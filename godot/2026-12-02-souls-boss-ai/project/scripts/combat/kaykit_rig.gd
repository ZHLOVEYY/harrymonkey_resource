class_name KayKitRig
extends RefCounted
## Loads optional CC0 KayKit Rig_Medium animation packs onto a Knight or Skeleton_Warrior instance,
## or builds a self-contained articulated procedural fighter rig with matching clip names when the
## optional third-party GLB packs are not placed in res://assets/.

const ANIM_PACKS: Array[String] = [
	"res://assets/animations/Rig_Medium_CombatMelee.glb",
	"res://assets/animations/Rig_Medium_MovementBasic.glb",
	"res://assets/animations/Rig_Medium_MovementAdvanced.glb",
	"res://assets/animations/Rig_Medium_General.glb",
]

const LOOP_CLIPS: Array[String] = [
	"Idle_A", "Idle_B", "Melee_2H_Idle", "Melee_Unarmed_Idle",
	"Walking_A", "Walking_B", "Walking_C", "Walking_Backwards",
	"Running_A", "Running_B", "Running_Strafe_Left", "Running_Strafe_Right",
	"Melee_Blocking", "Melee_2H_Attack_Spinning",
]

static var _cached_lib: AnimationLibrary = null
static var _cached_fallback_lib: AnimationLibrary = null


static func has_asset(path: String) -> bool:
	return ResourceLoader.exists(path)


static func get_shared_library() -> AnimationLibrary:
	if _cached_lib != null:
		return _cached_lib
	var lib := AnimationLibrary.new()
	for path in ANIM_PACKS:
		if not ResourceLoader.exists(path):
			continue
		var ps: PackedScene = load(path)
		if ps == null:
			continue
		var inst := ps.instantiate()
		var ap := _find_anim_player(inst)
		if ap != null:
			for anim_name in ap.get_animation_list():
				if anim_name == "T-Pose" or lib.has_animation(anim_name):
					continue
				var anim: Animation = ap.get_animation(anim_name).duplicate(true)
				anim.loop_mode = Animation.LOOP_LINEAR if anim_name in LOOP_CLIPS else Animation.LOOP_NONE
				lib.add_animation(anim_name, anim)
		inst.free()
	_cached_lib = lib
	return lib


static func setup_animator(model_root: Node3D) -> AnimationPlayer:
	var ap := _find_anim_player(model_root)
	if ap == null:
		ap = AnimationPlayer.new()
		ap.name = "AnimationPlayer"
		model_root.add_child(ap)
	ap.root_node = NodePath("..")
	var lib := get_shared_library()
	if lib.get_animation_list().is_empty():
		lib = _get_fallback_library()
	if not ap.has_animation_library(""):
		ap.add_animation_library("", lib)
	return ap


