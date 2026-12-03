---
name: illustration-to-live2d
description: Turn a single character illustration into a rigged 2.5D Live2D-style talking character. Prompt-steered anatomical layer split (tail, legs, back hair, skirt, torso, both arms, neck, face oval, eyes, ears, front hair, headdress), per-part registration, closed-eye / closed-mouth / open-mouth patches, damped-spring hair / ear / tail physics, LPC formant A/I/U/E/O lip-sync and a deterministic WebGL2 capture. Use when converting static 2D character art into an animated talking portrait or a showcase video without Live2D Cubism.
---

# illustration-to-live2d

One static illustration in, a living 2.5D puppet out: it breathes, blinks, turns its head, sways
its hair, ears and tail, and speaks a voice line with A/I/U/E/O mouth shapes. Everything runs
from scripts, so the result is reproducible frame by frame.

Read `references/pitfalls.md` before the first run on a new character. It lists, in the order
they bite, what goes wrong and which step prevents it.

## What you need

- Python 3.10+ with `numpy` and `opencv-python-headless` (visemes: `scipy`)
- Node.js 18+ with `playwright-core` and a Chrome / Chromium install, for the frame-exact capture
- `ffmpeg` and `ffprobe` on `PATH`
- Three image / audio models, any vendor that offers them:
  a **layer-decomposition** model that takes a part list (the demo used MiniMax Design
  `generate_image:layer_decompose`), an **in-place image edit** model for the closed-eyes +
  closed-mouth expression (MiniMax-H3-Image), an optional **super-resolution** model for small
  sources, and a TTS voice (or any voice WAV you already have).

## Pipeline

```
illustration (white bg, any size)
  0. make_studio_bg.py      cap the long side, grey studio backdrop      -> studio canvas
  1. layer decompose        + a comma-separated anatomical part list      -> L01..L16 RGBA
  2. register_layers.py     per-part placement back on the studio canvas  -> bundle/ + rig.json
  3. cut_patches.py         closed-eye edit + source -> 3 expression patches
  4. visemes.py             voice WAV -> A/I/U/E/O + openness per frame   -> visemes.json
  5. templates/stage.js     WebGL2 2.5D stage, renderAt(t) pure in t
  6. capture.mjs + ffmpeg   frame-exact JPEGs -> mux with the voice       -> demo.mp4
```

`scripts/run_example.sh` chains 2–6 (`site`, `stage`, `test [times]`, `full`).
`examples/` holds the two config files of the demo character.

## Step 0 — Prepare the image

