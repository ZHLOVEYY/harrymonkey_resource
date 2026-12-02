#!/usr/bin/env python3
"""Assemble a zero-seam 2.5D Live2D rig bundle for the DeepSeek whale-girl illustration.

Combines:
  1. MiniMax Design `layer_decompose` outputs:
     - L01.png      : inpainted warm room background
     - L02_base.png : clean full-character cutout with surface accessories inpainted out
     - L03..L08.png : 6 surface accessories (ear bows, whale apron badge, skirt bows, collar gem)
  2. Clean contour-based local sub-layer segmentation on L02_base (because general AI layer_decompose
     keeps thick-outline chibi characters fused as one cutout):
     - whale_tail   : bottom-left protruding tail, extended inward behind the skirt hem
     - back_hair    : long blue wavy back hair (left + right), extended inward behind torso/head
     - body         : continuous torso + heart-hands + dress + legs (zero shoulder/arm cut seams!),
                      with collar extended slightly upward behind the chin (zero neck gap!)
     - head         : full head silhouette along the exact chin/cheek curve (zero face-scale bulge!)
  3. MiniMax Design `MiniMax-H3-Image` closed-eyes + closed-mouth expression image:
     - registered via SIFT + ECC onto the face crop, cut by exact difference mask + feathered alpha
       into `eyes_closed` and `mouth_closed` patches (plus `mouth_open` vowel-warp patch).

usage: whale_assemble.py <orig.png> <face_crop.png> <expr_closed.png> <layers_dir> <out_dir>
"""
import json
import os
import sys

import cv2
import numpy as np


def resize_premultiplied(rgba, s):
    if abs(s - 1.0) < 1e-6:
        return rgba
    a = rgba[:, :, 3:4].astype(np.float32) / 255.0
    pm = np.concatenate([rgba[:, :, :3].astype(np.float32) * a, a * 255.0], axis=2)
    interp = cv2.INTER_AREA if s < 1 else cv2.INTER_LANCZOS4
    out = cv2.resize(pm, None, fx=s, fy=s, interpolation=interp)
    a2 = np.maximum(out[:, :, 3:4], 1e-4) / 255.0
    rgb = np.clip(out[:, :, :3] / a2, 0, 255)
    return np.concatenate([rgb, np.clip(out[:, :, 3:4], 0, 255)], axis=2).astype(np.uint8)


def sift_place_on_canvas(orig_rgb, layer_rgba, H, W, min_inliers=8):
    sift = cv2.SIFT_create(nfeatures=0, contrastThreshold=0.01, edgeThreshold=12)
    g1 = cv2.cvtColor(orig_rgb, cv2.COLOR_RGB2GRAY)
    g2 = cv2.cvtColor(layer_rgba[:, :, :3], cv2.COLOR_RGB2GRAY)
    m2 = (layer_rgba[:, :, 3] > 200).astype(np.uint8) * 255
    k1, d1 = sift.detectAndCompute(g1, None)
    k2, d2 = sift.detectAndCompute(g2, m2)
    if d2 is None or len(k2) < 6:
        return None, None
    bf = cv2.BFMatcher(cv2.NORM_L2)
    good = [m for pr in bf.knnMatch(d2, d1, k=2) if len(pr) == 2 for m, n in [pr] if m.distance < 0.80 * n.distance]
    if len(good) < 6:
        return None, None
    src = np.float32([k2[g.queryIdx].pt for g in good]).reshape(-1, 1, 2)
    dst = np.float32([k1[g.trainIdx].pt for g in good]).reshape(-1, 1, 2)
    M, inl = cv2.estimateAffinePartial2D(src, dst, method=cv2.RANSAC, ransacReprojThreshold=2.5, maxIters=5000)
    if M is None or int(inl.sum()) < min_inliers:
        return None, None
    # Premultiplied warp onto canvas to avoid dark halos
    a = layer_rgba[:, :, 3:4].astype(np.float32) / 255.0
    pm = np.concatenate([layer_rgba[:, :, :3].astype(np.float32) * a, a * 255.0], axis=2)
    warped = cv2.warpAffine(pm, M, (W, H), flags=cv2.INTER_LANCZOS4, borderMode=cv2.BORDER_CONSTANT, borderValue=(0, 0, 0, 0))
    a2 = np.maximum(warped[:, :, 3:4], 1e-4) / 255.0
    rgb = np.clip(warped[:, :, :3] / a2, 0, 255)
    canvas = np.concatenate([rgb, np.clip(warped[:, :, 3:4], 0, 255)], axis=2).astype(np.uint8)
    s = float(np.hypot(M[0, 0], M[1, 0]))
    info = {"scale": round(s, 4), "tx": round(float(M[0, 2]), 2), "ty": round(float(M[1, 2]), 2), "inliers": int(inl.sum())}
    return canvas, info


