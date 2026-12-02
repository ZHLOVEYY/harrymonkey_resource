class_name CombatDebugHud
extends CanvasLayer
## Live Diagnostic HUD combining:
## - Top-center: Act banner + Boss HP / Phase / Poise bars
## - Top-left: Knight HP / Stamina / State + live combat callouts
## - Right (F2): Boss Behavior Tree (tick-colored) + live Utility Move Scores & rejection reasons
## - Bottom-left (F1): Boss + Knight Clock-Driven Action Window timeline bars

var boss: BossController = null
var player: PlayerController = null

var show_clock_panel: bool = true
var show_brain_panel: bool = true

var _act_title: Label
var _act_sub: Label
var _boss_name_lbl: Label
var _boss_hp_fill: ColorRect
var _boss_poise_fill: ColorRect
var _phase_pill: Label

var _knight_hp_fill: ColorRect
var _knight_stamina_fill: ColorRect
var _knight_state_lbl: Label
var _callout_lbl: Label
var _callout_timer: float = 0.0

var _brain_panel: PanelContainer
var _brain_rt: RichTextLabel
var _boss_clock_bar: WindowTimelineBar
var _player_clock_bar: WindowTimelineBar
var _last_seen_interrupt: float = -99.0


func setup(p_boss: BossController, p_player: PlayerController, p_director: DemoDirector) -> void:
	boss = p_boss
	player = p_player
	_build_ui()
	boss.event_banner.connect(_show_callout)
	player.status_callout.connect(_show_callout)
	if p_director != null:
		p_director.act_changed.connect(_on_act_changed)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F1:
			show_clock_panel = not show_clock_panel
			_boss_clock_bar.visible = show_clock_panel
			_player_clock_bar.visible = show_clock_panel
		elif event.keycode == KEY_F2:
			show_brain_panel = not show_brain_panel
			_brain_panel.visible = show_brain_panel


func _on_act_changed(_idx: int, title: String, sub: String) -> void:
	if _act_title != null:
		_act_title.text = title
	if _act_sub != null:
		_act_sub.text = sub


