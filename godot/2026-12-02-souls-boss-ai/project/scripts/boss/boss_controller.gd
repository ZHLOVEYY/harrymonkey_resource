class_name BossController
extends CharacterBody3D
## Souls-like Boss Controller ported to Godot 4.7 GDScript:
## - Two-layer AI: Behavior Tree (intent) + Utility MoveSelector (attack choice)
## - Clock-driven ActionPlayback windows (zero hitbox leak on stagger/parry interrupt)
## - Phase-scaled delayed slow-blade wind-up with tracking (20% -> 55% -> 60%)
## - Multi-point swept WeaponTrace hit detection + Poise / Stagger / Riposte

signal phase_changed(new_phase: int, phase_name: String)
signal event_banner(text: String, color: Color)

@export var config: BossConfig
@export var moves: Array[BossMove] = []
@export var phase_roar_move: BossMove
@export var stagger_action: ActionData
@export var death_action: ActionData

var player: PlayerController = null
var tree: BehaviorTree = null
var situation: MoveSelector.Situation = MoveSelector.Situation.new()
var selection_rules: MoveSelector.Rules = MoveSelector.Rules.new()
var scores: Array[MoveSelector.ScoredMove] = []
var last_picked_move: BossMove = null

var health: float = 400.0
var max_health: float = 400.0
var poise: float = 100.0
var max_poise: float = 100.0
var phase: int = 0
var awake: bool = false

var playback: ActionPlayback = ActionPlayback.new()
var current_move: BossMove = null
var last_move: BossMove = null
var follow_up: BossMove = null
var _planned_follow_up: BossMove = null

var is_delay_holding: bool = false
var last_interrupt_clock: float = -10.0
var last_interrupt_label: String = ""
var open_to_riposte: bool = false
var force_next_delay: bool = false

var _clock: float = 0.0
var _ready_at: Dictionary = {}
var _next_attack_at: float = 0.5
var _poise_recovers_at: float = 0.0
var _guarding_since: float = -1.0
var _vulnerable_since: float = -1.0
var _punish_rolled: bool = false
var _punish_wanted: bool = false
var _delay_armed: bool = false
var _delay_at: float = 0.0
var _delay_left: float = 0.0
var _shockwave_fired: bool = false
var _hit_stop_left: float = 0.0

var _running: bool = false
var _stalking: bool = false
var _backing_off: bool = false
var _sidestepping: bool = false
var _circle_side: float = 1.0
var _decide_again_at: float = 0.0
var _playing_loco: String = ""
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _model: Node3D = null
var _anim: AnimationPlayer = null
var _weapon_node: Node3D = null
var _blade_fire: Node3D = null
var _weapon_trace: WeaponTrace = null
var _trail_mesh: ImmediateMesh = null
var _trail_node: MeshInstance3D = null
var _camera_rig: Node = null


func setup(p_data: Dictionary, p_player: PlayerController, p_camera_rig: Node, rng_seed: int = 42) -> void:
	_rng.seed = rng_seed
	config = p_data.boss_config
	moves = p_data.boss_moves
	phase_roar_move = p_data.boss_roar
	stagger_action = p_data.boss_stagger
	death_action = p_data.boss_death
	player = p_player
	_camera_rig = p_camera_rig

	max_health = config.max_health
	health = max_health
	max_poise = config.poise
	poise = max_poise
	_next_attack_at = config.opening_pause

	_setup_visuals()
	tree = _build_tree()


