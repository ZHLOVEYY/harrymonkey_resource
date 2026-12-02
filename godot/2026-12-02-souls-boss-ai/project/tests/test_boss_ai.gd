extends SceneTree
## Headless unit tests mirroring BossAiTests.cs + ActionPlayback clock-window safety + InputBuffer.
## Run: godot --headless --path src/godot --script res://tests/test_boss_ai.gd

var _passed := 0
var _failed := 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", msg)


func _init() -> void:
	_test_behavior_tree()
	_test_move_selector()
	_test_phases()
	_test_clock_windows_and_interrupt()
	_test_input_buffer()
	print("BOSS AI TESTS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_behavior_tree() -> void:
	var log: Array[String] = []
	var make_leaf := func(s: BehaviorTree.Status, lbl: String) -> BehaviorTree.Action:
		return BehaviorTree.Action.new(lbl, func() -> BehaviorTree.Status:
			log.append(lbl)
			return s)

	var sel := BehaviorTree.Selector.new("sel", [
		make_leaf.call(BehaviorTree.Status.FAILURE, "a"),
		make_leaf.call(BehaviorTree.Status.SUCCESS, "b"),
		make_leaf.call(BehaviorTree.Status.SUCCESS, "c"),
	])
	_assert(sel.tick(0) == BehaviorTree.Status.SUCCESS, "Selector stops at first non-failure")
	_assert(log == ["a", "b"], "Selector visited only a, b")

	# Higher-priority branch preempts lower branch immediately
	var urgent := [false]
	var run_log: Array[String] = []
	var tree := BehaviorTree.new(BehaviorTree.Selector.new("root", [
		BehaviorTree.Sequence.new("urgent", [
			BehaviorTree.Condition.new("is urgent", func() -> bool: return urgent[0]),
			BehaviorTree.Action.new("handle", func() -> BehaviorTree.Status:
				run_log.append("handle")
				return BehaviorTree.Status.RUNNING),
		]),
		BehaviorTree.Action.new("wander", func() -> BehaviorTree.Status:
			run_log.append("wander")
			return BehaviorTree.Status.RUNNING),
	]))
	tree.tick()
	urgent[0] = true
	tree.tick()
	_assert(run_log == ["wander", "handle"], "Higher branch preempts immediately")

	# Cooldown decorator
	var clock := [0.0]
	var runs := [0]
	var cd := BehaviorTree.Cooldown.new("cd",
		func() -> float: return 5.0,
		func() -> float: return clock[0],
		BehaviorTree.Action.new("act", func() -> BehaviorTree.Status:
			runs[0] += 1
			return BehaviorTree.Status.SUCCESS))
	_assert(cd.tick(0) == BehaviorTree.Status.SUCCESS, "Cooldown fires initially")
	clock[0] = 4.9
	_assert(cd.tick(1) == BehaviorTree.Status.FAILURE, "Cooldown blocks while active")
	_assert(absf(cd.remaining() - 0.1) < 0.01, "Cooldown remaining ~0.1s")
	clock[0] = 5.0
	_assert(cd.tick(2) == BehaviorTree.Status.SUCCESS and runs[0] == 2, "Cooldown fires again at 5.0s")


func _make_move(mname: String, min_r: float = 0.0, max_r: float = 3.5, w: float = 1.0) -> BossMove:
	var act := ActionData.new()
	act.action_name = mname
	var m := BossMove.new()
	m.move_name = mname
	m.action = act
	m.min_range = min_r
	m.max_range = max_r
	m.weight = w
	return m


func _test_move_selector() -> void:
	var rules := MoveSelector.Rules.new()
	var sit := MoveSelector.Situation.new()
	sit.distance = 2.0
	sit.angle = 10.0
	sit.phase = 0

	var slash := _make_move("Slash", 1.0, 3.0, 1.0)
	_assert(MoveSelector.score_move(slash, sit, 0.0, rules).score == 1.0, "Mid-range scores full weight")

	sit.distance = 0.5
	var close_res := MoveSelector.score_move(slash, sit, 0.0, rules)
	_assert(close_res.score == 0.0 and close_res.reason == "too close", "Too close rejected with reason")

	sit.distance = 2.0
	var cd_res := MoveSelector.score_move(slash, sit, 1.5, rules)
	_assert(cd_res.score == 0.0 and cd_res.reason.begins_with("cd"), "Cooldown rejected")

	# Guard break 4x bonus
	var guard_brk := _make_move("Smash", 0.0, 4.0, 1.0)
	guard_brk.anti_guard = true
	sit.player_guarding = true
	var gb_score := MoveSelector.score_move(guard_brk, sit, 0.0, rules).score
	sit.player_guarding = false
	var normal_score := MoveSelector.score_move(guard_brk, sit, 0.0, rules).score
	_assert(absf(gb_score - normal_score * 4.0) < 0.001, "Anti-guard gets 4x multiplier")

	# Punisher 3x bonus
	var lunge := _make_move("Lunge", 0.0, 6.0, 1.0)
	lunge.punisher = true
	sit.player_vulnerable = true
	var pun_score := MoveSelector.score_move(lunge, sit, 0.0, rules).score
	sit.player_vulnerable = false
	var base_lunge := MoveSelector.score_move(lunge, sit, 0.0, rules).score
	_assert(absf(pun_score - base_lunge * 3.0) < 0.001, "Punisher gets 3x multiplier")

	# Repeat penalty
	sit.last_move = slash
	var rep_score := MoveSelector.score_move(slash, sit, 0.0, rules).score
	_assert(absf(rep_score - 0.35) < 0.001, "Repeat penalty multiplies by 0.35")

	# Weighted draw & shortlist reporting
	var scores: Array[MoveSelector.ScoredMove] = []
	var heavy := _make_move("Heavy", 0.0, 4.0, 3.0)
	var light := _make_move("Light", 0.0, 4.0, 1.0)
	sit.last_move = null
	var picked_low := MoveSelector.pick([heavy, light], sit, func(_m): return 0.0, rules, 0.2, scores)
	var picked_high := MoveSelector.pick([heavy, light], sit, func(_m): return 0.0, rules, 0.9, scores)
	_assert(picked_low == heavy and picked_high == light, "Weighted draw proportional to scores")
	_assert(scores.size() == 2, "Scores array records every move")


func _test_phases() -> void:
	var cfg := BossConfig.new()
	_assert(cfg.phase_for(1.0) == 0, "100% HP is Phase 0")
	_assert(cfg.phase_for(0.56) == 0, "56% HP is still Phase 0")
	_assert(cfg.phase_for(0.55) == 1, "55% HP triggers Phase 1 (Relentless)")
	_assert(cfg.phase_for(0.25) == 2, "25% HP triggers Phase 2 (Desperate)")
	_assert(absf(float(cfg.phase_data(0).delay_chance) - 0.20) < 0.001, "Phase 0 delay chance 20%")
	_assert(absf(float(cfg.phase_data(1).delay_chance) - 0.55) < 0.001, "Phase 1 delay chance 55%")
	_assert(absf(float(cfg.phase_data(2).delay_chance) - 0.60) < 0.001, "Phase 2 delay chance 60%")


func _test_clock_windows_and_interrupt() -> void:
	var act := ActionData.new()
	act.duration = 1.2
	act.windows = [
		ActionWindow.make(ActionWindow.WindowType.ROTATION, 0.0, 0.35),
		ActionWindow.make(ActionWindow.WindowType.HITBOX, 0.40, 0.65),
		ActionWindow.make(ActionWindow.WindowType.SUPER_ARMOR, 0.30, 0.70),
	]
	var pb := ActionPlayback.new()
	var trace := WeaponTrace.new()
	pb.begin(act, trace)
	pb.advance(0.20, trace, null)
	_assert(pb.is_open(ActionWindow.WindowType.ROTATION), "Rotation open at 0.20s")
	_assert(not pb.is_open(ActionWindow.WindowType.HITBOX) and not trace.active, "Hitbox closed at 0.20s")
	pb.advance(0.30, trace, null) # t = 0.50
	_assert(pb.is_open(ActionWindow.WindowType.HITBOX) and trace.active, "Hitbox opens at 0.50s")
	# Simulate mid-swing parry / stagger interrupt!
	pb.end(trace)
	_assert(not pb.is_playing() and not pb.is_open(ActionWindow.WindowType.HITBOX) and not trace.active,
		"Interrupt immediately closes hitbox and clears action (zero leaked hitbox)")
	trace.free()


func _test_input_buffer() -> void:
	var buf := InputBuffer.new(0.35)
	buf.push(InputBuffer.Intent.DODGE, 1.0)
	_assert(buf.peek(1.30) == InputBuffer.Intent.DODGE, "Buffer retains intent within 0.35s")
	_assert(buf.peek(1.40) == InputBuffer.Intent.NONE, "Buffer expires intent after 0.35s")