Decomposition models reject some inputs outright (HTTP 400 "image content could not be
processed"): long sides above roughly 2500 px and pure white backgrounds. Run

```bash
python3 scripts/make_studio_bg.py character.png character_studio.png --max-side 2204 --aspect 2:3
```

It removes a white background with a soft threshold, caps the long side, and composites the
figure onto a grey studio gradient with padding. All later coordinates refer to this **studio
canvas** (source px). A source of 368×654 was first super-resolved ×4, then reduced to 1240×2204
and padded to 1468×2204; the canvas stays under the 2500 px limit.

## Step 1 — Decompose with a part list

Call the layer-decomposition model **with the part list as the prompt**, back to front, naming
parts the way a Live2D rigger would. Without a list the same model returned only two layers
(background + one whole-character cutout); with the list it returned sixteen in one call:

> 后发，鲸鱼尾巴，双腿，裙摆，围裙，身体，左手臂，右手臂，脖子，脸，眼睛，嘴巴，前发，头饰，鱼鳍耳朵

What came back, and what to expect in general:

- a full-canvas **background** with the character painted out (keep it: the split-screen shot
  uses it behind the puppet);
- **body parts** with the occluded areas completed: the neck continues under the chin, the
  torso is whole under the apron and arms, the legs continue under the skirt;
- a complete, **featureless face oval** (no eyes, no mouth) — the base for expression patches;
- **eyes** and **mouth** as separate small layers;
- one fused layer for paired parts (both fin ears in one image).

Inspect every layer on a checkerboard sheet before writing any placement code:
`register_layers.py` writes `check_parts.png` for that.

## Step 2 — Register every part

Each returned layer is cropped **and at its own scale** (0.22× to 1.0× in the demo), so nothing
is a 1:1 canvas crop. `register_layers.py` places each part back on the studio canvas with the
method that suits its texture, resamples everything to a common bundle scale (`ss`, 2× in the
demo) and crops each part to its own bbox:

| Part | `method` | Why |
|---|---|---|
| hair, skirt, apron, torso, legs, tail, arms, headdress | `sift` | SIFT similarity + RANSAC recovers scale, rotation and offset |
| neck, single ears (crisp outline, flat colour) | `edge` | alpha border against the image's Sobel edges; `skip_top` ignores the edge hidden under the chin |
| complete featureless face oval | `cover` | skin pixels must fall inside the oval, hair / background / collar outside, lower border snapped to the jawline (`ymax`, `edge_w`) |
| smooth face skin with a jawline only | `jaw` | lower jawline border against Sobel edges |
| eyes, brows, gems | `ssd` | exact masked SSD in a tight window |

A config entry:

```json
{"file": "L10.png", "name": "neck", "method": "edge", "parent": "head",
 "win": [560, 360, 900, 640], "scale": [0.15, 0.5], "skip_top": 0.3, "extend_bottom": 30}
```

- `win` is the search window in source px; `scale` the plausible scale range. Derive the range
  from `part size ÷ window size`.
- `extend_bottom` repeats the part's interior row downward so it tucks behind the part in
  front (neck behind the torso, back hair behind the shoulders).
- `"split": [{"suffix": "left", ...}, {"suffix": "right", ...}]` cuts a fused layer into its
  connected components, left to right, and registers each piece on its own window.
- `parent` names the stage group: `head`, `body`, `arm_l`, `arm_r`, `tail`, `back_hair`.

Output: `bundle/layers/*.png`, `bundle/rig.json` (canvas, per-part bbox, z, parent, role, a
placement report, a fidelity summary), `check_parts.png` and `check_rebuild.png` (source next to
the rebuilt stack). The rebuild must match the source except where patches will go (the mouth).

Demo placements, for calibration: tail 0.645, back hair 1.00, legs 0.40, skirt 1.00, apron 0.73,
neck 0.25, torso 0.55, right arm 0.46, left arm 0.63, face oval 0.31, eyes 0.24, ears 0.23 / 0.50,
front hair 0.43, headdress 0.43.

## Step 3 — Expression patches

Generate **one** same-framing edit from a square face crop of the studio image: "change only the
expression, eyes gently closed, mouth a small closed smile, every other pixel identical". Then

```bash
python3 scripts/cut_patches.py patches.json
```

1. Register the edit on the crop with SIFT on the **static region only** (mask out eyes and
   mouth). The demo: 482 / 1140 inliers, mean abs diff 6.8 on static pixels.
2. Map crop px to bundle px (crop offset + rescale) and compute the per-pixel difference between
   the registered edit and the source.
3. Threshold the difference inside **two separate eye ROIs and one mouth ROI**, open, close,
   dilate 14–18 px so no iris sliver survives, Gaussian-feather the alpha:
   `eyes_closed` and `mouth_closed` come from the edit.
4. `mouth_open` is cut from the **source itself**: difference between the source and the
   featureless face layer inside the mouth ROI. Use it when the decomposer re-renders the mouth
   part in other colours (it did).

Output: three patch layers appended to `rig.json` (`role: patch`, `parent: head`) and
`check_patches.png` (edit, source, open mouth over source, closed eyes + mouth over source).

If the source has closed eyes, invert the roles: cut `eyes_open` from the source and take the
closed shapes from the edit the same way.

## Step 4 — Voice, formants and blinks

```bash
python3 scripts/visemes.py voice.wav visemes.json 60
ffmpeg -i voice.wav -af "silencedetect=noise=-38dB:d=0.25" -f null -
```

`visemes.py` decimates to 12 kHz, runs order-12 LPC per 25 ms window, reads F1 / F2 and writes
per-frame openness plus soft A/I/U/E/O weights (60 fps). The demo line: 611 frames, 462 voiced.

Blinks go **only** inside the detected pauses, and never in the final seconds of a line that is
voiced to its end — check `visemes.json`, not only the pause list.

## Step 5 — Stage and capture

`templates/stage.js` is the demo stage; the constants at the top of the file are
character-specific (pivots, explode offsets, labels, camera keys, blinks). It

- draws every part as a subdivided WebGL2 grid with premultiplied alpha, deformed per vertex:
  head group with 2.5D feature parallax, neck blending head → body along its length, back hair /
  ahoge / ears / tail / skirt hem on damped springs pre-simulated at 240 Hz, arms rotating about
  the shoulder pivots;
- cross-fades `eyes` ↔ `eyes_closed`, `mouth_closed` ↔ `mouth_open`, and warps the open mouth per
  vowel (A taller, O/U narrower, E/I wider);
- exposes `window.renderAt(t)` — a pure function of time — so capture and audio share one clock.

```bash
STAGE_PORT=<free port> scripts/run_example.sh full
# or by hand:
node scripts/capture.mjs "<local_stage_url>" 31.6 out_capture 1920x1080 "0.6,7.0,12.6,24.2"   # check frames
node scripts/capture.mjs "<local_stage_url>" 31.6 out_capture 1920x1080                       # all frames
ffmpeg -framerate 30 -i out_capture/frames/%05d.jpg -i mixed.m4a -c:v libx264 -pix_fmt yuv420p -crf 18 -c:a copy -shortest demo.mp4
```

## Quality gate

Look at these before calling it done:

- [ ] `check_rebuild.png`: rebuilt stack matches the source; no cheek or jaw bulge
- [ ] `check_patches.png`: closed eyes cover both irises fully and never touch the mouth
- [ ] Exploded view: every part visible, labelled, not overlapping, all inside the frame
- [ ] Head turn at its extreme (crop head + neck): no flat cut, no gap at the collar
- [ ] Every blink frame cropped: mouth closed at that instant
- [ ] Captions, meters and labels clear of the figure and of the watermark corner

## Limits

2.5D layered deformation, not 3D: large side turns break the illusion. One open-mouth patch
warped per vowel — a close-up dialogue needs two or three painted mouth shapes. No webcam face
tracking, no Cubism `.cmo3` or VTube Studio export.