func _setup_visuals() -> void:
	if _model != null:
		return
	const BOSS_GLB := "res://assets/characters/Skeleton_Warrior.glb"
	if KayKitRig.has_asset(BOSS_GLB):
		var ps: PackedScene = load(BOSS_GLB)
		_model = ps.instantiate() as Node3D
		_model.name = "BossModel"
		_model.scale = Vector3(1.48, 1.48, 1.48)
		# KayKit characters face +Z; rotate 180 deg around Y so visual forward aligns with Godot -Z forward
		_model.rotation_degrees.y = 180.0
		add_child(_model)

		_anim = KayKitRig.setup_animator(_model)
		_anim.play("Melee_2H_Idle")

		# Attach two-handed greatsword to right hand slot
		_weapon_node = KayKitRig.attach_to_bone(
			_model, "handslot.r",
			"res://assets/weapons/sword_2handed.gltf",
			Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), Vector3(1.38, 1.38, 1.38)
		)
	else:
		var rig := KayKitRig.build_fallback_character(true)
		_model = rig["model"] as Node3D
		_model.scale = Vector3(1.38, 1.38, 1.38)
		_model.rotation_degrees.y = 180.0
		add_child(_model)
		_anim = KayKitRig.setup_animator(_model)
		_anim.play("Melee_2H_Idle")
		_weapon_node = rig["weapon"] as Node3D

	if _weapon_node != null:
		_blade_fire = VfxFactory.attach_blade_fire(_weapon_node)
		var pts := KayKitRig.add_blade_trace_points(_weapon_node, 0.35, 1.85, 4)
		_weapon_trace = WeaponTrace.new()
		_weapon_trace.name = "BossWeaponTrace"
		_weapon_trace.radius = 0.34
		_weapon_trace.hit_mask = 2 # Layer 2 = player_hurtbox
		add_child(_weapon_trace)
		_weapon_trace.set_points(pts)
		_weapon_trace.hit_landed.connect(_on_weapon_hit_landed)

	# Blade swing ribbon (red-gold arc while HITBOX window is active)
	_trail_mesh = ImmediateMesh.new()
	_trail_node = MeshInstance3D.new()
	_trail_node.name = "SlashRibbon"
	_trail_node.mesh = _trail_mesh
	_trail_node.top_level = true
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tmat.albedo_color = Color(1.0, 0.28, 0.08, 0.72)
	tmat.emission_enabled = true
	tmat.emission = Color(1.0, 0.38, 0.08)
	tmat.emission_energy_multiplier = 3.0
	_trail_node.material_override = tmat
	add_child(_trail_node)


func _build_tree() -> BehaviorTree:
	return BehaviorTree.new(
		BehaviorTree.Selector.new("Boss", [
			BehaviorTree.Sequence.new("Dead", [
				BehaviorTree.Condition.new("health <= 0", func() -> bool: return health <= 0.0),
				BehaviorTree.Action.new("stay down", _bt_stay_down),
			]),
			BehaviorTree.Sequence.new("Dormant", [
				BehaviorTree.Condition.new("not awake", func() -> bool: return not awake),
				BehaviorTree.Action.new("wait for player", _bt_dormant),
			]),
			BehaviorTree.Sequence.new("Busy", [
				BehaviorTree.Condition.new("in action", func() -> bool: return playback.is_playing()),
				BehaviorTree.Action.new("tick action", _bt_tick_action),
			]),
			BehaviorTree.Sequence.new("New Phase", [
				BehaviorTree.Condition.new("hp crossed threshold", func() -> bool: return config.phase_for(health / max_health) > phase),
				BehaviorTree.Action.new("enter phase", _bt_enter_phase),
			]),
			BehaviorTree.Sequence.new("Combo", [
				BehaviorTree.Condition.new("has follow-up", func() -> bool: return follow_up != null),
				BehaviorTree.Action.new("chain combo", _bt_start_follow_up),
			]),
			BehaviorTree.Sequence.new("Punish", [
				BehaviorTree.Condition.new("player OPEN", func() -> bool: return situation.player_vulnerable),
				BehaviorTree.Cooldown.new("punish cd", func() -> float: return config.punish_cooldown, func() -> float: return _clock,
					BehaviorTree.Sequence.new("go punish", [
						BehaviorTree.Condition.new("rolls punish", _decides_to_punish),
						BehaviorTree.Action.new("pick punish move", _bt_start_chosen_move),
					])
				),
			]),
			BehaviorTree.Sequence.new("Attack", [
				BehaviorTree.Condition.new("pause ready", func() -> bool: return _clock >= _next_attack_at),
				BehaviorTree.Action.new("score & pick move", _bt_start_chosen_move),
			]),
			BehaviorTree.Selector.new("Between Attacks", [
				BehaviorTree.Sequence.new("Chase", [
					BehaviorTree.Condition.new("far (>%.1fm)" % config.run_beyond, func() -> bool:
						_running = _beyond(config.run_beyond, _running)
						return _running),
					BehaviorTree.Action.new("run at player", func() -> BehaviorTree.Status: return _advance(config.run_speed, "Running_A")),
				]),
				BehaviorTree.Sequence.new("Stalk", [
					BehaviorTree.Condition.new("out of reach (>%.1fm)" % config.walk_beyond, func() -> bool:
						_stalking = _beyond(config.walk_beyond, _stalking)
						return _stalking),
					BehaviorTree.Action.new("walk at player", func() -> BehaviorTree.Status: return _advance(config.walk_speed, "Walking_A")),
				]),
				BehaviorTree.Sequence.new("Make Room", [
					BehaviorTree.Condition.new("too close (<%.1fm)" % config.make_room_within, func() -> bool:
						_backing_off = _within(config.make_room_within, _backing_off)
						return _backing_off),
					BehaviorTree.Action.new("back away", _bt_back_away),
				]),
				BehaviorTree.Sequence.new("Sidestep", [
					BehaviorTree.Condition.new("circle chance", _wants_to_sidestep),
					BehaviorTree.Action.new("circle strafe", _bt_circle),
				]),
				BehaviorTree.Action.new("watch", _bt_watch),
			]),
		])
	)


