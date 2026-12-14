extends Control

## Chess Puzzle screen: pick a puzzle, find your side's moves on the board.
## Wrong guesses are rejected (board resynced, no reveal); solving the full
## forced-mate sequence unlocks "Next Puzzle".

@onready var back_button: Button = $BackButton
@onready var puzzle_picker: OptionButton = $TopBar/PuzzlePicker
@onready var restart_button: Button = $TopBar/RestartButton
@onready var next_button: Button = $TopBar/NextButton
@onready var info_label: Label = $InfoLabel
@onready var feedback_label: Label = $FeedbackLabel
@onready var board: BoardView = $BoardView
@onready var flip_button: Button = %BoardControls/FlipButton
@onready var coord_toggle: OptionButton = %BoardControls/CoordToggle

var trainer := PuzzleTrainer.new()
var current_index: int = 0

func _ready() -> void:
	back_button.pressed.connect(func(): get_tree().change_scene_to_file("res://src/ui/MainMenu.tscn"))
	restart_button.pressed.connect(_start_puzzle_at)
	next_button.pressed.connect(_go_to_next_puzzle)
	board.move_made.connect(_on_board_move_made)
	flip_button.pressed.connect(board.flip_board)
	BoardView.populate_coordinate_toggle(coord_toggle)
	coord_toggle.item_selected.connect(func(idx): board.set_coordinate_mode(coord_toggle.get_item_id(idx)))

	trainer.load_puzzles()
	for puzzle in trainer.puzzles:
		puzzle_picker.add_item("%s" % puzzle.get("id", "?"))
	puzzle_picker.item_selected.connect(func(idx): _start_puzzle_at(idx))

	if not trainer.puzzles.is_empty():
		_start_puzzle_at(0)

func _start_puzzle_at(idx: int = -1) -> void:
	if trainer.puzzles.is_empty():
		return
	if idx >= 0:
		current_index = idx
	puzzle_picker.selected = current_index
	var puzzle: Dictionary = trainer.puzzles[current_index]
	trainer.start_puzzle(puzzle)
	board.load_position(trainer.state.to_fen())
	board.clear_coach_overlays()
	board.moves_enabled = true
	next_button.disabled = true

	info_label.text = "%s\n%s" % [puzzle.get("theme", ""), puzzle.get("description", "")]
	feedback_label.text = "Puzzle %d of %d" % [current_index + 1, trainer.puzzles.size()]
	feedback_label.modulate = Color(0.7, 0.7, 0.7)

func _go_to_next_puzzle() -> void:
	if trainer.puzzles.is_empty():
		return
	current_index = (current_index + 1) % trainer.puzzles.size()
	_start_puzzle_at(current_index)

func _on_board_move_made(_move: Dictionary, san: String) -> void:
	var result := trainer.attempt_move(san)
	board.load_position(trainer.state.to_fen())
	board.moves_enabled = true

	if result.get("solved", false):
		feedback_label.text = "Solved! Checkmate found."
		feedback_label.modulate = Color(0.3, 0.9, 0.3)
		next_button.disabled = false
	elif result.get("correct", false):
		feedback_label.text = "Correct — keep going."
		feedback_label.modulate = Color(0.3, 0.9, 0.3)
	elif result.get("finished", false):
		feedback_label.text = "This puzzle is already solved — try Next Puzzle."
		feedback_label.modulate = Color(0.7, 0.7, 0.7)
	else:
		feedback_label.text = "Not quite — that's not the forced line. Try again."
		feedback_label.modulate = Color(0.95, 0.4, 0.4)
