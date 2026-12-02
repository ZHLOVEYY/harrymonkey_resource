extends Node3D

@onready var cam: Camera3D = $Camera3D
@onready var hud_rows: Label = $HUD/Panel/Margin/VBox/Rows
@onready var hud_status: Label = $HUD/Panel/Margin/VBox/Status

var pot_mesh: ArrayMesh
var mat_outside: StandardMaterial3D
var mat_inside: StandardMaterial3D
var mat_ball: StandardMaterial3D

var pot_nodes: Array[Node3D] = []
var pot_positions: Array[Vector3] = [
	Vector3(-2.1, 0.01, 0.0),
	Vector3(0.0, 0.01, 0.0),
	Vector3(2.1, 0.01, 0.0),
]
var pot_shard_targets: Array[int] = [16, 16, 24]
var pot_seeds: Array[int] = [101, 202, 303]
var pot_smashed: Array[bool] = [false, false, false]
var pot_times_ms: Array[float] = [-1.0, -1.0, -1.0]
var pot_actual_shards: Array[int] = [0, 0, 0]

var elapsed := 0.0
var balls_launched: Array[bool] = [false, false, false]
var launch_times: Array[float] = [0.35, 5.4, 10.6]
var impact_times: Array[float] = [0.80, 5.85, 11.05]
var active_balls: Array[Dictionary] = []

func _ready() -> void:
	pot_mesh = PotBuilder.build_pot_mesh(20)

	mat_outside = StandardMaterial3D.new()
	mat_outside.albedo_color = Color("#b55533")
	mat_outside.roughness = 0.52
	mat_outside.metallic = 0.04

	mat_inside = StandardMaterial3D.new()
	mat_inside.albedo_color = Color("#f0cfa0")
	mat_inside.roughness = 0.88
	mat_inside.metallic = 0.0

	mat_ball = StandardMaterial3D.new()
	mat_ball.albedo_color = Color("#2e3440")
	mat_ball.roughness = 0.28
	mat_ball.metallic = 0.85

	# Spawn 3 identical pots
	for i in range(3):
		var mi := MeshInstance3D.new()
		mi.name = "Pot_%d" % (i + 1)
		mi.mesh = pot_mesh
		mi.material_override = mat_outside
		mi.position = pot_positions[i]
		add_child(mi)
		pot_nodes.append(mi)

	_update_hud("Ready — 3 identical pots (360 tris each)")

func _physics_process(delta: float) -> void:
	elapsed += delta

	# Launch iron balls on schedule
	for i in range(3):
		if not balls_launched[i] and elapsed >= launch_times[i]:
			balls_launched[i] = true
			_spawn_ball(i)

	# Move flying balls and trigger exact impact fracture
	for b in active_balls:
		var idx: int = b["idx"]
		var node: MeshInstance3D = b["node"]
		if not pot_smashed[idx]:
			var t := clampf((elapsed - launch_times[idx]) / (impact_times[idx] - launch_times[idx]), 0.0, 1.0)
			var start_p: Vector3 = b["start"]
			var hit_p: Vector3 = b["hit"]
			node.position = start_p.lerp(hit_p, t)
			if t >= 1.0:
				_fracture_pot(idx, hit_p)
				# Turn ball into a real RigidBody3D that continues through
				var rb := RigidBody3D.new()
				rb.position = hit_p
				rb.mass = 4.0
				var sm := MeshInstance3D.new()
				sm.mesh = node.mesh
				sm.material_override = mat_ball
				rb.add_child(sm)
				var col := CollisionShape3D.new()
				var sph := SphereShape3D.new()
				sph.radius = 0.18
				col.shape = sph
				rb.add_child(col)
				add_child(rb)
				rb.linear_velocity = Vector3(0.0, -0.4, -3.2)
				node.queue_free()
				b["node"] = null

	_update_camera(elapsed)

func _spawn_ball(idx: int) -> void:
	var hit_p := pot_positions[idx] + Vector3(0.0, 0.56, 0.35)
	var start_p := hit_p + Vector3(0.0, 0.25, 3.8)
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.18
	sph.height = 0.36
	mi.mesh = sph
	mi.material_override = mat_ball
	mi.position = start_p
	add_child(mi)
	active_balls.append({"idx": idx, "node": mi, "start": start_p, "hit": hit_p})

