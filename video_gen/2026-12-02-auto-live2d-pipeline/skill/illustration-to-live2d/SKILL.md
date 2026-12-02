---
name: illustration-to-live2d
description: Turn a single character illustration into a rigged 2.5D Live2D-style animated character in a WebGL2 browser stage with breathing, blinking, damped-spring hair/tail/ear physics, and real-time TTS A/I/U/E/O formant lip-sync. Use when converting static 2D character art into an animated talking portrait or showcase video without proprietary Live2D Cubism tooling.
---

# illustration-to-live2d

Convert a single static character illustration into a real-time 2.5D WebGL2 puppet with layered parallax, damped-spring secondary motion, seamless expression patches, and formant-driven lip-sync.

## Pipeline Overview

```
Single Illustration
  ├── 1. Layer Split (AI layer decompose + hybrid contour cut & inward backing extension)
  ├── 2. Multi-Method Registration (SIFT similarity + contour-edge + masked SSD)
  ├── 3. Expression Patch (in-place same-framing AI edit -> SIFT/ECC -> per-feature diff mask)
  ├── 4. Voice & Lip-Sync (TTS WAV -> LPC F1/F2 formants -> A/I/U/E/O + silence-aligned blinks)
  └── 5. WebGL2 2.5D Stage (per-vertex mesh warp + 240 Hz damped springs + frame-exact capture)
```

Read `references/pitfalls.md` before running on a new character—it documents the exact failure modes (swollen face alignment, neck cut gaps, shoulder/arm seams, chibi vs. tall-anime split differences, eye-mask bleed, yawning blinks) and how each step prevents them.

## Prerequisites

- Python 3.10+ with `pillow`, `numpy`, `scipy`, `opencv-python-headless`
- Node.js 18+ with `playwright-core` (plus Chrome/Chromium) for deterministic capture
- `ffmpeg` and `ffprobe` on `PATH`
- An image layer-decomposition model, an in-place image-editing model (for closed-eye / mouth patches), and a TTS generator (or any existing voice WAV)

## Step 1 — Layer Decomposition & Hybrid Cut

1. Run your AI layer-decomposition tool on the original illustration.
   - If a dedicated matting/background-removal endpoint fails or times out, skip it and pass the opaque original straight to layer decomposition (it separates the background as layer 1).
2. Inspect every returned layer on a checkerboard contact sheet before writing alignment code.
   - **Tall anime proportions (clean background)**: decomposition typically returns 10–12 anatomical RGBA parts (back hair, torso, arms, skirt, legs, neck, face, eyes, mouth, front hair) plus background.
   - **Thick-outline chibi / Q-version illustrations**: general decomposers often keep the entire character fused as one clean transparent cutout and only separate surface accessories (bows, badges, gems). Run a clean local contour split on the cutout into `tail` / `back_hair` / `body` / `head` while keeping the AI-extracted background and floating accessories.
3. **Inward backing extension (mandatory for moving joints)**:
   - Extend `neck` / upper `body` collar 30–40 px upward behind the chin so head tilt/nod never exposes a horizontal gap.
   - Extend `back_hair` 40–55 px inward behind the torso/head and `tail` 35–45 px inward behind the skirt hem so spring sway never opens a crack.
   - Keep torso + arms as one continuous layer unless arms need wide independent swings; if split, place upper shoulder behind torso straps or feather the joint carefully.

## Step 2 — Multi-Method Layer Registration

AI layer decomposers commonly return each cropped part at its own arbitrary scale (e.g. `0.25x` to `1.0x`), NOT 1:1 canvas crops. Never use translation-only template matching.

Choose the alignment method by texture density:

