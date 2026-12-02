class_name BossMoveLibrary
extends RefCounted
## Builds and saves data-driven BossConfig, BossMove, and ActionData .tres assets
## so the owner can inspect and tune every move directly in the Godot Inspector.


static func build_all() -> Dictionary:
	# --- Boss Actions ---
	var act_slash := _make_action("Boss_Slash", "Melee_2H_Attack_Slice", 1.15, 0.95, 22.0, 32.0, 0.09, false, false, 1.3, 0.25, 0.35, [
		ActionWindow.make(ActionWindow.WindowType.ROTATION, 0.0, 0.34),
		ActionWindow.make(ActionWindow.WindowType.HITBOX, 0.40, 0.66),
		ActionWindow.make(ActionWindow.WindowType.SUPER_ARMOR, 0.32, 0.72),
	])
	var act_slash_end := _make_action("Boss_Slash_End", "Melee_2H_Attack_Slice", 1.40, 0.85, 22.0, 32.0, 0.09, false, false, 1.2, 0.25, 0.35, [
		ActionWindow.make(ActionWindow.WindowType.ROTATION, 0.0, 0.36),
		ActionWindow.make(ActionWindow.WindowType.HITBOX, 0.44, 0.70),
		ActionWindow.make(ActionWindow.WindowType.SUPER_ARMOR, 0.34, 0.75),
	])
	# Readable ending holds follow-through so player sees it's their turn
	act_slash_end.hold_at = 0.88
	act_slash_end.hold_for = 0.24
	act_slash_end.hold_rate = 0.25

	var act_combo := _make_action("Boss_ComboSpin", "Melee_2H_Attack_Spin", 1.45, 1.45, 26.0, 42.0, 0.11, false, false, 1.6, 0.20, 0.45, [
		ActionWindow.make(ActionWindow.WindowType.ROTATION, 0.0, 0.30),
		ActionWindow.make(ActionWindow.WindowType.HITBOX, 0.42, 0.82),
		ActionWindow.make(ActionWindow.WindowType.SUPER_ARMOR, 0.30, 0.90),
	])

	var act_smash := _make_action("Boss_GuardSmash", "Melee_2H_Attack_Chop", 1.55, 1.0, 34.0, 55.0, 0.13, true, false, 1.4, 0.35, 0.38, [
		ActionWindow.make(ActionWindow.WindowType.ROTATION, 0.0, 0.56),
		ActionWindow.make(ActionWindow.WindowType.HITBOX, 0.66, 0.96),
		ActionWindow.make(ActionWindow.WindowType.SUPER_ARMOR, 0.38, 1.02),
	])
	act_smash.hold_at = 0.36
	act_smash.hold_for = 0.18
	act_smash.hold_rate = 0.18

	var act_lunge := _make_action("Boss_LungeCharge", "Melee_2H_Attack_Stab", 1.35, 1.15, 28.0, 45.0, 0.10, false, false, 0.0, 0.0, 0.0, [
		ActionWindow.make(ActionWindow.WindowType.ROTATION, 0.0, 0.36),
		ActionWindow.make(ActionWindow.WindowType.HITBOX, 0.42, 0.82),
		ActionWindow.make(ActionWindow.WindowType.SUPER_ARMOR, 0.28, 0.88),
	])

	var act_whirl := _make_action("Boss_FlameSpin", "Melee_2H_Attack_Spin", 1.60, 1.35, 32.0, 50.0, 0.12, false, false, 1.8, 0.25, 0.55, [
		ActionWindow.make(ActionWindow.WindowType.ROTATION, 0.0, 0.35),
		ActionWindow.make(ActionWindow.WindowType.HITBOX, 0.48, 0.98),
		ActionWindow.make(ActionWindow.WindowType.SUPER_ARMOR, 0.25, 1.10),
	])

	var act_roar := _make_action("Boss_PhaseRoar", "Use_Item", 1.35, 1.1, 0.0, 0.0, 0.0, false, true, 0.0, 0.0, 0.0, [
		ActionWindow.make(ActionWindow.WindowType.SUPER_ARMOR, 0.0, 1.35),
		ActionWindow.make(ActionWindow.WindowType.INVINCIBLE, 0.0, 0.90),
	])

	var act_stagger := _make_action("Boss_Stagger", "Hit_B", 2.10, 0.55, 0.0, 0.0, 0.0, false, true, 0.0, 0.0, 0.0, [
		ActionWindow.make(ActionWindow.WindowType.RIPOSTE, 0.15, 1.95),
	])
	act_stagger.category = ActionData.ActionCategory.REACTION

	var act_death := _make_action("Boss_Death", "Death_B", 2.50, 1.0, 0.0, 0.0, 0.0, false, true, 0.0, 0.0, 0.0, [])
	act_death.category = ActionData.ActionCategory.DEATH

	# --- Boss Moves ---
	var mv_combo := _make_move("ComboSpin", act_combo, null, 0.0, 4.2, 110.0, 0, -1, 4.0, 0.8, 0.35, false, false, 0.55)
	var mv_slash := _make_move("Slash", act_slash, act_slash_end, 0.0, 3.8, 80.0, 0, -1, 2.0, 1.35, 0.35, false, false, 0.45)
	mv_slash.follow_up_move = mv_combo
	mv_slash.follow_up_chance = 0.65

	var mv_smash := _make_move("OverheadSmash", act_smash, null, 0.0, 4.2, 80.0, 0, -1, 3.2, 1.0, 0.35, false, true, 0.55)
	mv_smash.shockwave_at = 0.72
	mv_smash.shockwave_radius = 4.0

	var mv_lunge := _make_move("LungeCharge", act_lunge, null, 3.0, 9.5, 65.0, 0, -1, 3.8, 1.15, 0.35, true, false, 0.60)
	mv_lunge.rush_distance = 4.8
	mv_lunge.rush_start = 0.24
	mv_lunge.rush_speed = 11.5

	var mv_whirl := _make_move("FlameWhirl", act_whirl, null, 0.0, 4.8, 130.0, 1, -1, 4.5, 1.5, 0.35, false, false, 0.55)
	mv_whirl.shockwave_at = 0.55
	mv_whirl.shockwave_radius = 4.6

	var mv_roar := _make_move("PhaseRoar", act_roar, null, 0.0, 99.0, 180.0, 0, -1, 0.0, 0.0, 0.0, false, false, 0.35)
	mv_roar.shockwave_at = 0.50
	mv_roar.shockwave_radius = 6.2

	var cfg := BossConfig.new()
	var moves: Array[BossMove] = [mv_slash, mv_smash, mv_lunge, mv_whirl]

	# --- Player Actions ---
	var p_light := _make_action("Knight_Slash", "Melee_1H_Attack_Slice_Diagonal", 0.72, 1.35, 42.0, 28.0, 0.07, false, false, 0.9, 0.12, 0.25, [
		ActionWindow.make(ActionWindow.WindowType.ROTATION, 0.0, 0.22),
		ActionWindow.make(ActionWindow.WindowType.HITBOX, 0.22, 0.44),
		ActionWindow.make(ActionWindow.WindowType.CANCEL_ATTACK, 0.46, 0.72),
		ActionWindow.make(ActionWindow.WindowType.CANCEL_DODGE, 0.42, 0.72),
		ActionWindow.make(ActionWindow.WindowType.CANCEL_MOVE, 0.56, 0.72),
	])
	p_light.stamina_cost = 18.0

	var p_heavy := _make_action("Knight_HeavyChop", "Melee_1H_Attack_Jump_Chop", 0.95, 1.35, 78.0, 52.0, 0.10, false, false, 1.4, 0.18, 0.35, [
		ActionWindow.make(ActionWindow.WindowType.ROTATION, 0.0, 0.30),
		ActionWindow.make(ActionWindow.WindowType.HITBOX, 0.34, 0.62),
		ActionWindow.make(ActionWindow.WindowType.CANCEL_DODGE, 0.64, 0.95),
	])
	p_heavy.stamina_cost = 28.0

	var p_dodge := _make_action("Knight_Roll", "Dodge_Forward", 0.52, 1.0, 0.0, 0.0, 0.0, false, true, 3.6, 0.02, 0.38, [
		ActionWindow.make(ActionWindow.WindowType.INVINCIBLE, 0.04, 0.36),
		ActionWindow.make(ActionWindow.WindowType.CANCEL_ATTACK, 0.38, 0.52),
		ActionWindow.make(ActionWindow.WindowType.CANCEL_MOVE, 0.40, 0.52),
	])
	p_dodge.category = ActionData.ActionCategory.DODGE
	p_dodge.stamina_cost = 22.0

	var p_parry := _make_action("Knight_Parry", "Melee_Block_Attack", 0.62, 1.45, 0.0, 0.0, 0.0, false, true, 0.4, 0.05, 0.20, [
		ActionWindow.make(ActionWindow.WindowType.PARRY, 0.06, 0.34),
		ActionWindow.make(ActionWindow.WindowType.CANCEL_ATTACK, 0.36, 0.62),
	])
	p_parry.stamina_cost = 15.0

	var p_riposte := _make_action("Knight_Riposte", "Melee_1H_Attack_Stab", 1.15, 1.3, 120.0, 0.0, 0.15, true, true, 1.2, 0.18, 0.32, [
		ActionWindow.make(ActionWindow.WindowType.INVINCIBLE, 0.0, 1.05),
		ActionWindow.make(ActionWindow.WindowType.HITBOX, 0.32, 0.65),
	])

	var p_drink := _make_action("Knight_Flask", "Use_Item", 1.35, 1.15, 0.0, 0.0, 0.0, false, true, 0.0, 0.0, 0.0, [
		ActionWindow.make(ActionWindow.WindowType.HEAL, 0.55, 0.72),
		ActionWindow.make(ActionWindow.WindowType.CANCEL_DODGE, 1.05, 1.35),
	])
	p_drink.category = ActionData.ActionCategory.REACTION

	var p_guard_break := _make_action("Knight_GuardBreak", "Hit_B", 0.95, 1.0, 0.0, 0.0, 0.0, false, true, -1.0, 0.0, 0.25, [])
	p_guard_break.category = ActionData.ActionCategory.REACTION

	var p_hit := _make_action("Knight_Hit", "Hit_A", 0.55, 1.1, 0.0, 0.0, 0.0, false, true, -0.7, 0.0, 0.20, [])
	p_hit.category = ActionData.ActionCategory.REACTION

	var p_guard_hit := _make_action("Knight_GuardHit", "Melee_Block_Hit", 0.42, 1.4, 0.0, 0.0, 0.0, false, true, -0.4, 0.0, 0.16, [])
	p_guard_hit.category = ActionData.ActionCategory.REACTION

	return {
		"boss_config": cfg,
		"boss_moves": moves,
		"boss_roar": mv_roar,
		"boss_stagger": act_stagger,
		"boss_death": act_death,
		"boss_actions": [act_slash, act_slash_end, act_combo, act_smash, act_lunge, act_whirl, act_roar, act_stagger, act_death],
		"player_actions": {
			"light": p_light,
			"heavy": p_heavy,
			"dodge": p_dodge,
			"parry": p_parry,
			"riposte": p_riposte,
			"drink": p_drink,
			"guard_break": p_guard_break,
			"hit": p_hit,
			"guard_hit": p_guard_hit,
		},
	}


