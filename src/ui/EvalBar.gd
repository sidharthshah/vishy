extends Control
class_name EvalBar

## Vertical evaluation bar: fill proportion represents White's advantage.
## Centipawn scores are compressed with a soft curve so bar motion stays
## readable even for large swings; mate scores pin the bar to (near) full.

const CP_SOFT_RANGE := 600.0  # cp magnitude that maps to ~90% fill

var white_fraction: float = 0.5  # 0.0 = all black, 1.0 = all white
var label_text: String = "0.0"

func set_evaluation(cp, mate) -> void:
	if mate != null:
		var m: int = mate
		white_fraction = 1.0 if m > 0 else 0.0
		label_text = "M%d" % abs(m)
	elif cp != null:
		var c: int = cp
		var normalized: float = clampf(float(c) / CP_SOFT_RANGE, -1.0, 1.0)
		white_fraction = 0.5 + normalized * 0.5
		label_text = "%+.1f" % (c / 100.0)
	else:
		white_fraction = 0.5
		label_text = "0.0"
	queue_redraw()

func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	draw_rect(full, Color(0.1, 0.1, 0.1))

	var white_height := size.y * white_fraction
	var white_rect := Rect2(Vector2(0, size.y - white_height), Vector2(size.x, white_height))
	draw_rect(white_rect, Color(0.95, 0.95, 0.95))

	var font := ThemeDB.fallback_font
	var font_size := 14
	var text_color := Color.BLACK if white_fraction > 0.5 else Color.WHITE
	var text_y: float = (size.y - white_height - 4) if white_fraction > 0.5 else (size.y - 6)
	text_y = clampf(text_y, font_size, size.y - 4)
	draw_string(font, Vector2(2, text_y), label_text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 4, font_size, text_color)