func _show_callout(text: String, color: Color) -> void:
	if _callout_lbl == null:
		return
	_callout_lbl.text = text
	_callout_lbl.modulate = color
	_callout_timer = 2.4


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- TOP-CENTER: Act Banner + Boss HP / Poise Bar ---
	var top_box := VBoxContainer.new()
	top_box.position = Vector2(360, 18)
	top_box.size = Vector2(960, 118)
	top_box.add_theme_constant_override("separation", 4)
	root.add_child(top_box)

	var act_bg := PanelContainer.new()
	act_bg.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.07, 0.11, 0.84), Color(0.95, 0.72, 0.25, 0.85)))
	top_box.add_child(act_bg)

	var act_v := VBoxContainer.new()
	act_v.add_theme_constant_override("separation", 1)
	act_bg.add_child(act_v)

	_act_title = Label.new()
	_act_title.text = "ACT 1 · BEHAVIOR TREE + CLOCK WINDOWS"
	_act_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_act_title.add_theme_font_size_override("font_size", 21)
	_act_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	act_v.add_child(_act_title)

	_act_sub = Label.new()
	_act_sub.text = "Godot 4.7 GDScript Port · Data-Driven Moves + Utility AI"
	_act_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_act_sub.add_theme_font_size_override("font_size", 15)
	_act_sub.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94))
	act_v.add_child(_act_sub)

	# Boss Header + Phase Pill + HP + Poise wrapped in dark glass backing for contrast
	var boss_panel := PanelContainer.new()
	boss_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.05, 0.08, 0.80), Color(0.55, 0.24, 0.20, 0.75)))
	top_box.add_child(boss_panel)

	var boss_v := VBoxContainer.new()
	boss_v.add_theme_constant_override("separation", 4)
	boss_panel.add_child(boss_v)

	var boss_row := HBoxContainer.new()
	boss_row.add_theme_constant_override("separation", 12)
	boss_v.add_child(boss_row)

	_boss_name_lbl = Label.new()
	_boss_name_lbl.text = "THE ASHEN WARDEN"
	_boss_name_lbl.add_theme_font_size_override("font_size", 18)
	_boss_name_lbl.add_theme_color_override("font_color", Color(0.98, 0.94, 0.88))
	_boss_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boss_row.add_child(_boss_name_lbl)

	_phase_pill = Label.new()
	_phase_pill.text = "PHASE 1 · MEASURED (DELAY 20%)"
	_phase_pill.add_theme_font_size_override("font_size", 16)
	_phase_pill.add_theme_color_override("font_color", Color(0.98, 0.82, 0.42))
	boss_row.add_child(_phase_pill)

	# Boss HP Bar
	var hp_bg := ColorRect.new()
	hp_bg.custom_minimum_size = Vector2(932, 16)
	hp_bg.color = Color(0.12, 0.08, 0.09, 0.95)
	boss_v.add_child(hp_bg)
	_boss_hp_fill = ColorRect.new()
	_boss_hp_fill.color = Color(0.84, 0.16, 0.15, 1.0)
	_boss_hp_fill.position = Vector2(2, 2)
	_boss_hp_fill.size = Vector2(928, 12)
	hp_bg.add_child(_boss_hp_fill)

	# Boss Poise Bar
	var poise_bg := ColorRect.new()
	poise_bg.custom_minimum_size = Vector2(932, 7)
	poise_bg.color = Color(0.12, 0.12, 0.14, 0.92)
	boss_v.add_child(poise_bg)
	_boss_poise_fill = ColorRect.new()
	_boss_poise_fill.color = Color(0.98, 0.78, 0.24, 1.0)
	_boss_poise_fill.position = Vector2(1, 1)
	_boss_poise_fill.size = Vector2(930, 5)
	poise_bg.add_child(_boss_poise_fill)

	# --- TOP-LEFT: Knight Status ---
	var k_panel := PanelContainer.new()
	k_panel.position = Vector2(20, 18)
	k_panel.size = Vector2(316, 118)
	k_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.06, 0.09, 0.80), Color(0.32, 0.40, 0.54, 0.75)))
	root.add_child(k_panel)

	var kv := VBoxContainer.new()
	kv.add_theme_constant_override("separation", 5)
	k_panel.add_child(kv)

	var k_hdr := Label.new()
	k_hdr.text = "KNIGHT (2-State + 0.35s Buffer)"
	k_hdr.add_theme_font_size_override("font_size", 15)
	k_hdr.add_theme_color_override("font_color", Color(0.82, 0.90, 1.0))
	kv.add_child(k_hdr)

	var khp_bg := ColorRect.new()
	khp_bg.custom_minimum_size = Vector2(288, 13)
	khp_bg.color = Color(0.12, 0.10, 0.10, 0.9)
	kv.add_child(khp_bg)
	_knight_hp_fill = ColorRect.new()
	_knight_hp_fill.color = Color(0.22, 0.78, 0.42)
	_knight_hp_fill.position = Vector2(2, 2)
	_knight_hp_fill.size = Vector2(284, 9)
	khp_bg.add_child(_knight_hp_fill)

	var kst_bg := ColorRect.new()
	kst_bg.custom_minimum_size = Vector2(288, 9)
	kst_bg.color = Color(0.10, 0.12, 0.10, 0.9)
	kv.add_child(kst_bg)
	_knight_stamina_fill = ColorRect.new()
	_knight_stamina_fill.color = Color(0.88, 0.76, 0.24)
	_knight_stamina_fill.position = Vector2(1, 1)
	_knight_stamina_fill.size = Vector2(286, 7)
	kst_bg.add_child(_knight_stamina_fill)

	_knight_state_lbl = Label.new()
	_knight_state_lbl.text = "Locomotion"
	_knight_state_lbl.add_theme_font_size_override("font_size", 14)
	_knight_state_lbl.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	kv.add_child(_knight_state_lbl)

	var hint_lbl := Label.new()
	hint_lbl.text = "[Tab] Auto/Play  [F1/F2] Debug HUD"
	hint_lbl.add_theme_font_size_override("font_size", 12)
	hint_lbl.add_theme_color_override("font_color", Color(0.58, 0.64, 0.74))
	kv.add_child(hint_lbl)

	# Center-bottom live event callout banner
	_callout_lbl = Label.new()
	_callout_lbl.position = Vector2(24, 750)
	_callout_lbl.size = Vector2(1180, 44)
	_callout_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout_lbl.add_theme_font_size_override("font_size", 24)
	_callout_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_callout_lbl.add_theme_constant_override("outline_size", 6)
	root.add_child(_callout_lbl)

	# --- RIGHT PANEL (F2): Boss Behavior Tree + Utility Move Scores ---
	_brain_panel = PanelContainer.new()
	_brain_panel.position = Vector2(1352, 18)
	_brain_panel.size = Vector2(548, 1044)
	_brain_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.05, 0.08, 0.84), Color(0.35, 0.42, 0.56, 0.80)))
	root.add_child(_brain_panel)

	_brain_rt = RichTextLabel.new()
	_brain_rt.bbcode_enabled = true
	_brain_rt.fit_content = false
	_brain_rt.scroll_active = false
	_brain_rt.add_theme_font_size_override("normal_font_size", 16)
	_brain_rt.add_theme_font_size_override("bold_font_size", 17)
	_brain_rt.add_theme_font_size_override("mono_font_size", 15)
	_brain_panel.add_child(_brain_rt)

	# --- BOTTOM-LEFT (F1): Clock-Driven Action Window Timelines ---
	_boss_clock_bar = WindowTimelineBar.new()
	_boss_clock_bar.title = "BOSS CLOCK WINDOWS"
	_boss_clock_bar.playback = boss.playback
	_boss_clock_bar.position = Vector2(20, 818)
	_boss_clock_bar.size = Vector2(760, 126)
	root.add_child(_boss_clock_bar)

	_player_clock_bar = WindowTimelineBar.new()
	_player_clock_bar.title = "KNIGHT CLOCK WINDOWS"
	_player_clock_bar.playback = player.playback
	_player_clock_bar.position = Vector2(20, 954)
	_player_clock_bar.size = Vector2(760, 108)
	root.add_child(_player_clock_bar)


