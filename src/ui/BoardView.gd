extends Control
class_name BoardView

## Interactive 8x8 chess board: click/drag-and-drop piece movement, White/Black
## flip, coordinate labels, and a custom _draw() overlay for arrows and square
## highlights (coach recommendations, threats, last move, check warning).

signal move_made(move: Dictionary, san: String)
signal illegal_move_attempted(from_sq: int, to_sq: int)
signal square_clicked(sq: int)

enum CoordinateMode { ON, OFF, HOVER }

const SQUARE_COLOR_LIGHT := Color("eeeed2")
const SQUARE_COLOR_DARK := Color("769656")
const HIGHLIGHT_LAST_MOVE := Color(1.0, 1.0, 0.0, 0.35)
const HIGHLIGHT_CHECK := Color(1.0, 0.1, 0.1, 0.55)
const HIGHLIGHT_SELECTED := Color(0.2, 0.6, 1.0, 0.4)
const HIGHLIGHT_LEGAL_TARGET := Color(0.1, 0.1, 0.1, 0.25)

const ARROW_COLORS := {
	"green": Color(0.2, 0.75, 0.2, 0.85),
	"red": Color(0.85, 0.15, 0.15, 0.85),
	"blue": Color(0.15, 0.4, 0.85, 0.85),
}

const PIECE_GLYPHS := {
	1: "♙", 2: "♘", 3: "♗", 4: "♖", 5: "♕", 6: "♔",
	-1: "♟", -2: "♞", -3: "♝", -4: "♜", -5: "♛", -6: "♚",
}

var state: ChessBoardState
var repetition_tracker := MoveValidator.RepetitionTracker.new()

## When false, clicks only emit square_clicked (for drills/scanners) instead
## of selecting/dragging pieces for a real chess move.
var moves_enabled: bool = true

var board_is_white_at_bottom: bool = true
var coordinate_mode: int = CoordinateMode.ON

var square_size: float = 80.0
var board_origin: Vector2 = Vector2.ZERO

var selected_square: int = -1
var legal_targets_for_selected: Array = []
var last_move_from: int = -1
var last_move_to: int = -1

var dragging: bool = false
var drag_from_square: int = -1
var drag_mouse_pos: Vector2 = Vector2.ZERO

var pending_promotion_move: Dictionary = {}
var mouse_pos: Vector2 = Vector2(-1, -1)

var arrows: Array = []            # [{from:int, to:int, color:String}]
var highlight_squares: Array = [] # [int]

@onready var promotion_modal: Control = $PromotionModal
@onready var flip_button: Button = $Controls/FlipButton
@onready var coord_toggle: OptionButton = $Controls/CoordToggle

func _ready() -> void:
	state = ChessBoardState.new()
	state.load_fen(ChessBoardState.START_FEN)
	repetition_tracker.record(state)
	if promotion_modal:
		promotion_modal.visible = false
		$PromotionModal/Row/QueenButton.pressed.connect(func(): resolve_promotion(5))
		$PromotionModal/Row/RookButton.pressed.connect(func(): resolve_promotion(4))
		$PromotionModal/Row/BishopButton.pressed.connect(func(): resolve_promotion(3))
		$PromotionModal/Row/KnightButton.pressed.connect(func(): resolve_promotion(2))
	if flip_button:
		flip_button.pressed.connect(flip_board)
	if coord_toggle:
		coord_toggle.add_item("Coordinates: On", CoordinateMode.ON)
		coord_toggle.add_item("Coordinates: Off", CoordinateMode.OFF)
		coord_toggle.add_item("Coordinates: Hover", CoordinateMode.HOVER)
		coord_toggle.selected = 0
		coord_toggle.item_selected.connect(func(idx): set_coordinate_mode(coord_toggle.get_item_id(idx)))
	_recompute_layout()
	queue_redraw()

