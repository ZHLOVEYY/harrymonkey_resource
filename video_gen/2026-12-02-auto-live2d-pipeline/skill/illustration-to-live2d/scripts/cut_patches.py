#!/usr/bin/env python3
"""Cut expression patches for a registered Live2D bundle.

  eyes_closed   from a same-framing AI edit (eyes closed + mouth closed), registered on the face crop
  mouth_closed  from the same edit
  mouth_open    from the source itself (the original mouth), masked by its difference from the
                featureless face layer

The edit was generated from a square face crop of the source; this script maps crop coordinates onto
the bundle canvas (crop offset + rescale), computes the per-pixel difference between the registered
edit and the source, and turns it into feathered alpha masks inside tight per-feature ROIs.
Left and right eyes use two separate ROIs so the blink patch can never touch the mouth.

usage: cut_patches.py <config.json>
{
  "bundle_dir": "...", "source": "<studio png>", "face_crop": "<crop png>", "expr": "<edit png>",
  "ss": 2, "crop_to_source": [scale, tx, ty] (crop px -> source px: s*x + t),
  "win": [x0, y0, x1, y1]              source-px window that holds eyes + mouth
  "eyes_rois": [[x0,y0,x1,y1], [..]], "mouth_roi": [x0,y0,x1,y1],
  "patches": {"face": "face", "eyes": "eyes"}   bundle layer names used as the featureless reference
}
"""
import json
import os
import sys

import cv2
import numpy as np


def register_edit(crop_rgb, expr_rgb, static_mask):
    sift = cv2.SIFT_create(nfeatures=0, contrastThreshold=0.01)
    gc = cv2.cvtColor(crop_rgb, cv2.COLOR_RGB2GRAY)
    ge = cv2.cvtColor(expr_rgb, cv2.COLOR_RGB2GRAY)
    kc, dc = sift.detectAndCompute(gc, static_mask)
    ke, de = sift.detectAndCompute(ge, None)
    bf = cv2.BFMatcher(cv2.NORM_L2)
    good = [m for m, n in bf.knnMatch(de, dc, k=2) if m.distance < 0.75 * n.distance]
    src = np.float32([ke[g.queryIdx].pt for g in good]).reshape(-1, 1, 2)
    dst = np.float32([kc[g.trainIdx].pt for g in good]).reshape(-1, 1, 2)
    M, inl = cv2.estimateAffinePartial2D(src, dst, method=cv2.RANSAC, ransacReprojThreshold=2.0, maxIters=5000)
    return M, int(inl.sum()), len(good)


def feather(mask, dilate_px, blur_px):
    m = cv2.morphologyEx(mask, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, np.ones((21, 21), np.uint8))
    m = cv2.dilate(m, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (dilate_px * 2 + 1, dilate_px * 2 + 1)))
    return cv2.GaussianBlur(m, (blur_px * 2 + 1, blur_px * 2 + 1), 0)


