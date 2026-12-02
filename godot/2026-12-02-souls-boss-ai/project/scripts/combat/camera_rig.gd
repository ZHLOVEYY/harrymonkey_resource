class_name CombatCameraRig
extends Node3D
## Dynamic 3/4 combat camera framing both fighters slightly left-of-center
## so the right-side Boss Brain HUD never covers the duel.

@export var follow_speed: float = 4.5
@export var camera_offset: Vector3 = Vector3(5.6, 5.2, 8.2)
@export var look_right_bias: float = 1.65

var boss: Node3D = null
var player: Node3D = null

var _cam: Camera3D = null
var _shake_trauma: float = 0.0
var _shake_time: float = 0.0


func _ready() -> void:
	_cam = get_node_or_null("Camera3D") as Camera3D


func setup(p_boss: Node3D, p_player: Node3D) -> void:
	boss = p_boss
	player = p_player
	if _cam == null:
		_cam = get_node_or_null("Camera3D") as Camera3D
	_snap_now()


func shake(amount: float) -> void:
	_shake_trauma = minf(1.0, _shake_trauma + amount)


func _snap_now() -> void:
	if boss == null or player == null or _cam == null:
		return
	var mid := boss.global_position.lerp(player.global_position, 0.45)
	global_position = mid
	_cam.position = camera_offset
	_cam.look_at(mid + Vector3(look_right_bias, 1.25, 0.0), Vector3.UP)


func _physics_process(delta: float) -> void:
	if boss == null or player == null or _cam == null:
		return
	var mid := boss.global_position.lerp(player.global_position, 0.45)
	var dist := boss.global_position.distance_to(player.global_position)
	var zoom := clampf(dist / 6.5, 0.92, 1.38)

	global_position = global_position.lerp(mid, clampf(follow_speed * delta, 0.0, 1.0))

	var target_local := Vector3(camera_offset.x * zoom, camera_offset.y * (0.9 + 0.12 * zoom), camera_offset.z * zoom)
	_cam.position = _cam.position.lerp(target_local, clampf(3.5 * delta, 0.0, 1.0))

	var shake_offset := Vector3.ZERO
	if _shake_trauma > 0.0:
		_shake_time += delta * 42.0
		var mag := _shake_trauma * _shake_trauma * 0.28
		shake_offset = Vector3(sin(_shake_time * 1.3) * mag, cos(_shake_time * 1.7) * mag * 0.8, 0.0)
		_shake_trauma = maxf(0.0, _shake_trauma - delta * 2.4)

	var look_pt := global_position + Vector3(look_right_bias, 1.25, 0.0) + shake_offset
	_cam.look_at(look_pt, Vector3.UP)
