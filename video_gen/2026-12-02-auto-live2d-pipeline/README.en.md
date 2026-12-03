# 2026-12-02 · Single Illustration to 2.5D Live2D Pipeline & Reusable Skill

[中文](README.md) | **English**

![Single Illustration to 2.5D Live2D Pipeline & Reusable Skill](media/demo.gif)

Full video: [media/demo.mp4](media/demo.mp4)

## What it is

One static character illustration (the demo uses a DeepSeek whale maid, a 368×654 image) becomes a living 2.5D Live2D stage: the layer-decomposition model is given a Live2D-style part list and returns 16 layers in one call (background plus tail, legs, back hair, skirt, apron, torso, both arms, neck, a featureless face oval, eyes, fin ears, front hair, headdress), three expression patches (eyes closed / mouth closed / mouth open) go on top, and a subdivided mesh, 240 Hz damped springs and the voice's formants drive it so the character breathes, blinks, turns her head, wags her tail and speaks a Chinese line. The whole workflow and 14 field-tested pitfalls are packaged as a standalone skill (built with GLM 5.4).

## Core idea (one sentence)

The three slowest parts of hand-made Live2D go to three places: the decomposition model splits the parts by list and completes what was hidden, a same-framing expression edit supplies the closed-eyes and closed-mouth patches, and local scripts handle placement, seam hiding and real-time motion.

## Source

- Author: [@pengx17](https://x.com/i/web/status/2127683521192103954)
- Original demo and write-up: [live2d-workflow.pages.dev](https://live2d-workflow.pages.dev/) (the original auto-rigging engine `PSD2Live` is closed source; this entry is a 2.5D web stage and reusable skill rewritten from its idea)

## Included tools and parts

| What | File |
|---|---|
| Standalone reusable agent skill (not tied to a client; drop into any folder that reads SKILL.md) | [skill/illustration-to-live2d/SKILL.md](skill/illustration-to-live2d/SKILL.md) |
| 14 field-tested pitfalls and fixes (part list, HTTP 400, featureless parts, fused and re-drawn layers, neck gap, shoulder seam, blinks on an open mouth, …) | [skill/illustration-to-live2d/references/pitfalls.md](skill/illustration-to-live2d/references/pitfalls.md) |
| White-background / oversize pre-treatment: soft white removal, long-side cap, grey studio canvas | [skill/illustration-to-live2d/scripts/make_studio_bg.py](skill/illustration-to-live2d/scripts/make_studio_bg.py) |
| Config-driven layer registration: SIFT similarity, border-vs-edge, skin cover + jaw snap for the face oval, masked SSD, fused-layer split, backing extension | [skill/illustration-to-live2d/scripts/register_layers.py](skill/illustration-to-live2d/scripts/register_layers.py) |
| Expression patches: static-region registration of the edit → difference masks → separate eye ROIs + mouth ROI; open mouth cut from the source | [skill/illustration-to-live2d/scripts/cut_patches.py](skill/illustration-to-live2d/scripts/cut_patches.py) |
| Dependency-free LPC formant extractor (WAV → A/I/U/E/O weights over time) | [skill/illustration-to-live2d/scripts/visemes.py](skill/illustration-to-live2d/scripts/visemes.py) |
| WebGL2 2.5D stage template: head / neck / body blend, back-hair / ahoge / fin-ear / tail / skirt springs, labelled exploded parts, rig overlay | [skill/illustration-to-live2d/templates/stage.js](skill/illustration-to-live2d/templates/stage.js) |
| Deterministic frame capture (`window.renderAt(t)`, zero audio drift) and the end-to-end runner | [skill/illustration-to-live2d/scripts/capture.mjs](skill/illustration-to-live2d/scripts/capture.mjs) · [run_example.sh](skill/illustration-to-live2d/scripts/run_example.sh) |
| The demo character's two configs (part order, search windows, scale ranges, ROIs) | [skill/illustration-to-live2d/examples/](skill/illustration-to-live2d/examples/) |

The four model calls (decompose, expression edit, super-resolution, TTS) ran on MiniMax Design; every number of the placement and patch steps lives in the config files.

## Pitfalls at a glance

Full text in [pitfalls.md](skill/illustration-to-live2d/references/pitfalls.md); the ones that bite hardest:

1. **The decomposer needs a part list**: with no prompt the same model returns two layers (background + whole character); with a list such as `back hair, tail, legs, skirt, apron, torso, left arm, right arm, neck, face, eyes, mouth, front hair, headdress, ears` it returns 16 in one call, and "face" comes back as a complete featureless oval.
2. **HTTP 400 is about the image**: long sides above roughly 2500 px and pure white backgrounds are rejected; cap the long side at 2204 and composite onto a grey studio canvas first.
3. **Every layer has its own scale (0.22x–1.0x), and featureless parts need another method**: textured parts use SIFT similarity; neck and ears, which are outline only, snap to Sobel edges; the face oval is placed so skin falls inside, hair and collar outside, and its lower border snaps to the jawline. Interior-only skin matching lets the face grow by almost 40 % and bulge over the cheek.
4. **Fused and re-drawn layers**: both fin ears arrived in one layer with the left one re-drawn larger, so they are split into connected components and placed separately; the mouth layer came back in other colours, so the open-mouth patch is cut from the difference between the source and the face oval.
5. **Seams and blinks**: the neck is its own part behind the torso, extended downward by repeating an interior row and blended from head to collar in the stage, so a head turn shows no flat cut; blinks sit only in voice pauses, never while the last syllable is still sounding.

## How to run

```bash
# 0. White background / oversize image -> grey studio canvas (long side ≤ 2204, 2:3)
python3 skill/illustration-to-live2d/scripts/make_studio_bg.py character.png character_studio.png

# 1. With the decomposer output and the same-framing closed-eyes edit on disk, place every part
#    (needs numpy + opencv-python-headless; config format in examples/assemble.json)
python3 skill/illustration-to-live2d/scripts/register_layers.py assemble.json

# 2. Cut the eyes-closed / mouth-closed / mouth-open patches (config in examples/patches.json)
python3 skill/illustration-to-live2d/scripts/cut_patches.py patches.json

# 3. Voice -> 60 fps A/I/U/E/O formant curve
python3 skill/illustration-to-live2d/scripts/visemes.py voice.wav visemes.json 60

# 4. Capture the WebGL2 stage frame by frame and mux (needs playwright-core + ffmpeg)
STAGE_PORT=<free port> skill/illustration-to-live2d/scripts/run_example.sh full
```

## Limits

- 2.5D layered deformation and patch swaps, not 3D; large side turns still break the illusion;
- one open-mouth patch warped per vowel; a close-up dialogue still needs two or three painted mouth shapes;
- no webcam face tracking and no export to Live2D Cubism `.cmo3` or VTube Studio project formats;
- thick-outline chibi illustrations did not split in testing; normal-proportion art does.
