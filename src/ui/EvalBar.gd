extends Control
class_name EvalBar

## Vertical evaluation bar: fill proportion represents White's advantage.
## Centipawn scores are compressed with a soft curve so bar motion stays
## readable even for large swings; mate scores pin the bar to (near) full.

const CP_SOFT_RANGE := 600.0  # cp magnitude that maps to ~90% fill
const CORNER_RADIUS := 8

var white_fraction: float = 0.5  # 0.0 = all black, 1.0 = all white
var label_text: String = "0.0"

var _track_style := StyleBoxFlat.new()
var _fill_style := StyleBoxFlat.new()

func _ready() -> void:
	_track_style.bg_color = Palette.SURFACE_CARD
	_track_style.border_color = Palette.RAISED_BORDER
	_track_style.set_border_width_all(1)
	_track_style.set_corner_radius_all(CORNER_RADIUS)

	_fill_style.bg_color = Palette.TEXT_PRIMARY
	_fill_style.set_corner_radius_all(CORNER_RADIUS)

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
	draw_style_box(_track_style, full)

	var white_height: float = maxf(size.y * white_fraction, CORNER_RADIUS * 2.0)
	var fill_rect := Rect2(Vector2(0, size.y - white_height), Vector2(size.x, white_height))
	draw_style_box(_fill_style, fill_rect)

	# Gold tick marking the halfway (even) line.
	var mid_y := size.y * 0.5
	draw_line(Vector2(0, mid_y), Vector2(size.x, mid_y), Palette.with_alpha(Palette.GOLD_WARNING, 0.6), 1.5)

	var font := ThemeDB.fallback_font
	var font_size := 14
	var text_color: Color = Palette.BG_DEEP if white_fraction > 0.5 else Palette.TEXT_PRIMARY
	var text_y: float = (size.y - white_height - 4) if white_fraction > 0.5 else (size.y - 6)
	text_y = clampf(text_y, font_size, size.y - 4)
	draw_string(font, Vector2(2, text_y), label_text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 4, font_size, text_color)