func _recompute_layout() -> void:
	var board_px: float = min(size.x, size.y)
	square_size = board_px / 8.0
	board_origin = Vector2((size.x - board_px) / 2.0, (size.y - board_px) / 2.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_recompute_layout()
		queue_redraw()

## --- Coordinate <-> screen mapping (handles board flip) ---

func _square_to_screen_rank_file(sq: int) -> Vector2i:
	var file := sq % 8
	var rank := sq / 8
	var screen_file := file if board_is_white_at_bottom else (7 - file)
	var screen_rank := (7 - rank) if board_is_white_at_bottom else rank
	return Vector2i(screen_file, screen_rank)

func _screen_rank_file_to_square(screen_file: int, screen_rank: int) -> int:
	var file := screen_file if board_is_white_at_bottom else (7 - screen_file)
	var rank := (7 - screen_rank) if board_is_white_at_bottom else screen_rank
	return rank * 8 + file

func square_center(sq: int) -> Vector2:
	var sf := _square_to_screen_rank_file(sq)
	return board_origin + Vector2((sf.x + 0.5) * square_size, (sf.y + 0.5) * square_size)

func _screen_pos_to_square(pos: Vector2) -> int:
	var local := pos - board_origin
	if local.x < 0 or local.y < 0:
		return -1
	var sf := Vector2i(int(local.x / square_size), int(local.y / square_size))
	if sf.x < 0 or sf.x > 7 or sf.y < 0 or sf.y > 7:
		return -1
	return _screen_rank_file_to_square(sf.x, sf.y)

## --- Public API ---

func flip_board() -> void:
	board_is_white_at_bottom = not board_is_white_at_bottom
	queue_redraw()

func set_coordinate_mode(mode: int) -> void:
	coordinate_mode = mode
	queue_redraw()

func load_position(fen: String) -> void:
	state = ChessBoardState.new()
	state.load_fen(fen)
	repetition_tracker = MoveValidator.RepetitionTracker.new()
	repetition_tracker.record(state)
	selected_square = -1
	legal_targets_for_selected = []
	last_move_from = -1
	last_move_to = -1
	arrows = []
	highlight_squares = []
	queue_redraw()

func set_coach_arrows(new_arrows: Array, new_highlights: Array = []) -> void:
	arrows = new_arrows
	highlight_squares = new_highlights
	queue_redraw()

func clear_coach_overlays() -> void:
	arrows = []
	highlight_squares = []
	queue_redraw()

## --- Input handling: click-to-move and drag-and-drop ---

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_on_press(mb.position)
			else:
				_on_release(mb.position)
	elif event is InputEventMouseMotion:
		mouse_pos = event.position
		if dragging:
			drag_mouse_pos = event.position
		if dragging or coordinate_mode == CoordinateMode.HOVER:
			queue_redraw()

func _on_press(pos: Vector2) -> void:
	var sq := _screen_pos_to_square(pos)
	if sq == -1:
		return
	square_clicked.emit(sq)
	if not moves_enabled:
		return
	var piece: int = state.board[sq]

	if selected_square != -1 and legal_targets_for_selected.has(sq):
		_attempt_move(selected_square, sq)
		return

	if piece != ChessBoardState.EMPTY and ChessBoardState.piece_color(piece) == state.side_to_move:
		selected_square = sq
		drag_from_square = sq
		dragging = true
		drag_mouse_pos = pos
		legal_targets_for_selected = _legal_targets_from(sq)
	else:
		selected_square = -1
		legal_targets_for_selected = []
	queue_redraw()

func _on_release(pos: Vector2) -> void:
	if not dragging:
		return
	dragging = false
	var sq := _screen_pos_to_square(pos)
	if sq != -1 and sq != drag_from_square and legal_targets_for_selected.has(sq):
		_attempt_move(drag_from_square, sq)
	queue_redraw()

func _legal_targets_from(from_sq: int) -> Array:
	var targets: Array = []
	for m in MoveValidator.generate_legal_moves(state):
		if m["from"] == from_sq:
			if not targets.has(m["to"]):
				targets.append(m["to"])
	return targets

func _attempt_move(from_sq: int, to_sq: int) -> void:
	var candidates: Array = []
	for m in MoveValidator.generate_legal_moves(state):
		if m["from"] == from_sq and m["to"] == to_sq:
			candidates.append(m)

	if candidates.is_empty():
		illegal_move_attempted.emit(from_sq, to_sq)
		selected_square = -1
		legal_targets_for_selected = []
		queue_redraw()
		return

	if candidates.size() > 1:
		# Multiple candidates means underpromotion choice; ask the player.
		pending_promotion_move = {"from": from_sq, "to": to_sq, "candidates": candidates}
		_show_promotion_modal(ChessBoardState.piece_color(state.board[from_sq]))
		return

	_commit_move(candidates[0])

func _show_promotion_modal(color: int) -> void:
	if promotion_modal:
		promotion_modal.visible = true

func resolve_promotion(promo_piece_type: int) -> void:
	if pending_promotion_move.is_empty():
		return
	for m in pending_promotion_move["candidates"]:
		if ChessBoardState.piece_type(m["promo"]) == promo_piece_type:
			_commit_move(m)
			break
	pending_promotion_move = {}
	if promotion_modal:
		promotion_modal.visible = false

func _commit_move(move: Dictionary) -> void:
	var san := SanNotation.move_to_san(state, move)
	state.apply_move(move)
	repetition_tracker.record(state)
	last_move_from = move["from"]
	last_move_to = move["to"]
	selected_square = -1
	legal_targets_for_selected = []
	queue_redraw()
	move_made.emit(move, san)

## --- Drawing ---

func _draw() -> void:
	if square_size <= 0:
		return
	_draw_squares()
	_draw_coordinates()
	_draw_highlights()
	_draw_pieces()
	_draw_drag_ghost()
	_draw_coach_overlays()

func _draw_squares() -> void:
	for screen_rank in range(8):
		for screen_file in range(8):
			var file := screen_file if board_is_white_at_bottom else (7 - screen_file)
			var rank := (7 - screen_rank) if board_is_white_at_bottom else screen_rank
			var is_dark := (file + rank) % 2 == 0
			var color := SQUARE_COLOR_DARK if is_dark else SQUARE_COLOR_LIGHT
			var rect := Rect2(board_origin + Vector2(screen_file, screen_rank) * square_size, Vector2(square_size, square_size))
			draw_rect(rect, color)

func _draw_coordinates() -> void:
	if coordinate_mode == CoordinateMode.OFF:
		return

	var hover_rank := -1
	var hover_file := -1
	if coordinate_mode == CoordinateMode.HOVER:
		var hover_sq := _screen_pos_to_square(mouse_pos)
		if hover_sq == -1:
			return
		var sf := _square_to_screen_rank_file(hover_sq)
		hover_file = sf.x
		hover_rank = sf.y

	var font := ThemeDB.fallback_font
	var font_size := maxi(1, int(square_size * 0.18))
	for screen_rank in range(8):
		if coordinate_mode == CoordinateMode.HOVER and screen_rank != hover_rank:
			continue
		var rank := (7 - screen_rank) if board_is_white_at_bottom else screen_rank
		var label_pos := board_origin + Vector2(2, screen_rank * square_size + font_size)
		draw_string(font, label_pos, str(rank + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.BLACK)
	for screen_file in range(8):
		if coordinate_mode == CoordinateMode.HOVER and screen_file != hover_file:
			continue
		var file := screen_file if board_is_white_at_bottom else (7 - screen_file)
		var label_pos := board_origin + Vector2((screen_file + 1) * square_size - font_size, 8 * square_size - 2)
		draw_string(font, label_pos, char(97 + file), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.BLACK)

func _draw_highlights() -> void:
	if last_move_from != -1:
		_fill_square(last_move_from, HIGHLIGHT_LAST_MOVE)
	if last_move_to != -1:
		_fill_square(last_move_to, HIGHLIGHT_LAST_MOVE)
	if selected_square != -1:
		_fill_square(selected_square, HIGHLIGHT_SELECTED)
	for t in legal_targets_for_selected:
		_fill_square(t, HIGHLIGHT_LEGAL_TARGET)

	var king_sq := state.king_square(state.side_to_move)
	if king_sq != -1 and MoveValidator.is_in_check(state, state.side_to_move):
		_fill_square(king_sq, HIGHLIGHT_CHECK)

	for sq in highlight_squares:
		_fill_square(sq, Color(1.0, 0.7, 0.0, 0.35))

func _fill_square(sq: int, color: Color) -> void:
	var sf := _square_to_screen_rank_file(sq)
	var rect := Rect2(board_origin + Vector2(sf.x, sf.y) * square_size, Vector2(square_size, square_size))
	draw_rect(rect, color)

func _draw_pieces() -> void:
	var font := ThemeDB.fallback_font
	var font_size := maxi(1, int(square_size * 0.72))
	for sq in range(64):
		if dragging and sq == drag_from_square:
			continue
		var piece: int = state.board[sq]
		if piece == ChessBoardState.EMPTY:
			continue
		var glyph: String = PIECE_GLYPHS[piece]
		var center := square_center(sq)
		var text_size := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
		var draw_pos := center - Vector2(text_size.x / 2.0, -text_size.y / 4.0)
		var fill_color := Color.WHITE if piece > 0 else Color.BLACK
		draw_string(font, draw_pos, glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size, fill_color)
		draw_string_outline(font, draw_pos, glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size, 2, Color(0.3, 0.3, 0.3))

func _draw_drag_ghost() -> void:
	if not dragging or drag_from_square == -1:
		return
	var piece: int = state.board[drag_from_square]
	if piece == ChessBoardState.EMPTY:
		return
	var font := ThemeDB.fallback_font
	var font_size := maxi(1, int(square_size * 0.72))
	var glyph: String = PIECE_GLYPHS[piece]
	var text_size := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	var draw_pos := drag_mouse_pos - Vector2(text_size.x / 2.0, -text_size.y / 4.0)
	var fill_color := Color.WHITE if piece > 0 else Color.BLACK
	draw_string(font, draw_pos, glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size, fill_color)
	draw_string_outline(font, draw_pos, glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size, 2, Color(0.3, 0.3, 0.3))

func _draw_coach_overlays() -> void:
	for arrow in arrows:
		var from_sq: int = ChessBoardState.name_to_square(arrow["from"]) if arrow["from"] is String else arrow["from"]
		var to_sq: int = ChessBoardState.name_to_square(arrow["to"]) if arrow["to"] is String else arrow["to"]
		var color: Color = ARROW_COLORS.get(arrow.get("color", "green"), ARROW_COLORS["green"])
		_draw_arrow(square_center(from_sq), square_center(to_sq), color)

func _draw_arrow(from_pos: Vector2, to_pos: Vector2, color: Color) -> void:
	var direction := (to_pos - from_pos).normalized()
	var shortened_to := to_pos - direction * square_size * 0.35
	var width := square_size * 0.12
	draw_line(from_pos, shortened_to, color, width)
	var arrow_size := square_size * 0.28
	var perp := Vector2(-direction.y, direction.x)
	var tip := to_pos - direction * square_size * 0.15
	var base_left := shortened_to + perp * arrow_size * 0.5
	var base_right := shortened_to - perp * arrow_size * 0.5
	draw_colored_polygon(PackedVector2Array([tip, base_left, base_right]), color)
