class_name DemoDirector
extends Node
## Deterministic 4-Act test-player driver for the 28-second Godot showcase video.
## Drives ONLY the Knight; the Boss runs 100% real Behavior Tree + Utility MoveSelector +
## Clock-Driven ActionPlayback + Swept WeaponTrace!

signal act_changed(act_idx: int, title: String, subtitle: String)

var boss: BossController = null
var player: PlayerController = null

var elapsed: float = 0.0
var current_act: int = 0

var _act1_dodged: bool = false
var _act1_countered: bool = false
var _act2_drank: bool = false
var _act3_pushed_phase2: bool = false
var _act3_armed_delay: bool = false
var _act3_baited_roll: bool = false
var _act4_parried: bool = false
var _act4_riposted: bool = false
var _atk_cd: float = 0.0


func setup(p_boss: BossController, p_player: PlayerController) -> void:
	boss = p_boss
	player = p_player
	_enter_act(1, "ACT 1 · BEHAVIOR TREE + CLOCK WINDOWS", "Boss scores moves live · Knight dodges via i-frame clock window")


func _physics_process(delta: float) -> void:
	if boss == null or player == null or not player.auto_demo:
		return
	elapsed += delta
	_atk_cd = maxf(0.0, _atk_cd - delta)

	# Act transitions on clean timeline beats (28s total showcase)
	if elapsed >= 22.0 and current_act < 4:
		_enter_act(4, "ACT 4 · PARRY INTERRUPT -> ZERO HITBOX LEAK", "Parry stops Action Clock mid-swing · Hitbox snaps OFF -> Riposte")
	elif elapsed >= 15.0 and current_act < 3:
		_enter_act(3, "ACT 3 · PHASE 2 EMBER BLADE + DELAYED SWING", "HP < 55% ignites blade · 0.08x slow wind-up tracks & baits early roll")
	elif elapsed >= 6.4 and current_act < 2:
		_enter_act(2, "ACT 2 · READING PLAYER: GUARD-BREAK x4 & PUNISH x3", "Hold shield > 0.8s triggers 4x Smash · Flask drink triggers 3x Lunge")

	match current_act:
		1: _tick_act1()
		2: _tick_act2()
		3: _tick_act3()
		4: _tick_act4()


func _enter_act(idx: int, title: String, sub: String) -> void:
	current_act = idx
	act_changed.emit(idx, title, sub)


func _dir_to_boss() -> Vector3:
	var v := boss.global_position - player.global_position
	v.y = 0.0
	return v.normalized() if v.length_squared() > 0.0001 else Vector3.FORWARD


func _dist() -> float:
	var v := boss.global_position - player.global_position
	v.y = 0.0
	return v.length()


func _boss_hitbox_soon(lead: float = 0.14) -> bool:
	if not boss.playback.is_playing() or boss.is_delay_holding:
		return false
	var hb_start := ActionWindow.first_start(boss.playback.action.windows, ActionWindow.WindowType.HITBOX)
	if hb_start < 0.0:
		return false
	return boss.playback.elapsed >= hb_start - lead and boss.playback.elapsed <= hb_start + 0.14


func _tick_act1() -> void:
	player.desired_guard = false
	var d := _dist()
	var to_b := _dir_to_boss()
	var right := Vector3(-to_b.z, 0.0, to_b.x)

	# Dodge cleanly through Boss's opening combo using i-frames
	if _boss_hitbox_soon(0.14) and not player.playback.is_playing():
		player.desired_move_world = (right + to_b * 0.3).normalized()
		player.queue_intent(InputBuffer.Intent.DODGE)
		_act1_dodged = true
		return

	if d > 2.7:
		player.desired_move_world = to_b
	else:
		player.desired_move_world = right * 0.45
		# Counter-strike during Boss recovery
		if _act1_dodged and not boss.playback.is_playing() and not player.playback.is_playing() and _atk_cd <= 0.0:
			player.queue_intent(InputBuffer.Intent.LIGHT_ATTACK)
			_atk_cd = 0.78
			_act1_countered = true


