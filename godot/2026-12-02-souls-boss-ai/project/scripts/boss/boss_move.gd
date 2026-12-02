class_name BossMove
extends Resource
## Data-driven Boss Move asset: action timeline + utility scoring gates/weights + combo follow-up.

@export var move_name: String = "Slash"
@export var action: ActionData
@export var ending_action: ActionData

@export_group("When it may start")
@export var min_range: float = 0.0
@export var max_range: float = 3.6
@export var max_angle: float = 75.0
@export var from_phase: int = 0
@export var until_phase: int = -1
@export var cooldown: float = 2.5

@export_group("Utility Scoring")
@export var weight: float = 1.0
@export var repeat_penalty: float = 0.35
@export var punisher: bool = false
@export var anti_guard: bool = false

@export_group("Rush & Area Effect")
@export var rush_distance: float = 0.0
@export var rush_start: float = 0.25
@export var rush_speed: float = 13.0
@export var shockwave_at: float = -1.0
@export var shockwave_radius: float = 4.2

@export_group("Afterwards")
@export var recover_time: float = 0.45
@export var follow_up_move: BossMove
@export var follow_up_chance: float = 0.0


func used_in_phase(phase: int) -> bool:
	return phase >= from_phase and (until_phase < 0 or phase <= until_phase)
