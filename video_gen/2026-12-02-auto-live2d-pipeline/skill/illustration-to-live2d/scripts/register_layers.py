#!/usr/bin/env python3
"""Config-driven registration + bundling of AI-decomposed Live2D parts onto the source canvas.

Every decomposed part is cropped AND at its own scale, so each one is registered back onto the
source canvas by the method that suits its texture, then resampled to a common bundle scale and
cropped to its own bbox for the web stage.

  sift   : textured parts (hair, torso, dress, legs, tail, arms)   -> SIFT similarity + RANSAC
  edge   : crisp outlined parts without texture (neck, ears)        -> alpha border vs. Sobel edges
  cover  : a complete featureless face oval                        -> skin cover + jaw-border snap
  jaw    : smooth face skin with a visible jawline only            -> lower jawline border vs. edges
  ssd    : small distinct parts (eyes, brows, gems)                 -> exact masked SSD in a window

usage: register_layers.py <config.json>
{
  "source": "inputs/character_studio.png",   reference canvas (what the parts were split from)
  "layers_dir": "build/parts",               L01..LNN.png as returned by the decomposer
  "out_dir": "build/bundle",
  "bg": "L01.png",                           full-canvas background layer (optional)
  "ss": 2,                                   bundle supersampling relative to the source canvas
  "parts": [                                 back to front
    {"file": "L02.png", "name": "back_hair", "method": "sift", "parent": "back_hair"},
    {"file": "L10.png", "name": "neck", "method": "edge", "parent": "head",
     "win": [x0, y0, x1, y1], "scale": [smin, smax], "skip_top": 0.3, "extend_bottom": 30},
    {"file": "L11.png", "name": "face", "method": "cover", "parent": "head",
     "win": [x0, y0, x1, y1], "scale": [smin, smax], "ymax": <chin row in source px>, "edge_w": 1.5},
    {"file": "L14.png", "name": "eyes", "method": "ssd", "parent": "head",
     "win": [x0, y0, x1, y1], "scale": [smin, smax]},
    {"file": "L13.png", "name": "ear", "method": "edge", "parent": "head",
     "split": [{"suffix": "left", "win": [..], "scale": [..]}, {"suffix": "right", "win": [..], "scale": [..]}]}
  ]
}
"split" cuts one fused layer into its connected components (left to right) and registers each
piece on its own window. Writes <out_dir>/layers/*.png, rig.json, check_parts.png, check_rebuild.png.
"""
import json
import os
import sys

import cv2
import numpy as np


def resize_premultiplied(rgba, s):
    """resize without colour fringes: premultiply -> resample -> unpremultiply"""
    if abs(s - 1.0) < 1e-6:
        return rgba
    a = rgba[:, :, 3:4].astype(np.float32) / 255.0
    pm = np.concatenate([rgba[:, :, :3].astype(np.float32) * a, a * 255.0], axis=2)
    interp = cv2.INTER_AREA if s < 1 else cv2.INTER_LANCZOS4
    out = cv2.resize(pm, None, fx=s, fy=s, interpolation=interp)
    a2 = np.maximum(out[:, :, 3:4], 1e-4) / 255.0
    rgb = np.clip(out[:, :, :3] / a2, 0, 255)
    return np.concatenate([rgb, np.clip(out[:, :, 3:4], 0, 255)], axis=2).astype(np.uint8)


def sift_place(gray, k1, d1, bf, sift, layer):
    mask = (layer[:, :, 3] > 200).astype(np.uint8) * 255
    k2, d2 = sift.detectAndCompute(cv2.cvtColor(layer[:, :, :3], cv2.COLOR_RGB2GRAY), mask)
    if d2 is None:
        return None
    good = [m for m, n in (pr for pr in bf.knnMatch(d2, d1, k=2) if len(pr) == 2) if m.distance < 0.85 * n.distance]
    if len(good) < 6:
        return None
    src = np.float32([k2[g.queryIdx].pt for g in good]).reshape(-1, 1, 2)
    dst = np.float32([k1[g.trainIdx].pt for g in good]).reshape(-1, 1, 2)
    M, inl = cv2.estimateAffinePartial2D(src, dst, method=cv2.RANSAC, ransacReprojThreshold=3.0, maxIters=5000)
    if M is None or int(inl.sum()) < 8:
        return None
    return {"scale": float(np.hypot(M[0, 0], M[1, 0])), "x": float(M[0, 2]), "y": float(M[1, 2]),
            "angle": float(np.degrees(np.arctan2(M[1, 0], M[0, 0]))), "inliers": int(inl.sum())}


