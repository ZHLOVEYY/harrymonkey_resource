extends Node3D
## Main scene controller for BossArena.tscn.
## Wires BossController, PlayerController, CombatCameraRig, DemoDirector, and CombatDebugHud.

@export var auto_demo_on_start: bool = true
@export var rng_seed: int = 42

@onready var boss: BossController = $Boss
@onready var player: PlayerController = $Player
@onready var camera_rig: CombatCameraRig = $CameraRig
@onready var demo_director: DemoDirector = $DemoDirector
@onready var debug_hud: CombatDebugHud = $DebugHud

var _log_headless: bool = false
var _prev_move: BossMove = null


func _ready() -> void:
	var data := BossMoveLibrary.build_all()
	player.auto_demo = auto_demo_on_start
	boss.setup(data, player, camera_rig, rng_seed)
	player.setup(data.player_actions, boss, camera_rig)
	camera_rig.setup(boss, player)
	debug_hud.setup(boss, player, demo_director)
	demo_director.setup(boss, player)

	_log_headless = DisplayServer.get_name() == "headless"
	if _log_headless:
		boss.event_banner.connect(func(txt: String, _c: Color): print("[%5.2fs] BOSS: %s" % [demo_director.elapsed, txt]))
		player.status_callout.connect(func(txt: String, _c: Color): print("[%5.2fs] KNIGHT: %s" % [demo_director.elapsed, txt]))
		demo_director.act_changed.connect(func(_i: int, title: String, _s: String): print("\n=== [%5.2fs] %s ===" % [demo_director.elapsed, title]))


func _physics_process(_delta: float) -> void:
	if not _log_headless:
		return
	if boss.current_move != _prev_move:
		_prev_move = boss.current_move
		if boss.current_move != null:
			var score_bits: Array[String] = []
			for sc in boss.scores:
				var info := ",".join(sc.tags) if not sc.tags.is_empty() else sc.reason
				score_bits.append("%s=%.2f(%s)" % [sc.move.move_name, sc.score, info])
			print("[%5.2fs] MOVE=%s dist=%.1fm guard=%s open=%s ph=%d hp=%.0f/%.0f | %s" % [
				demo_director.elapsed, boss.current_move.move_name, boss.situation.distance,
				str(boss.situation.player_guarding), str(boss.situation.player_vulnerable),
				boss.phase + 1, boss.health, boss.max_health, " ; ".join(score_bits)
			])
