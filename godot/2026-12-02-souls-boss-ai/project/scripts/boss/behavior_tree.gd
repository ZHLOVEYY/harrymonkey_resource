class_name BehaviorTree
extends RefCounted
## Lightweight zero-dependency Behavior Tree with built-in per-tick introspection
## for live diagnostic overlays. Ported from BehaviorTree.cs (MIT).

enum Status {
	FAILURE = 0,
	SUCCESS = 1,
	RUNNING = 2,
}


class BtNode extends RefCounted:
	var name: String = ""
	var last_status: Status = Status.FAILURE
	var last_tick: int = -1
	var children: Array[BtNode] = []

	func _init(p_name: String) -> void:
		name = p_name

	func tick(tick_id: int) -> Status:
		last_tick = tick_id
		last_status = _on_tick(tick_id)
		return last_status

	func _on_tick(_tick_id: int) -> Status:
		return Status.FAILURE


class Selector extends BtNode:
	func _init(p_name: String, p_children: Array[BtNode]) -> void:
		super(p_name)
		children = p_children

	func _on_tick(tick_id: int) -> Status:
		for child in children:
			var s := child.tick(tick_id)
			if s != Status.FAILURE:
				return s
		return Status.FAILURE


class Sequence extends BtNode:
	func _init(p_name: String, p_children: Array[BtNode]) -> void:
		super(p_name)
		children = p_children

	func _on_tick(tick_id: int) -> Status:
		for child in children:
			var s := child.tick(tick_id)
			if s != Status.SUCCESS:
				return s
		return Status.SUCCESS


class Condition extends BtNode:
	var _test: Callable

	func _init(p_name: String, p_test: Callable) -> void:
		super(p_name)
		_test = p_test

	func _on_tick(_tick_id: int) -> Status:
		return Status.SUCCESS if bool(_test.call()) else Status.FAILURE


class Action extends BtNode:
	var _fn: Callable

	func _init(p_name: String, p_fn: Callable) -> void:
		super(p_name)
		_fn = p_fn

	func _on_tick(_tick_id: int) -> Status:
		return _fn.call() as Status


class Inverter extends BtNode:
	func _init(child: BtNode) -> void:
		super("not")
		children = [child]

	func _on_tick(tick_id: int) -> Status:
		var s := children[0].tick(tick_id)
		if s == Status.SUCCESS:
			return Status.FAILURE
		if s == Status.FAILURE:
			return Status.SUCCESS
		return Status.RUNNING


class Cooldown extends BtNode:
	var _seconds_fn: Callable
	var _clock_fn: Callable
	var _ready_at: float = -1e9

	func _init(p_name: String, p_seconds_fn: Callable, p_clock_fn: Callable, child: BtNode) -> void:
		super(p_name)
		_seconds_fn = p_seconds_fn
		_clock_fn = p_clock_fn
		children = [child]

	func remaining() -> float:
		return maxf(0.0, _ready_at - float(_clock_fn.call()))

	func reset() -> void:
		_ready_at = -1e9

	func _on_tick(tick_id: int) -> Status:
		var now := float(_clock_fn.call())
		if now < _ready_at:
			return Status.FAILURE
		var s := children[0].tick(tick_id)
		if s == Status.SUCCESS:
			_ready_at = now + float(_seconds_fn.call())
		return s


var root: BtNode
var current_tick: int = -1


func _init(p_root: BtNode) -> void:
	root = p_root


func tick() -> Status:
	current_tick += 1
	return root.tick(current_tick)


func walk(visitor: Callable) -> void:
	_walk_rec(root, 0, visitor)


func _walk_rec(node: BtNode, depth: int, visitor: Callable) -> void:
	visitor.call(node, depth)
	for child in node.children:
		_walk_rec(child, depth + 1, visitor)
