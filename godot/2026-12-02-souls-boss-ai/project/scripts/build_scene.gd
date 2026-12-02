extends SceneTree
## Generates resources/*.tres and scenes/boss_arena.tscn using Godot 4.7's native serializer.
## Uses optional CC0 KayKit Dungeon meshes if present in res://assets/dungeon/, otherwise builds
## a clean stylized stone arena with Godot primitive meshes and warm torch lighting.


func _init() -> void:
	# 1. Save data-driven .tres move & config assets
	BossMoveLibrary.save_tres_assets()

	# 2. Author BossArena.tscn with stone arena + moody Souls lighting
	var root := Node3D.new()
	root.name = "BossArena"
	root.set_script(load("res://scripts/boss_arena_main.gd"))

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.05, 0.07, 0.14)
	sky_mat.sky_horizon_color = Color(0.14, 0.13, 0.18)
	sky_mat.ground_bottom_color = Color(0.04, 0.04, 0.06)
	sky_mat.ground_horizon_color = Color(0.10, 0.09, 0.13)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.28, 0.40)
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	env.glow_enabled = true
	env.glow_intensity = 0.85
	env.glow_bloom = 0.25
	env.glow_hdr_threshold = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.09, 0.10, 0.15)
	env.fog_density = 0.018

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	root.add_child(we)
	we.owner = root

	var sun := DirectionalLight3D.new()
	sun.name = "MoonKeyLight"
	sun.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	sun.light_color = Color(0.76, 0.84, 1.0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.shadow_blur = 1.4
	root.add_child(sun)
	sun.owner = root

	var rim := DirectionalLight3D.new()
	rim.name = "EmberRimLight"
	rim.rotation_degrees = Vector3(-24.0, -142.0, 0.0)
	rim.light_color = Color(1.0, 0.56, 0.28)
	rim.light_energy = 0.65
	rim.shadow_enabled = false
	root.add_child(rim)
	rim.owner = root

	var floor_body := StaticBody3D.new()
	floor_body.name = "ArenaFloorCollision"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var floor_col := CollisionShape3D.new()
	floor_col.name = "FloorBox"
	var box := BoxShape3D.new()
	box.size = Vector3(32.0, 1.0, 32.0)
	floor_col.shape = box
	floor_col.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_col)
	root.add_child(floor_body)
	floor_body.owner = root
	floor_col.owner = root

	var arena := Node3D.new()
	arena.name = "StoneArena"
	root.add_child(arena)
	arena.owner = root

	if ResourceLoader.exists("res://assets/dungeon/floor_tile_large.gltf"):
		_populate_kaykit_arena(arena, root)
	else:
		_populate_primitive_arena(arena, root)

	# --- BOSS (CharacterBody3D) ---
	var boss := CharacterBody3D.new()
	boss.name = "Boss"
	boss.set_script(load("res://scripts/boss/boss_controller.gd"))
	boss.position = Vector3(-1.2, 0.0, -2.6)
	boss.rotation_degrees.y = 180.0
	boss.collision_layer = 8
	boss.collision_mask = 9
	var bcol := CollisionShape3D.new()
	bcol.name = "BodyShape"
	var bcaps := CapsuleShape3D.new()
	bcaps.radius = 0.62
	bcaps.height = 2.65
	bcol.shape = bcaps
	bcol.position = Vector3(0.0, 1.32, 0.0)
	boss.add_child(bcol)

	var bhurt := Area3D.new()
	bhurt.name = "Hurtbox"
	bhurt.collision_layer = 4
	bhurt.collision_mask = 0
	var bhcol := CollisionShape3D.new()
	bhcol.name = "HurtShape"
	var bhcaps := CapsuleShape3D.new()
	bhcaps.radius = 0.82
	bhcaps.height = 2.75
	bhcol.shape = bhcaps
	bhcol.position = Vector3(0.0, 1.38, 0.0)
	bhurt.add_child(bhcol)
	boss.add_child(bhurt)

	root.add_child(boss)
	boss.owner = root
	bcol.owner = root
	bhurt.owner = root
	bhcol.owner = root

	# --- PLAYER KNIGHT (CharacterBody3D) ---
	var player := CharacterBody3D.new()
	player.name = "Player"
	player.set_script(load("res://scripts/player/player_controller.gd"))
	player.position = Vector3(-1.2, 0.0, 2.8)
	player.collision_layer = 8
	player.collision_mask = 9
	var pcol := CollisionShape3D.new()
	pcol.name = "BodyShape"
	var pcaps := CapsuleShape3D.new()
	pcaps.radius = 0.45
	pcaps.height = 1.85
	pcol.shape = pcaps
	pcol.position = Vector3(0.0, 0.92, 0.0)
	player.add_child(pcol)

	var phurt := Area3D.new()
	phurt.name = "Hurtbox"
	phurt.collision_layer = 2
	phurt.collision_mask = 0
	var phcol := CollisionShape3D.new()
	phcol.name = "HurtShape"
	var phcaps := CapsuleShape3D.new()
	phcaps.radius = 0.62
	phcaps.height = 1.95
	phcol.shape = phcaps
	phcol.position = Vector3(0.0, 0.98, 0.0)
	phurt.add_child(phcol)
	player.add_child(phurt)

	root.add_child(player)
	player.owner = root
	pcol.owner = root
	phurt.owner = root
	phcol.owner = root

	# --- CAMERA RIG ---
	var cam_rig := Node3D.new()
	cam_rig.name = "CameraRig"
	cam_rig.set_script(load("res://scripts/combat/camera_rig.gd"))
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.fov = 48.0
	cam.current = true
	cam_rig.add_child(cam)
	root.add_child(cam_rig)
	cam_rig.owner = root
	cam.owner = root

	# --- DEMO DIRECTOR ---
	var dir := Node.new()
	dir.name = "DemoDirector"
	dir.set_script(load("res://scripts/combat/demo_director.gd"))
	root.add_child(dir)
	dir.owner = root

	# --- DEBUG HUD ---
	var hud := CanvasLayer.new()
	hud.name = "DebugHud"
	hud.set_script(load("res://scripts/ui/debug_hud.gd"))
	root.add_child(hud)
	hud.owner = root

	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err != OK:
		printerr("FAILED PACK SCENE: ", err)
		quit(1)
		return
	var save_err := ResourceSaver.save(packed, "res://scenes/boss_arena.tscn")
	print("SAVED scenes/boss_arena.tscn err=", save_err)
	root.free()
	quit(0 if save_err == OK else 1)