def masked_ssd_map(img, tpl, msk):
    """exact masked SSD for every placement (FFT correlation), normalised per masked pixel"""
    h, w = tpl.shape[:2]
    mt = tpl * msk[..., None]
    const = float((mt * tpl).sum())
    r = np.zeros((img.shape[0] - h + 1, img.shape[1] - w + 1), np.float64)
    for c in range(3):
        r += -2.0 * cv2.matchTemplate(img[..., c], mt[..., c], cv2.TM_CCORR)
        r += cv2.matchTemplate(img[..., c] ** 2, msk, cv2.TM_CCORR)
    return (r + const) / max(float(msk.sum()), 1.0)


def ssd_place(orig, layer, win, srange):
    (x0, y0, x1, y1) = win
    region = orig[y0:y1, x0:x1].astype(np.float32)
    cands = []
    for s in np.arange(srange[0], srange[1], 0.01):
        rs = resize_premultiplied(layer, float(s))
        h, w = rs.shape[:2]
        if h >= region.shape[0] or w >= region.shape[1] or h < 6 or w < 6:
            continue
        msk = (rs[:, :, 3] > 250).astype(np.float32)
        msk = cv2.erode(msk, np.ones((3, 3), np.uint8))
        if msk.sum() < 40:
            continue
        m = masked_ssd_map(region, rs[:, :, :3].astype(np.float32), msk)
        j, i = np.unravel_index(np.argmin(m), m.shape)
        cands.append((float(m[j, i]), float(s), int(i + x0), int(j + y0), w, h))
    cands.sort()
    return cands


def jaw_place(orig, layer, win, srange):
    """Align smooth face skin by its lower jawline alpha border against source luminance edges.
    Interior-only colour matching lets a smooth skin fill scale up and swallow its template."""
    (x0, y0, x1, y1) = win
    g = cv2.cvtColor(orig[y0:y1, x0:x1], cv2.COLOR_RGB2GRAY).astype(np.float32)
    edge = np.hypot(cv2.Sobel(g, cv2.CV_32F, 1, 0, ksize=3), cv2.Sobel(g, cv2.CV_32F, 0, 1, ksize=3))
    cands = []
    for s in np.arange(srange[0], srange[1], 0.005):
        rs = resize_premultiplied(layer, float(s))
        h, w = rs.shape[:2]
        if h >= edge.shape[0] or w >= edge.shape[1] or h < 20 or w < 20:
            continue
        a = (rs[:, :, 3] > 128).astype(np.uint8)
        border = cv2.dilate(a, np.ones((3, 3), np.uint8)) - cv2.erode(a, np.ones((3, 3), np.uint8))
        border[:int(h * 0.45), :] = 0  # lower jaw + chin silhouette only; the forehead sits under bangs
        if border.sum() < 40:
            continue
        score = cv2.matchTemplate(edge, border.astype(np.float32), cv2.TM_CCORR) / float(border.sum())
        j, i = np.unravel_index(np.argmax(score), score.shape)
        cands.append((float(score[j, i]), float(s), int(x0 + i), int(y0 + j), w, h))
    cands.sort(reverse=True)
    return cands