static func save_tres_assets() -> void:
	var data := build_all()
	ResourceSaver.save(data.boss_config, "res://resources/boss_config.tres")
	for a in data.boss_actions:
		var act := a as ActionData
		ResourceSaver.save(act, "res://resources/actions/%s.tres" % act.action_name.to_lower())
	for m in data.boss_moves:
		var mv := m as BossMove
		ResourceSaver.save(mv, "res://resources/moves/move_%s.tres" % mv.move_name.to_lower())
	ResourceSaver.save(data.boss_roar, "res://resources/moves/move_phaseroar.tres")


static func _make_action(
	aname: String, anim: String, dur: float, speed: float,
	dmg: float, poise_dmg: float, hit_stop: float,
	breaks_guard: bool, unparryable: bool,
	step_fwd: float, step_start: float, step_time: float,
	wins: Array
) -> ActionData:
	var a := ActionData.new()
	a.action_name = aname
	a.anim_name = anim
	a.duration = dur
	a.playback_speed = speed
	a.damage = dmg
	a.poise_damage = poise_dmg
	a.hit_stop = hit_stop
	a.breaks_guard = breaks_guard
	a.unparryable = unparryable
	a.step_forward = step_fwd
	a.step_start = step_start
	a.step_time = step_time
	var typed_wins: Array[ActionWindow] = []
	for w in wins:
		typed_wins.append(w as ActionWindow)
	a.windows = typed_wins
	return a


static func _make_move(
	mname: String, act: ActionData, ending: ActionData,
	min_r: float, max_r: float, max_ang: float,
	from_p: int, until_p: int, cd: float,
	weight: float, rep_pen: float, punisher: bool, anti_guard: bool, rec: float
) -> BossMove:
	var m := BossMove.new()
	m.move_name = mname
	m.action = act
	m.ending_action = ending
	m.min_range = min_r
	m.max_range = max_r
	m.max_angle = max_ang
	m.from_phase = from_p
	m.until_phase = until_p
	m.cooldown = cd
	m.weight = weight
	m.repeat_penalty = rep_pen
	m.punisher = punisher
	m.anti_guard = anti_guard
	m.recover_time = rec
	return m
