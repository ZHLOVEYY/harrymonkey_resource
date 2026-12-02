# 2026-12-02 · Godot 4.7 Runtime Non-Voronoi Mesh Fracturing

[中文](README.md) | **English**

![Godot 4.7 Runtime Non-Voronoi Mesh Fracturing](media/demo.gif)

Full video: [media/demo.mp4](media/demo.mp4)

## What it is

Runtime 3D mesh fracturing in Godot 4.7 using pure GDScript and zero addons. Three identical terracotta pots are smashed sequentially, each breaking into a distinct set of 16–24 solid shards with a contrasting interior clay material.

## The idea in one sentence

Instead of 3D Voronoi cells, recursively slice the mesh with random planes through each piece's bounding-box center, cap the cut polygon with 2D triangulation on a second material surface, and spawn convex `RigidBody3D` shards.

## Original source

- Algorithm reference: Daniel Greenheck's [OpenFracture](https://github.com/dgreenheck/OpenFracture) (MIT, Unity C# package)
- Original demo post: [@vidar_0208](https://x.com/vidar_0208/status/2127115817988849830)
- This folder is an independent Godot 4.7 GDScript implementation; no Unity source files are included.

## Components

| Part | File |
|---|---|
| FIFO random half-space plane slicer, cut-loop stitching, `Geometry2D.triangulate_polygon` capping, 2-surface `ArrayMesh` | `project/mesh_fracturer.gd` |
| Watertight 360-triangle outward-wound terracotta pot generator | `project/pot_builder.gd` |
| 3-pot sequential shatter showcase, impact impulse, and live timing HUD | `project/main.gd`, `project/main.tscn` |

## How to run

Open `project/project.godot` in Godot 4.7 and run the main scene, or from the command line:

```bash
godot --path project
```

## Limits

- Input meshes must be closed (watertight), non-self-intersecting, single-surface, and outward-wound.
- Cuts pass through each piece's bounding-box center, producing uniform shards rather than impact-localized cracking.
- Synchronous main-thread slicing scales with triangle count and shard count; high-poly props should pre-fracture or spread cuts across frames.
- Floating-fragment connected-component splitting for hollow non-convex meshes is not included.
