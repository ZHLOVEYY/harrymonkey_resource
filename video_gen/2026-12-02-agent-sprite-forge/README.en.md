# 2026-12-02 · Agent Sprite Forge: multi-skill pipeline from one master still to pixel-exact 2D sprites and maps

[中文](README.md) | **English**

![Hibit flat lineless master still converted to an 80 px true-pixel sprite with learned 16-colour palette](https://raw.githubusercontent.com/0x0funky/agent-sprite-forge/539cdd6646ffd77355a2a2c9ce2fe78326561489/src/hibit/hibit-master-to-pixels.png)

*Image from 0x0funky's repo (MIT): flat lineless master still (left), 80 px hibit pixel finish shown at 4× (centre), and the 16-colour palette learned from source pixels plus an auto-derived 1 px outline hue (right).*

## What it is

Agent Sprite Forge is an open-source (MIT) multi-skill 2D game-art pipeline built for coding agents (Claude Code plugin, Codex, Grok).
It splits **AI media generation** from **deterministic Python post-processing**: generative models only produce one approved character master still and one image-to-video clip per action, while local Python tools handle soft-matte keying, 12 numeric QC gates, automated fix-clause retakes, foot registration, loop selection, attack retiming, pixel-exact quantization and engine packaging.

## Original source

- Repo: [0x0funky/agent-sprite-forge](https://github.com/0x0funky/agent-sprite-forge) (MIT, by 0x0funky, actively updated)
- Chinese overview post: [BeyondTheBoxCN on X](https://x.com/i/web/status/2127205973689311374)
- Author's demo: live-run comparisons in the repo README (Aria 6-action set, Pip fox-mage `hibit` one-screen demo, `pixel-looks` 4-character battle) and measured notes in `docs/validation-2026-10-06.md`

| AI "pixel art" vs. inferred 1× grid sprite (face closeup) | Old binary keyer fringe vs. 0.4 soft matte (2× crop) |
|---|---|
| ![](https://raw.githubusercontent.com/0x0funky/agent-sprite-forge/539cdd6646ffd77355a2a2c9ce2fe78326561489/src/pixel-looks/closeup.png) | ![](https://raw.githubusercontent.com/0x0funky/agent-sprite-forge/539cdd6646ffd77355a2a2c9ce2fe78326561489/src/validation/grok-old-vs-new-fringe-2x.png) |

*Images from 0x0funky's repo (MIT). Left: uneven 1254 px AI-painted blocks (2×) next to the `pixel_look.py master` 33×55 1× sprite (40×). Right: frame 81 of the same Grok video clip keyed with the legacy binary keyer vs. the 0.4 soft-matte keyer.*

## How it works

### 1. Image and video generation (3-tier router, no local diffusion)

The repo ships no local diffusion checkpoints and is not a ComfyUI workflow. Every image or clip goes through one router (`generate2dmedia/scripts/route_media.py`) in a strict three-tier fallback order, logging every job and hash into `<project>/.forge/ledger.jsonl`:

| Order | Route | Images / Edits | Image-to-Video | Used when |
|---|---|---|---|---|
| 1 | Paid cloud APIs | OpenAI (`gpt-image-2.5-sunburst` default, native alpha, up to 16 refs), Google Gemini (3.1 Flash / 3 Pro, up to 14 refs), xAI (`grok-imagine-image-2.0`, up to 5 refs), BytePlus (Seedream 5.0, up to 10 refs), fal.ai (reference edits only: Nano Banana 2/Pro, Seedream 5, GPT Image 2) | xAI (`grok-imagine-video-1.5`, last-frame pin at 480p/720p), BytePlus (Seedance 2.0/2.5, last-frame pin), fal.ai (Kling v3, Veo 3.1, Luma Ray 3.2, MiniMax H3, Wan 3.0, Vidu Q3, LTX-2.5, all pinning last frame) | Provider API key is set in env or user config |
| 2 | Signed-in local CLIs (subscription quota, no API key) | Host native tool → Codex CLI (`codex exec` native `image_gen`, up to 8 refs) → Google Antigravity CLI (`agy`, up to 8 refs) → Grok CLI (one-shot `image_gen` / `image_edit`) | Grok CLI ACP mode (`grok agent stdio`, 6 s or 10 s at 480p/720p, no last-frame pin) | No API key configured, or API routes fail for account/quota reasons |
| 3 | Code-drawn fallback (`codeart2d`) | PixelSpec JSON, portable SVG, seam-proven autotiles | 2-bone FK/IK rigged animation, procedural `fx.v1` | Only on explicit user request or when `route_media.py` returns `no-route` |

### 2. How the five skills fit together

The five folders under `skills/` invoke each other's scripts by relative path:

| Skill | Responsibility | Main outputs |
|---|---|---|
| `generate2dmedia` | Session capability check (`forge_doctor.py`), 3-tier media routing, spend ledger and job resume | Raw PNG / MP4 artifacts, sha256 receipts, ledger |
| `generate2dsprite` | Character master stills (`master_still.py`), FX/icon/prop sheets, reference-locked small pixel sprites (`pixel_look.py`), engine export | `master.json`, registered frames, Godot `SpriteFrames` / `AnimatedSprite3D`, Aseprite JSON |
| `video2dsprite` | Full character action sets from one master (`sprite_set.py`): soft-matte key, 12 gates, retakes, loop/retime, finishing, packaging | Fixed-canvas frames, `animation.json` 3.0, VP9-alpha WebM, packed-alpha MP4 |
| `generate2dmap` | Layered painted maps (ground base → dressed ref → 3×3 prop pack), terrain tiles, 480×270 `hibit` plates, HD-2D scenes and nav checks | `map_bundle.v2`, walkable HTML preview, Tiled / Godot `TileMapLayer` / LDtk exports |
| `codeart2d` | Explicit-only code-drawn fallback with no image model | Palette-exact frames, seam-proven tilesets, JS FX runtime |

The main character workflow runs in order: **capability check → generate 3 master still takes on a flat key (magenta default; green/blue for purple/pink designs), single-change edit near-misses, approve into a standard class frame + `identity_recap` → generate one I2V clip per action on action-specific canvases (3:4 with 34% headroom for jump, 16:9 for attack; pin end frame on idle/attack where supported) → soft-matte key + 12 numeric gates (area, feet drift, identity, zoom, turning, border touch, backdrop leak, extra blobs, motion energy, end-pose IoU, OKLab colour bleed, timing) + up to 3 automatic retakes appending gate fix clauses → fixed-transform registration + loop seam picker (`gait_loop.py`) or one-shot retiming (`retime.py --auto-oneshot`, cutting slow-mo holds and pinning hit frames to ~0.7 s) → chosen finish → mandatory visual contact-sheet review → engine export**.

### 3. Four finish routes

- **HD (default)**: locks one body scale from the master rest pose, premultiplied area downscale, plus OKLab chroma colour-lock to damp colour shimmer on fast limbs.
- **Pixel**: 4×4 cluster crisp downscale, shared ≤32-colour palette per character, selective 1 px outline, binary alpha, no dithering.
- **Hibit (80 px hi-bit pixel art)**: **deliberately never asks the image model for pixel art**. The master uses flat lineless 3-tone cel shading; post-processing learns a 16-colour palette via k-means++ from source pixels, runs an 8×8 sub-pixel majority-vote downscale (never averaging colours), applies temporal hysteresis against flicker, and adds a 1 px outline auto-derived from the character's dominant hue. FX prefer [patch-gg/pixelfx](https://github.com/patch-gg/pixelfx) (MIT, local Node, 16–91 frames free) or fall back to 2×2 generated FX sheets quantized to the character's palette.
- **Pixel Looks (classic small 1× sprites ~33×55, opt-in)**: goes the opposite way — shows the model a visual reference sprite (no style adjectives), infers the model's uneven 15–30 px blocks via `pixel_look.py`, snaps them onto an exact 1× lattice (doubling low-detail rows when block aspect ratio drifts >4%, OKLab k-means down to 48 colours, closing a 1 px outline by rule). Every additional cast member or side/back view is generated **beside the master in one 1536×1024 frame** so the master acts as a visual pixel-size ruler.

My reading (not the author's words):

- **The real value is deterministic containment, not prompt magic.** Moving from 0.3 sprite-sheet slicing to 0.4 "one approved still + per-action I2V + 12-gate retake loop" demotes generative models from unreliable final artists to raw motion sources, while putting every pixel-critical invariant into code.
- **Using the master as an in-frame ruler solves a stubborn failure mode.** Text prompts rarely preserve pixel density or character height across separate generations; placing the master on the left half of a single canvas and extracting only the right half on the measured cell size is a clean, transferable pattern.

## Why it is worth a look

- **Two concrete blueprints for real pixel art from generative models.** Both `hibit` (flat art + 8×8 majority vote + temporal hysteresis) and `pixel-looks` (grid inference + side-by-side ruler + head-row locking against face boiling) report measured before/after metrics in the repo (1254 px figure with 88,410 colours → 33×55 with 48 colours and 0 soft pixels; 145-frame key leak 7,780 → 0 px; attack clip 4.1 s → 0.7 s).
- **Lightweight, MIT-licensed post-processing.** Core scripts require only Python 3.10+, numpy, Pillow, scipy and ffmpeg 5.1+ (no CUDA or local diffusion weights), making individual stages (soft-matte keyer, majority-vote pixelizer, attack retimer) easy to study or adapt.
- **Things to watch (all from the author's repo docs; not reproduced locally):**
  - **Paid cloud API adapters are doc-transcribed, not live-tested**: `skills/generate2dmedia/references/capabilities.json` notes explicitly that the author had no API keys and made no live paid API calls; the README's showcase runs were produced via signed-in Codex CLI + Grok CLI routes.
  - **Cross-platform and editor imports are unverified**: `docs/known-limitations.md` states all development and measurements ran on Windows 11 (macOS and Linux untested), and Godot 4 (`SpriteFrames`, `AnimatedSprite3D`, `TileMapLayer`), Aseprite and LDtk exports passed script-level parse round trips only — **never opened in the actual editors** (some Godot property names were written from memory of the Godot 4 source).
  - **Numeric gates do not replace visual review**: as the repo itself flags, metrics cannot catch a mutated weapon, covered face or stray text, so human/multimodal review of the generated contact sheets remains mandatory; soft-matte and loop thresholds were calibrated on a small set of real clips (Ryo, Pip, Aria) and may need tuning for other styles or colours.