func _physics_process(delta: float) -> void:
	if tree == null or config == null:
		return
	if _hit_stop_left > 0.0:
		_hit_stop_left -= delta
		if _anim != null:
			_anim.speed_scale = 0.04
		return

	_clock += delta
	_sense(delta)
	_dt_frame = delta
	tree.tick()
	_update_slash_ribbon()

	if not is_on_floor():
		velocity.y -= 24.0 * delta
	else:
		velocity.y = 0.0
	move_and_slide()
	# Keep inside stone arena radius
	var flat := Vector2(global_position.x, global_position.z)
	if flat.length() > 11.2:
		flat = flat.normalized() * 11.2
		global_position.x = flat.x
		global_position.z = flat.y


var _dt_frame: float = 0.016


func _sense(delta: float) -> void:
	if _clock >= _poise_recovers_at and not playback.is_playing():
		poise = move_toward(poise, max_poise, config.poise_recovery * delta)

	situation.phase = phase
	situation.last_move = last_move

	if player == null or player.health <= 0.0:
		situation.distance = 999.0
		situation.angle = 0.0
		situation.player_vulnerable = false
		situation.player_guarding = false
		return

	var to_p := _to_player()
	situation.distance = to_p.length()
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	situation.angle = rad_to_deg(fwd.normalized().angle_to(to_p.normalized())) if to_p.length_squared() > 0.0001 else 0.0

	if player.is_guarding:
		if _guarding_since < 0.0:
			_guarding_since = _clock
		situation.player_guarding = (_clock - _guarding_since) >= config.guard_notice_time
	else:
		_guarding_since = -1.0
		situation.player_guarding = false

	if player.is_recovering_or_drinking():
		if _vulnerable_since < 0.0:
			_vulnerable_since = _clock
			_punish_rolled = false
		situation.player_vulnerable = (_clock - _vulnerable_since) >= config.reaction_delay
	else:
		_vulnerable_since = -1.0
		situation.player_vulnerable = false


func _decides_to_punish() -> bool:
	if not _punish_rolled:
		_punish_rolled = true
		_punish_wanted = _rng.randf() < config.punish_chance
	return _punish_wanted


func _bt_stay_down() -> BehaviorTree.Status:
	velocity.x = 0.0
	velocity.z = 0.0
	if _weapon_trace != null:
		_weapon_trace.end_trace()
	return BehaviorTree.Status.RUNNING


func _bt_dormant() -> BehaviorTree.Status:
	if situation.distance <= config.wake_distance:
		awake = true
		_next_attack_at = _clock + config.opening_pause
		event_banner.emit("BOSS AWAKENED · UTILITY AI ONLINE", Color(1.0, 0.78, 0.35))
		return BehaviorTree.Status.SUCCESS
	velocity.x = 0.0
	velocity.z = 0.0
	_play_loco("Melee_2H_Idle")
	return BehaviorTree.Status.RUNNING


func _bt_enter_phase() -> BehaviorTree.Status:
	phase = config.phase_for(health / max_health)
	var pd := config.phase_data(phase)
	follow_up = null
	_planned_follow_up = null
	_next_attack_at = _clock + float(pd.pause_min)
	if bool(pd.empowered) and _blade_fire != null:
		_blade_fire.visible = true
	phase_changed.emit(phase, String(pd.name))
	event_banner.emit("PHASE %d · %s — BLADE IGNITED (DELAY %.0f%%)" % [phase + 1, String(pd.name).to_upper(), float(pd.delay_chance) * 100.0], Color(1.0, 0.42, 0.14))
	if phase == 1 and phase_roar_move != null:
		_begin_move(phase_roar_move)
	return BehaviorTree.Status.SUCCESS