func _populate_primitive_arena(arena: Node3D, root: Node3D) -> void:
	var stone_a := StandardMaterial3D.new()
	stone_a.albedo_color = Color(0.24, 0.25, 0.29)
	stone_a.roughness = 0.88
	var stone_b := StandardMaterial3D.new()
	stone_b.albedo_color = Color(0.19, 0.20, 0.24)
	stone_b.roughness = 0.92
	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(1.0, 0.52, 0.14)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.45, 0.10)
	ember_mat.emission_energy_multiplier = 3.2

	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(3.92, 0.24, 3.92)
	for gx in range(-3, 4):
		for gz in range(-3, 4):
			var tile := MeshInstance3D.new()
			tile.name = "Slab_%d_%d" % [gx + 3, gz + 3]
			tile.mesh = slab_mesh
			tile.material_override = stone_a if ((gx + gz) % 2 == 0) else stone_b
			tile.position = Vector3(gx * 4.0, -0.12, gz * 4.0)
			arena.add_child(tile)
			tile.owner = root

	var pil_mesh := CylinderMesh.new()
	pil_mesh.top_radius = 0.65
	pil_mesh.bottom_radius = 0.78
	pil_mesh.height = 6.4
	var flame_mesh := SphereMesh.new()
	flame_mesh.radius = 0.24
	flame_mesh.height = 0.52
	var radius := 11.4
	for i in 8:
		var ang := i * TAU / 8.0 + PI / 8.0
		var px := cos(ang) * radius
		var pz := sin(ang) * radius
		var pil := MeshInstance3D.new()
		pil.name = "Pillar_%d" % i
		pil.mesh = pil_mesh
		pil.material_override = stone_b
		pil.position = Vector3(px, 3.2, pz)
		arena.add_child(pil)
		pil.owner = root

		if i % 2 == 0:
			var flame := MeshInstance3D.new()
			flame.name = "BrazierFlame_%d" % i
			flame.mesh = flame_mesh
			flame.material_override = ember_mat
			flame.position = Vector3(px * 0.87, 2.8, pz * 0.87)
			arena.add_child(flame)
			flame.owner = root

			var tl := OmniLight3D.new()
			tl.name = "TorchLight_%d" % i
			tl.position = Vector3(px * 0.84, 3.1, pz * 0.84)
			tl.light_color = Color(1.0, 0.56, 0.22)
			tl.light_energy = 4.2
			tl.omni_range = 12.5
			tl.omni_attenuation = 1.4
			arena.add_child(tl)
			tl.owner = root


