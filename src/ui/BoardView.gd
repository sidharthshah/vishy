extends Control
class_name BoardView

## Interactive 8x8 chess board: click/drag-and-drop piece movement, White/Black
## flip, coordinate labels, and a custom _draw() overlay for arrows and square
## highlights (coach recommendations, threats, last move, check warning).

signal move_made(move: Dictionary, san: String)
signal illegal_move_attempted(from_sq: int, to_sq: int)
signal square_clicked(sq: int)
signal move_animation_finished()

enum CoordinateMode { ON, OFF, HOVER }

const SQUARE_COLOR_LIGHT := Palette.BOARD_LIGHT
const SQUARE_COLOR_DARK := Palette.BOARD_DARK
static var HIGHLIGHT_LAST_MOVE: Color = Palette.with_alpha(Palette.MOVE_INDICATOR, 0.45)
static var HIGHLIGHT_CHECK: Color = Palette.with_alpha(Palette.BLUNDER_RED, 0.55)
static var HIGHLIGHT_SELECTED: Color = Palette.with_alpha(Palette.BOARD_HIGHLIGHT, 0.45)
static var HIGHLIGHT_LEGAL_TARGET: Color = Palette.with_alpha(Palette.BOARD_HIGHLIGHT, 0.3)

static var ARROW_COLORS: Dictionary = {
	"green": Palette.with_alpha(Palette.ARROW_BEST_MOVE, 0.9),
	"red": Palette.with_alpha(Palette.ARROW_THREAT, 0.9),
	"blue": Palette.with_alpha(Palette.ARROW_TACTICAL, 0.9),
}

## "cburnett" piece set (see assets/pieces/ATTRIBUTION.md). Loaded once per
## script, not per-instance, since every BoardView shares the same textures.
static var PIECE_TEXTURES: Dictionary = {
	1: preload("res://assets/pieces/wP.svg"), 2: preload("res://assets/pieces/wN.svg"),
	3: preload("res://assets/pieces/wB.svg"), 4: preload("res://assets/pieces/wR.svg"),
	5: preload("res://assets/pieces/wQ.svg"), 6: preload("res://assets/pieces/wK.svg"),
	-1: preload("res://assets/pieces/bP.svg"), -2: preload("res://assets/pieces/bN.svg"),
	-3: preload("res://assets/pieces/bB.svg"), -4: preload("res://assets/pieces/bR.svg"),
	-5: preload("res://assets/pieces/bQ.svg"), -6: preload("res://assets/pieces/bK.svg"),
}

var state: ChessBoardState
var repetition_tracker := MoveValidator.RepetitionTracker.new()

## When false, clicks only emit square_clicked (for drills/scanners) instead
## of selecting/dragging pieces for a real chess move.
var moves_enabled: bool = true

var board_is_white_at_bottom: bool = true
var coordinate_mode: int = CoordinateMode.ON
var show_side_bars: bool = false

const SIDE_BAR_HEIGHT := 5.0
const SIDE_BAR_GAP := 4.0

var square_size: float = 80.0
var board_origin: Vector2 = Vector2.ZERO

var selected_square: int = -1
var legal_targets_for_selected: Array = []
var last_move_from: int = -1
var last_move_to: int = -1

var dragging: bool = false
var drag_from_square: int = -1
var drag_mouse_pos: Vector2 = Vector2.ZERO

var anim_active: bool = false
var anim_piece: int = 0
var anim_from_sq: int = -1
var anim_to_sq: int = -1
var anim_elapsed: float = 0.0
var anim_duration: float = 0.32

var pending_promotion_move: Dictionary = {}
var mouse_pos: Vector2 = Vector2(-1, -1)

var arrows: Array = []            # [{from:int, to:int, color:String}]
var highlight_squares: Array = [] # [int]

@onready var promotion_modal: Control = $PromotionModal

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
	_recompute_layout()
	queue_redraw()

