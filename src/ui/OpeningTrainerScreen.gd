extends Control

## Module 2 screen: pick a book line, then either watch it play out with
## commentary (Guided Mode) or try to supply the student's side's moves from
## memory (Test Mode), with hints on a miss instead of an instant reveal.

enum Mode { GUIDED, TEST }

@onready var back_button: Button = $BackButton
@onready var opening_picker: OptionButton = $TopBar/OpeningPicker
@onready var mode_toggle: OptionButton = $TopBar/ModeToggle
@onready var restart_button: Button = $TopBar/RestartButton
@onready var next_move_button: Button = $NextMoveButton
@onready var info_label: Label = $InfoLabel
@onready var board: BoardView = $BoardView
@onready var flip_button: Button = %BoardControls/FlipButton
@onready var coord_toggle: OptionButton = %BoardControls/CoordToggle

var trainer := OpeningTrainer.new()
var mode: int = Mode.GUIDED

func _ready() -> void:
	back_button.pressed.connect(func(): get_tree().change_scene_to_file("res://src/ui/MainMenu.tscn"))
	restart_button.pressed.connect(_start_selected_opening)
	next_move_button.pressed.connect(_on_next_move_pressed)
	board.move_made.connect(_on_board_move_made)
	flip_button.pressed.connect(board.flip_board)
	BoardView.populate_coordinate_toggle(coord_toggle)
	coord_toggle.item_selected.connect(func(idx): board.set_coordinate_mode(coord_toggle.get_item_id(idx)))

	mode_toggle.add_item("Guided Mode", Mode.GUIDED)
	mode_toggle.add_item("Test Mode", Mode.TEST)
	mode_toggle.item_selected.connect(_on_mode_selected)

	trainer.load_openings()
	for opening in trainer.openings:
		opening_picker.add_item("%s — %s" % [opening.get("eco", ""), opening.get("name", "")])
	opening_picker.item_selected.connect(func(_i): _start_selected_opening())

	if not trainer.openings.is_empty():
		_start_selected_opening()

func _on_mode_selected(idx: int) -> void:
	mode = mode_toggle.get_item_id(idx)
	_start_selected_opening()

func _start_selected_opening() -> void:
	if trainer.openings.is_empty():
		return
	var idx: int = opening_picker.selected if opening_picker.selected >= 0 else 0
	trainer.start_opening(trainer.openings[idx])
	board.load_position(trainer.state.to_fen())
	board.clear_coach_overlays()
	board.moves_enabled = mode == Mode.TEST
	next_move_button.visible = mode == Mode.GUIDED

	var opening: Dictionary = trainer.current_opening
	if mode == Mode.GUIDED:
		info_label.text = "Guided Mode — %s (%s perspective). Press 'Play Next Move' to step through." % [opening.get("name", ""), opening.get("perspective", "")]
	else:
		info_label.text = "Test Mode — %s (%s perspective). Play %s's moves from memory." % [opening.get("name", ""), opening.get("perspective", ""), opening.get("perspective", "")]
	info_label.modulate = Color(1, 1, 1)

func _on_next_move_pressed() -> void:
	if trainer.is_finished():
		return
	var step := trainer.guided_play_next()
	board.load_position(trainer.state.to_fen())
	if step.has("move") and not step["move"].is_empty():
		board.set_coach_arrows([{"from": ChessBoardState.square_name(step["move"]["from"]), "to": ChessBoardState.square_name(step["move"]["to"]), "color": "green"}])

	var idea: String = step.get("key_idea", "")
	if idea != "":
		info_label.text = "%s — %s" % [step.get("san", ""), idea]
	else:
		info_label.text = "%s" % step.get("san", "")
	info_label.modulate = Color(1, 1, 1)

	if trainer.is_finished():
		info_label.text += "  (line complete!)"
		next_move_button.disabled = true

func _on_board_move_made(_move: Dictionary, san: String) -> void:
	if mode != Mode.TEST:
		return
	var result := trainer.test_attempt(san)
	board.load_position(trainer.state.to_fen())
	board.moves_enabled = true

	if result.get("finished", false) and result.get("correct", false):
		info_label.text = "Correct! Line complete — you know this opening."
		info_label.modulate = Color(0.3, 0.9, 0.3)
	elif result.get("correct", false):
		info_label.text = "Correct! (opponent replied automatically)"
		info_label.modulate = Color(0.3, 0.9, 0.3)
	elif result.get("finished", false):
		info_label.text = "This line is already complete — restart to try again."
		info_label.modulate = Color(1, 1, 1)
	else:
		info_label.text = "Not quite. Hint: %s" % result.get("hint", "")
		info_label.modulate = Color(0.95, 0.4, 0.4)