func _populate_kaykit_arena(arena: Node3D, root: Node3D) -> void:
	var ps_floor: PackedScene = load("res://assets/dungeon/floor_tile_large.gltf")
	var ps_grate: PackedScene = load("res://assets/dungeon/floor_tile_extralarge_grates.gltf")
	var ps_pillar: PackedScene = load("res://assets/dungeon/pillar_decorated.gltf")
	var ps_wall: PackedScene = load("res://assets/dungeon/wall_archedwindow_open.gltf")
	var ps_torch: PackedScene = load("res://assets/dungeon/torch_lit.gltf")
	var ps_banner: PackedScene = load("res://assets/dungeon/banner_red.gltf")
	var ps_rubble: PackedScene = load("res://assets/dungeon/rubble_large.gltf")

	for gx in range(-3, 4):
		for gz in range(-3, 4):
			var use_grate := (gx == 0 and gz == 0)
			var tile := (ps_grate if use_grate else ps_floor).instantiate() as Node3D
			tile.name = "Floor_%d_%d" % [gx + 3, gz + 3]
			tile.position = Vector3(gx * 4.0, 0.0, gz * 4.0)
			arena.add_child(tile)
			tile.owner = root

	var radius := 11.4
	for i in 8:
		var ang := i * TAU / 8.0 + PI / 8.0
		var px := cos(ang) * radius
		var pz := sin(ang) * radius
		var pil := ps_pillar.instantiate() as Node3D
		pil.name = "Pillar_%d" % i
		pil.position = Vector3(px, 0.0, pz)
		pil.scale = Vector3(1.25, 1.45, 1.25)
		arena.add_child(pil)
		pil.owner = root

		if i % 2 == 0:
			var t := ps_torch.instantiate() as Node3D
			t.name = "Torch_%d" % i
			t.position = Vector3(px * 0.89, 2.5, pz * 0.89)
			t.look_at_from_position(t.position, Vector3(0.0, 2.5, 0.0), Vector3.UP)
			arena.add_child(t)
			t.owner = root

			var tl := OmniLight3D.new()
			tl.name = "TorchLight_%d" % i
			tl.position = Vector3(px * 0.84, 3.1, pz * 0.84)
			tl.light_color = Color(1.0, 0.56, 0.22)
			tl.light_energy = 4.2
			tl.omni_range = 12.5
			tl.omni_attenuation = 1.4
			arena.add_child(tl)
			tl.owner = root

		var wall := ps_wall.instantiate() as Node3D
		wall.name = "ArchWall_%d" % i
		var mid_ang := ang + PI / 8.0
		wall.position = Vector3(cos(mid_ang) * 12.4, 0.0, sin(mid_ang) * 12.4)
		wall.rotation.y = -mid_ang + PI * 0.5
		wall.scale = Vector3(1.35, 1.35, 1.35)
		arena.add_child(wall)
		wall.owner = root

		if i % 2 == 1:
			var ban := ps_banner.instantiate() as Node3D
			ban.name = "Banner_%d" % i
			ban.position = Vector3(px * 0.90, 2.6, pz * 0.90)
			ban.rotation.y = -ang - PI * 0.5
			arena.add_child(ban)
			ban.owner = root

	for r_pos in [Vector3(-8.2, 0.0, -6.5), Vector3(7.6, 0.0, -7.2), Vector3(-7.4, 0.0, 7.8), Vector3(8.5, 0.0, 6.2)]:
		var rub := ps_rubble.instantiate() as Node3D
		rub.name = "Rubble"
		rub.position = r_pos
		rub.rotation_degrees.y = r_pos.x * 23.0
		arena.add_child(rub)
		rub.owner = root