func _fracture_pot(idx: int, hit_point: Vector3) -> void:
	pot_smashed[idx] = true
	var pot_node := pot_nodes[idx]
	var pot_pos := pot_node.global_position
	pot_node.visible = false

	var rng := RandomNumberGenerator.new()
	rng.seed = pot_seeds[idx]

	var t0 := Time.get_ticks_usec()
	var frags := MeshFracturer.fracture(pot_mesh, pot_shard_targets[idx], mat_outside, mat_inside, rng)
	var t1 := Time.get_ticks_usec()
	var ms := float(t1 - t0) / 1000.0

	pot_times_ms[idx] = ms
	pot_actual_shards[idx] = frags.size()
	print("FRACTURE_BENCH pot=%d target=%d actual=%d ms=%.2f" % [idx + 1, pot_shard_targets[idx], frags.size(), ms])

	for f in frags:
		var rb := RigidBody3D.new()
		var world_center: Vector3 = pot_pos + f["center"]
		rb.position = world_center
		rb.mass = clampf(f["volume"] * 12.0, 0.15, 3.0)

		var mi := MeshInstance3D.new()
		mi.mesh = f["mesh"]
		rb.add_child(mi)

		var col := CollisionShape3D.new()
		col.shape = f["mesh"].create_convex_shape(true, false)
		rb.add_child(col)

		add_child(rb)

		# Outward + forward impact impulse (weighty ceramic shatter, stays in frame)
		var dir := (world_center - hit_point)
		var dist := maxf(dir.length(), 0.20)
		dir = dir.normalized()
		var impulse := (dir * (1.45 / sqrt(dist)) + Vector3(0.0, 0.85, -0.75)) * rb.mass
		rb.apply_central_impulse(impulse)
		rb.angular_velocity = Vector3(
			rng.randf_range(-3.5, 3.5),
			rng.randf_range(-3.5, 3.5),
			rng.randf_range(-3.5, 3.5)
		)

	_update_hud("Pot #%d shattered -> %d shards in %.2f ms" % [idx + 1, frags.size(), ms])

func _update_hud(status_text: String) -> void:
	var lines: Array[String] = []
	for i in range(3):
		if pot_times_ms[i] < 0.0:
			lines.append("Pot #%d  (%2d shards) :  waiting..." % [i + 1, pot_shard_targets[i]])
		else:
			lines.append("Pot #%d  (%2d shards) :  %5.2f ms" % [i + 1, pot_actual_shards[i], pot_times_ms[i]])
	hud_rows.text = "\n".join(lines)
	hud_status.text = status_text

func _update_camera(t: float) -> void:
	var target_pos: Vector3
	var look_at_pos: Vector3
	if t < 4.5:
		# Focus on Pot #1
		target_pos = Vector3(-2.5, 1.55, 3.2)
		look_at_pos = Vector3(-2.1, 0.55, -0.3)
	elif t < 9.8:
		# Glide to Pot #2
		var k := smoothstep(4.5, 5.5, t)
		target_pos = Vector3(-2.5, 1.55, 3.2).lerp(Vector3(0.2, 1.55, 3.2), k)
		look_at_pos = Vector3(-2.1, 0.55, -0.3).lerp(Vector3(0.0, 0.55, -0.3), k)
	elif t < 14.8:
		# Glide to Pot #3
		var k := smoothstep(9.8, 10.8, t)
		target_pos = Vector3(0.2, 1.55, 3.2).lerp(Vector3(2.5, 1.55, 3.2), k)
		look_at_pos = Vector3(0.0, 0.55, -0.3).lerp(Vector3(2.1, 0.55, -0.3), k)
	else:
		# Wide pull-back showing all 3 shattered piles
		var k := smoothstep(14.8, 16.4, t)
		target_pos = Vector3(2.5, 1.55, 3.2).lerp(Vector3(0.0, 3.1, 6.2), k)
		look_at_pos = Vector3(2.1, 0.55, -0.3).lerp(Vector3(0.0, 0.3, -0.6), k)

	cam.position = target_pos
	cam.look_at(look_at_pos, Vector3.UP)