| Layer type | Method | Why |
|---|---|---|
| Textured parts (hair, torso, dress, legs, large bows) | SIFT keypoints + RANSAC `estimateAffinePartial2D` (similarity) | Recovers exact scale + translation with sub-pixel accuracy |
| Smooth low-texture face skin | **Lower jawline alpha-contour vs. source Sobel edge** (`jaw_edge_place`) | Interior-only color matching lets smooth skin scale 35–40% too big and bulge past the cheek |
| Small distinct parts (eyes, mouth, gems, small bows) | Multi-scale exact masked SSD via `TM_CCORR` inside a tight search window | Avoids snapping onto dark collars or eyelashes |
| Thin hair-occluded strokes (brows under bangs) | Tight window above eyes, or drop if >50% occluded | Raw RGB matching snaps to lash lines |

Verify the assembled stack with a side-by-side `original | rebuilt` head close-up before moving on.

## Step 3 — In-Place Expression Patches

Instead of rubber-stretching static eyelids or mouths, generate one same-framing expression edit from a square face crop:
- If the original has **open eyes + closed mouth** → edit to **closed eyes + open "A" mouth**.
- If the original has **open eyes + open mouth** → edit to **closed eyes + closed gentle smile** (then use the original open mouth for vowel warping).

Registration and extraction:
1. Mask out the eye/mouth region on the base crop, run SIFT similarity + optional `findTransformECC` on static regions (hair, headdress, collar), and verify static mean abs diff `< 12`.
2. Compute per-pixel RGB difference `|warped_expr - base_crop|`.
3. Extract `eyes_closed` using **two separate eye ROIs** (left eye and right eye independently—never one box that can dip into the mouth), dilate 16–20 px so lower iris rims are 100% covered, and Gaussian-feather the alpha edge.
4. Extract `mouth_closed` / `mouth_open` from its own tight ROI with feathered alpha.

## Step 4 — Voice, LPC Formant Lip-Sync & Silence-Aligned Blinks

1. Generate or supply a voice track (`WAV`, 24 kHz or 44.1 kHz).
2. Extract frame-accurate `A / I / U / E / O` vowel weights and speech openness with `scripts/visemes.py`:
   ```bash
   python scripts/visemes.py voice.wav visemes.json 60
   ```
   The script decimates to 12 kHz, runs order-12 Levinson-Durbin LPC per 25 ms Hamming window, extracts F1/F2 formants, maps them to vowel prototypes (`A/I/U/E/O`), and smooths openness with 10 ms attack / 70 ms release.
3. Schedule blinks strictly inside inter-clause silence gaps found via `ffmpeg`:
   ```bash
   ffmpeg -i voice.wav -af "silencedetect=noise=-38dB:d=0.25" -f null -
   ```
   Never place periodic blinks blindly over speech—blinking while the mouth is wide open reads as yawning.

## Step 5 — WebGL2 2.5D Stage & Frame-Exact Capture

1. Render all layers in a WebGL2 stage using premultiplied alpha (`gl.blendFunc(ONE, ONE_MINUS_SRC_ALPHA)`) and a subdivided deformable grid per layer.
2. Pre-simulate all secondary springs (back hair, bangs/ahoge, ears, tail) deterministically at 240 Hz from the timeline state `stateAt(t)` so `window.renderAt(t)` is a pure function of `t`.
3. Capture frames deterministically (zero audio/video drift) with `scripts/capture.mjs`:
   ```bash
   node scripts/capture.mjs "<local_stage_url>" 31.6 out_capture 1920x1080
   ```
4. Mix and mux the voice track at exact offsets with `ffmpeg` (`-c:v libx264 -pix_fmt yuv420p -crf 18`).

## Visual Quality Gate (Do Before Delivery)

Inspect a 6-frame contact sheet, the 1.5 s opening frame, and close-up blink/turn frames:
- [ ] Face silhouette matches original with zero cheek/jaw bulge
- [ ] Head tilt/nod reveals zero neck flat-cut gap
- [ ] Shoulder/arm joints have zero polygonal cut seams over straps or sleeves
- [ ] Closed-eye patch covers 100% of both irises and never touches the mouth
- [ ] Every blink during speech lands in a silence pause with mouth closed
- [ ] Captions and meters never collide with character feet, face, or badges
