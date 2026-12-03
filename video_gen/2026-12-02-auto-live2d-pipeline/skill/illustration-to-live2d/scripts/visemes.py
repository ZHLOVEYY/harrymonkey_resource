#!/usr/bin/env python3
"""Formant A/I/U/E/O viseme timeline from the TTS wav.

openness : RMS envelope per video frame (fast attack, slow release)
vowel    : per-frame F1/F2 by LPC (pre-emphasis -> Hamming -> Levinson-Durbin -> root angles),
           soft nearest-neighbour weights against five vowel prototypes (female speaker)

usage: visemes.py <in.wav> <out.json> [fps]
"""
import json
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import lfilter, resample_poly

PROTO = {"A": (850, 1220), "I": (320, 2500), "U": (370, 950), "E": (540, 1700), "O": (570, 840)}
VOWELS = list(PROTO)
FS_LPC = 12000          # decimated rate: everything below 6 kHz, where F1-F3 of a female voice live
WIN = 300               # 25 ms
ORDER = 12


def lpc(x, order):
    r = np.correlate(x, x, mode="full")[len(x) - 1:len(x) + order]
    if r[0] <= 0:
        return None
    a = np.zeros(order + 1)
    a[0] = 1.0
    e = r[0]
    for i in range(1, order + 1):
        k = -(r[i] + np.dot(a[1:i], r[i - 1:0:-1])) / e
        a_new = a.copy()
        a_new[1:i] = a[1:i] + k * a[i - 1:0:-1]
        a_new[i] = k
        a = a_new
        e *= 1.0 - k * k
        if e <= 0:
            return None
    return a


def formants(frame, fs):
    x = lfilter([1.0, -0.97], [1.0], frame) * np.hamming(len(frame))
    x = x - x.mean()
    a = lpc(x, ORDER)
    if a is None:
        return []
    r = np.roots(a)
    r = r[np.imag(r) > 0.01]
    ang = np.arctan2(np.imag(r), np.real(r))
    freq = ang * fs / (2 * np.pi)
    bw = -0.5 * fs / (2 * np.pi) * np.log(np.abs(r))
    keep = sorted(f for f, b in zip(freq, bw) if 180 < f < fs / 2 - 200 and b < 500)
    return keep


def vowel_weights(f1, f2):
    d = np.array([np.hypot((f1 - p[0]) / 140.0, (f2 - p[1]) / 330.0) for p in PROTO.values()])
    w = np.exp(-0.5 * d * d)
    s = w.sum()
    return w / s if s > 1e-9 else np.array([1.0, 0, 0, 0, 0])


def main():
    src, dst = sys.argv[1], sys.argv[2]
    fps = int(sys.argv[3]) if len(sys.argv) > 3 else 60
    fs, wav = wavfile.read(src)
    x = wav.astype(np.float64)
    if x.ndim == 2:
        x = x.mean(axis=1)
    x /= max(1.0, np.abs(x).max())
    duration = len(x) / fs

    x12 = resample_poly(x, 12000, fs)
    fs12 = 12000
    n = int(np.ceil(duration * fps))
    opens, vw = [], []
    for i in range(n):
        t = i / fps
        # openness: RMS over a 40 ms window centred on the frame
        c = int(t * fs)
        seg = x[max(0, c - int(0.02 * fs)):c + int(0.02 * fs)]
        rms = np.sqrt(np.mean(seg * seg)) if len(seg) else 0.0
        db = 20 * np.log10(rms + 1e-9)
        opens.append(float(np.clip((db + 38.0) / 22.0, 0.0, 1.0)))
        c12 = int(t * fs12)
        frame = x12[max(0, c12 - WIN // 2):c12 - WIN // 2 + WIN]
        if len(frame) == WIN and rms > 0.02:
            f = formants(frame, fs12)
            f1 = f[0] if len(f) >= 1 else 300.0
            f2 = f[1] if len(f) >= 2 else 900.0
            # a root that is too low is the fundamental: take the next pair instead
            if len(f) >= 3 and f1 < 250:
                f1, f2 = f[1], f[2]
            vw.append(vowel_weights(f1, f2))
        else:
            vw.append(vowel_weights(300.0, 900.0))

    # envelope: 10 ms attack, 70 ms release
    open_s = np.zeros(n)
    ca, cr = np.exp(-1.0 / (fps * 0.010)), np.exp(-1.0 / (fps * 0.070))
    for i in range(n):
        a = ca if opens[i] > open_s[i - 1] else cr
        prev = open_s[i - 1] if i else 0.0
        open_s[i] = a * prev + (1 - a) * opens[i]
    open_s = np.clip(open_s / max(0.35, np.percentile(open_s, 97)), 0, 1) ** 0.8

    # vowel weights: median over 5 frames, then a 3-frame mean
    V = np.array(vw)
    for k in range(5):
        V[:, k] = np.median(np.stack([np.roll(V[:, k], s) for s in range(-2, 3)]), axis=0)
    V = (V + np.roll(V, 1, 0) + np.roll(V, -1, 0)) / 3.0
    V /= np.maximum(V.sum(axis=1, keepdims=True), 1e-9)

    frames = [{"t": round(i / fps, 4), "open": round(float(open_s[i]), 3), "v": [round(float(z), 3) for z in V[i]]}
              for i in range(n)]
    dom = [VOWELS[int(np.argmax(V[i]))] for i in range(n) if open_s[i] > 0.25]
    hist = {v: dom.count(v) for v in VOWELS}
    out = {
        "fps": fps,
        "duration": round(duration, 3),
        "vowels": VOWELS,
        "method": "openness = smoothed RMS envelope; vowel = nearest (F1,F2) from 12 kHz LPC order 12, soft weights",
        "prototypes": PROTO,
        "frames": frames,
    }
    with open(dst, "w") as fh:
        json.dump(out, fh)
    print(f"frames={n} duration={duration:.3f}s voiced_frames(>0.25)={len(dom)} dominant-vowel histogram={hist}")


if __name__ == "__main__":
    main()
