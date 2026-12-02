class_name ActionPlayback
extends RefCounted
## Clock-driven action timeline runner.
## Ending or interrupting an action unconditionally closes its weapon hitbox and all windows.

var action: ActionData = null
var elapsed: float = 0.0
var _prev_elapsed: float = 0.0


func is_playing() -> bool:
	return action != null


func is_over() -> bool:
	return action != null and elapsed >= action.duration


func is_open(wtype: ActionWindow.WindowType) -> bool:
	return action != null and action.is_open(wtype, elapsed)


func begin(new_action: ActionData, weapon_trace: WeaponTrace = null) -> void:
	if weapon_trace != null:
		weapon_trace.end_trace()
	action = new_action
	elapsed = 0.0
	_prev_elapsed = 0.0


func end(weapon_trace: WeaponTrace = null) -> void:
	if weapon_trace != null:
		weapon_trace.end_trace()
	action = null
	elapsed = 0.0
	_prev_elapsed = 0.0


func advance(dt: float, weapon_trace: WeaponTrace = null, owner_node: Node = null) -> void:
	if action == null:
		return
	_prev_elapsed = elapsed
	elapsed += dt
	if weapon_trace == null:
		return
	if is_open(ActionWindow.WindowType.HITBOX):
		weapon_trace.begin_trace(owner_node, action)
	else:
		weapon_trace.end_trace()


func step_velocity(forward: Vector3) -> Vector3:
	if action == null or is_zero_approx(action.step_forward) or action.step_time <= 0.0:
		return Vector3.ZERO
	var frame := elapsed - _prev_elapsed
	if frame <= 0.0:
		return Vector3.ZERO
	var s0 := action.step_start
	var s1 := action.step_start + action.step_time
	var a := clampf(_prev_elapsed, s0, s1)
	var b := clampf(elapsed, s0, s1)
	var stepped := b - a
	if stepped <= 0.0:
		return Vector3.ZERO
	return forward * (action.step_forward / action.step_time * stepped / frame)
