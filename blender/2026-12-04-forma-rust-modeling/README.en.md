# 2026-12-04 · Forma: a Rust hard-surface modelling kernel for AI agents

[中文](README.md) | **English**

![Forma's built-in four-view preview](https://raw.githubusercontent.com/wrong-nebula/forma/91b530c3827dd2c85edc5704e29312062acdf361/assets/readme_quad_views.png)

*Image from the author's repo (GPL-3.0-or-later): Forma's own four-view preview render.*

## What it is

A pure-Rust headless 3D modelling engine built for AI agents. The AI writes a short shape script
(primitives, boolean cuts, bevels, subdivision, lofts, sweeps, threads) and the engine returns a
watertight mesh, exported as GLB / STEP / 3MF / STL / OBJ, plus a four-view preview PNG and an SVG
blueprint. It ships as a CLI, an MCP server and an npm (WASM) package: about 1.7 MB native, about
0.8 MB as WASM.

It is not a Blender replacement: rigging, skinning, shape keys, animation retargeting, map baking
and headless PBR rendering are all outside its core.

## Original source

- Repo: [wrong-nebula/forma](https://github.com/wrong-nebula/forma) (GPL-3.0-or-later, created 2026-12-02, v0.4.5)
- Author's own words: the repo README, `ROADMAP.md`, `CONTRIBUTING.md`
- Author's demo: the four-view preview and the 12-model benchmark chart in the README, plus the result files under `bench/results/`
- Quick try: `npx -y forma-3d eval --strict --out part.glb --render part.png script.forma` (the author's quickstart)

![The author's 12-model benchmark](https://raw.githubusercontent.com/wrong-nebula/forma/91b530c3827dd2c85edc5704e29312062acdf361/assets/readme_benchmarks.png)

*Image from the author's repo (GPL-3.0-or-later): Forma against Blender on 12 models; the numbers are the author's own.*

## How it works

| Part | What it does |
|---|---|
| Mesh kernel | Booleans (with multi-hole batching), bevels, shell, crease-aware Catmull-Clark subdivision, voxel remesh, QEM decimation, loft, sweep, thread |
| Forma-Pipe language | `name = primitive \| op \| op`; semantic selectors (vertical edges, top rim, sharp edges…), relational placement (`on` / `align`), `clearance()` / `section()` queries, transactional rollback, GBNF grammar |
| Zero-GPU output | Four-view preview PNG, SVG blueprint, GLB / STEP / 3MF / STL / OBJ, and `.blend` through a Blender CLI bridge |
| Distribution | Native CLI / MCP about 1.7 MB, npm WASM about 0.8 MB; 4 MCP tools whose schemas total 900 tokens |

My reading (not the author's words):

- **The speed comes from process start-up.** The author reports 15.3 ms for cold start plus export against 1,306.8 ms for headless Blender (8-model suite). In an agent's try-and-check loop, start-up is the main cost, and Forma cuts it to a few milliseconds.
- **Watertight is the default.** Under `--strict` a mistake does not produce a broken mesh; it raises an error and rolls back, so a failed attempt leaves no bad geometry behind.
- **The language is deliberately short.** The author puts the language reference at about 485 tokens and the 4 MCP tool schemas at 900 tokens, so the model has less to write.

## Why it is worth a look

- **Trying shapes for hard-surface parts gets two orders of magnitude faster.** Changing a silhouette no longer means waiting for another headless Blender start.
- **Semantic selectors suit an AI better than vertex indices.** "Bevel the vertical edges" instead of "edges 12, 17 and 23" is harder to get wrong.
- **3D printing gets a dedicated addon.** 18 printer profiles, 9 DFM checks and swept hinge-clearance checks.

Limits:

- **It does not touch the character pipeline at all.** Rigging, skinning, shape keys, animation retargeting, map baking and headless PBR rendering are listed by the author as out of core scope, planned as separate companion apps that do not exist in the repo yet.
- **The road is one-way.** Export carries only position, normal and UV, and import reads only those plus materials, so an already rigged model cannot go back in.
- **Little is saved on left/right symmetric models.** The mirror op unions the original with its mirror (there is no mirrored copy), so every symmetric part needs a macro plus two instantiations; materials cannot be reused by name (a bare material name yields a default grey one); the sphere is a fixed 512 faces, so low-poly spheres are not possible. These three only show up in use; the author's docs do not mention them.
- **All benchmarks are self-reported.** The result files shipped in the repo cover only 4 models, and recomputing them on code tokens gives about 2×; the README's 3.49× is a sum of API completion tokens over 12 models.
- **GPL-3.0-or-later.** Fine to run as a CLI; do not link it into a closed-source game.
- **Usability is poor for now.** It fits trying shapes for hard-surface parts and replaces none of the steps of modelling, rigging, animation or art.
