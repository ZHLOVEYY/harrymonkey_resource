# 2026-12-02 · skill-endless-scene: an agent skill for procedural endless 3D travel scenes

[中文](README.md) | **English**

![Author's demo: a brushed-metal GT cornering on an endless garden boulevard with speed lines and autopilot/manual HUD](https://raw.githubusercontent.com/josazar/skill-endless-scene/c612e3c540c8eb83db630adcb68363aee6510542/skills/endless-scene/examples/gt-endless-boulevard.jpg)

*Image from the author's repository (MIT license, Joseph Azar): `examples/gt-endless-boulevard.jpg`.*

## What it is

[skill-endless-scene](https://github.com/josazar/skill-endless-scene) is not a ready-to-play game project; it is an AI agent skill package (`SKILL.md`, 7 sub-skills, and Node offline validators) built for coding agents such as Claude Code, Codex, and Gemini CLI.

It turns "endless cinematic travel shots" into a checked pipeline: the vehicle and camera stay fixed while a finite pool of road sections recycles beyond the fog, and a procedural car is lofted from a measured station table in metres into ~140 editable meshes before being emitted to Spline 3D through the Spline MCP.

## Original source

- Original post: [Joseph Azar (@parazar) on X](https://x.com/parazar/status/2127463406248534267) (2026-11-30, with a 44.6 s demo video showing autopilot and WASD manual takeover)
- Repo: [josazar/skill-endless-scene](https://github.com/josazar/skill-endless-scene) (MIT license, created 2026-11-30, actively updated; notes pinned to commit `c612e3c`)
- Author's demos: turnaround sheet, boulevard bend, felt cyclist ride, and cliff-road stagecoach renders in `skills/endless-scene/examples/`

| Reference turnaround sheet (station-table source) | Cliff-road stagecoach & rigged horse pair |
|---|---|
| ![](https://raw.githubusercontent.com/josazar/skill-endless-scene/c612e3c540c8eb83db630adcb68363aee6510542/skills/endless-scene/examples/gt-reference-sheet.jpg) | ![](https://raw.githubusercontent.com/josazar/skill-endless-scene/c612e3c540c8eb83db630adcb68363aee6510542/skills/endless-scene/examples/stagecoach-cliff-road.jpg) |

*Images from the author's repository (MIT license, Joseph Azar).*

## How it works

A shared `scene.json` coordinates seven sub-skills and their offline emitters/checkers:

| Sub-skill / mechanism | What it builds | Status stated by author |
|---|---|---|
| `road` (looping pool) | Fixed pool of straight or S-bend street sections (≥3 pieces) recycling behind the camera and re-entering beyond fog; fog far distance is constrained inside the pool's visible front | verified in Play |
| `vehicle` (station-table car / parts kit) | Measures a turnaround sheet into metre cross-sections joined by a Fritsch-Carlson monotone cubic (zero bulge, ~140 editable meshes, 12 materials, ~83k verts); plus a part-by-part carriage/wagon kit | car in studio and carriage on road verified; car on road marked early |
| `animal` (quadruped gait) | Headless Blender scripts rig a static quadruped GLB with 35 identity-rest (+Z, roll 0) bones; runtime IK locks planted hooves in world space (0.0 mm slip claimed) and blends walk, trot, and gallop by speed | rig and gait verified in Play; treadmill hook marked early |
| `ride` / `horizon` / `sprites` / `speed-fx` | Treadmill banks, heading-following curved skyline cards, 2.5D sprite cutouts, plus speed lines, near-prop vertex stretch, camera push/cuts, and film grain | methods from verified demos; scripts checked offline |

Engine-agnostic rules documented in `SKILL.md` and `references/layers.md`:

- **Three-speed parallax budget**: Apparent speed `focal_px · v / d` and own-depth formula `focal_px · travel · (1/d − 1/(d+D))` decide what belongs on flat horizon cards (<~2 px depth) versus real geometry. Near layers (<15 m) rely on repeated low rhythm (dashes, bollards, shadows) to sell speed, and anything contacting the ground belongs to a moving pool piece rather than a backdrop card.
- **One distance clock**: Integrate travel distance once from a speed table (`cruise` / `rush`); road scrolling, wheel rotation (`v / tyreRadius`), speed FX, camera push, and animal gaits all read that single distance value instead of wall time, so speed changes and frozen captures stay locked together.
- **TAA-aware shaders**: Vertex-displacing custom materials supply previous vertex positions to avoid temporal AA ghosting, and screen-space film grain uses cells ≥2 px because 1 px noise loses most of its contrast under TAA.

My reading (interpretation beyond the author's text):

- **The real leverage is offline geometric assertion before touching the 3D editor.** Asking an LLM to freestyle 3D geometry routinely causes bulges, popping seams, and clipping wheels. Encoding hard invariants (monotone cubic overshoot = 0, tyre clearance at 28° lock, fog distance inside the visible pool front) into fast Node assertions turns an agent into a disciplined builder instead of trial-and-error prompting.

## Why it is worth a look

*This is a bookmark entry, not a local reproduction of the Spline scene; notes below come from reading the author's repository and published demos.*

- **The math and discipline port cleanly to Godot, Blender, or Unity.** While the emitters target Spline 3D, Spline MCP, and TSL shader documents exclusively, the parallax budget, fog-hidden treadmill pool, single distance clock, monotone-cubic vehicle lofting, and headless Blender quadruped rig pipeline are engine-agnostic patterns.
- **Strong blueprint for AI-assisted 3D skills.** Pairing concise rules (`SKILL.md`), a concrete failure ledger (`references/traps.md`), and deterministic offline checks is a pattern worth copying into other 3D/game-dev skills.
- **Limits to keep in mind (from the author's docs and repo state):**
  - Locked to Spline's runtime and MCP bridge; there is no Godot, Unity, Unreal, or standalone three.js project included, so porting requires rewriting the emitters and shaders for your target engine.
  - Brand-new repo (created 2026-11-30) with uneven sub-skill verification: the author's own README marks the procedural car on the moving road as `early` and four sub-skills as `scripts checked offline` rather than live Play verified.
  - One helper in the wagon parts kit uses `new URL(import.meta.url).pathname` instead of `fileURLToPath`, which can break if cloned under a directory path containing spaces or non-ASCII characters; use a plain ASCII path.