def ssd_place_in_win(orig_rgb, layer_rgba, H, W, win, smin, smax):
    """Exact masked SSD placement for small accessories with few SIFT keypoints (e.g. collar gem)."""
    x0, y0, x1, y1 = win
    patch = orig_rgb[y0:y1, x0:x1].astype(np.float32)
    best = None
    for s in np.arange(smin, smax, 0.01):
        rs = resize_premultiplied(layer_rgba, float(s))
        h, w = rs.shape[:2]
        if h >= patch.shape[0] or w >= patch.shape[1] or h < 8 or w < 8:
            continue
        msk = (rs[:, :, 3] > 230).astype(np.float32)
        if msk.sum() < 40:
            continue
        tpl = rs[:, :, :3].astype(np.float32)
        mt = tpl * msk[..., None]
        const = float((mt * tpl).sum())
        r = np.zeros((patch.shape[0] - h + 1, patch.shape[1] - w + 1), np.float64)
        for c in range(3):
            r += -2.0 * cv2.matchTemplate(patch[..., c], mt[..., c], cv2.TM_CCORR)
            r += cv2.matchTemplate(patch[..., c] ** 2, msk, cv2.TM_CCORR)
        r = (r + const) / float(msk.sum())
        j, i = np.unravel_index(np.argmin(r), r.shape)
        score = float(r[j, i])
        if best is None or score < best[0]:
            best = (score, float(s), int(x0 + i), int(y0 + j), rs)
    score, s, bx, by, rs = best
    canvas = np.zeros((H, W, 4), np.uint8)
    h, w = rs.shape[:2]
    canvas[by:by + h, bx:bx + w] = rs
    return canvas, {"method": "masked-ssd", "scale": round(s, 4), "tx": bx, "ty": by, "ssd": round(score, 1)}