func _panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _process(delta: float) -> void:
	if boss == null or player == null:
		return

	# Top Boss bars
	var hp_ratio := clampf(boss.health / maxf(1.0, boss.max_health), 0.0, 1.0)
	_boss_hp_fill.size.x = 928.0 * hp_ratio
	var poise_ratio := clampf(boss.poise / maxf(1.0, boss.max_poise), 0.0, 1.0)
	_boss_poise_fill.size.x = 930.0 * poise_ratio

	var pd := boss.config.phase_data(boss.phase)
	var ph_col := Color(1.0, 0.45, 0.16) if boss.phase >= 1 else Color(0.95, 0.80, 0.42)
	_phase_pill.text = "PHASE %d · %s  (DELAY %.0f%%)" % [boss.phase + 1, String(pd.name).to_upper(), float(pd.delay_chance) * 100.0]
	_phase_pill.add_theme_color_override("font_color", ph_col)

	# Knight bars
	_knight_hp_fill.size.x = 284.0 * clampf(player.health / maxf(1.0, player.max_health), 0.0, 1.0)
	_knight_stamina_fill.size.x = 286.0 * clampf(player.stamina / maxf(1.0, player.max_stamina), 0.0, 1.0)
	var flags: Array[String] = []
	if player.playback.is_open(ActionWindow.WindowType.INVINCIBLE):
		flags.append("[I-FRAMES]")
	if player.playback.is_open(ActionWindow.WindowType.PARRY):
		flags.append("[PARRY]")
	if player.is_guarding:
		flags.append("[GUARD]")
	if player.is_drinking:
		flags.append("[DRINKING · OPEN]")
	_knight_state_lbl.text = player.state_name() + ("  " + " ".join(flags) if not flags.is_empty() else "")

	# Callout fade
	if _callout_timer > 0.0:
		_callout_timer = maxf(0.0, _callout_timer - delta)
		_callout_lbl.visible = true
		_callout_lbl.modulate.a = minf(1.0, _callout_timer * 2.0)
	else:
		_callout_lbl.visible = false

	# Clock bar delayed-hold & interrupt flags
	_boss_clock_bar.is_delayed_hold = boss.is_delay_holding
	if boss.last_interrupt_clock > _last_seen_interrupt:
		_last_seen_interrupt = boss.last_interrupt_clock
		_boss_clock_bar.interrupt_flash = 2.6
		_boss_clock_bar.interrupt_text = boss.last_interrupt_label

	# Rebuild Boss Brain Overlay (F2)
	if show_brain_panel:
		_update_brain_text()