def edge_place(orig, layer, win, srange, skip_top=0.0):
    """Align a crisp-outlined part by its alpha border against source luminance edges.
    `skip_top` drops the top fraction of the border (hidden behind another part, no edge there)."""
    (x0, y0, x1, y1) = win
    g = cv2.cvtColor(orig[y0:y1, x0:x1], cv2.COLOR_RGB2GRAY).astype(np.float32)
    edge = np.hypot(cv2.Sobel(g, cv2.CV_32F, 1, 0, ksize=3), cv2.Sobel(g, cv2.CV_32F, 0, 1, ksize=3))
    cands = []
    for s in np.arange(srange[0], srange[1], 0.005):
        rs = resize_premultiplied(layer, float(s))
        h, w = rs.shape[:2]
        if h >= edge.shape[0] or w >= edge.shape[1] or h < 20 or w < 20:
            continue
        a = (rs[:, :, 3] > 128).astype(np.uint8)
        border = cv2.dilate(a, np.ones((3, 3), np.uint8)) - cv2.erode(a, np.ones((3, 3), np.uint8))
        border[:int(h * skip_top), :] = 0
        if border.sum() < 40:
            continue
        score = cv2.matchTemplate(edge, border.astype(np.float32), cv2.TM_CCORR) / float(border.sum())
        j, i = np.unravel_index(np.argmax(score), score.shape)
        cands.append((float(score[j, i]), float(s), int(x0 + i), int(y0 + j), w, h))
    cands.sort(reverse=True)
    return cands


def cover_place(orig, layer, win, srange, ymax, edge_w=1.0):
    """Align a complete featureless face oval: it must cover every face-skin pixel of the source
    above the chin line (`ymax`), and must not spill onto anything that is not hair or outline
    (neck and chest skin below `ymax`, collar, background). Eye and mouth strokes cut the skin
    region into pieces, so it is split by the chin height, not by connected components.
    A border-vs-edges term (`edge_w`) then snaps the oval's lower outline onto the chin line.
    Works where the jawline alone is ambiguous (3/4 view, cheek hidden under a side lock)."""
    (x0, y0, x1, y1) = win
    reg = orig[y0:y1, x0:x1].astype(np.int16)
    r, g, b = reg[..., 0], reg[..., 1], reg[..., 2]
    skin = (r > 205) & (r - b > 14) & (r - g > 8)
    below = np.arange(y0, y1)[:, None] >= ymax
    face = (skin & ~below).astype(np.float32)
    face = cv2.erode(face, np.ones((3, 3), np.uint8))
    hair = (b > r + 8) | ((r + g + b) < 330)
    bad = ((~skin & ~hair) | (skin & below)).astype(np.float32)
    gray = cv2.cvtColor(orig[y0:y1, x0:x1], cv2.COLOR_RGB2GRAY).astype(np.float32)
    edge = np.hypot(cv2.Sobel(gray, cv2.CV_32F, 1, 0, ksize=3), cv2.Sobel(gray, cv2.CV_32F, 0, 1, ksize=3))
    cands = []
    for s in np.arange(srange[0], srange[1], 0.005):
        rs = resize_premultiplied(layer, float(s))
        h, w = rs.shape[:2]
        if h >= face.shape[0] or w >= face.shape[1] or h < 20 or w < 20:
            continue
        a = (rs[:, :, 3] > 128).astype(np.uint8)
        oval = cv2.erode(a.astype(np.float32), np.ones((5, 5), np.uint8))
        if oval.sum() < 200:
            continue
        border = (cv2.dilate(a, np.ones((3, 3), np.uint8)) - cv2.erode(a, np.ones((3, 3), np.uint8)))
        border[:int(h * 0.5), :] = 0  # jaw and chin outline only
        cover = 4.0 * cv2.matchTemplate(face, oval, cv2.TM_CCORR) - 3.0 * cv2.matchTemplate(bad, oval, cv2.TM_CCORR)
        snap = cv2.matchTemplate(edge, border.astype(np.float32), cv2.TM_CCORR) / max(float(border.sum()), 1.0)
        score = cover / float(face.sum()) + edge_w * snap / 1000.0
        j, i = np.unravel_index(np.argmax(score), score.shape)
        cands.append((float(score[j, i]), float(s), int(x0 + i), int(y0 + j), w, h))
    cands.sort(reverse=True)
    return cands


