class_name WindowTimelineBar
extends Control
## Custom _draw() widget visualizing Clock-Driven Action Windows in real time.
## Makes it unmistakable that Hitbox / I-Frame / SuperArmor / Rotation are read from
## an independent clock and vanish immediately on interrupt.

var title: String = "BOSS ACTION CLOCK"
var playback: ActionPlayback = null
var is_delayed_hold: bool = false
var interrupt_flash: float = 0.0
var interrupt_text: String = ""

const ROW_TYPES: Array[int] = [
	ActionWindow.WindowType.ROTATION,
	ActionWindow.WindowType.HITBOX,
	ActionWindow.WindowType.SUPER_ARMOR,
	ActionWindow.WindowType.INVINCIBLE,
	ActionWindow.WindowType.PARRY,
	ActionWindow.WindowType.HEAL,
]

const ROW_COLORS: Dictionary = {
	ActionWindow.WindowType.ROTATION: Color(0.32, 0.68, 1.0, 0.90),
	ActionWindow.WindowType.HITBOX: Color(1.0, 0.26, 0.22, 0.95),
	ActionWindow.WindowType.SUPER_ARMOR: Color(1.0, 0.78, 0.22, 0.92),
	ActionWindow.WindowType.INVINCIBLE: Color(0.24, 0.94, 1.0, 0.95),
	ActionWindow.WindowType.PARRY: Color(0.35, 1.0, 0.58, 0.95),
	ActionWindow.WindowType.HEAL: Color(0.42, 0.95, 0.52, 0.92),
}


func _process(delta: float) -> void:
	if interrupt_flash > 0.0:
		interrupt_flash = maxf(0.0, interrupt_flash - delta)
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var font := ThemeDB.fallback_font

	# Glass panel background
	draw_rect(Rect2(0, 0, w, h), Color(0.05, 0.06, 0.09, 0.80), true)
	var border_col := Color(0.38, 1.0, 0.65, 0.95) if interrupt_flash > 0.0 else (Color(1.0, 0.82, 0.24, 0.95) if is_delayed_hold else Color(0.32, 0.36, 0.46, 0.75))
	draw_rect(Rect2(0, 0, w, h), border_col, false, 2.0)

	var act: ActionData = playback.action if playback != null else null
	var header := title
	if act != null:
		header += "  ·  %s   t = %.2f / %.2fs" % [act.action_name, playback.elapsed, act.duration]
	else:
		header += "  ·  IDLE (all windows OFF)"
	draw_string(font, Vector2(12, 22), header, HORIZONTAL_ALIGNMENT_LEFT, w - 24, 15, Color(0.95, 0.95, 0.98))

	if is_delayed_hold:
		var badge_rect := Rect2(w - 236, 6, 224, 22)
		draw_rect(badge_rect, Color(0.95, 0.68, 0.12, 0.92), true)
		draw_string(font, Vector2(badge_rect.position.x + 8, 21), "DELAYED HOLD · 0.08x", HORIZONTAL_ALIGNMENT_LEFT, 210, 14, Color(0.08, 0.06, 0.02))
	elif interrupt_flash > 0.0 and not interrupt_text.is_empty():
		var badge_rect := Rect2(w - 296, 6, 284, 22)
		draw_rect(badge_rect, Color(0.18, 0.72, 0.42, 0.95), true)
		draw_string(font, Vector2(badge_rect.position.x + 8, 21), interrupt_text, HORIZONTAL_ALIGNMENT_LEFT, 272, 13, Color(0.98, 1.0, 0.98))

	# Determine which window rows belong to this action (or default 3 tracks when idle)
	var active_rows: Array[int] = []
	if act != null:
		for wt in ROW_TYPES:
			for win in act.windows:
				if win != null and win.type == wt:
					active_rows.append(wt)
					break
	if active_rows.is_empty():
		active_rows = [ActionWindow.WindowType.ROTATION, ActionWindow.WindowType.HITBOX, ActionWindow.WindowType.SUPER_ARMOR]

	var label_w := 86.0
	var track_x := label_w + 10.0
	var track_w := w - track_x - 14.0
	var top_y := 34.0
	var row_h := minf(20.0, (h - top_y - 10.0) / float(maxi(1, active_rows.size())))

	var dur := act.duration if (act != null and act.duration > 0.01) else 1.0
	var cur_t := playback.elapsed if (playback != null and act != null) else 0.0

	for idx in active_rows.size():
		var wt: int = active_rows[idx]
		var ry := top_y + idx * row_h
		var is_now_open := act != null and act.is_open(wt as ActionWindow.WindowType, cur_t)
		var base_col: Color = ROW_COLORS.get(wt, Color.WHITE)

		# Track label
		var lbl_col := base_col if is_now_open else Color(0.58, 0.62, 0.70)
		var dot := "● " if is_now_open else "○ "
		draw_string(font, Vector2(12, ry + row_h - 5), dot + ActionWindow.type_label(wt as ActionWindow.WindowType), HORIZONTAL_ALIGNMENT_LEFT, label_w, 13, lbl_col)

		# Background bar
		var bar_rect := Rect2(track_x, ry + 3, track_w, row_h - 6)
		draw_rect(bar_rect, Color(0.14, 0.16, 0.21, 0.9), true)

		# Draw all configured intervals for this WindowType
		if act != null:
			for win in act.windows:
				if win == null or win.type != wt:
					continue
				var x0 := track_x + clampf(win.start / dur, 0.0, 1.0) * track_w
				var x1 := track_x + clampf(win.end / dur, 0.0, 1.0) * track_w
				var seg_col := base_col if is_now_open else Color(base_col.r, base_col.g, base_col.b, 0.35)
				draw_rect(Rect2(x0, ry + 3, maxf(3.0, x1 - x0), row_h - 6), seg_col, true)

	# Draw live playhead needle
	if act != null:
		var px := track_x + clampf(cur_t / dur, 0.0, 1.0) * track_w
		var needle_col := Color(1.0, 0.85, 0.25) if is_delayed_hold else Color(1.0, 1.0, 1.0, 0.95)
		draw_line(Vector2(px, top_y), Vector2(px, top_y + active_rows.size() * row_h), needle_col, 2.5)
