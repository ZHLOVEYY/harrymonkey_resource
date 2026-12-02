class_name ActionData
extends Resource
## Pure data definition of one combat action (player or boss).
## Windows are read from the action's own clock rather than animation events.

enum ActionCategory {
	ATTACK = 0,
	DODGE = 1,
	REACTION = 2,
	DEATH = 3,
}

@export var action_name: String = "Action"
@export var anim_name: String = "Idle_A"
@export var fade_in: float = 0.08
@export var playback_speed: float = 1.0
@export var duration: float = 1.0

@export_group("Wind-up Hold")
@export var hold_at: float = 0.0
@export var hold_for: float = 0.0
@export var hold_rate: float = 0.12

@export_group("Movement & Behaviour")
@export var category: ActionCategory = ActionCategory.ATTACK
@export var stamina_cost: float = 0.0
@export var step_forward: float = 0.0
@export var step_start: float = 0.0
@export var step_time: float = 0.35
@export var rotation_speed: float = 360.0

@export_group("Clock Windows")
@export var windows: Array[ActionWindow] = []

@export_group("Attack Payload")
@export var damage: float = 20.0
@export var poise_damage: float = 35.0
@export var hit_stop: float = 0.08
@export var breaks_guard: bool = false
@export var unparryable: bool = false


func has_hold() -> bool:
	return hold_for > 0.0


func speed_at(time: float) -> float:
	if has_hold() and time >= hold_at and time < hold_at + hold_for:
		return playback_speed * hold_rate
	return playback_speed


func is_open(wtype: ActionWindow.WindowType, time: float) -> bool:
	return ActionWindow.is_open(windows, wtype, time)
