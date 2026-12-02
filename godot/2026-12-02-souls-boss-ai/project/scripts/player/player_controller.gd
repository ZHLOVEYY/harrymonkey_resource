class_name PlayerController
extends CharacterBody3D
## Two-state Souls-like Player Controller (LocomotionState vs ActionState) + 0.35s InputBuffer.
## Works identically under DemoDirector (auto_demo = true) or direct keyboard/mouse control (Tab).

signal status_callout(text: String, color: Color)

@export var auto_demo: bool = true

var health: float = 160.0
var max_health: float = 160.0
var stamina: float = 100.0
var max_stamina: float = 100.0
var is_guarding: bool = false
var is_drinking: bool = false

var playback: ActionPlayback = ActionPlayback.new()
var input_buffer: InputBuffer = InputBuffer.new(0.35)
var boss: BossController = null
var actions: Dictionary = {}

## Auto-demo steering target set by DemoDirector
var desired_move_world: Vector3 = Vector3.ZERO
var desired_guard: bool = false

var _clock: float = 0.0
var _heal_applied: bool = false
var _hit_stop_left: float = 0.0
var _playing_loco: String = ""

var _model: Node3D = null
var _anim: AnimationPlayer = null
var _sword_node: Node3D = null
var _shield_node: Node3D = null
var _weapon_trace: WeaponTrace = null
var _camera_rig: Node = null


func setup(p_actions: Dictionary, p_boss: BossController, p_camera_rig: Node) -> void:
	actions = p_actions
	boss = p_boss
	_camera_rig = p_camera_rig
	_setup_visuals()


func _setup_visuals() -> void:
	if _model != null:
		return
	const KNIGHT_GLB := "res://assets/characters/Knight.glb"
	if KayKitRig.has_asset(KNIGHT_GLB):
		var ps: PackedScene = load(KNIGHT_GLB)
		_model = ps.instantiate() as Node3D
		_model.name = "KnightModel"
		_model.rotation_degrees.y = 180.0
		add_child(_model)

		_anim = KayKitRig.setup_animator(_model)
		_anim.play("Idle_A")

		_sword_node = KayKitRig.attach_to_bone(
			_model, "handslot.r",
			"res://assets/weapons/sword_1handed.gltf",
			Vector3.ZERO, Vector3.ZERO, Vector3(1.15, 1.15, 1.15)
		)
		_shield_node = KayKitRig.attach_to_bone(
			_model, "handslot.l",
			"res://assets/weapons/shield_round.gltf",
			Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), Vector3(1.1, 1.1, 1.1)
		)
	else:
		var rig := KayKitRig.build_fallback_character(false)
		_model = rig["model"] as Node3D
		_model.rotation_degrees.y = 180.0
		add_child(_model)
		_anim = KayKitRig.setup_animator(_model)
		_anim.play("Idle_A")
		_sword_node = rig["weapon"] as Node3D
		_shield_node = rig["shield"] as Node3D

	if _sword_node != null:
		var pts := KayKitRig.add_blade_trace_points(_sword_node, 0.25, 1.15, 3)
		_weapon_trace = WeaponTrace.new()
		_weapon_trace.name = "KnightWeaponTrace"
		_weapon_trace.radius = 0.26
		_weapon_trace.hit_mask = 4 # Layer 3 = boss_hurtbox
		add_child(_weapon_trace)
		_weapon_trace.set_points(pts)


func queue_intent(intent: InputBuffer.Intent) -> void:
	input_buffer.push(intent, _clock)


func state_name() -> String:
	if playback.is_playing():
		return "Action · " + playback.action.action_name
	return "Locomotion · Guard" if is_guarding else "Locomotion"


func is_recovering_or_drinking() -> bool:
	if is_drinking:
		return true
	if not playback.is_playing():
		return false
	var act := playback.action
	if act.category != ActionData.ActionCategory.ATTACK:
		return false
	var last_hb := ActionWindow.last_end(act.windows, ActionWindow.WindowType.HITBOX)
	return last_hb > 0.0 and playback.elapsed >= last_hb


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			auto_demo = not auto_demo
			status_callout.emit("MANUAL PLAY MODE" if not auto_demo else "AUTO DEMO MODE", Color(0.55, 0.88, 1.0))
			return
		if auto_demo:
			return
		match event.keycode:
			KEY_SPACE: queue_intent(InputBuffer.Intent.DODGE)
			KEY_F: queue_intent(InputBuffer.Intent.HEAVY_ATTACK)
			KEY_E: queue_intent(InputBuffer.Intent.PARRY)
			KEY_R: queue_intent(InputBuffer.Intent.DRINK)
	elif not auto_demo and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			queue_intent(InputBuffer.Intent.LIGHT_ATTACK)


