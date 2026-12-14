extends Control

## Module 1 screen: coordinate flash and color/rank flash drills. Threat
## scanning and the notation translator are available via BoardVisionDrill's
## API but not yet surfaced here as separate UI modes.

enum Mode { COORDINATE, COLOR_RANK }

const EMPTY_FEN := "8/8/8/8/8/8/8/8 w - - 0 1"

@onready var back_button: Button = $BackButton
@onready var flip_button: Button = %FlipButton
@onready var mode_toggle: OptionButton = $TopBar/ModeToggle
@onready var prompt_label: Label = $PromptLabel
@onready var feedback_label: Label = $FeedbackLabel
@onready var stats_label: Label = $StatsLabel
@onready var board: BoardView = $BoardView

var drill := BoardVisionDrill.new()
var mode: int = Mode.COORDINATE
var current_prompt: Dictionary = {}
var prompt_start_ms: int = 0

func _ready() -> void:
	back_button.pressed.connect(func(): get_tree().change_scene_to_file("res://src/ui/MainMenu.tscn"))
	flip_button.pressed.connect(func(): board.flip_board())

	mode_toggle.add_item("Coordinate Flash", Mode.COORDINATE)
	mode_toggle.add_item("Color/Rank Flash", Mode.COLOR_RANK)
	mode_toggle.item_selected.connect(_on_mode_selected)

	board.moves_enabled = false
	board.load_position(EMPTY_FEN)
	board.set_coordinate_mode(BoardView.CoordinateMode.OFF)
	board.square_clicked.connect(_on_square_clicked)

	_next_prompt()

func _on_mode_selected(idx: int) -> void:
	mode = mode_toggle.get_item_id(idx)
	_next_prompt()

func _next_prompt() -> void:
	if mode == Mode.COORDINATE:
		current_prompt = drill.generate_coordinate_prompt()
	else:
		current_prompt = drill.generate_color_rank_prompt()
	prompt_label.text = current_prompt["text"]
	prompt_start_ms = Time.get_ticks_msec()

func _on_square_clicked(sq: int) -> void:
	var elapsed := (Time.get_ticks_msec() - prompt_start_ms) / 1000.0
	var correct: bool
	if mode == Mode.COORDINATE:
		correct = drill.answer_coordinate_prompt(current_prompt, sq, elapsed)
	else:
		correct = drill.answer_color_rank_prompt(current_prompt, sq, elapsed)

	if correct:
		feedback_label.text = "Correct! (%.1fs)" % elapsed
		feedback_label.modulate = Color(0.3, 0.9, 0.3)
	else:
		feedback_label.text = "Not quite — that was %s (%.1fs)" % [ChessBoardState.square_name(sq), elapsed]
		feedback_label.modulate = Color(0.95, 0.4, 0.4)

	stats_label.text = "Accuracy: %d%%   Avg reaction: %.2fs   Attempts: %d" % [
		int(round(drill.overall_accuracy() * 100.0)),
		drill.average_reaction_time(),
		drill.reaction_times.size(),
	]

	_next_prompt()
