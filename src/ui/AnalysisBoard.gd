extends Control

## Phase 2 integration surface: wires BoardView to a live Stockfish UciWorker
## for a continuously-updating evaluation bar, MultiPV candidate-move arrows,
## and a clean right-hand engine sidebar.

const ANALYSIS_MULTIPV := 3
const ANALYSIS_MOVETIME_MS := 1000

@onready var header_bg: Panel = %HeaderBg
@onready var screen_title: Label = %ScreenTitle
@onready var back_button: Button = $BackButton
@onready var flip_button: Button = %BoardControls/FlipButton
@onready var coord_toggle: OptionButton = %BoardControls/CoordToggle
@onready var board: BoardView = $BoardView
@onready var eval_bar: EvalBar = $EvalBar
@onready var sidebar: PanelContainer = %Sidebar
@onready var engine_heading: Label = %EngineHeading
@onready var eval_card: PanelContainer = %EvalCard
@onready var eval_score_label: Label = %EvalScoreLabel
@onready var eval_detail_label: Label = %EvalDetailLabel
@onready var lines_heading: Label = %LinesHeading
@onready var lines_list: VBoxContainer = %LinesList
@onready var prev_move_button: Button = %PrevMoveButton
@onready var next_move_button: Button = %NextMoveButton
@onready var reset_button: Button = %ResetButton

var worker: UciWorker
var multipv_lines: Dictionary = {}  # multipv index -> info dict
var line_rows: Array = []           # [{score: Label, moves: Label}]
var history_fens: Array[String] = [ChessBoardState.START_FEN]
var history_index: int = 0

const MULTIPV_ARROW_COLORS := ["green", "blue", "blue"]

func _ready() -> void:
	ScreenChrome.style_header_bar(header_bg, screen_title, back_button)
	ScreenChrome.style_board_controls(flip_button, coord_toggle)
	ScreenChrome.style_sidebar_panel(sidebar)
	ScreenChrome.set_button_icon(prev_move_button, "prev")
	ScreenChrome.set_button_icon(next_move_button, "next")
	ScreenChrome.set_button_icon(reset_button, "reset")
	ScreenChrome.style_inset_card(eval_card)
	ScreenChrome.style_section_label(engine_heading)
	ScreenChrome.style_section_label(lines_heading)

	eval_score_label.add_theme_font_override("font", ScreenChrome.FONT_MONO_BOLD)
	eval_score_label.add_theme_font_size_override("font_size", 28)
	eval_score_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)

	eval_detail_label.add_theme_font_override("font", ScreenChrome.FONT_REGULAR)
	eval_detail_label.add_theme_font_size_override("font_size", 12)
	eval_detail_label.add_theme_color_override("font_color", Palette.TEXT_MUTED)

	_build_line_rows()

	back_button.pressed.connect(func(): get_tree().change_scene_to_file("res://src/ui/MainMenu.tscn"))
	flip_button.pressed.connect(board.flip_board)
	prev_move_button.pressed.connect(func(): _step_history(-1))
	next_move_button.pressed.connect(func(): _step_history(1))
	reset_button.pressed.connect(_on_reset_pressed)
	_update_history_buttons()
	BoardView.populate_coordinate_toggle(coord_toggle)
	coord_toggle.item_selected.connect(func(idx): board.set_coordinate_mode(coord_toggle.get_item_id(idx)))
	board.move_made.connect(_on_board_move_made)

	var stockfish_path := StockfishLocator.find_path()
	if stockfish_path == "":
		eval_detail_label.text = "Stockfish not found — live analysis disabled."
		push_warning("Stockfish binary not found; live analysis disabled. Install with `brew install stockfish` or place it in bin/.")
		return

	worker = UciWorker.new()
	add_child(worker)
	worker.uci_ready.connect(_on_uci_ready)
	worker.evaluation_updated.connect(_on_evaluation_updated)
	worker.best_move_ready.connect(_on_best_move_ready)
	worker.engine_crashed.connect(_on_engine_crashed)

	if not worker.start(stockfish_path):
		eval_detail_label.text = "Failed to start Stockfish."
		push_warning("Failed to start Stockfish at %s" % stockfish_path)
		return

