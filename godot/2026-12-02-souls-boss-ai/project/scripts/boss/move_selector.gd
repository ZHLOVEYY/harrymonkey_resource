class_name MoveSelector
extends RefCounted
## Utility scorer + top-K weighted random move picker.
## Keeps score AND rejection reason for every move so the live debug overlay can explain each decision.


class Situation extends RefCounted:
	var distance: float = 0.0
	var angle: float = 0.0
	var phase: int = 0
	var player_vulnerable: bool = false
	var player_guarding: bool = false
	var last_move: BossMove = null


class Rules extends RefCounted:
	var shortlist: int = 3
	var punish_bonus: float = 3.0
	var range_falloff: float = 0.5
	var guard_bonus: float = 4.0


class ScoredMove extends RefCounted:
	var move: BossMove
	var score: float = 0.0
	var reason: String = ""
	var tags: Array[String] = []


static func score_move(move: BossMove, sit: Situation, cooldown_left: float, rules: Rules) -> ScoredMove:
	var res := ScoredMove.new()
	res.move = move
	if move == null or move.action == null:
		res.reason = "no action"
		return res
	if not move.used_in_phase(sit.phase):
		res.reason = "phase %d+" % (move.from_phase + 1)
		return res
	if cooldown_left > 0.0:
		res.reason = "cd %.1fs" % cooldown_left
		return res
	if sit.distance < move.min_range:
		res.reason = "too close"
		return res
	if sit.distance > move.max_range:
		res.reason = "too far"
		return res
	if sit.angle > move.max_angle:
		res.reason = "off angle"
		return res

	var s := maxf(0.0, move.weight)
	var half := (move.max_range - move.min_range) * 0.5
	if half > 0.0:
		var mid := move.min_range + half
		var off_centre := absf(sit.distance - mid) / half
		s *= (1.0 - rules.range_falloff * off_centre)

	if sit.player_vulnerable and move.punisher:
		s *= rules.punish_bonus
		res.tags.append("PUNISH x%.0f" % rules.punish_bonus)
	if sit.player_guarding and move.anti_guard:
		s *= rules.guard_bonus
		res.tags.append("GUARD-BRK x%.0f" % rules.guard_bonus)
	if move == sit.last_move:
		s *= move.repeat_penalty
		res.tags.append("REPEAT x%.2f" % move.repeat_penalty)

	res.score = s
	if s <= 0.0:
		res.reason = "no weight"
	return res


static func pick(
	moves: Array[BossMove],
	sit: Situation,
	cooldown_fn: Callable,
	rules: Rules,
	roll: float,
	out_scores: Array[ScoredMove] = []
) -> BossMove:
	out_scores.clear()
	var candidates: Array[ScoredMove] = []
	for move in moves:
		var cd := float(cooldown_fn.call(move)) if move != null else 0.0
		var scored := score_move(move, sit, cd, rules)
		out_scores.append(scored)
		if scored.score > 0.0:
			candidates.append(scored)

	if candidates.is_empty():
		return null

	candidates.sort_custom(func(a: ScoredMove, b: ScoredMove) -> bool: return a.score > b.score)
	var count := mini(maxi(1, rules.shortlist), candidates.size())

	var total := 0.0
	for i in count:
		total += candidates[i].score

	var target := clampf(roll, 0.0, 0.999999) * total
	for i in count:
		target -= candidates[i].score
		if target < 0.0:
			return candidates[i].move
	return candidates[count - 1].move


static func pick_follow_up(finished: BossMove, sit: Situation, roll: float) -> BossMove:
	if finished == null or finished.follow_up_move == null or finished.follow_up_move.action == null:
		return null
	if not finished.follow_up_move.used_in_phase(sit.phase):
		return null
	if roll < finished.follow_up_chance:
		return finished.follow_up_move
	return null