func _recompute_layout() -> void:
	var v_reserve := (SIDE_BAR_HEIGHT + SIDE_BAR_GAP) * 2.0 if show_side_bars else 0.0
	var board_px: float = maxf(0.0, minf(size.x, size.y - v_reserve))
	square_size = board_px / 8.0
	board_origin = Vector2((size.x - board_px) / 2.0, (size.y - board_px) / 2.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_recompute_layout()
		queue_redraw()

func _process(delta: float) -> void:
	if not anim_active:
		return
	anim_elapsed += delta
	if anim_elapsed >= anim_duration:
		anim_active = false
		queue_redraw()
		move_animation_finished.emit()
	else:
		queue_redraw()

func animate_piece_move(from_sq: int, to_sq: int, duration: float = 0.32) -> void:
	if state == null or from_sq < 0 or from_sq >= 64 or to_sq < 0 or to_sq >= 64:
		move_animation_finished.emit()
		return
	anim_piece = state.board[from_sq]
	if anim_piece == ChessBoardState.EMPTY:
		move_animation_finished.emit()
		return
	anim_from_sq = from_sq
	anim_to_sq = to_sq
	anim_elapsed = 0.0
	anim_duration = maxf(0.05, duration)
	anim_active = true
	queue_redraw()

func cancel_animation() -> void:
	if anim_active:
		anim_active = false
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

## Flip Board / Coordinates controls live in each screen's own top bar (not
## inside BoardView itself — a shared Control positioned relative to the
## board's own rect would sit on top of the board, since the board is drawn
## centered within that same rect). This helper just populates the dropdown
## items consistently; screens wire selection to set_coordinate_mode().
static func populate_coordinate_toggle(toggle: OptionButton) -> void:
	toggle.clear()
	toggle.add_item("Coordinates: On", CoordinateMode.ON)
	toggle.add_item("Coordinates: Off", CoordinateMode.OFF)
	toggle.add_item("Coordinates: Hover", CoordinateMode.HOVER)
	toggle.selected = 0

func flip_board() -> void:
	board_is_white_at_bottom = not board_is_white_at_bottom
	queue_redraw()

func set_coordinate_mode(mode: int) -> void:
	coordinate_mode = mode
	queue_redraw()

func set_show_side_bars(enabled: bool) -> void:
	show_side_bars = enabled
	_recompute_layout()
	queue_redraw()

func load_position(fen: String) -> void:
	cancel_animation()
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
	_draw_side_bars()
	_draw_squares()
	_draw_coordinates()
	_draw_highlights()
	_draw_pieces()
	_draw_drag_ghost()
	_draw_coach_overlays()

func _draw_side_bars() -> void:
	if not show_side_bars:
		return
	var board_px := square_size * 8.0
	var top_rect := Rect2(board_origin.x, board_origin.y - SIDE_BAR_GAP - SIDE_BAR_HEIGHT, board_px, SIDE_BAR_HEIGHT)
	var bottom_rect := Rect2(board_origin.x, board_origin.y + board_px + SIDE_BAR_GAP, board_px, SIDE_BAR_HEIGHT)
	var white_rect := bottom_rect if board_is_white_at_bottom else top_rect
	var black_rect := top_rect if board_is_white_at_bottom else bottom_rect

	# White's side: crisp ivory bar
	draw_rect(white_rect, Palette.TEXT_PRIMARY, true)

	# Black's side: deep charcoal fill with a subtle outline so it reads clearly on dark BG
	draw_rect(black_rect, Color(0.06, 0.08, 0.06, 1.0), true)
	draw_rect(black_rect, Palette.with_alpha(Palette.TEXT_MUTED, 0.45), false, 1.0)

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
	var piece_size := square_size * 0.82
	for sq in range(64):
		if dragging and sq == drag_from_square:
			continue
		if anim_active and sq == anim_from_sq:
			continue
		var piece: int = state.board[sq]
		if piece == ChessBoardState.EMPTY:
			continue
		var center := square_center(sq)
		var rect := Rect2(center - Vector2(piece_size, piece_size) / 2.0, Vector2(piece_size, piece_size))
		draw_texture_rect(PIECE_TEXTURES[piece], rect, false)

	if anim_active and anim_piece != ChessBoardState.EMPTY:
		var t := clampf(anim_elapsed / anim_duration, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - t, 3.0)
		var pos := square_center(anim_from_sq).lerp(square_center(anim_to_sq), eased)
		var rect := Rect2(pos - Vector2(piece_size, piece_size) / 2.0, Vector2(piece_size, piece_size))
		draw_texture_rect(PIECE_TEXTURES[anim_piece], rect, false)

func _draw_drag_ghost() -> void:
	if not dragging or drag_from_square == -1:
		return
	var piece: int = state.board[drag_from_square]
	if piece == ChessBoardState.EMPTY:
		return
	var piece_size := square_size * 0.82
	var rect := Rect2(drag_mouse_pos - Vector2(piece_size, piece_size) / 2.0, Vector2(piece_size, piece_size))
	draw_texture_rect(PIECE_TEXTURES[piece], rect, false)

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
