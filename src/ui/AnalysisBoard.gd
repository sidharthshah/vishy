extends Control

## Phase 2 integration surface: wires BoardView to a live Stockfish UciWorker
## for a continuously-updating evaluation bar and MultiPV candidate-move
## arrows. Analysis restarts after every move and whenever the board is
## flipped/reset; it does not drive gameplay (Phase 4+ handles that).

const ANALYSIS_MULTIPV := 3
const ANALYSIS_MOVETIME_MS := 1000

@onready var board: BoardView = $BoardView
@onready var eval_bar: EvalBar = $EvalBar
@onready var back_button: Button = $BackButton
@onready var flip_button: Button = %BoardControls/FlipButton
@onready var coord_toggle: OptionButton = %BoardControls/CoordToggle

var worker: UciWorker
var multipv_lines: Dictionary = {}  # multipv index -> info dict

const MULTIPV_ARROW_COLORS := ["green", "blue", "blue"]

func _ready() -> void:
	back_button.pressed.connect(func(): get_tree().change_scene_to_file("res://src/ui/MainMenu.tscn"))
	flip_button.pressed.connect(board.flip_board)
	BoardView.populate_coordinate_toggle(coord_toggle)
	coord_toggle.item_selected.connect(func(idx): board.set_coordinate_mode(coord_toggle.get_item_id(idx)))

	var stockfish_path := StockfishLocator.find_path()
	if stockfish_path == "":
		push_warning("Stockfish binary not found; live analysis disabled. Install with `brew install stockfish` or place it in bin/.")
		return

	worker = UciWorker.new()
	add_child(worker)
	worker.uci_ready.connect(_on_uci_ready)
	worker.evaluation_updated.connect(_on_evaluation_updated)
	worker.best_move_ready.connect(_on_best_move_ready)
	worker.engine_crashed.connect(_on_engine_crashed)

	if not worker.start(stockfish_path):
		push_warning("Failed to start Stockfish at %s" % stockfish_path)
		return

	board.move_made.connect(_on_board_move_made)

func _on_uci_ready() -> void:
	worker.set_multipv(ANALYSIS_MULTIPV)
	_analyze_current_position()

func _on_board_move_made(_move: Dictionary, _san: String) -> void:
	_analyze_current_position()

func _analyze_current_position() -> void:
	if worker == null or not worker.is_running():
		return
	multipv_lines.clear()
	worker.stop_search()
	worker.set_position_fen(board.state.to_fen())
	worker.go_movetime(ANALYSIS_MOVETIME_MS)

func _on_evaluation_updated(info: Dictionary) -> void:
	multipv_lines[info["multipv"]] = info

	var top: Dictionary = multipv_lines.get(1, {})
	if not top.is_empty():
		eval_bar.set_evaluation(top.get("cp"), top.get("mate"))

	_redraw_multipv_arrows()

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
	pass  # Live analysis loop restarts on the next move; nothing to do here yet.

func _on_engine_crashed() -> void:
	push_warning("Stockfish process ended unexpectedly.")
