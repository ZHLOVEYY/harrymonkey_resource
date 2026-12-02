class_name WeaponTrace
extends Node3D
## Multi-point swept sphere hit detection along a blade.
## Prevents fast swings from skipping targets between physics frames, with per-swing hit deduplication.

signal hit_landed(victim: Node, action: ActionData, hit_pos: Vector3)

@export var radius: float = 0.28
@export var hit_mask: int = 0
@export var sub_step_distance: float = 0.30
@export var max_sub_steps: int = 6

var trace_points: Array[Node3D] = []
var active: bool = false
var current_action: ActionData = null

var _owner_node: Node = null
var _previous: Array[Vector3] = []
var _has_previous: bool = false
var _already_hit: Dictionary = {}
var _sphere_shape: SphereShape3D = null
var _query: PhysicsShapeQueryParameters3D = null

## Recent tip trail positions for visual slash arc ribbon
var tip_trail: Array[Vector3] = []
const MAX_TRAIL_POINTS := 12


func _ready() -> void:
	_sphere_shape = SphereShape3D.new()
	_sphere_shape.radius = radius
	_query = PhysicsShapeQueryParameters3D.new()
	_query.shape = _sphere_shape
	_query.collide_with_areas = true
	_query.collide_with_bodies = true


func set_points(points: Array[Node3D]) -> void:
	trace_points = points
	_previous.resize(points.size())
	_has_previous = false


func begin_trace(owner_node: Node, action: ActionData) -> void:
	if active:
		return
	_owner_node = owner_node
	current_action = action
	active = true
	_already_hit.clear()
	tip_trail.clear()
	_snapshot_points()
	_has_previous = true


func end_trace() -> void:
	active = false
	current_action = null


func _snapshot_points() -> void:
	if _previous.size() != trace_points.size():
		_previous.resize(trace_points.size())
	for i in trace_points.size():
		if is_instance_valid(trace_points[i]):
			_previous[i] = trace_points[i].global_position


func _physics_process(_delta: float) -> void:
	if trace_points.is_empty():
		return
	if _previous.size() != trace_points.size():
		_snapshot_points()
		_has_previous = true
		return

	if active and _has_previous:
		var tip := trace_points[trace_points.size() - 1]
		if is_instance_valid(tip):
			var tip_pos := tip.global_position
			tip_trail.append(tip_pos)
			if tip_trail.size() > MAX_TRAIL_POINTS:
				tip_trail.pop_front()
			var tip_travel := _previous[trace_points.size() - 1].distance_to(tip_pos)
			var steps := clampi(ceili(tip_travel / maxf(0.02, sub_step_distance)), 1, max_sub_steps)
			for i in trace_points.size():
				if not is_instance_valid(trace_points[i]):
					continue
				var from_p := _previous[i]
				var to_p := trace_points[i].global_position
				for s in range(1, steps + 1):
					var sample_p := from_p.lerp(to_p, float(s) / float(steps))
					_probe_sphere(sample_p)
	else:
		if not tip_trail.is_empty():
			tip_trail.pop_front()

	_snapshot_points()
	_has_previous = true


func _probe_sphere(pos: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	_sphere_shape.radius = radius
	_query.collision_mask = hit_mask
	_query.transform = Transform3D(Basis.IDENTITY, pos)
	var results := space.intersect_shape(_query, 8)
	for hit in results:
		var col: Object = hit.get("collider")
		if col == null:
			continue
		var victim := _find_damageable(col as Node)
		if victim == null or victim == _owner_node:
			continue
		var vid := victim.get_instance_id()
		if _already_hit.has(vid):
			continue
		var act_snapshot := current_action
		var res_code: int = victim.call("take_hit", _owner_node, act_snapshot, pos)
		if res_code != 0: # 0 = ignored (i-frames)
			_already_hit[vid] = true
			if active and act_snapshot != null:
				hit_landed.emit(victim, act_snapshot, pos)
		if not active:
			return


func _find_damageable(node: Node) -> Node:
	var cur := node
	while cur != null:
		if cur.has_method("take_hit"):
			return cur
		cur = cur.get_parent()
	return null
