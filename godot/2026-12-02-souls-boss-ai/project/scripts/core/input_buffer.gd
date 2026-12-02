class_name InputBuffer
extends RefCounted
## Single-slot input buffer (default 0.35 s) that fires when a cancel window opens.

enum Intent {
	NONE = 0,
	LIGHT_ATTACK = 1,
	HEAVY_ATTACK = 2,
	DODGE = 3,
	PARRY = 4,
	DRINK = 5,
}

var lifetime: float = 0.35
var _intent: Intent = Intent.NONE
var _pressed_at: float = -999.0


func _init(p_lifetime: float = 0.35) -> void:
	lifetime = p_lifetime


func push(intent: Intent, now: float) -> void:
	if intent == Intent.NONE:
		return
	_intent = intent
	_pressed_at = now


func peek(now: float) -> Intent:
	if _intent != Intent.NONE and now - _pressed_at > lifetime:
		_intent = Intent.NONE
	return _intent


func clear() -> void:
	_intent = Intent.NONE


static func intent_name(intent: Intent) -> String:
	match intent:
		Intent.LIGHT_ATTACK: return "LightAttack"
		Intent.HEAVY_ATTACK: return "HeavyAttack"
		Intent.DODGE: return "Dodge"
		Intent.PARRY: return "Parry"
		Intent.DRINK: return "Drink"
	return "None"