func _bt_start_follow_up() -> BehaviorTree.Status:
	var mv := follow_up
	follow_up = null
	_planned_follow_up = null
	_begin_move(mv)
	return BehaviorTree.Status.SUCCESS


func _bt_start_chosen_move() -> BehaviorTree.Status:
	var picked := MoveSelector.pick(moves, situation, Callable(self, "cooldown_left"), selection_rules, _rng.randf(), scores)
	if picked == null:
		return BehaviorTree.Status.FAILURE
	last_picked_move = picked
	_punish_wanted = false
	_begin_move(picked)
	return BehaviorTree.Status.SUCCESS


func _begin_move(mv: BossMove) -> void:
	current_move = mv
	_shockwave_fired = false
	if mv.cooldown > 0.0:
		_ready_at[mv] = _clock + mv.cooldown

	_planned_follow_up = MoveSelector.pick_follow_up(mv, situation, _rng.randf())
	var act: ActionData = mv.ending_action if (_planned_follow_up == null and mv.ending_action != null) else mv.action
	_play_action(act)


func _play_action(act: ActionData) -> void:
	playback.begin(act, _weapon_trace)
	_playing_loco = ""
	open_to_riposte = act == stagger_action
	is_delay_holding = false
	_delay_left = 0.0
	_delay_armed = false

	if current_move != null and current_move != phase_roar_move:
		var delay_point := _compute_delay_point(act)
		var chance := float(config.phase_data(phase).delay_chance)
		if delay_point >= 0.0 and (force_next_delay or _rng.randf() < chance):
			force_next_delay = false
			_delay_armed = true
			_delay_at = delay_point

	if _anim != null and _anim.has_animation(act.anim_name):
		_anim.play(act.anim_name, act.fade_in)
		_anim.speed_scale = act.playback_speed


func _compute_delay_point(act: ActionData) -> float:
	var first_blow := ActionWindow.first_start(act.windows, ActionWindow.WindowType.HITBOX)
	if first_blow < 0.0:
		return -1.0
	if act.has_hold() and act.hold_at < first_blow:
		return act.hold_at + act.hold_for * 0.5
	var pt := first_blow - config.delay_lead
	return pt if pt >= config.delay_min_windup else -1.0


func _bt_tick_action() -> BehaviorTree.Status:
	# Handle Elden Ring-style delayed slow-blade wind-up
	if _holding_delayed_swing():
		velocity.x = 0.0
		velocity.z = 0.0
		return BehaviorTree.Status.RUNNING

	playback.advance(_dt_frame, _weapon_trace, self)
	var act := playback.action
	if _anim != null and act != null:
		_anim.speed_scale = act.speed_at(playback.elapsed)

	# Optional shockwave effect synced to action clock
	if current_move != null and current_move.shockwave_at >= 0.0 and not _shockwave_fired and playback.elapsed >= current_move.shockwave_at:
		_shockwave_fired = true
		var col := Color(1.0, 0.36, 0.10, 0.95) if phase >= 1 else Color(1.0, 0.68, 0.25, 0.9)
		VfxFactory.spawn_shockwave(get_parent(), global_position, current_move.shockwave_radius, col, 0.55)
		if _camera_rig != null and _camera_rig.has_method("shake"):
			_camera_rig.call("shake", 0.32)

	if playback.is_open(ActionWindow.WindowType.ROTATION):
		_rotate_towards(_to_player(), act.rotation_speed, _dt_frame)

	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var step_v := playback.step_velocity(fwd)
	var rush_v := _compute_rush_velocity(fwd)
	velocity.x = step_v.x + rush_v.x
	velocity.z = step_v.z + rush_v.z

	if not playback.is_over():
		return BehaviorTree.Status.RUNNING

	_finish_action()
	return BehaviorTree.Status.SUCCESS