def split_components(layer):
    """Split a multi-part layer into its connected components (left to right by centroid)."""
    a = (layer[:, :, 3] > 128).astype(np.uint8)
    a = cv2.morphologyEx(a, cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8))
    n, lbl = cv2.connectedComponents(a, connectivity=8)
    comps = []
    for k in range(1, n):
        m = lbl == k
        if m.sum() < 200:
            continue
        ys, xs = np.where(m)
        sub = layer[ys.min():ys.max() + 1, xs.min():xs.max() + 1].copy()
        keep = cv2.dilate(m[ys.min():ys.max() + 1, xs.min():xs.max() + 1].astype(np.uint8), np.ones((7, 7), np.uint8))
        sub[:, :, 3] = (sub[:, :, 3] * keep).astype(np.uint8)
        comps.append((float(xs.mean()), sub))
    comps.sort(key=lambda c: c[0])
    return [c[1] for c in comps]


def extend_bottom(rgba, px):
    """Repeat interior rows from just above the bottom edge downward, so the part tucks behind the
    part in front of it. Rows 8..14 px above the bottom are skin/fabric, not the dark outline row."""
    if px <= 0:
        return rgba
    h, w = rgba.shape[:2]
    out = np.zeros((h + px, w, 4), np.uint8)
    out[:h] = rgba
    row = rgba[max(0, h - 12)]
    out[h:] = row[None]
    return out