static func build_fallback_character(is_boss: bool) -> Dictionary:
	## Builds a readable articulated primitive fighter facing +Z (matching KayKit orientation)
	## with BodyPivot, WeaponPivot (+ weapon mesh), ShieldPivot, and an AnimationPlayer.
	var root := Node3D.new()
	root.name = "BossModel" if is_boss else "KnightModel"

	var body_pivot := Node3D.new()
	body_pivot.name = "BodyPivot"
	root.add_child(body_pivot)

	var primary := Color(0.24, 0.22, 0.28) if is_boss else Color(0.32, 0.44, 0.62)
	var accent := Color(0.76, 0.24, 0.14) if is_boss else Color(0.84, 0.66, 0.26)
	var steel := Color(0.74, 0.78, 0.84)

	# Torso
	var torso := _make_mesh_box(Vector3(0.68, 0.92, 0.42), primary, 0.45, 0.48)
	torso.name = "Torso"
	torso.position = Vector3(0.0, 1.05, 0.0)
	body_pivot.add_child(torso)

	# Shoulders / Mantle
	var shoulders := _make_mesh_box(Vector3(0.92, 0.24, 0.48), accent, 0.55, 0.40)
	shoulders.name = "Shoulders"
	shoulders.position = Vector3(0.0, 1.44, 0.0)
	body_pivot.add_child(shoulders)

	# Helm / Head
	var head := _make_mesh_box(Vector3(0.40, 0.42, 0.40), steel if not is_boss else Color(0.84, 0.80, 0.72), 0.35, 0.42)
	head.name = "Head"
	head.position = Vector3(0.0, 1.76, 0.0)
	body_pivot.add_child(head)

	# Visor / Eye glow facing +Z
	var visor := _make_mesh_box(Vector3(0.28, 0.08, 0.08), Color(1.0, 0.45, 0.12) if is_boss else Color(0.25, 0.72, 1.0), 0.1, 0.2, true)
	visor.position = Vector3(0.0, 1.78, 0.19)
	body_pivot.add_child(visor)

	# Legs
	for side in [-1.0, 1.0]:
		var leg := _make_mesh_box(Vector3(0.22, 0.62, 0.24), primary.darkened(0.2), 0.3, 0.6)
		leg.position = Vector3(side * 0.19, 0.31, 0.0)
		body_pivot.add_child(leg)

	# Weapon pivot on right hand (facing +Z)
	var weapon_pivot := Node3D.new()
	weapon_pivot.name = "WeaponPivot"
	weapon_pivot.position = Vector3(-0.46, 1.24, 0.16)
	body_pivot.add_child(weapon_pivot)

	var weapon_node := Node3D.new()
	weapon_node.name = "Sword"
	weapon_pivot.add_child(weapon_node)

	var blade_len := 1.85 if is_boss else 1.15
	var blade_w := 0.16 if is_boss else 0.10
	var hilt := _make_mesh_box(Vector3(0.34 if is_boss else 0.24, 0.08, 0.09), accent, 0.7, 0.3)
	hilt.position = Vector3(0.0, 0.20, 0.0)
	weapon_node.add_child(hilt)

	var blade := _make_mesh_box(Vector3(blade_w, blade_len, 0.045), steel, 0.82, 0.25)
	blade.position = Vector3(0.0, 0.22 + blade_len * 0.5, 0.0)
	weapon_node.add_child(blade)

	# Optional round shield for knight
	var shield_node: Node3D = null
	if not is_boss:
		var shield_pivot := Node3D.new()
		shield_pivot.name = "ShieldPivot"
		shield_pivot.position = Vector3(0.46, 1.12, 0.22)
		body_pivot.add_child(shield_pivot)
		shield_node = Node3D.new()
		shield_node.name = "Shield"
		var sm := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.38
		cyl.bottom_radius = 0.38
		cyl.height = 0.08
		sm.mesh = cyl
		sm.rotation_degrees.x = 90.0
		var mat := StandardMaterial3D.new()
		mat.albedo_color = accent
		mat.metallic = 0.5
		mat.roughness = 0.42
		sm.material_override = mat
		shield_node.add_child(sm)
		shield_pivot.add_child(shield_node)

	return {
		"model": root,
		"weapon": weapon_node,
		"shield": shield_node,
	}