func _build_line_rows() -> void:
	line_rows.clear()
	for i in range(ANALYSIS_MULTIPV):
		var row_card := PanelContainer.new()
		ScreenChrome.style_inset_card(row_card)
		lines_list.add_child(row_card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row_card.add_child(row)

		var badge := Label.new()
		badge.text = "--"
		badge.custom_minimum_size = Vector2(58, 0)
		badge.add_theme_font_override("font", ScreenChrome.FONT_MONO_BOLD)
		badge.add_theme_font_size_override("font_size", 13)
		badge.add_theme_color_override("font_color", Palette.AI_EMERALD if i == 0 else Palette.TACTICAL_BLUE)
		row.add_child(badge)

		var moves := Label.new()
		moves.text = "Waiting for engine..."
		moves.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		moves.clip_text = true
		moves.add_theme_font_override("font", ScreenChrome.FONT_MONO)
		moves.add_theme_font_size_override("font_size", 12)
		moves.add_theme_color_override("font_color", Palette.TEXT_PRIMARY if i == 0 else Palette.TEXT_MUTED)
		row.add_child(moves)

		line_rows.append({"score": badge, "moves": moves})

func _on_reset_pressed() -> void:
	history_fens = [ChessBoardState.START_FEN]
	history_index = 0
	board.load_position(ChessBoardState.START_FEN)
	board.clear_coach_overlays()
	_update_history_buttons()
	_analyze_current_position()

func _on_uci_ready() -> void:
	worker.set_multipv(ANALYSIS_MULTIPV)
	_analyze_current_position()

func _on_board_move_made(_move: Dictionary, _san: String) -> void:
	if history_index < history_fens.size() - 1:
		history_fens = history_fens.slice(0, history_index + 1)
	history_fens.append(board.state.to_fen())
	history_index = history_fens.size() - 1
	_update_history_buttons()
	_analyze_current_position()

func _step_history(delta: int) -> void:
	var next_idx := clampi(history_index + delta, 0, history_fens.size() - 1)
	if next_idx == history_index:
		return
	history_index = next_idx
	board.load_position(history_fens[history_index])
	board.clear_coach_overlays()
	_update_history_buttons()
	_analyze_current_position()

func _update_history_buttons() -> void:
	prev_move_button.disabled = history_index <= 0
	next_move_button.disabled = history_index >= history_fens.size() - 1

func _analyze_current_position() -> void:
	if worker == null or not worker.is_running():
		return
	multipv_lines.clear()
	eval_detail_label.text = "Analyzing position..."
	worker.stop_search()
	worker.set_position_fen(board.state.to_fen())
	worker.go_movetime(ANALYSIS_MOVETIME_MS)

func _on_evaluation_updated(info: Dictionary) -> void:
	multipv_lines[info["multipv"]] = info

	var top: Dictionary = multipv_lines.get(1, {})
	if not top.is_empty():
		eval_bar.set_evaluation(top.get("cp"), top.get("mate"))
		eval_score_label.text = _format_score(top)
		var turn := "White to move" if board.state.side_to_move == ChessBoardState.WHITE else "Black to move"
		var depth := int(top.get("depth", 0))
		eval_detail_label.text = "%s  ·  Depth %d" % [turn, depth]

	_update_line_rows()
	_redraw_multipv_arrows()

func _format_score(info: Dictionary) -> String:
	var mate: Variant = info.get("mate")
	if mate != null:
		var m := int(mate)
		return ("+M%d" % abs(m)) if m >= 0 else ("-M%d" % abs(m))
	var cp: Variant = info.get("cp")
	if cp != null:
		return "%+.2f" % (int(cp) / 100.0)
	return "0.00"

func _update_line_rows() -> void:
	for i in range(ANALYSIS_MULTIPV):
		var idx := i + 1
		var row: Dictionary = line_rows[i]
		if not multipv_lines.has(idx):
			(row["score"] as Label).text = "--"
			(row["moves"] as Label).text = "..."
			continue
		var info: Dictionary = multipv_lines[idx]
		(row["score"] as Label).text = _format_score(info)
		var pv: Array = info.get("pv", [])
		var preview := pv.slice(0, mini(pv.size(), 5))
		(row["moves"] as Label).text = " ".join(PackedStringArray(preview))

func _redraw_multipv_arrows() -> void:
	var arrows: Array = []
	var indices := multipv_lines.keys()
	indices.sort()
	for idx in indices:
		var info: Dictionary = multipv_lines[idx]
		var pv: Array = info.get("pv", [])
		if pv.is_empty():
			continue
		var color: String = MULTIPV_ARROW_COLORS[(idx - 1) % MULTIPV_ARROW_COLORS.size()]
		var arrow: Variant = _uci_move_to_arrow(pv[0], color)
		if arrow != null:
			arrows.append(arrow)
	board.set_coach_arrows(arrows)

func _uci_move_to_arrow(uci_move: String, color: String) -> Variant:
	if uci_move.length() < 4:
		return null
	return {"from": uci_move.substr(0, 2), "to": uci_move.substr(2, 2), "color": color}

func _on_best_move_ready(_best: String, _ponder: String) -> void:
	pass

func _on_engine_crashed() -> void:
	eval_detail_label.text = "Stockfish process ended unexpectedly."
	push_warning("Stockfish process ended unexpectedly.")