func _update_brain_text() -> void:
	var sit := boss.situation
	var sb := PackedStringArray()
	sb.append("[b][color=#ffd966]BOSS BRAIN LIVE (F2)[/color][/b]   [color=#9aa4b8]Godot 4.7[/color]")
	var sense_flags := ""
	if sit.player_guarding:
		sense_flags += "  [b][color=#ff7b47]GUARDING![/color][/b]"
	if sit.player_vulnerable:
		sense_flags += "  [b][color=#ffd95a]OPEN![/color][/b]"
	if boss.is_delay_holding:
		sense_flags += "  [b][color=#ffe066]SLOW-HOLD[/color][/b]"
	sb.append("dist [b]%.1fm[/b]  angle [b]%.0f°[/b]  next atk [b]%.1fs[/b]%s" % [
		minf(sit.distance, 99.9), sit.angle, boss.seconds_to_next_attack(), sense_flags
	])
	sb.append("poise [b]%.0f/%.0f[/b]   doing: [color=#9de8ff]%s[/color]\n" % [
		boss.poise, boss.max_poise,
		boss.playback.action.action_name if boss.playback.is_playing() else "locomotion"
	])

	sb.append("[b][color=#b8c6e0]1 · UTILITY MOVE SCORES (TOP-3 DRAW)[/color][/b]")
	var live_scores: Array[MoveSelector.ScoredMove] = []
	for mv in boss.moves:
		live_scores.append(MoveSelector.score_move(mv, sit, boss.cooldown_left(mv), boss.selection_rules))
	live_scores.sort_custom(func(a: MoveSelector.ScoredMove, b: MoveSelector.ScoredMove) -> bool: return a.score > b.score)

	for sc in live_scores:
		var mname := sc.move.move_name
		var picked_mark := " [color=#ffe066]★[/color]" if sc.move == boss.last_picked_move else ""
		if sc.score > 0.0:
			var blocks := clampi(int(round(sc.score * 4.0)), 1, 14)
			var bar := "█".repeat(blocks)
			var tag_str := (" [b][color=#ffd95a]" + " ".join(sc.tags) + "[/color][/b]") if not sc.tags.is_empty() else ""
			sb.append("[color=#7cf58f]%-14s %4.2f %s[/color]%s%s" % [mname, sc.score, bar, tag_str, picked_mark])
		else:
			sb.append("[color=#7c8596]%-14s ---- (%s)[/color]%s" % [mname, sc.reason, picked_mark])

	sb.append("\n[b][color=#b8c6e0]2 · BEHAVIOR TREE (PRIORITY INTENT)[/color][/b]")
	var cur_tick := boss.tree.current_tick
	boss.tree.walk(func(node: BehaviorTree.BtNode, depth: int) -> void:
		# Show Boss root + top priority branches + Between Attacks sub-intents cleanly inside viewport
		if depth > 2:
			return
		var col := "#5c6473"
		var icon := "·"
		if node.last_tick == cur_tick:
			if node.last_status == BehaviorTree.Status.RUNNING:
				col = "#ffd95a"
				icon = "▶"
			elif node.last_status == BehaviorTree.Status.SUCCESS:
				col = "#6ef084"
				icon = "●"
			else:
				col = "#e87872"
				icon = "×"
		var extra := ""
		if node is BehaviorTree.Cooldown:
			var rem := (node as BehaviorTree.Cooldown).remaining()
			if rem > 0.0:
				extra = " (%.1fs)" % rem
		var indent := "  ".repeat(depth)
		sb.append("%s[color=%s]%s %s%s[/color]" % [indent, col, icon, node.name, extra])
	)

	_brain_rt.text = "\n".join(sb)
