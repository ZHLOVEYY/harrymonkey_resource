#!/usr/bin/env python3
"""Prepare a character illustration for a layer-decomposition model.

Such models reject some inputs outright (HTTP 400 "image content could not be processed"): long
sides above roughly 2500 px and pure white backgrounds. This script removes a white background
with a soft threshold (and un-mixes the white from anti-aliased edge pixels), caps the long side,
and composites the figure onto a grey studio gradient with padding.

usage: make_studio_bg.py <in.png> <out.png> [--max-side 2204] [--aspect 2:3] [--pad 0.16]
"""
import argparse

import cv2
import numpy as np


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("dst")
    ap.add_argument("--max-side", type=int, default=2204, help="long side of the output canvas")
    ap.add_argument("--aspect", default="2:3", help="canvas aspect, width:height")
    ap.add_argument("--pad", type=float, default=0.16, help="figure margin as a share of the canvas")
    ap.add_argument("--white", default="250,236", help="min-channel values that are fully background, fully figure")
    a = ap.parse_args()
    hi, lo = (float(v) for v in a.white.split(","))

    raw = cv2.imread(a.src, cv2.IMREAD_UNCHANGED)
    img = cv2.cvtColor(raw, cv2.COLOR_BGRA2RGBA) if raw.shape[2] == 4 else cv2.cvtColor(raw, cv2.COLOR_BGR2RGB)
    if img.shape[2] == 3:
        mn = img.min(axis=2).astype(np.float32)
        alpha = np.clip((hi - mn) / (hi - lo), 0, 1)
        # edge pixels are figure colour blended with white: recover the figure colour
        af = np.maximum(alpha, 1e-3)[..., None]
        rgb = np.clip((img.astype(np.float32) - (1 - af) * 255) / af, 0, 255)
        img = np.dstack([rgb, alpha * 255]).astype(np.uint8)
    ys, xs = np.where(img[:, :, 3] > 8)
    fig = img[ys.min():ys.max() + 1, xs.min():xs.max() + 1]

    aw, ah = (float(v) for v in a.aspect.split(":"))
    H = a.max_side if ah >= aw else int(round(a.max_side * ah / aw))
    W = int(round(H * aw / ah))
    s = min(W * (1 - 2 * a.pad) / fig.shape[1], H * (1 - 2 * a.pad) / fig.shape[0])
    pm = fig[:, :, :3].astype(np.float32) * fig[:, :, 3:4] / 255.0
    pm = cv2.resize(np.dstack([pm, fig[:, :, 3]]), None, fx=s, fy=s, interpolation=cv2.INTER_AREA)
    fh, fw = pm.shape[:2]
    x0, y0 = (W - fw) // 2, (H - fh) // 2

    yy = np.linspace(0, 1, H)[:, None, None]
    xx = np.linspace(0, 1, W)[None, :, None]
    base = 176 - 30 * yy - 8 * xx                       # lighter on top, slightly darker to the right
    canvas = np.repeat(base, 3, axis=2)
    roi = canvas[y0:y0 + fh, x0:x0 + fw]
    af = pm[:, :, 3:4] / 255.0
    canvas[y0:y0 + fh, x0:x0 + fw] = pm[:, :, :3] + roi * (1 - af)
    cv2.imwrite(a.dst, cv2.cvtColor(np.clip(canvas, 0, 255).astype(np.uint8), cv2.COLOR_RGB2BGR))
    print(f"{a.dst}: canvas {W}x{H}, figure {fw}x{fh} at ({x0},{y0}), scale {s:.3f}")


if __name__ == "__main__":
    main()