func _physics_process(delta: float) -> void:
	if _hit_stop_left > 0.0:
		_hit_stop_left -= delta
		if _anim != null:
			_anim.speed_scale = 0.04
		return

	_clock += delta

	if not auto_demo:
		_read_manual_move()

	# Stamina regen when not acting
	if not playback.is_playing():
		var regen := 16.0 if is_guarding else 34.0
		stamina = minf(max_stamina, stamina + regen * delta)

	if playback.is_playing():
		_tick_action(delta)
	else:
		_tick_locomotion(delta)

	if not is_on_floor():
		velocity.y -= 24.0 * delta
	else:
		velocity.y = 0.0
	move_and_slide()

	var flat := Vector2(global_position.x, global_position.z)
	if flat.length() > 11.2:
		flat = flat.normalized() * 11.2
		global_position.x = flat.x
		global_position.z = flat.y


func _read_manual_move() -> void:
	var ix := float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
	var iz := float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
	desired_guard = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_key_pressed(KEY_SHIFT)
	if is_zero_approx(ix) and is_zero_approx(iz):
		desired_move_world = Vector3.ZERO
	else:
		var cam := get_viewport().get_camera_3d()
		var fwd := -cam.global_transform.basis.z if cam != null else Vector3.FORWARD
		var right := cam.global_transform.basis.x if cam != null else Vector3.RIGHT
		fwd.y = 0.0
		right.y = 0.0
		desired_move_world = (right.normalized() * ix - fwd.normalized() * iz).normalized()


func _tick_locomotion(delta: float) -> void:
	is_drinking = false
	is_guarding = desired_guard

	# Consume buffered input immediately in LocomotionState
	var pending := input_buffer.peek(_clock)
	if pending != InputBuffer.Intent.NONE:
		if _try_start_intent(pending):
			input_buffer.clear()
			return

	_face_boss(420.0, delta)
	var spd := 2.4 if is_guarding else 5.2
	velocity.x = move_toward(velocity.x, desired_move_world.x * spd, 22.0 * delta)
	velocity.z = move_toward(velocity.z, desired_move_world.z * spd, 22.0 * delta)

	if is_guarding:
		_play_loco("Melee_Blocking")
	elif Vector2(velocity.x, velocity.z).length() > 0.6:
		_play_loco("Running_A")
	else:
		_play_loco("Idle_A")


func _tick_action(delta: float) -> void:
	is_guarding = false
	playback.advance(delta, _weapon_trace, self)
	var act := playback.action
	if _anim != null and act != null:
		_anim.speed_scale = act.speed_at(playback.elapsed)

	# Flask heal window
	if is_drinking and not _heal_applied and playback.is_open(ActionWindow.WindowType.HEAL):
		_heal_applied = true
		health = minf(max_health, health + 55.0)
		VfxFactory.spawn_sparks(get_parent(), global_position + Vector3(0, 1.1, 0), Color(0.35, 1.0, 0.55), 18, 3.8)

	if playback.is_open(ActionWindow.WindowType.ROTATION):
		_face_boss(act.rotation_speed, delta)

	# Fire buffered input as soon as the matching cancel window opens
	var pending := input_buffer.peek(_clock)
	if pending != InputBuffer.Intent.NONE:
		var can_cancel := false
		if pending == InputBuffer.Intent.DODGE and playback.is_open(ActionWindow.WindowType.CANCEL_DODGE):
			can_cancel = true
		elif (pending == InputBuffer.Intent.LIGHT_ATTACK or pending == InputBuffer.Intent.HEAVY_ATTACK) and playback.is_open(ActionWindow.WindowType.CANCEL_ATTACK):
			can_cancel = true
		if can_cancel and _try_start_intent(pending):
			input_buffer.clear()
			return

	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	var step_v := playback.step_velocity(fwd.normalized())
	velocity.x = step_v.x
	velocity.z = step_v.z

	if playback.is_over():
		playback.end(_weapon_trace)
		is_drinking = false


