extends Control

## Module 3 screen: pick an endgame scenario, play it out, and get each move
## checked against Stockfish at depth 20+ (EndgameTrainer handles the
## terminal-position special case itself).

@onready var back_button: Button = $BackButton
@onready var scenario_picker: OptionButton = $TopBar/ScenarioPicker
@onready var restart_button: Button = $TopBar/RestartButton
@onready var info_label: Label = $InfoLabel
@onready var feedback_label: Label = $FeedbackLabel
@onready var board: BoardView = $BoardView
@onready var flip_button: Button = %BoardControls/FlipButton
@onready var coord_toggle: OptionButton = %BoardControls/CoordToggle

var worker: UciWorker
var trainer := EndgameTrainer.new()
var engine_ready := false

func _ready() -> void:
	back_button.pressed.connect(func(): get_tree().change_scene_to_file("res://src/ui/MainMenu.tscn"))
	restart_button.pressed.connect(_start_selected_scenario)
	board.move_made.connect(_on_board_move_made)
	flip_button.pressed.connect(board.flip_board)
	BoardView.populate_coordinate_toggle(coord_toggle)
	coord_toggle.item_selected.connect(func(idx): board.set_coordinate_mode(coord_toggle.get_item_id(idx)))

	trainer.load_endgames()
	for scenario in trainer.scenarios:
		scenario_picker.add_item("%s — %s" % [scenario.get("category", ""), scenario.get("name", "")])
	scenario_picker.item_selected.connect(func(_i): _start_selected_scenario())

	add_child(trainer)
	worker = UciWorker.new()
	add_child(worker)
	trainer.attach_worker(worker)
	trainer.move_rejected.connect(_on_move_rejected)
	trainer.move_evaluated.connect(_on_move_evaluated)

	var stockfish_path := StockfishLocator.find_path()
	if stockfish_path == "":
		feedback_label.text = "Stockfish not found — moves will not be verified."
		feedback_label.modulate = Color(0.95, 0.4, 0.4)
	elif worker.start(stockfish_path):
		worker.uci_ready.connect(_on_uci_ready)
	else:
		feedback_label.text = "Failed to start Stockfish."
		feedback_label.modulate = Color(0.95, 0.4, 0.4)

	if not trainer.scenarios.is_empty():
		_start_selected_scenario()

func _on_uci_ready() -> void:
	engine_ready = true

func _start_selected_scenario() -> void:
	if trainer.scenarios.is_empty():
		return
	var idx: int = scenario_picker.selected if scenario_picker.selected >= 0 else 0
	var scenario: Dictionary = trainer.scenarios[idx]
	trainer.start_scenario(scenario)
	board.load_position(trainer.state.to_fen())
	board.clear_coach_overlays()
	board.moves_enabled = true

	var principles: Array = scenario.get("key_principles", [])
	info_label.text = "%s (%s to play, goal: %s)\n%s" % [
		scenario.get("name", ""),
		scenario.get("perspective", ""),
		scenario.get("outcome", ""),
		"\n".join(principles),
	]
	feedback_label.text = ""

func _on_board_move_made(_move: Dictionary, san: String) -> void:
	var accepted := trainer.attempt_move(san)
	board.load_position(trainer.state.to_fen())
	if accepted:
		feedback_label.text = "Checking with the engine..." if engine_ready else "(engine unavailable — move applied without verification)"
		feedback_label.modulate = Color(0.7, 0.7, 0.7)

func _on_move_rejected(reason: String) -> void:
	feedback_label.text = reason
	feedback_label.modulate = Color(0.95, 0.4, 0.4)

func _on_move_evaluated(result: Dictionary) -> void:
	board.load_position(trainer.state.to_fen())
	if result.get("still_on_track", false):
		feedback_label.text = "On track! (%s)" % _format_eval(result)
		feedback_label.modulate = Color(0.3, 0.9, 0.3)
	else:
		feedback_label.text = "That let the result slip. (%s)" % _format_eval(result)
		feedback_label.modulate = Color(0.95, 0.6, 0.1)

func _format_eval(result: Dictionary) -> String:
	var mate: Variant = result.get("mate")
	var cp: Variant = result.get("cp")
	if mate != null:
		return "mate in %d" % abs(int(mate)) if int(mate) != 0 else "checkmate delivered"
	if cp != null:
		return "%+.2f" % (int(cp) / 100.0)
	return "draw"
