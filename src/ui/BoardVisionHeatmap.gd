extends Control
class_name BoardVisionHeatmap

## Custom-drawn 8x8 weakness heatmap for Board Vision Drills.
## Shades each square from emerald (fast & accurate) to amber (slow/mixed)
## to crimson (frequently missed) for the selected perspective (White/Black).

const FONT_MONO: Font = preload("res://assets/theme/SpaceMonoRegular.tres")

var mastery_store: BoardVisionMasteryStore
var perspective: String = "white"

func set_data(store: BoardVisionMasteryStore, new_perspective: String) -> void:
	mastery_store = store
	perspective = "black" if new_perspective == "black" else "white"
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 16.0 or h <= 16.0:
		return

	var pad_left := 14.0
	var pad_bottom := 14.0
	var board_px := minf(w - pad_left - 2.0, h - pad_bottom - 2.0)
	if board_px <= 16.0:
		return
	var sq_size := board_px / 8.0
	var origin := Vector2(pad_left + (w - pad_left - board_px) * 0.5, (h - pad_bottom - board_px) * 0.5)
	var white_bottom := perspective == "white"

	# Subtle frame
	draw_rect(Rect2(origin - Vector2(1, 1), Vector2(board_px + 2, board_px + 2)), Palette.RAISED_BORDER, false, 1.0)

	for sr in range(8):
		for sf in range(8):
			var file := sf if white_bottom else (7 - sf)
			var rank := (7 - sr) if white_bottom else sr
			var sq := rank * 8 + file
			var rect := Rect2(origin + Vector2(sf * sq_size, sr * sq_size), Vector2(sq_size, sq_size))
			var col := _color_for_square(sq, (file + rank) % 2 == 0)
			draw_rect(rect, col, true)
			draw_rect(rect, Palette.with_alpha(Palette.BG_DEEP, 0.35), false, 1.0)

	# Tiny rank/file labels along left & bottom edges
	for sr in range(8):
		var rank := (7 - sr) if white_bottom else sr
		draw_string(
			FONT_MONO,
			Vector2(origin.x - 11.0, origin.y + (sr + 0.72) * sq_size),
			str(rank + 1),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			9,
			Palette.TEXT_MUTED
		)
	for sf in range(8):
		var file := sf if white_bottom else (7 - sf)
		draw_string(
			FONT_MONO,
			Vector2(origin.x + (sf + 0.32) * sq_size, origin.y + board_px + 11.0),
			char(97 + file),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			9,
			Palette.TEXT_MUTED
		)

func _color_for_square(sq: int, is_dark: bool) -> Color:
	if mastery_store == null:
		return Palette.SURFACE_ELEVATED if is_dark else Palette.with_alpha(Palette.RAISED_BORDER, 0.7)
	var entry: Dictionary = mastery_store.perspectives[perspective][sq]
	var attempts := int(entry.get("attempts", 0))
	if attempts == 0:
		return Palette.with_alpha(Palette.BG_DEEP, 0.85) if is_dark else Palette.SURFACE_ELEVATED

	var weakness := mastery_store.square_weakness(perspective, sq)
	if weakness <= 0.45:
		var t := clampf(weakness / 0.45, 0.0, 1.0)
		return Palette.AI_EMERALD.lerp(Palette.GOLD_WARNING, t)
	var t := clampf((weakness - 0.45) / 0.55, 0.0, 1.0)
	return Palette.GOLD_WARNING.lerp(Palette.BLUNDER_RED, t)