func _holding_delayed_swing() -> bool:
	if _delay_armed and playback.elapsed >= _delay_at:
		_delay_armed = false
		_delay_left = _rng.randf_range(config.delay_extra_min, config.delay_extra_max)
		is_delay_holding = true
		VfxFactory.spawn_glint(get_parent(), _weapon_node if _weapon_node != null else self, Color(1.0, 0.85, 0.22), _delay_left)
		event_banner.emit("DELAYED WIND-UP (%.2fs @ 0.08x) · TRACKING PLAYER" % _delay_left, Color(1.0, 0.84, 0.25))
	if _delay_left <= 0.0:
		is_delay_holding = false
		return false
	_delay_left -= _dt_frame
	if _anim != null and playback.action != null:
		_anim.speed_scale = playback.action.playback_speed * config.delay_creep_rate
	_rotate_towards(_to_player(), config.delay_tracking_deg, _dt_frame)
	if _delay_left <= 0.0:
		is_delay_holding = false
		if _anim != null and playback.action != null:
			_anim.speed_scale = playback.action.speed_at(playback.elapsed)
	return true


func _compute_rush_velocity(fwd: Vector3) -> Vector3:
	if current_move == null or current_move.rush_distance <= 0.0:
		return Vector3.ZERO
	var dur := current_move.rush_distance / maxf(1.0, current_move.rush_speed)
	if playback.elapsed >= current_move.rush_start and playback.elapsed < current_move.rush_start + dur:
		return fwd * current_move.rush_speed
	return Vector3.ZERO


func _finish_action() -> void:
	playback.end(_weapon_trace)
	is_delay_holding = false
	open_to_riposte = false
	if current_move == null:
		return
	var finished_move := current_move
	last_move = finished_move
	current_move = null
	follow_up = _planned_follow_up
	_planned_follow_up = null
	if follow_up == null:
		var pd := config.phase_data(phase)
		_next_attack_at = _clock + _rng.randf_range(float(pd.pause_min), float(pd.pause_max)) + finished_move.recover_time


func _advance(spd: float, anim_name: String) -> BehaviorTree.Status:
	_rotate_towards(_to_player(), config.turn_speed, _dt_frame)
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	velocity.x = move_toward(velocity.x, fwd.x * spd, 16.0 * _dt_frame)
	velocity.z = move_toward(velocity.z, fwd.z * spd, 16.0 * _dt_frame)
	_play_loco(anim_name)
	return BehaviorTree.Status.RUNNING


func _bt_back_away() -> BehaviorTree.Status:
	_rotate_towards(_to_player(), config.turn_speed, _dt_frame)
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	velocity.x = move_toward(velocity.x, -fwd.x * config.strafe_speed, 14.0 * _dt_frame)
	velocity.z = move_toward(velocity.z, -fwd.z * config.strafe_speed, 14.0 * _dt_frame)
	_play_loco("Walking_Backwards")
	return BehaviorTree.Status.RUNNING


func _wants_to_sidestep() -> bool:
	if _clock >= _decide_again_at:
		_sidestepping = _rng.randf() < config.sidestep_chance
		_decide_again_at = _clock + _rng.randf_range(0.9, 1.8)
		if _sidestepping:
			_circle_side = -1.0 if _rng.randf() < 0.5 else 1.0
	return _sidestepping


func _bt_circle() -> BehaviorTree.Status:
	_rotate_towards(_to_player(), config.turn_speed, _dt_frame)
	var right := global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	velocity.x = move_toward(velocity.x, right.x * _circle_side * config.strafe_speed, 14.0 * _dt_frame)
	velocity.z = move_toward(velocity.z, right.z * _circle_side * config.strafe_speed, 14.0 * _dt_frame)
	_play_loco("Running_Strafe_Right" if _circle_side > 0.0 else "Running_Strafe_Left")
	return BehaviorTree.Status.RUNNING


func _bt_watch() -> BehaviorTree.Status:
	_rotate_towards(_to_player(), config.turn_speed, _dt_frame)
	velocity.x = move_toward(velocity.x, 0.0, 14.0 * _dt_frame)
	velocity.z = move_toward(velocity.z, 0.0, 14.0 * _dt_frame)
	_play_loco("Melee_2H_Idle")
	return BehaviorTree.Status.RUNNING


func _play_loco(anim_name: String) -> void:
	if _anim == null or _playing_loco == anim_name:
		return
	if _anim.has_animation(anim_name):
		_anim.play(anim_name, 0.18)
		_anim.speed_scale = 1.0
		_playing_loco = anim_name


func _beyond(dist: float, already: bool) -> bool:
	return situation.distance > (dist - config.move_hysteresis if already else dist)


func _within(dist: float, already: bool) -> bool:
	return situation.distance < (dist + config.move_hysteresis if already else dist)