static func _make_mesh_box(size: Vector3, col: Color, metallic: float, roughness: float, emissive: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = metallic
	mat.roughness = roughness
	if emissive:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 2.4
	mi.material_override = mat
	return mi


static func _get_fallback_library() -> AnimationLibrary:
	if _cached_fallback_lib != null:
		return _cached_fallback_lib
	var lib := AnimationLibrary.new()
	# Idle & locomotion
	lib.add_animation("Idle_A", _make_pose_anim(1.0, true, Vector3(0, 0, 0), Vector3(24, 0, -14), Vector3(0, 0.03, 0), Vector3(28, 0, -10)))
	lib.add_animation("Melee_2H_Idle", _make_pose_anim(1.0, true, Vector3(0, 0, 0), Vector3(32, -10, -18), Vector3(0, 0.04, 0), Vector3(36, -6, -14)))
	lib.add_animation("Walking_A", _make_pose_anim(0.7, true, Vector3(0, 0.0, 0), Vector3(36, -6, -12), Vector3(0, 0.07, 0), Vector3(26, 6, -18)))
	lib.add_animation("Walking_Backwards", _make_pose_anim(0.7, true, Vector3(0, 0.0, 0), Vector3(28, 4, -14), Vector3(0, 0.05, 0), Vector3(34, -4, -10)))
	lib.add_animation("Running_A", _make_pose_anim(0.5, true, Vector3(0, 0.0, 0), Vector3(50, -10, -24), Vector3(0, 0.10, 0), Vector3(30, 8, -14)))
	lib.add_animation("Running_Strafe_Left", _make_pose_anim(0.6, true, Vector3(0, 0.0, 0), Vector3(32, 10, -18), Vector3(0, 0.06, 0), Vector3(32, -6, -10)))
	lib.add_animation("Running_Strafe_Right", _make_pose_anim(0.6, true, Vector3(0, 0.0, 0), Vector3(32, -10, -10), Vector3(0, 0.06, 0), Vector3(32, 6, -18)))
	lib.add_animation("Melee_Blocking", _make_pose_anim(0.6, true, Vector3(0, -0.05, 0), Vector3(12, 0, -28), Vector3(0, -0.03, 0), Vector3(12, 0, -28)))

	# Combat swings (wind-up -> forward arc through +Z during HITBOX -> follow-through)
	lib.add_animation("Melee_2H_Attack_Slice", _make_swing_anim(1.15, Vector3(-35, -75, -55), Vector3(95, 55, 40), Vector3(35, 30, -10)))
	lib.add_animation("Melee_2H_Attack_Chop", _make_swing_anim(1.40, Vector3(-115, 0, -10), Vector3(115, 0, 8), Vector3(45, 0, -12)))
	lib.add_animation("Melee_2H_Attack_Stab", _make_swing_anim(1.20, Vector3(-20, -20, -40), Vector3(92, 0, 0), Vector3(30, 0, -15)))
	lib.add_animation("Melee_2H_Attack_Spinning", _make_spin_anim(1.45))
	lib.add_animation("Melee_1H_Attack_Slice_Diagonal", _make_swing_anim(0.60, Vector3(-30, -60, -40), Vector3(95, 45, 25), Vector3(26, 0, -12)))
	lib.add_animation("Melee_1H_Attack_Chop", _make_swing_anim(0.95, Vector3(-105, 0, -8), Vector3(108, 0, 5), Vector3(32, 0, -12)))

	# Dodges, hits, roar, drink, death
	lib.add_animation("Dodge_Forward", _make_body_tilt_anim(0.55, Vector3(58, 0, 0), Vector3(0, -0.25, 0.25)))
	lib.add_animation("Dodge_Backward", _make_body_tilt_anim(0.55, Vector3(-28, 0, 0), Vector3(0, -0.10, -0.20)))
	lib.add_animation("Hit_A", _make_body_tilt_anim(0.55, Vector3(-26, 12, 0), Vector3(0, -0.06, -0.12)))
	lib.add_animation("Hit_B", _make_body_tilt_anim(0.80, Vector3(-42, -16, 0), Vector3(0, -0.18, -0.18)))
	lib.add_animation("Cheer", _make_swing_anim(1.25, Vector3(-135, 0, -12), Vector3(-145, 0, 12), Vector3(28, 0, -14)))
	lib.add_animation("Use_Item", _make_body_tilt_anim(0.95, Vector3(-16, 0, 0), Vector3(0, -0.05, 0)))
	lib.add_animation("Death_A", _make_death_anim(1.20))

	_cached_fallback_lib = lib
	return lib


static func _make_pose_anim(length: float, loop: bool, pos_a: Vector3, rot_a: Vector3, pos_b: Vector3, rot_b: Vector3) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var t_pos := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t_pos, NodePath("BodyPivot:position"))
	a.track_insert_key(t_pos, 0.0, pos_a)
	a.track_insert_key(t_pos, length * 0.5, pos_b)
	a.track_insert_key(t_pos, length, pos_a)
	var t_rot := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t_rot, NodePath("BodyPivot/WeaponPivot:rotation_degrees"))
	a.track_insert_key(t_rot, 0.0, rot_a)
	a.track_insert_key(t_rot, length * 0.5, rot_b)
	a.track_insert_key(t_rot, length, rot_a)
	return a