def checker(h, w, cell=16):
    yy, xx = np.mgrid[0:h, 0:w]
    chk = (((yy // cell) + (xx // cell)) % 2)[..., None].astype(np.float32)
    return chk * 55 + (1 - chk) * 85


def register(orig, gray, k1, d1, bf, sift, name, layer, part):
    """Register one part image on the source canvas -> (scale, x, y, report) or None."""
    method = part["method"]
    if method == "sift":
        p = sift_place(gray, k1, d1, bf, sift, layer)
        if p is None:
            print("SIFT FAILED", name)
            return None
        return p["scale"], p["x"], p["y"], {"method": "sift", **p}
    if method == "jaw":
        c = jaw_place(orig, layer, part["win"], part["scale"])
        if not c:
            print("JAW FAILED", name)
            return None
        return c[0][1], float(c[0][2]), float(c[0][3]), {"method": "jaw-edge-contour", "top3": [list(map(lambda z: round(z, 2), q)) for q in c[:3]]}
    if method == "edge":
        c = edge_place(orig, layer, part["win"], part["scale"], part.get("skip_top", 0.0))
        if not c:
            print("EDGE FAILED", name)
            return None
        return c[0][1], float(c[0][2]), float(c[0][3]), {"method": "border-vs-edges", "top3": [list(map(lambda z: round(z, 2), q)) for q in c[:3]]}
    if method == "cover":
        c = cover_place(orig, layer, part["win"], part["scale"], part["ymax"], part.get("edge_w", 1.0))
        if not c:
            print("COVER FAILED", name)
            return None
        return c[0][1], float(c[0][2]), float(c[0][3]), {"method": "skin-cover+jaw-snap", "top3": [list(map(lambda z: round(z, 3), q)) for q in c[:3]]}
    c = ssd_place(orig, layer, part["win"], part["scale"])
    if not c:
        print("SSD FAILED", name)
        return None
    return c[0][1], float(c[0][2]), float(c[0][3]), {"method": "masked-ssd", "top3": [list(map(lambda z: round(z, 1), q)) for q in c[:3]]}


def main():
    with open(sys.argv[1]) as fh:
        cfg = json.load(fh)
    src_path, layers_dir, out_dir = cfg["source"], cfg["layers_dir"], cfg["out_dir"]
    SS = int(cfg.get("ss", 2))
    os.makedirs(os.path.join(out_dir, "layers"), exist_ok=True)
    orig = cv2.cvtColor(cv2.imread(src_path, cv2.IMREAD_COLOR), cv2.COLOR_BGR2RGB)
    H, W = orig.shape[:2]
    gray = cv2.cvtColor(orig, cv2.COLOR_RGB2GRAY)
    sift = cv2.SIFT_create(nfeatures=0, contrastThreshold=0.01, edgeThreshold=12)
    k1, d1 = sift.detectAndCompute(gray, None)
    bf = cv2.BFMatcher(cv2.NORM_L2)

    bundle, report = {}, {}
    for part in cfg["parts"]:
        name = part["name"]
        path = os.path.join(layers_dir, part["file"])
        layer = cv2.cvtColor(cv2.imread(path, cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA)
        pieces = [(name, layer, part)]
        if part.get("split"):
            # a layer holding several parts (left + right ear): register each piece on its own
            comps = split_components(layer)
            pieces = []
            for suffix, sub in zip(part["split"], comps):
                spec = dict(part)
                spec.update(suffix)
                pieces.append((f"{name}_{suffix['suffix']}", sub, spec))
        for pname, piece, spec in pieces:
            res = register(orig, gray, k1, d1, bf, sift, pname, piece, spec)
            if res is None:
                continue
            s, x, y, rep = res
            rs = resize_premultiplied(piece, s * SS)
            rs = extend_bottom(rs, int(spec.get("extend_bottom", 0) * SS))
            h, w = rs.shape[:2]
            bx, by = int(round(x * SS)), int(round(y * SS))
            ys, xs = np.where(rs[:, :, 3] > 0)
            if len(ys) == 0:
                continue
            cx0, cx1, cy0, cy1 = int(xs.min()), int(xs.max()) + 1, int(ys.min()), int(ys.max()) + 1
            bundle[pname] = (rs[cy0:cy1, cx0:cx1], bx + cx0, by + cy0)
            rep.update(source_scale=round(s, 4), bundle_size=[cx1 - cx0, cy1 - cy0])
            report[pname] = rep
            print(f"{pname:14s} {rep['method']:20s} scale {s:.3f} -> bundle {SS}x: origin ({bx + cx0},{by + cy0}) "
                  f"size {cx1 - cx0}x{cy1 - cy0}"
                  + (f"  inliers {rep['inliers']}" if "inliers" in rep else f"  top3 {rep['top3']}"))
            if not part.get("split"):
                break

    # stack back to front on a canvas for the fidelity check
    comp = np.zeros((H * SS, W * SS, 4), np.uint8)
    rig = {"canvas": {"w": W * SS, "h": H * SS, "supersample": SS}, "source_px": [W, H], "layers": [], "placement": report}
    if cfg.get("bg"):
        bg = cv2.cvtColor(cv2.imread(os.path.join(layers_dir, cfg["bg"]), cv2.IMREAD_COLOR), cv2.COLOR_BGR2RGB).astype(np.float32)
        if bg.shape[:2] == orig.shape[:2]:
            # the decomposer repaints the backdrop a little brighter than the source: fit a per-channel
            # linear map on the character-free border frame so a split screen shows the same grey
            fr = np.zeros((H, W), bool)
            fr[:20, :] = fr[-20:, :] = True
            fr[:, :60] = fr[:, -60:] = True
            before = np.abs(bg - orig)[fr].mean()
            for c in range(3):
                a, b = np.polyfit(bg[:, :, c][fr], orig[:, :, c].astype(np.float32)[fr], 1)
                bg[:, :, c] = bg[:, :, c] * a + b
            print(f"bg colour match: mean abs diff on border frame {before:.2f} -> {np.abs(bg - orig)[fr].mean():.2f}")
        bg = np.clip(bg, 0, 255).astype(np.uint8)
        cv2.imwrite(os.path.join(out_dir, "bg.png"), cv2.cvtColor(bg, cv2.COLOR_RGB2BGR))
        rig["bg"] = "bg.png"
    ordered = []  # (part, piece names) back to front
    for part in cfg["parts"]:
        names = [f"{part['name']}_{s['suffix']}" for s in part["split"]] if part.get("split") else [part["name"]]
        ordered.append((part, names))
    for z, (part, names) in enumerate(ordered):
        for name in names:
            if name not in bundle:
                continue
            crop, ox, oy = bundle[name]
            x0, y0 = max(0, ox), max(0, oy)
            x1, y1 = min(W * SS, ox + crop.shape[1]), min(H * SS, oy + crop.shape[0])
            piece = crop[y0 - oy:y1 - oy, x0 - ox:x1 - ox]
            roi = comp[y0:y1, x0:x1]
            a = piece[:, :, 3:4].astype(np.float32) / 255.0
            roi[:, :, :3] = (piece[:, :, :3] * a + roi[:, :, :3] * (1 - a)).astype(np.uint8)
            roi[:, :, 3] = np.maximum(roi[:, :, 3], piece[:, :, 3])
            f = os.path.join(out_dir, "layers", f"{name}.png")
            cv2.imwrite(f, cv2.cvtColor(piece, cv2.COLOR_RGBA2BGRA))
            rig["layers"].append({"name": name, "file": f"layers/{name}.png", "x": int(x0), "y": int(y0),
                                  "w": int(x1 - x0), "h": int(y1 - y0), "z": z, "parent": part.get("parent", "root"),
                                  "role": "part"})
            bundle[name] = (piece, x0, y0)

    up = cv2.resize(orig, None, fx=SS, fy=SS, interpolation=cv2.INTER_LINEAR)
    m = comp[:, :, 3] > 250
    diff = np.abs(comp[:, :, :3].astype(np.int16) - up.astype(np.int16)).sum(axis=2)
    rig["fidelity"] = {"opaque_px": int(m.sum()), "share_of_canvas": round(float(m.mean()), 4),
                       "pixels_within_12_of_source": round(float((diff[m] < 12).mean()), 4) if m.any() else 0,
                       "mean_abs_diff": round(float(diff[m].mean()), 3) if m.any() else 0}
    print("fidelity:", rig["fidelity"])
    with open(os.path.join(out_dir, "rig.json"), "w") as fh:
        json.dump(rig, fh, indent=1)

    # check_parts.png: every part on a checkerboard, labelled, in stacking order
    tiles = []
    for name, (piece, ox, oy) in bundle.items():
        ph, pw = piece.shape[:2]
        cell = np.zeros((360, 300, 3), np.uint8)
        cell[:] = checker(360, 300)
        sc = min(280 / pw, 320 / ph)
        rs = cv2.resize(piece, (max(1, int(pw * sc)), max(1, int(ph * sc))), interpolation=cv2.INTER_AREA)
        rh, rw = rs.shape[:2]
        a = rs[:, :, 3:4].astype(np.float32) / 255.0
        ox2, oy2 = (300 - rw) // 2, (360 - rh) // 2 + 10
        cell[oy2:oy2 + rh, ox2:ox2 + rw] = (rs[:, :, :3] * a + cell[oy2:oy2 + rh, ox2:ox2 + rw] * (1 - a)).astype(np.uint8)
        cv2.putText(cell, f"{name} ({pw}x{ph})", (8, 22), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (255, 255, 255), 1, cv2.LINE_AA)
        tiles.append(cell)
    cols = 5
    rows = [tiles[i:i + cols] for i in range(0, len(tiles), cols)]
    rows = [r + [np.zeros_like(tiles[0])] * (cols - len(r)) for r in rows]
    cv2.imwrite(os.path.join(out_dir, "check_parts.png"), cv2.cvtColor(np.concatenate([np.concatenate(r, axis=1) for r in rows], axis=0), cv2.COLOR_RGB2BGR))

    # check_rebuild.png: source | rebuild over checkerboard
    vis = (comp[:, :, :3] * (comp[:, :, 3:4] / 255.0) + checker(H * SS, W * SS, 64) * (1 - comp[:, :, 3:4] / 255.0)).astype(np.uint8)
    strip = np.concatenate([up, vis], axis=1)
    fx = 1000.0 / strip.shape[1]
    cv2.imwrite(os.path.join(out_dir, "check_rebuild.png"),
                cv2.cvtColor(cv2.resize(strip, None, fx=fx, fy=fx, interpolation=cv2.INTER_AREA), cv2.COLOR_RGB2BGR))


if __name__ == "__main__":
    main()