func _to_player() -> Vector3:
	if player == null:
		return Vector3.ZERO
	var v := player.global_position - global_position
	v.y = 0.0
	return v


func _rotate_towards(dir: Vector3, deg_per_sec: float, dt: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var target_yaw := atan2(-dir.x, -dir.z)
	var diff := wrapf(target_yaw - rotation.y, -PI, PI)
	var max_step := deg_to_rad(deg_per_sec) * dt
	rotation.y += clampf(diff, -max_step, max_step)


func cooldown_left(mv: BossMove) -> float:
	if mv == null or not _ready_at.has(mv):
		return 0.0
	return maxf(0.0, float(_ready_at[mv]) - _clock)


func seconds_to_next_attack() -> float:
	return maxf(0.0, _next_attack_at - _clock)


func phase_name() -> String:
	return String(config.phase_data(phase).name)


func take_hit(_attacker: Node, act: ActionData, hit_pos: Vector3) -> int:
	if health <= 0.0:
		return 0
	if playback.is_open(ActionWindow.WindowType.INVINCIBLE):
		return 0

	awake = true
	health = maxf(0.0, health - act.damage)
	poise = maxf(0.0, poise - act.poise_damage)
	_poise_recovers_at = _clock + config.poise_recovery_delay
	_hit_stop_left = act.hit_stop
	VfxFactory.spawn_sparks(get_parent(), hit_pos, Color(1.0, 0.72, 0.25), 22, 6.2)
	if _camera_rig != null and _camera_rig.has_method("shake"):
		_camera_rig.call("shake", 0.22)

	if health <= 0.0:
		_interrupt_into(death_action, "DEFEATED")
		event_banner.emit("HEIR OF ASH FELLED", Color(1.0, 0.85, 0.35))
		return 2

	var armored := playback.is_open(ActionWindow.WindowType.SUPER_ARMOR)
	if poise <= 0.0 and not armored and stagger_action != null:
		poise = max_poise
		_interrupt_into(stagger_action, "POISE BROKEN -> HITBOX CLEARED")
		event_banner.emit("POISE BROKEN · OPEN TO RIPOSTE!", Color(0.45, 0.95, 0.55))
	return 1


func on_parried(hit_pos: Vector3) -> void:
	if health <= 0.0 or stagger_action == null:
		return
	VfxFactory.spawn_sparks(get_parent(), hit_pos, Color(0.45, 1.0, 0.75), 34, 8.0)
	VfxFactory.spawn_shockwave(get_parent(), hit_pos, 3.2, Color(0.4, 1.0, 0.75, 0.95), 0.38)
	_hit_stop_left = 0.14
	if _camera_rig != null and _camera_rig.has_method("shake"):
		_camera_rig.call("shake", 0.40)
	poise = max_poise
	_interrupt_into(stagger_action, "PARRY INTERRUPT -> HITBOX CLEARED")
	event_banner.emit("PARRIED! CLOCK STOPPED · HITBOX CLEARED INSTANTLY", Color(0.38, 1.0, 0.72))


func _interrupt_into(reaction: ActionData, reason_lbl: String) -> void:
	# Core architectural proof: ending ActionPlayback unconditionally kills WeaponTrace!
	playback.end(_weapon_trace)
	current_move = null
	follow_up = null
	_planned_follow_up = null
	is_delay_holding = false
	_delay_armed = false
	_delay_left = 0.0
	last_interrupt_clock = _clock
	last_interrupt_label = reason_lbl
	_next_attack_at = _clock + 1.2
	_play_action(reaction)


func _on_weapon_hit_landed(_victim: Node, act: ActionData, _hit_pos: Vector3) -> void:
	if act == null:
		return
	_hit_stop_left = act.hit_stop
	if _camera_rig != null and _camera_rig.has_method("shake"):
		_camera_rig.call("shake", 0.26)


func _update_slash_ribbon() -> void:
	if _trail_mesh == null or _weapon_trace == null:
		return
	_trail_mesh.clear_surfaces()
	var pts := _weapon_trace.tip_trail
	if pts.size() < 2 or _weapon_trace.trace_points.is_empty():
		return
	var base_pt := _weapon_trace.trace_points[0].global_position
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for p in pts:
		var inner := p.lerp(base_pt, 0.55)
		_trail_mesh.surface_add_vertex(p)
		_trail_mesh.surface_add_vertex(inner)
	_trail_mesh.surface_end()
