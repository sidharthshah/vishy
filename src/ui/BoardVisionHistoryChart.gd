extends Control
class_name BoardVisionHistoryChart

## Custom-drawn performance-over-time chart for Board Vision Drills.
## Plots Pace (correct/min, emerald) and Accuracy (%, teal) across recent
## sessions so users can see speed and precision trends at a glance.

const FONT_MONO: Font = preload("res://assets/theme/SpaceMonoRegular.tres")
const FONT_REGULAR: Font = preload("res://assets/theme/JakartaRegular.tres")

var sessions: Array = []

func set_sessions(new_sessions: Array) -> void:
	sessions = new_sessions.duplicate()
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 10.0 or h <= 10.0:
		return

	# Subtle chart container background
	var bg_rect := Rect2(Vector2.ZERO, size)
	draw_rect(bg_rect, Palette.with_alpha(Palette.BG_DEEP, 0.72), true)
	draw_rect(bg_rect, Palette.RAISED_BORDER, false, 1.0)

	if sessions.is_empty():
		var msg := "Complete a session to track your performance over time."
		var msg_size := FONT_REGULAR.get_string_size(msg, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
		draw_string(
			FONT_REGULAR,
			Vector2((w - msg_size.x) * 0.5, h * 0.5 + 4.0),
			msg,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			13,
			Palette.TEXT_MUTED
		)
		return

	var pad_left := 44.0
	var pad_right := 44.0
	var pad_top := 18.0
	var pad_bottom := 26.0
	var plot_w := maxf(10.0, w - pad_left - pad_right)
	var plot_h := maxf(10.0, h - pad_top - pad_bottom)

	# Compute pace ceiling (round up to nice multiple of 10, minimum 20)
	var max_cpm := 20.0
	for s in sessions:
		max_cpm = maxf(max_cpm, float(s.get("correct_per_min", 0.0)))
	max_cpm = ceil(max_cpm / 10.0) * 10.0

	# Horizontal grid lines (0%, 50%, 100%)
	for i in range(3):
		var frac := float(i) / 2.0
		var y := pad_top + plot_h * (1.0 - frac)
		draw_line(
			Vector2(pad_left, y),
			Vector2(pad_left + plot_w, y),
			Palette.with_alpha(Palette.RAISED_BORDER, 0.75),
			1.0
		)
		# Left Y-axis: Pace (correct/min)
		var pace_val := int(round(max_cpm * frac))
		draw_string(
			FONT_MONO,
			Vector2(6.0, y + 4.0),
			"%d" % pace_val,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			10,
			Palette.with_alpha(Palette.AI_EMERALD, 0.85)
		)
		# Right Y-axis: Accuracy (%)
		var acc_val := int(round(100.0 * frac))
		draw_string(
			FONT_MONO,
			Vector2(pad_left + plot_w + 6.0, y + 4.0),
			"%d%%" % acc_val,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			10,
			Palette.with_alpha(Palette.TACTICAL_BLUE, 0.85)
		)

	var count := sessions.size()
	var pace_pts := PackedVector2Array()
	var acc_pts := PackedVector2Array()

	for i in range(count):
		var s: Dictionary = sessions[i]
		var x := pad_left + (plot_w * 0.5 if count == 1 else plot_w * (float(i) / float(count - 1)))
		var cpm := clampf(float(s.get("correct_per_min", 0.0)), 0.0, max_cpm)
		var acc := clampf(float(s.get("accuracy", 0.0)), 0.0, 100.0)
		var y_pace := pad_top + plot_h * (1.0 - cpm / max_cpm)
		var y_acc := pad_top + plot_h * (1.0 - acc / 100.0)
		pace_pts.append(Vector2(x, y_pace))
		acc_pts.append(Vector2(x, y_acc))

	# Subtle area fill under Pace curve
	if pace_pts.size() >= 2:
		var poly := PackedVector2Array()
		for p in pace_pts:
			poly.append(p)
		poly.append(Vector2(pace_pts[pace_pts.size() - 1].x, pad_top + plot_h))
		poly.append(Vector2(pace_pts[0].x, pad_top + plot_h))
		draw_colored_polygon(poly, Palette.with_alpha(Palette.AI_EMERALD, 0.12))

	# Accuracy line (secondary, teal)
	if acc_pts.size() >= 2:
		draw_polyline(acc_pts, Palette.with_alpha(Palette.TACTICAL_BLUE, 0.85), 2.0, true)

	# Pace line (primary, emerald)
	if pace_pts.size() >= 2:
		draw_polyline(pace_pts, Palette.AI_EMERALD, 2.5, true)

	# Data point dots + X-axis labels
	for i in range(count):
		draw_circle(acc_pts[i], 3.0, Palette.TACTICAL_BLUE)
		draw_circle(pace_pts[i], 4.0, Palette.AI_EMERALD)
		draw_circle(pace_pts[i], 2.0, Palette.BG_DEEP)

		var show_label := count <= 6 or i == 0 or i == count - 1 or i % 2 == 0
		if show_label:
			var label := _short_session_label(sessions[i], i + 1)
			var lsize := FONT_MONO.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
			var lx := clampf(pace_pts[i].x - lsize.x * 0.5, pad_left, pad_left + plot_w - lsize.x)
			draw_string(
				FONT_MONO,
				Vector2(lx, h - 7.0),
				label,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				10,
				Palette.TEXT_MUTED
			)

func _short_session_label(s: Dictionary, index_num: int) -> String:
	var iso := str(s.get("date_iso", ""))
	if iso.length() >= 10:
		# "2026-12-14 ..." -> "12/14"
		return "%s/%s" % [iso.substr(5, 2), iso.substr(8, 2)]
	return "#%d" % index_num
