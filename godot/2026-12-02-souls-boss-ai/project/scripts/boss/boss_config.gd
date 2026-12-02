class_name BossConfig
extends Resource
## Tunable Boss configuration (phases, locomotion hysteresis, player-reading thresholds, poise).

@export var display_name: String = "THE ASHEN WARDEN"
@export var max_health: float = 460.0
@export var wake_distance: float = 12.0
@export var opening_pause: float = 0.6

@export_group("Phases")
## Each entry: { name, health_below, pause_min, pause_max, empowered, delay_chance }
@export var phases: Array[Dictionary] = [
	{ "name": "Measured", "health_below": 1.0, "pause_min": 0.85, "pause_max": 1.35, "empowered": false, "delay_chance": 0.20 },
	{ "name": "Relentless", "health_below": 0.55, "pause_min": 0.50, "pause_max": 0.95, "empowered": true, "delay_chance": 0.55 },
	{ "name": "Desperate", "health_below": 0.25, "pause_min": 0.35, "pause_max": 0.65, "empowered": true, "delay_chance": 0.60 },
]

@export_group("Locomotion & Hysteresis")
@export var run_beyond: float = 8.5
@export var walk_beyond: float = 3.8
@export var make_room_within: float = 1.5
@export var move_hysteresis: float = 0.6
@export var run_speed: float = 5.4
@export var walk_speed: float = 2.6
@export var strafe_speed: float = 2.2
@export var turn_speed: float = 190.0
@export var sidestep_chance: float = 0.35

@export_group("Reading the Player & Delayed Swings")
@export var reaction_delay: float = 0.20
@export var punish_chance: float = 0.85
@export var punish_cooldown: float = 2.5
@export var guard_notice_time: float = 0.80
@export var delay_extra_min: float = 0.55
@export var delay_extra_max: float = 0.80
@export var delay_lead: float = 0.14
@export var delay_min_windup: float = 0.10
@export var delay_creep_rate: float = 0.08
@export var delay_tracking_deg: float = 140.0

@export_group("Poise")
@export var poise: float = 100.0
@export var poise_recovery: float = 13.0
@export var poise_recovery_delay: float = 3.0


func phase_for(health_share: float) -> int:
	var idx := 0
	for i in range(1, phases.size()):
		if health_share <= float(phases[i].get("health_below", 0.0)):
			idx = i
	return idx


func phase_data(idx: int) -> Dictionary:
	if phases.is_empty():
		return { "name": "Default", "health_below": 1.0, "pause_min": 1.0, "pause_max": 1.5, "empowered": false, "delay_chance": 0.2 }
	return phases[clampi(idx, 0, phases.size() - 1)]
