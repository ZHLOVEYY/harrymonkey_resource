# Optional CC0 3D Assets (not bundled)

This project runs out of the box with built-in Godot primitive meshes and procedural animations so no third-party asset packs are redistributed in this repository.

To use the exact low-poly knight, skeleton boss, animations, weapons, and stone dungeon shown in `../media/demo.mp4`, download the free CC0 KayKit packs from [kaylousberg.itch.io](https://kaylousberg.itch.io/) and place the files at the paths below, then regenerate `scenes/boss_arena.tscn` with `godot --headless --path . --script res://scripts/build_scene.gd`:

- `characters/Knight.glb` (KayKit Adventurers)
- `characters/Skeleton_Warrior.glb` (KayKit Skeletons)
- `animations/Rig_Medium_CombatMelee.glb`, `Rig_Medium_MovementBasic.glb`, `Rig_Medium_MovementAdvanced.glb`, `Rig_Medium_General.glb` (KayKit Character Animations)
- `weapons/sword_2handed.gltf`, `sword_1handed.gltf`, `shield_round.gltf`
- `dungeon/floor_tile_large.gltf`, `floor_tile_extralarge_grates.gltf`, `pillar_decorated.gltf`, `wall_archedwindow_open.gltf`, `torch_lit.gltf`, `banner_red.gltf`, `rubble_large.gltf` (KayKit Dungeon Remastered)