def extend_layer_inward(layer_rgba, target_mask, radius=28):
    """Extend a layer's RGB+alpha into `target_mask` via inpainting so rotating/swaying never opens a gap."""
    h, w = layer_rgba.shape[:2]
    orig_a = layer_rgba[:, :, 3] > 128
    grow = (target_mask > 0) & (~orig_a)
    if grow.sum() == 0:
        return layer_rgba
    # Dilate source region slightly to get clean boundary for Telea inpaint
    inpaint_mask = (grow.astype(np.uint8) * 255)
    # Seed RGB outside orig_a with nearest neighbor before Telea so borders don't pull black
    bgr = cv2.cvtColor(layer_rgba[:, :, :3], cv2.COLOR_RGB2BGR)
    # Use distance transform nearest-pixel fill inside `grow`, then blur slightly for smooth hidden backing
    _, idx = cv2.distanceTransformWithLabels((~orig_a).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    # Map label -> pixel coordinate
    oy, ox = np.where(orig_a)
    # OpenCV labels 1..N correspond to zero-pixels in row-major order
    ys, xs = np.where(grow)
    lbl = idx[ys, xs] - 1
    lbl = np.clip(lbl, 0, len(oy) - 1)
    out = layer_rgba.copy()
    out[ys, xs, :3] = layer_rgba[oy[lbl], ox[lbl], :3]
    # Smooth only the newly extended backing region
    blurred = cv2.GaussianBlur(out[:, :, :3], (15, 15), 0)
    out[ys, xs, :3] = blurred[ys, xs]
    # Soft alpha falloff at the outer edge of the extended region
    ext_union = (orig_a | grow).astype(np.uint8) * 255
    dist_out = cv2.distanceTransform(ext_union, cv2.DIST_L2, 5)
    new_a = layer_rgba[:, :, 3].copy()
    fade = np.clip(dist_out[ys, xs] / 6.0, 0, 1) * 255.0
    new_a[ys, xs] = np.maximum(new_a[ys, xs], fade.astype(np.uint8))
    out[:, :, 3] = new_a
    return out


def composite_over(dst, src):
    a = src[:, :, 3:4].astype(np.float32) / 255.0
    dst[:, :, :3] = (src[:, :, :3] * a + dst[:, :, :3] * (1.0 - a)).astype(np.uint8)
    dst[:, :, 3] = np.maximum(dst[:, :, 3], src[:, :, 3])


def save_layer(out_dir, name, canvas, z, parent="root", role="part", extra=None):
    ys, xs = np.where(canvas[:, :, 3] > 2)
    if len(ys) == 0:
        return None
    x0, x1, y0, y1 = int(xs.min()), int(xs.max()) + 1, int(ys.min()), int(ys.max()) + 1
    crop = canvas[y0:y1, x0:x1]
    path = os.path.join(out_dir, "layers", f"{name}.png")
    cv2.imwrite(path, cv2.cvtColor(crop, cv2.COLOR_RGBA2BGRA))
    entry = {"name": name, "file": f"layers/{name}.png", "x": x0, "y": y0, "w": x1 - x0, "h": y1 - y0,
             "z": z, "parent": parent, "role": role}
    if extra:
        entry.update(extra)
    return entry


def main():
    orig_path, crop_path, expr_path, layers_dir, out_dir = sys.argv[1:6]
    os.makedirs(os.path.join(out_dir, "layers"), exist_ok=True)

    orig = cv2.cvtColor(cv2.imread(orig_path, cv2.IMREAD_COLOR), cv2.COLOR_BGR2RGB)
    H, W = orig.shape[:2]

    # Copy background L01 directly
    bg = cv2.imread(os.path.join(layers_dir, "L01.png"), cv2.IMREAD_COLOR)
    cv2.imwrite(os.path.join(out_dir, "bg.png"), bg)

    # 1. Align clean base character (L02_base.png) onto 1080x1568 canvas
    base_raw = cv2.cvtColor(cv2.imread(os.path.join(layers_dir, "L02_base.png"), cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA)
    base, base_info = sift_place_on_canvas(orig, base_raw, H, W)
    assert base is not None, "Failed to align L02_base onto orig"
    print("L02_base aligned:", base_info)

    # 2. Align the 6 MiniMax Design accessories (L03..L08) onto canvas
    acc_specs = [
        ("bow_left",    "L03.png", "head", (40, 610, 210, 770),   (0.15, 0.50)),
        ("bow_right",   "L04.png", "head", (760, 340, 940, 520),  (0.15, 0.50)),
        ("whale_badge", "L05.png", "body", (610, 1020, 790, 1210),(0.15, 0.50)),
        ("skirt_bow_l", "L06.png", "body", (450, 1170, 610, 1340),(0.15, 0.50)),
        ("skirt_bow_r", "L07.png", "body", (760, 1150, 895, 1320),(0.15, 0.50)),
        ("collar_gem",  "L08.png", "body", (575, 815, 675, 915),  (0.15, 0.55)),
    ]
    accessories = {}
    placement = {"base_character": base_info}
    for name, fname, parent, win, srange in acc_specs:
        raw = cv2.cvtColor(cv2.imread(os.path.join(layers_dir, fname), cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA)
        canv, info = sift_place_on_canvas(orig, raw, H, W, min_inliers=8)
        if canv is None:
            canv, info = ssd_place_in_win(orig, raw, H, W, win, srange[0], srange[1])
        else:
            info["method"] = "sift"
        accessories[name] = (canv, parent)
        placement[name] = info
        print(f"acc {name:12s}: {info}")

    # 3. Clean local contour segmentation of `base` into 4 zero-seam structural layers:
    #    whale_tail (z=0), back_hair (z=1), body (z=2), head (z=7)
    alpha_fg = base[:, :, 3] > 80

    # 3a. Head polygon (tightly follows the crisp dark chin/cheek outline, leaving white collar on body)
    head_poly = np.array([
        [0, 0], [W, 0], [W, 625],
        [925, 625], [835, 625], [765, 710], [695, 775], [615, 818],
        [525, 838], [445, 842], [380, 825], [320, 795], [250, 865],
        [185, 880], [0, 880]
    ], np.int32)
    head_mask_raw = np.zeros((H, W), np.uint8)
    cv2.fillPoly(head_mask_raw, [head_poly], 255)
    # Keep lower-right drooping back-hair locks OUT of head
    right_hair_cut = np.array([[855, 580], [W, 570], [W, 920], [785, 890], [765, 710], [835, 625]], np.int32)
    cv2.fillPoly(head_mask_raw, [right_hair_cut], 0)
    head_bin = (head_mask_raw > 0) & alpha_fg

    # 3b. Body polygon (tight along dress/sleeves/skirt/shoes, excluding blue back hair on left)
    body_poly = np.array([
        [435, 790], [695, 775],
        [745, 835], [775, 915], [810, 995], [795, 1085],
        [835, 1175], [895, 1280], [895, 1365], [760, 1415],
        [720, 1545], [390, 1545], [375, 1405],
        [215, 1295], [220, 1220], [315, 1125], [400, 1020], [405, 920], [425, 840]
    ], np.int32)
    body_mask_raw = np.zeros((H, W), np.uint8)
    cv2.fillPoly(body_mask_raw, [body_poly], 255)
    body_bin = (body_mask_raw > 0) & alpha_fg & (~head_bin)

    # 3c. Whale tail polygon (bottom-left cyan tail + curved navy stem under the skirt)
    tail_poly = np.array([
        [40, 1150], [210, 1165], [245, 1235], [250, 1295],
        [370, 1345], [435, 1365], [435, 1435], [230, 1445], [40, 1445]
    ], np.int32)
    tail_mask_raw = np.zeros((H, W), np.uint8)
    cv2.fillPoly(tail_mask_raw, [tail_poly], 255)
    tail_bin = (tail_mask_raw > 0) & alpha_fg & (~body_bin)

    # 3d. Back hair = remaining opaque pixels, filtering out tiny stray skirt/shoe specks (< 3000 px)
    bh_raw = (alpha_fg & (~head_bin) & (~body_bin) & (~tail_bin)).astype(np.uint8)
    n_cc, lbl_cc, stats_cc, _ = cv2.connectedComponentsWithStats(bh_raw, connectivity=8)
    back_hair_bin = np.zeros_like(alpha_fg)
    for k in range(1, n_cc):
        if stats_cc[k, cv2.CC_STAT_AREA] >= 3000:
            back_hair_bin |= (lbl_cc == k)

    # Build clean RGBA layers with soft 3px seam feathering + generous INWARD backing extension
    # so rotating head, wagging tail, or swaying back hair NEVER opens a single pixel gap!
    def mask_to_layer(bin_mask, feather_px=2):
        out = base.copy()
        m = bin_mask.astype(np.float32)
        if feather_px > 0:
            # Dilate slightly so adjacent boundaries overlap by 2px instead of leaving a 1px crack
            m = cv2.dilate(m, np.ones((feather_px * 2 + 1, feather_px * 2 + 1), np.uint8))
            m = cv2.GaussianBlur(m, (feather_px * 2 + 1, feather_px * 2 + 1), 0)
        out[:, :, 3] = np.clip(out[:, :, 3].astype(np.float32) * m, 0, 255).astype(np.uint8)
        return out

    head_layer = mask_to_layer(head_bin, feather_px=1)
    body_layer = mask_to_layer(body_bin, feather_px=1)
    tail_layer = mask_to_layer(tail_bin, feather_px=1)
    back_hair_layer = mask_to_layer(back_hair_bin, feather_px=1)

    # Inward backing extension (the fix for run 1's neck-gap & seam pitfalls!):
    # - body extends 38 px UP behind the chin/head so nodding/turning head NEVER shows a neck cut!
    body_grow = cv2.dilate(body_bin.astype(np.uint8), np.ones((75, 41), np.uint8)) & (head_bin.astype(np.uint8))
    # Only grow upward near the collar x=400..720, y=755..875
    collar_box = np.zeros((H, W), np.uint8)
    collar_box[755:880, 410:715] = 1
    body_layer = extend_layer_inward(body_layer, body_grow & collar_box)

    # - whale_tail extends 45 px RIGHT/UP behind the skirt hem so wagging +/-18 deg NEVER separates!
    tail_grow = cv2.dilate(tail_bin.astype(np.uint8), np.ones((55, 95), np.uint8)) & (body_bin.astype(np.uint8))
    tail_layer = extend_layer_inward(tail_layer, tail_grow)

    # - back_hair extends 55 px INWARD behind head and dress so swaying hair NEVER opens a crack!
    bh_grow = cv2.dilate(back_hair_bin.astype(np.uint8), np.ones((75, 115), np.uint8)) & ((body_bin | head_bin).astype(np.uint8))
    back_hair_layer = extend_layer_inward(back_hair_layer, bh_grow)

    # 4. Expression patches from expr_closed.png registered onto whale_face_crop.png (offset y=80 on orig)
    crop_rgb = cv2.cvtColor(cv2.imread(crop_path, cv2.IMREAD_COLOR), cv2.COLOR_BGR2RGB)
    expr_rgb = cv2.cvtColor(cv2.imread(expr_path, cv2.IMREAD_COLOR), cv2.COLOR_BGR2RGB)
    CROP_X, CROP_Y = 0, 80

    sift = cv2.SIFT_create(nfeatures=0, contrastThreshold=0.01)
    gc = cv2.cvtColor(crop_rgb, cv2.COLOR_RGB2GRAY)
    ge = cv2.cvtColor(expr_rgb, cv2.COLOR_RGB2GRAY)
    static_m = np.ones(gc.shape, np.uint8) * 255
    static_m[440:780, 280:800] = 0
    kc, dc = sift.detectAndCompute(gc, static_m)
    ke, de = sift.detectAndCompute(ge, None)
    bf = cv2.BFMatcher(cv2.NORM_L2)
    good = [m for m, n in bf.knnMatch(de, dc, k=2) if m.distance < 0.75 * n.distance]
    src_pts = np.float32([ke[g.queryIdx].pt for g in good]).reshape(-1, 1, 2)
    dst_pts = np.float32([kc[g.trainIdx].pt for g in good]).reshape(-1, 1, 2)
    M_e, inl_e = cv2.estimateAffinePartial2D(src_pts, dst_pts, method=cv2.RANSAC, ransacReprojThreshold=2.0)
    # Refine with ECC on static regions (hair/headdress/hands)
    W_ecc = M_e.astype(np.float32)
    try:
        # ECC expects template->input warp (maps crop coords -> expr coords), so invert M_e
        W_inv = cv2.invertAffineTransform(M_e).astype(np.float32)
        cc, W_inv = cv2.findTransformECC(gc, ge, W_inv, cv2.MOTION_AFFINE,
                                         (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 80, 1e-5),
                                         inputMask=static_m)
        warped_expr = cv2.warpAffine(expr_rgb, W_inv, (crop_rgb.shape[1], crop_rgb.shape[0]),
                                     flags=cv2.INTER_LANCZOS4 + cv2.WARP_INVERSE_MAP)
        ecc_cc = float(cc)
    except cv2.error:
        warped_expr = cv2.warpAffine(expr_rgb, M_e, (crop_rgb.shape[1], crop_rgb.shape[0]), flags=cv2.INTER_LANCZOS4)
        ecc_cc = -1.0

    diff = np.abs(warped_expr.astype(np.float32) - crop_rgb.astype(np.float32)).mean(axis=2)
    static_diff = float(diff[static_m > 0].mean())
    print(f"expr registration: inliers={int(inl_e.sum())}/{len(good)}, ecc={ecc_cc:.4f}, static_diff={static_diff:.2f}")

    # Cut eyes_closed from TWO separate eye ROIs so it NEVER touches the mouth and covers 100% of both irises
    def build_diff_patch(rois, thresh=12.0, dilate_px=18, blur_px=11):
        sub_d = np.zeros(crop_rgb.shape[:2], np.uint8)
        for (x0, y0, x1, y1) in rois:
            sub_d[y0:y1, x0:x1] = np.maximum(sub_d[y0:y1, x0:x1], (diff[y0:y1, x0:x1] > thresh).astype(np.uint8) * 255)
        sub_d = cv2.morphologyEx(sub_d, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
        sub_d = cv2.morphologyEx(sub_d, cv2.MORPH_CLOSE, np.ones((21, 21), np.uint8))
        sub_d = cv2.dilate(sub_d, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (dilate_px * 2 + 1, dilate_px * 2 + 1)))
        a = cv2.GaussianBlur(sub_d, (blur_px * 2 + 1, blur_px * 2 + 1), 0)
        canv = np.zeros((H, W, 4), np.uint8)
        canv[CROP_Y:CROP_Y + crop_rgb.shape[0], CROP_X:CROP_X + crop_rgb.shape[1], :3] = warped_expr
        canv[CROP_Y:CROP_Y + crop_rgb.shape[0], CROP_X:CROP_X + crop_rgb.shape[1], 3] = a
        return canv, a

    eyes_closed_canv, eyes_a = build_diff_patch(
        [(310, 505, 515, 705), (575, 425, 790, 625)], thresh=10.0, dilate_px=20, blur_px=11
    )
    mouth_closed_canv, mouth_a = build_diff_patch(
        [(530, 635, 660, 725)], thresh=14.0, dilate_px=14, blur_px=9
    )

    # Also cut mouth_open (from original crop, using the exact same mouth alpha mask!) for formant warp
    mouth_open_canv = np.zeros((H, W, 4), np.uint8)
    mouth_open_canv[CROP_Y:CROP_Y + crop_rgb.shape[0], CROP_X:CROP_X + crop_rgb.shape[1], :3] = crop_rgb
    mouth_open_canv[CROP_Y:CROP_Y + crop_rgb.shape[0], CROP_X:CROP_X + crop_rgb.shape[1], 3] = mouth_a

    # 5. Save all layers + rig.json
    ordered = [
        ("whale_tail",  tail_layer,       0, "tail", "part", None),
        ("back_hair",   back_hair_layer,  1, "back_hair", "part", None),
        ("body",        body_layer,       2, "body", "part", None),
        ("whale_badge", accessories["whale_badge"][0], 3, "body", "part", None),
        ("skirt_bow_l", accessories["skirt_bow_l"][0], 4, "body", "part", None),
        ("skirt_bow_r", accessories["skirt_bow_r"][0], 5, "body", "part", None),
        ("collar_gem",  accessories["collar_gem"][0],  6, "body", "part", None),
        ("head",        head_layer,       7, "head", "part", None),
        ("bow_left",    accessories["bow_left"][0],    8, "head", "part", None),
        ("bow_right",   accessories["bow_right"][0],   9, "head", "part", None),
        ("eyes_closed", eyes_closed_canv, 10, "head", "patch", {"replaces": "eyes"}),
        ("mouth_closed",mouth_closed_canv,11, "head", "patch", {"replaces": "mouth_closed"}),
        ("mouth_open",  mouth_open_canv,  12, "head", "patch", {"replaces": "mouth_open"}),
    ]

    rig = {"canvas": {"w": W, "h": H, "supersample": 1}, "source_px": [W, H],
           "bg": "bg.png", "layers": [], "placement": placement,
           "expr_registration": {"inliers": int(inl_e.sum()), "ecc": round(ecc_cc, 4), "static_diff": round(static_diff, 2)}}

    comp = np.zeros((H, W, 4), np.uint8)
    for name, canv, z, parent, role, extra in ordered:
        entry = save_layer(out_dir, name, canv, z, parent=parent, role=role, extra=extra)
        if entry:
            rig["layers"].append(entry)
            if role == "part":
                composite_over(comp, canv)

    # Fidelity vs orig (on opaque character pixels)
    m_op = comp[:, :, 3] > 240
    diff_fg = np.abs(comp[:, :, :3].astype(np.int16) - orig.astype(np.int16)).sum(axis=2)
    rig["fidelity"] = {
        "opaque_px": int(m_op.sum()),
        "share_of_canvas": round(float(m_op.mean()), 4),
        "pixels_within_12_of_source": round(float((diff_fg[m_op] < 12).mean()), 4),
        "mean_abs_diff": round(float(diff_fg[m_op].mean()), 3),
    }
    print("rebuild fidelity:", rig["fidelity"])
    with open(os.path.join(out_dir, "rig.json"), "w") as fh:
        json.dump(rig, fh, indent=1)

    # Verification sheets:
    # A. check_parts.png (the 4 main structural layers + 2 patches on checkerboard)
    tiles = []
    for lbl, canv in [("whale_tail", tail_layer), ("back_hair", back_hair_layer),
                      ("body (+collar ext)", body_layer), ("head", head_layer),
                      ("eyes_closed", eyes_closed_canv), ("mouth_closed", mouth_closed_canv)]:
        cell = np.zeros((440, 320, 3), np.uint8)
        yy, xx = np.mgrid[0:440, 0:320]
        chk = (((yy // 16) + (xx // 16)) % 2)[..., None]
        cell[:] = chk * 55 + (1 - chk) * 85
        rs = cv2.resize(canv, (280, int(280 * H / W)), interpolation=cv2.INTER_AREA)
        nh, nw = rs.shape[:2]
        a = rs[:, :, 3:4].astype(np.float32) / 255.0
        ox, oy = (320 - nw) // 2, (440 - nh) // 2 + 12
        cell[oy:oy + nh, ox:ox + nw] = (rs[:, :, :3] * a + cell[oy:oy + nh, ox:ox + nw] * (1 - a)).astype(np.uint8)
        cv2.putText(cell, lbl, (8, 22), cv2.FONT_HERSHEY_SIMPLEX, 0.55, (255, 255, 255), 1, cv2.LINE_AA)
        tiles.append(cell)
    cv2.imwrite(os.path.join(out_dir, "check_parts.png"),
                cv2.cvtColor(np.concatenate([np.concatenate(tiles[:3], axis=1), np.concatenate(tiles[3:6], axis=1)], axis=0), cv2.COLOR_RGB2BGR))

    # B. check_rebuild.png: orig | rebuild over bg | rebuild with closed eyes+mouth over bg
    bg_rgb = cv2.cvtColor(bg, cv2.COLOR_BGR2RGB)
    def over_bg(fg_rgba):
        a = fg_rgba[:, :, 3:4].astype(np.float32) / 255.0
        return (fg_rgba[:, :, :3] * a + bg_rgb * (1 - a)).astype(np.uint8)

    comp_closed = comp.copy()
    composite_over(comp_closed, eyes_closed_canv)
    composite_over(comp_closed, mouth_closed_canv)
    strip = np.concatenate([orig, over_bg(comp), over_bg(comp_closed)], axis=1)
    cv2.imwrite(os.path.join(out_dir, "check_rebuild.png"),
                cv2.cvtColor(cv2.resize(strip, None, fx=0.45, fy=0.45, interpolation=cv2.INTER_AREA), cv2.COLOR_RGB2BGR))


if __name__ == "__main__":
    main()