func _tick_act2() -> void:
	var d := _dist()
	var to_b := _dir_to_boss()

	# Sub-beat 2A (6.4s - 11.4s): Turtle behind shield at close range (>0.8s) until AntiGuard x4 shatters shield!
	if elapsed < 11.4:
		player.desired_guard = true
		if d > 2.85:
			player.desired_move_world = to_b
		elif d < 2.1:
			player.desired_move_world = -to_b * 0.4
		else:
			player.desired_move_world = Vector3.ZERO
		return

	# Sub-beat 2B (11.4s - 15.0s): Back off to ~5.2m and drink flask to trigger Punish x3 LungeCharge!
	player.desired_guard = false
	if not _act2_drank:
		if d < 5.0 and elapsed < 12.6:
			player.desired_move_world = -to_b
		else:
			player.desired_move_world = Vector3.ZERO
			if not player.playback.is_playing():
				player.queue_intent(InputBuffer.Intent.DRINK)
				_act2_drank = true
	else:
		player.desired_move_world = Vector3.ZERO
		if _boss_hitbox_soon(0.12) and not player.playback.is_playing():
			var right := Vector3(-to_b.z, 0.0, to_b.x)
			player.desired_move_world = right
			player.queue_intent(InputBuffer.Intent.DODGE)


func _tick_act3() -> void:
	player.desired_guard = false
	var d := _dist()
	var to_b := _dir_to_boss()
	var right := Vector3(-to_b.z, 0.0, to_b.x)

	# Sub-beat 3A: Push Boss below 55% HP to trigger real Phase 2 Roar + Fire Blade!
	if boss.phase < 1:
		if d > 2.55:
			player.desired_move_world = to_b
		else:
			player.desired_move_world = Vector3.ZERO
			if not player.playback.is_playing() and _atk_cd <= 0.0:
				player.queue_intent(InputBuffer.Intent.HEAVY_ATTACK)
				_atk_cd = 0.88
				_act3_pushed_phase2 = true
		return

	# Sub-beat 3B: Arm guaranteed delayed swing on Boss's first post-roar attack!
	if not _act3_armed_delay and boss.current_move != boss.phase_roar_move:
		boss.force_next_delay = true
		_act3_armed_delay = true

	# If Boss enters Delayed Hold (0.08x creep), Knight panics & rolls EARLY to show why slow-blade works!
	if boss.is_delay_holding and not _act3_baited_roll and not player.playback.is_playing():
		player.desired_move_world = (right - to_b * 0.2).normalized()
		player.queue_intent(InputBuffer.Intent.DODGE)
		_act3_baited_roll = true
		return

	if d > 3.1:
		player.desired_move_world = to_b
	elif d < 2.2:
		player.desired_move_world = -to_b * 0.5
	else:
		player.desired_move_world = right * 0.5


func _tick_act4() -> void:
	player.desired_guard = false
	var d := _dist()
	var to_b := _dir_to_boss()

	# If Boss is staggered and open to riposte -> step in and execute Riposte finisher!
	if boss.open_to_riposte and not _act4_riposted:
		if d > 2.6:
			player.desired_move_world = to_b
		else:
			player.desired_move_world = Vector3.ZERO
			if not player.playback.is_playing():
				player.queue_intent(InputBuffer.Intent.LIGHT_ATTACK) # auto-upgrades to Riposte!
				_act4_riposted = true
		return

	# Otherwise stay at parry range (~2.6m) and time Parry right as Boss's hitbox arrives!
	if not _act4_parried:
		if d > 2.65:
			player.desired_move_world = to_b
		elif d < 2.0:
			player.desired_move_world = -to_b * 0.5
		else:
			player.desired_move_world = Vector3.ZERO
		if _boss_hitbox_soon(0.18) and not player.playback.is_playing():
			player.queue_intent(InputBuffer.Intent.PARRY)
			_act4_parried = true
			return

	player.desired_move_world = Vector3.ZERO