def main():
    with open(sys.argv[1]) as fh:
        cfg = json.load(fh)
    B = cfg["bundle_dir"]
    SS = int(cfg.get("ss", 2))
    crop_rgb = cv2.cvtColor(cv2.imread(cfg["face_crop"], cv2.IMREAD_COLOR), cv2.COLOR_BGR2RGB)
    expr_rgb = cv2.cvtColor(cv2.imread(cfg["expr"], cv2.IMREAD_COLOR), cv2.COLOR_BGR2RGB)
    source = cv2.cvtColor(cv2.imread(cfg["source"], cv2.IMREAD_COLOR), cv2.COLOR_BGR2RGB)

    # 1. register the edit on the crop, using only static pixels (everything but the eyes/mouth box)
    sx0, sy0, sx1, sy1 = [int(v) for v in cfg["static_box"]]
    static = np.ones(crop_rgb.shape[:2], np.uint8) * 255
    static[sy0:sy1, sx0:sx1] = 0
    M, n_inl, n_good = register_edit(crop_rgb, expr_rgb, static)
    warped = cv2.warpAffine(expr_rgb, M, (crop_rgb.shape[1], crop_rgb.shape[0]), flags=cv2.INTER_LANCZOS4)
    d0 = np.abs(warped.astype(np.float32) - crop_rgb.astype(np.float32)).mean(axis=2)
    print(f"edit registration: inliers {n_inl}/{n_good}, scale {np.hypot(M[0, 0], M[1, 0]):.4f}, "
          f"static mean abs diff {d0[static > 0].mean():.2f}")

    # 2. sample source and registered edit in the eye/mouth window at bundle resolution
    x0, y0, x1, y1 = cfg["win"]
    k, tx, ty = cfg["crop_to_source"]
    # crop px -> window px: scale k*SS, translate so that source x0,y0 maps to 0,0
    A = np.float32([[k * SS, 0, (tx - x0) * SS], [0, k * SS, (ty - y0) * SS]])
    win_w, win_h = (x1 - x0) * SS, (y1 - y0) * SS
    edit_win = cv2.warpAffine(warped, A, (win_w, win_h), flags=cv2.INTER_LANCZOS4)
    src_win = cv2.warpAffine(crop_rgb, A, (win_w, win_h), flags=cv2.INTER_LANCZOS4)
    diff = np.abs(edit_win.astype(np.float32) - src_win.astype(np.float32)).mean(axis=2)

    # reference upsampled source (bundle scale) for the open-mouth pixels
    src_full = cv2.resize(source, None, fx=SS, fy=SS, interpolation=cv2.INTER_LANCZOS4)
    src_full_win = src_full[y0 * SS:y1 * SS, x0 * SS:x1 * SS]

    # 3. featureless reference = bundle face (+ eyes) layers composited in this window
    ref = np.zeros((win_h, win_w, 3), np.float32)
    for name in cfg["patches"].values():
        L = next(l for l in json.load(open(os.path.join(B, "rig.json")))["layers"] if l["name"] == name)
        im = cv2.cvtColor(cv2.imread(os.path.join(B, L["file"]), cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA).astype(np.float32)
        # layer may be cropped to the canvas; place it on a window-sized canvas
        lx, ly = L["x"] - x0 * SS, L["y"] - y0 * SS
        canvas = np.zeros((win_h, win_w, 4), np.float32)
        sx, sy = max(0, lx), max(0, ly)
        ex, ey = min(win_w, lx + im.shape[1]), min(win_h, ly + im.shape[0])
        if ex > sx and ey > sy:
            canvas[sy:ey, sx:ex] = im[sy - ly:ey - ly, sx - lx:ex - lx]
        a = canvas[:, :, 3:4] / 255.0
        ref = canvas[:, :, :3] * a + ref * (1 - a)
    diff_open = np.abs(src_full_win.astype(np.float32) - ref).mean(axis=2)

    def roi_mask(roi):
        m = np.zeros((win_h, win_w), np.uint8)
        rx0, ry0, rx1, ry1 = [int(v) for v in roi]
        m[(ry0 - y0) * SS:(ry1 - y0) * SS, (rx0 - x0) * SS:(rx1 - x0) * SS] = 255
        return m

    def cut(rgb, alpha, label):
        ys, xs = np.where(alpha > 2)
        bx0, by0, bx1, by1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
        rgba = np.dstack([rgb[by0:by1, bx0:bx1], alpha[by0:by1, bx0:bx1]])
        path = os.path.join(B, "layers", f"{label}.png")
        cv2.imwrite(path, cv2.cvtColor(rgba, cv2.COLOR_RGBA2BGRA))
        return {"name": label, "file": f"layers/{label}.png", "x": int(x0 * SS + bx0), "y": int(y0 * SS + by0),
                "w": int(bx1 - bx0), "h": int(by1 - by0), "parent": "head", "role": "patch",
                "alpha_px": int((alpha > 128).sum())}

    out = []
    m = np.zeros((win_h, win_w), np.uint8)
    for roi in cfg["eyes_rois"]:
        m = cv2.bitwise_or(m, roi_mask(roi))
    eyes_a = feather(((diff > float(cfg.get("thr", 12.0))) & (m > 0)).astype(np.uint8) * 255, 18, 9)
    out.append(cut(edit_win, eyes_a, "eyes_closed"))
    m = roi_mask(cfg["mouth_roi"])
    mouth_closed_a = feather(((diff > float(cfg.get("thr", 12.0))) & (m > 0)).astype(np.uint8) * 255, 14, 7)
    out.append(cut(edit_win, mouth_closed_a, "mouth_closed"))
    mouth_open_a = feather(((diff_open > float(cfg.get("thr_open", 22.0))) & (m > 0)).astype(np.uint8) * 255, 8, 5)
    out.append(cut(src_full_win, mouth_open_a, "mouth_open"))

    rig_path = os.path.join(B, "rig.json")
    rig = json.load(open(rig_path))
    rig["layers"] = [l for l in rig["layers"] if l.get("role") != "patch"]
    z = max(l["z"] for l in rig["layers"]) + 1
    for i, p in enumerate(out):
        p["z"] = z + i
        rig["layers"].append(p)
    rig["expr_registration"] = {"inliers": n_inl, "good": n_good, "static_diff": round(float(d0[static > 0].mean()), 2)}
    json.dump(rig, open(rig_path, "w"), indent=1)
    for p in out:
        print(f"{p['name']:14s} {p['w']}x{p['h']} at bundle ({p['x']},{p['y']})  alpha px {p['alpha_px']}")

    # check image: source | edit registered | eyes_closed over source | closed eyes+mouth over source
    def over(base, rgba_patch, P):
        c = base.copy()
        px0, py0 = P["x"] - x0 * SS, P["y"] - y0 * SS
        im = rgba_patch.astype(np.float32)
        a = im[:, :, 3:4] / 255.0
        roi = c[py0:py0 + im.shape[0], px0:px0 + im.shape[1]]
        c[py0:py0 + im.shape[0], px0:px0 + im.shape[1]] = im[:, :, :3] * a + roi * (1 - a)
        return c

    def load(p):
        return cv2.cvtColor(cv2.imread(os.path.join(B, p["file"]), cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA)
    ec, mc, mo = load(out[0]), load(out[1]), load(out[2])
    a = over(src_full_win, ec, out[0])
    b = over(a, mc, out[1])
    c = over(src_full_win, mo, out[2])
    strip = np.concatenate([edit_win, src_full_win, c.astype(np.uint8), b.astype(np.uint8)], axis=1)
    fx = 1800.0 / strip.shape[1]
    cv2.imwrite(os.path.join(B, "check_patches.png"), cv2.cvtColor(cv2.resize(strip, None, fx=fx, fy=fx, interpolation=cv2.INTER_AREA), cv2.COLOR_RGB2BGR))


if __name__ == "__main__":
    main()