func _try_start_intent(intent: InputBuffer.Intent) -> bool:
	var key := ""
	match intent:
		InputBuffer.Intent.LIGHT_ATTACK:
			if boss != null and boss.open_to_riposte and global_position.distance_to(boss.global_position) <= 3.6:
				key = "riposte"
			else:
				key = "light"
		InputBuffer.Intent.HEAVY_ATTACK: key = "heavy"
		InputBuffer.Intent.DODGE: key = "dodge"
		InputBuffer.Intent.PARRY: key = "parry"
		InputBuffer.Intent.DRINK: key = "drink"
	if key.is_empty() or not actions.has(key):
		return false
	var act: ActionData = actions[key]
	if stamina < act.stamina_cost and key != "riposte":
		return false
	stamina = maxf(0.0, stamina - act.stamina_cost)
	_start_action(act, key == "drink")
	if key == "dodge":
		# Roll sideways/forward around boss when in auto_demo or toward move dir
		var roll_dir := desired_move_world if desired_move_world.length_squared() > 0.05 else (-global_transform.basis.z)
		roll_dir.y = 0.0
		if roll_dir.length_squared() > 0.01:
			rotation.y = atan2(-roll_dir.x, -roll_dir.z)
	elif key == "riposte":
		status_callout.emit("RIPOSTE CRITICAL!", Color(1.0, 0.85, 0.30))
	elif key == "drink":
		status_callout.emit("DRINKING FLASK (VULNERABLE)", Color(0.45, 0.95, 0.55))
	return true


func _start_action(act: ActionData, drinking: bool = false) -> void:
	playback.begin(act, _weapon_trace)
	is_drinking = drinking
	_heal_applied = false
	_playing_loco = ""
	if _anim != null and _anim.has_animation(act.anim_name):
		_anim.play(act.anim_name, act.fade_in)
		_anim.speed_scale = act.playback_speed


func _play_loco(anim_name: String) -> void:
	if _anim == null or _playing_loco == anim_name:
		return
	if _anim.has_animation(anim_name):
		_anim.play(anim_name, 0.14)
		_anim.speed_scale = 1.0
		_playing_loco = anim_name


func _face_boss(deg_per_sec: float, dt: float) -> void:
	if boss == null:
		return
	var dir := boss.global_position - global_position
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return
	var target_yaw := atan2(-dir.x, -dir.z)
	var diff := wrapf(target_yaw - rotation.y, -PI, PI)
	rotation.y += clampf(diff, -deg_to_rad(deg_per_sec) * dt, deg_to_rad(deg_per_sec) * dt)


func take_hit(attacker: Node, act: ActionData, hit_pos: Vector3) -> int:
	# 1. Invincible dodge i-frames (clock window!)
	if playback.is_open(ActionWindow.WindowType.INVINCIBLE):
		VfxFactory.spawn_sparks(get_parent(), hit_pos, Color(0.35, 0.92, 1.0), 12, 4.5)
		status_callout.emit("DODGED! (I-FRAMES ACTIVE)", Color(0.35, 0.92, 1.0))
		return 0

	# 2. Parry window!
	if playback.is_open(ActionWindow.WindowType.PARRY) and not act.unparryable:
		if attacker != null and attacker.has_method("on_parried"):
			attacker.call("on_parried", hit_pos)
		return 2

	# 3. Shield Guard!
	if is_guarding:
		if act.breaks_guard:
			stamina = 0.0
			health = maxf(20.0, health - act.damage * 0.45)
			VfxFactory.spawn_sparks(get_parent(), hit_pos, Color(1.0, 0.42, 0.15), 32, 7.5)
			VfxFactory.spawn_shockwave(get_parent(), global_position, 2.8, Color(1.0, 0.35, 0.12, 0.95), 0.38)
			status_callout.emit("GUARD BROKEN BY ANTI-GUARD MOVE!", Color(1.0, 0.42, 0.18))
			_start_action(actions["guard_break"])
			return 1
		else:
			stamina = maxf(0.0, stamina - 18.0)
			VfxFactory.spawn_sparks(get_parent(), hit_pos, Color(0.95, 0.9, 0.55), 16, 5.0)
			status_callout.emit("BLOCKED", Color(0.95, 0.88, 0.45))
			_start_action(actions["guard_hit"])
			return 1

	# 4. Direct hit (floor at 25 HP during auto-demo so knight survives to show all 4 acts)
	var min_hp := 25.0 if auto_demo else 0.0
	health = maxf(min_hp, health - act.damage)
	_hit_stop_left = act.hit_stop
	VfxFactory.spawn_sparks(get_parent(), hit_pos, Color(1.0, 0.25, 0.22), 24, 6.0)
	_start_action(actions["hit"])
	return 1
