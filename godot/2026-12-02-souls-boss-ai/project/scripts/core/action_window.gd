class_name ActionWindow
extends Resource
## Clock-driven time window on an ActionData timeline.
## Ported pattern from berkencami/souls-like-boss-fight (MIT).

enum WindowType {
	HITBOX = 0,
	INVINCIBLE = 1,
	SUPER_ARMOR = 2,
	ROTATION = 3,
	CANCEL_ATTACK = 4,
	CANCEL_DODGE = 5,
	CANCEL_MOVE = 6,
	CANCEL_GUARD = 7,
	PARRY = 8,
	RIPOSTE = 9,
	HEAL = 10,
}

@export var type: WindowType = WindowType.HITBOX
@export var start: float = 0.0
@export var end: float = 0.2


static func make(p_type: WindowType, p_start: float, p_end: float) -> ActionWindow:
	var w := ActionWindow.new()
	w.type = p_type
	w.start = p_start
	w.end = p_end
	return w


func contains(time: float) -> bool:
	return time >= start and time < end


static func is_open(windows: Array[ActionWindow], p_type: WindowType, time: float) -> bool:
	for w in windows:
		if w != null and w.type == p_type and w.contains(time):
			return true
	return false


static func first_start(windows: Array[ActionWindow], p_type: WindowType) -> float:
	var earliest := -1.0
	for w in windows:
		if w != null and w.type == p_type:
			if earliest < 0.0 or w.start < earliest:
				earliest = w.start
	return earliest


static func last_end(windows: Array[ActionWindow], p_type: WindowType) -> float:
	var latest := 0.0
	for w in windows:
		if w != null and w.type == p_type and w.end > latest:
			latest = w.end
	return latest


static func type_label(p_type: WindowType) -> String:
	match p_type:
		WindowType.HITBOX: return "HITBOX"
		WindowType.INVINCIBLE: return "I-FRAME"
		WindowType.SUPER_ARMOR: return "ARMOR"
		WindowType.ROTATION: return "ROTATE"
		WindowType.CANCEL_ATTACK: return "C-ATK"
		WindowType.CANCEL_DODGE: return "C-ROLL"
		WindowType.CANCEL_MOVE: return "C-MOVE"
		WindowType.CANCEL_GUARD: return "C-GRD"
		WindowType.PARRY: return "PARRY"
		WindowType.RIPOSTE: return "RIPOSTE"
		WindowType.HEAL: return "HEAL"
	return "WIN"
