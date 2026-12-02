# 2026-12-02 · Souls-like Boss AI Architecture in Godot 4.7

[中文](README.md) | **English**

![Souls-like Boss AI reproduction: Behavior Tree, Utility scorer, clock-driven windows, and delayed slow-blade tracking](media/demo.gif)

Full video: [media/demo.mp4](media/demo.mp4) (28 s, 1920×1080, 60 fps)

## What it is

A pure-GDScript Godot 4.7 reproduction of a 3D Souls-like boss combat and AI architecture with zero third-party plugins. The arena runs a 4-act live showcase by default (press `Tab` at any time to take over with keyboard and mouse) and overlays a real-time diagnostic HUD:

- Top-right: Utility move scorer showing per-move live scores and rejection reasons (range, cooldown, phase gate, guard-break 4×, heal-punish 3×, anti-repeat 0.35×)
- Bottom-right: Priority Behavior Tree with live per-tick node status highlighting
- Bottom-left: Clock-driven action window timelines (`ROTATE`, `HITBOX`, `ARMOR`, `I-FRAME`, `PARRY`) for both Boss and Knight, including the 0.08× delayed wind-up hold

![Live Boss Brain HUD and clock-driven window timelines](media/hud_overview.png)

## The idea in one sentence

Every move is a `.tres` resource card whose hitboxes and flags are driven by an independent action clock rather than animation events (so interrupts clear hitboxes on the exact frame with zero stuck-hitbox bugs), while the boss brain splits into a lightweight Behavior Tree for priority intent and a Utility scorer that weighs range, cooldowns, and player openings before drawing from the top 3 candidates.

## Original source

- Open-source repo: [berkencami/souls-like-boss-fight](https://github.com/berkencami/souls-like-boss-fight) — berkencami (MIT, Unity 6 C#)
- Original post: [r/Unity3D](https://www.reddit.com/r/Unity3D/comments/1y98dkv/soulslike_boss_fight_i_built_from_scratch_in/)
- This directory is an independent Godot 4.7 GDScript implementation containing none of the original Unity source or assets. The demo video renders with free CC0 [KayKit](https://kaylousberg.itch.io/) packs; no third-party asset packs are redistributed here. Out of the box, the project runs with built-in procedural fighters and a stone arena, and automatically switches to KayKit meshes/animations if dropped into the paths listed in `project/assets/README.md`.

## Implementation

| Part | File |
|---|---|
| Data-driven move/window resources (`ActionWindow`, `ActionData`, `BossMove`, `BossConfig`) and 15 `.tres` assets | `project/scripts/core/action_*.gd`, `project/scripts/boss/boss_*.gd`, `project/resources/` |
| Clock-driven window playback and 0.35 s input buffer (unconditionally clears `WeaponTrace` and windows on interrupt) | `project/scripts/core/action_playback.gd`, `project/scripts/core/input_buffer.gd` |
| Zero-dependency Behavior Tree (Selector / Sequence / Condition / Action / Inverter / Cooldown with per-tick introspection) | `project/scripts/boss/behavior_tree.gd` |
| Utility move scorer (phase/cooldown/range/angle gates, range-center falloff, guard-break 4×, punish 3×, repeat 0.35×, top-3 weighted draw) | `project/scripts/boss/move_selector.gd` |
| Boss controller (3 phases with 20%/55%/60% delayed wind-ups, Phase 2 ignited blade, poise stagger, 0.6 m movement hysteresis, follow-through ending clips) | `project/scripts/boss/boss_controller.gd` |
| Multi-point swept blade detection (sub-stepped `SphereShape3D` `intersect_shape` along blade `Marker3D`s with per-swing hit deduplication) | `project/scripts/combat/weapon_trace.gd` |
| 2-state player controller (Locomotion / Action, i-frame roll, guard, parry, riposte, flask heal) and showcase director | `project/scripts/player/player_controller.gd`, `project/scripts/combat/demo_director.gd` |
| Live Boss Brain diagnostic HUD and custom `_draw()` window timeline bars | `project/scripts/ui/debug_hud.gd`, `project/scripts/ui/window_timeline_bar.gd` |
| 28 headless unit tests (BT priority/cooldown, utility scoring bonuses/gates, phase thresholds, interrupt hitbox clearing, input buffer) | `project/tests/test_boss_ai.gd` |

## How to run

Open `project/project.godot` in Godot 4.7 and run the main scene (`Tab` toggles auto-showcase / manual play: `WASD` move, `LMB` light attack, `F` heavy attack, `Space` dodge roll, `RMB` guard, `E` parry, `R` flask, `F1/F2` toggle HUD), or run from the CLI:

```bash
# Run the 3D arena showcase
godot --path project

# Run the 28 headless unit tests
godot --headless --path project --script res://tests/test_boss_ai.gd
```

## Limits

- Ports the core combat/AI architecture with 6 representative moves; omits the original Unity repo's full 17-move roster, 8 URP shaders, audio, and post-processing.
- Runs out of the box with built-in primitive meshes and procedural swing animations; drop in the free CC0 KayKit packs listed in `project/assets/README.md` and run `build_scene.gd` for skeletal meshes and dungeon props.
- Single-player simulation; in multiplayer games, run the boss brain, action clock, and `WeaponTrace` sweeps authoritatively on the host/server.