static func _make_swing_anim(length: float, windup_deg: Vector3, strike_deg: Vector3, recover_deg: Vector3) -> Animation:
	var a := Animation.new()
	a.length = length
	var t_rot := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t_rot, NodePath("BodyPivot/WeaponPivot:rotation_degrees"))
	a.track_insert_key(t_rot, 0.0, Vector3(28, 0, -14))
	a.track_insert_key(t_rot, length * 0.30, windup_deg)
	a.track_insert_key(t_rot, length * 0.58, strike_deg)
	a.track_insert_key(t_rot, length, recover_deg)
	var t_body := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t_body, NodePath("BodyPivot:rotation_degrees"))
	a.track_insert_key(t_body, 0.0, Vector3.ZERO)
	a.track_insert_key(t_body, length * 0.30, Vector3(-12, -16, 0))
	a.track_insert_key(t_body, length * 0.58, Vector3(16, 18, 0))
	a.track_insert_key(t_body, length, Vector3.ZERO)
	return a


static func _make_spin_anim(length: float) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_NONE
	var t_body := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t_body, NodePath("BodyPivot:rotation_degrees"))
	a.track_insert_key(t_body, 0.0, Vector3(0, 0, 0))
	a.track_insert_key(t_body, length * 0.25, Vector3(10, 180, 0))
	a.track_insert_key(t_body, length * 0.72, Vector3(10, 540, 0))
	a.track_insert_key(t_body, length, Vector3(0, 720, 0))
	var t_wep := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t_wep, NodePath("BodyPivot/WeaponPivot:rotation_degrees"))
	a.track_insert_key(t_wep, 0.0, Vector3(88, 0, -90))
	a.track_insert_key(t_wep, length * 0.80, Vector3(88, 0, -90))
	a.track_insert_key(t_wep, length, Vector3(32, 0, -14))
	return a


static func _make_body_tilt_anim(length: float, tilt_deg: Vector3, offset: Vector3) -> Animation:
	var a := Animation.new()
	a.length = length
	var t_r := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t_r, NodePath("BodyPivot:rotation_degrees"))
	a.track_insert_key(t_r, 0.0, Vector3.ZERO)
	a.track_insert_key(t_r, length * 0.35, tilt_deg)
	a.track_insert_key(t_r, length, Vector3.ZERO)
	var t_p := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t_p, NodePath("BodyPivot:position"))
	a.track_insert_key(t_p, 0.0, Vector3.ZERO)
	a.track_insert_key(t_p, length * 0.35, offset)
	a.track_insert_key(t_p, length, Vector3.ZERO)
	return a


static func _make_death_anim(length: float) -> Animation:
	var a := Animation.new()
	a.length = length
	var t_r := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t_r, NodePath("BodyPivot:rotation_degrees"))
	a.track_insert_key(t_r, 0.0, Vector3.ZERO)
	a.track_insert_key(t_r, length, Vector3(-88, 0, 0))
	var t_p := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t_p, NodePath("BodyPivot:position"))
	a.track_insert_key(t_p, 0.0, Vector3.ZERO)
	a.track_insert_key(t_p, length, Vector3(0, -0.55, -0.6))
	return a


static func find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var s := find_skeleton(c)
		if s != null:
			return s
	return null


static func attach_to_bone(model_root: Node3D, bone_name: String, asset_path: String, local_offset: Vector3 = Vector3.ZERO, local_rot_deg: Vector3 = Vector3.ZERO, scale_val: Vector3 = Vector3.ONE) -> Node3D:
	var skel := find_skeleton(model_root)
	if skel == null:
		return null
	var attach := BoneAttachment3D.new()
	attach.name = "Attach_" + bone_name.replace(".", "_")
	attach.bone_name = bone_name
	skel.add_child(attach)

	if not ResourceLoader.exists(asset_path):
		return attach
	var ps: PackedScene = load(asset_path)
	if ps == null:
		return attach
	var item := ps.instantiate() as Node3D
	item.position = local_offset
	item.rotation_degrees = local_rot_deg
	item.scale = scale_val
	attach.add_child(item)
	return item


static func add_blade_trace_points(weapon_node: Node3D, start_y: float, end_y: float, count: int = 4) -> Array[Node3D]:
	var pts: Array[Node3D] = []
	if weapon_node == null:
		return pts
	for i in count:
		var m := Marker3D.new()
		m.name = "BladePt_%d" % i
		var t := float(i) / float(maxi(1, count - 1))
		m.position = Vector3(0.0, lerpf(start_y, end_y, t), 0.0)
		weapon_node.add_child(m)
		pts.append(m)
	return pts


static func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var ap := _find_anim_player(c)
		if ap != null:
			return ap
	return null
