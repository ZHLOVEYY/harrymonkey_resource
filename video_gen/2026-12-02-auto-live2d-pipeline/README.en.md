# 2026-12-02 · Single Illustration to 2.5D Live2D Pipeline & Reusable Skill

[中文](README.md) | **English**

![Single Illustration to 2.5D Live2D Pipeline & Reusable Skill](media/demo.gif)

Full video: [media/demo.mp4](media/demo.mp4)

## What it is

A reproducible single-illustration-to-2.5D-Live2D workflow (demonstrated on a DeepSeek whale-girl chibi illustration) combining AI layer decomposition, in-place expression patching, hybrid contour segmentation with inward backing extension, a WebGL2 mesh-deformation stage with damped springs (hair, ahoge, fin-ears, tail), and LPC formant lip-sync—packaged with 10 field-tested pitfalls as a standalone reusable agent skill (built with GLM 5.4).

## The idea in one sentence

Split the three slowest parts of manual Live2D production: AI handles layer separation and same-framing eye/mouth patches, multi-method registration plus inward backing extension prevents joint gaps, and a lightweight browser stage drives real-time secondary springs and audio formant lip-sync.

## Original source

- Author: [@pengx17](https://x.com/i/web/status/2127683521192103954)
- Original demo & write-up: [live2d-workflow.pages.dev](https://live2d-workflow.pages.dev/) (the original `PSD2Live` auto-rigging engine is closed-source; this entry provides an open 2.5D WebGL2 stage and standalone skill following the same architecture)

## Included tool & components

| Component | File |
|---|---|
| Standalone reusable agent skill (drop into any `SKILL.md`-compatible agent folder) | [skill/illustration-to-live2d/SKILL.md](skill/illustration-to-live2d/SKILL.md) |
| 10 field-tested pitfalls & fixes (face-skin bulge, neck flat-cut gap, shoulder/arm Z-order seam, chibi vs. tall-anime split behavior, per-layer scale mismatch, yawning blinks) | [skill/illustration-to-live2d/references/pitfalls.md](skill/illustration-to-live2d/references/pitfalls.md) |
| Multi-method registration, inward backing extension, and SIFT/ECC diff-mask expression patch extraction | [skill/illustration-to-live2d/scripts/assemble_layers.py](skill/illustration-to-live2d/scripts/assemble_layers.py) |
| ML-free LPC F1/F2 formant extractor (WAV → A/I/U/E/O timeline JSON) | [skill/illustration-to-live2d/scripts/visemes.py](skill/illustration-to-live2d/scripts/visemes.py) |
| WebGL2 2.5D deformable mesh + damped-spring stage template | [skill/illustration-to-live2d/templates/stage.js](skill/illustration-to-live2d/templates/stage.js) |
| Deterministic frame-exact Chromium capture (`window.renderAt(t)`, zero A/V drift) | [skill/illustration-to-live2d/scripts/capture.mjs](skill/illustration-to-live2d/scripts/capture.mjs) |

## Key pitfalls covered

Full details in [pitfalls.md](skill/illustration-to-live2d/references/pitfalls.md):

1. **Chibi vs. tall-anime decomposition**: general AI layer decomposition splits tall illustrations into 10–12 body parts, but keeps thick-outline chibi characters fused as one cutout and only pops off surface accessories (even on a second pass after background removal). Combine AI background/accessories with clean local contour cuts for head, body, back hair, and tail.
2. **Arbitrary per-layer scales (0.25x–1.0x)**: decomposed PNGs are not 1:1 canvas crops; use SIFT similarity (RANSAC) for textured parts and bounded multi-scale masked SSD for small parts.
3. **Smooth face-skin bulge**: matching low-texture skin by interior color alone lets the face layer scale ~37% too large and bulge past the cheek; align by lower jawline contour against source Sobel edges instead.
4. **Neck cut gap & shoulder/arm seam**: tightly clipped neck layers expose a flat edge on head nod, and placing an arm layer above the torso exposes polygonal cuts over straps. Extend neck/collar backing 30–40 px upward behind the chin, attach the head pivot to the moving torso top, and keep torso + arms continuous unless wide independent arm swings are needed.
5. **Eye-mask mouth bleed & yawning blinks**: extract left and right eyes from two separate ROIs with generous dilation so iris slivers never peek through, and schedule blinks strictly inside `ffmpeg silencedetect` pauses between clauses.

## How to run

```bash
# 1. Extract 60 fps A/I/U/E/O formant visemes from a voice WAV
python3 skill/illustration-to-live2d/scripts/visemes.py voice.wav visemes.json 60

# 2. Register layers & extract feathered expression patches (pillow, numpy, scipy, opencv-python-headless)
python3 skill/illustration-to-live2d/scripts/assemble_layers.py \
  orig.png face_crop.png expr_closed.png layers_dir/ out_bundle/

# 3. Serve the stage directory statically and run frame-exact capture (playwright-core)
node skill/illustration-to-live2d/scripts/capture.mjs \
  "<local_stage_url>" 31.6 out_capture 1920x1080
```

## Limits

- 2.5D layered mesh deformation and expression patching, not true 3D—large side turns still break illusion.
- One generated expression sheet plus scale warping approximates vowel shapes; close-up dialogue benefits from multiple painted mouth shapes.
- No live webcam face tracking and no proprietary Live2D Cubism `.cmo3` or VTube Studio export.
