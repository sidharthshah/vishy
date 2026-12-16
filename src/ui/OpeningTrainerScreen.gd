extends Control

## Module 2 screen: pick a book line, then either watch it play out with
## commentary (Guided Mode) or try to supply the student's side's moves from
## memory (Test Mode), with hints on a miss instead of an instant reveal.

enum Mode { GUIDED, TEST }

@onready var header_bg: Panel = %HeaderBg
@onready var screen_title: Label = %ScreenTitle
@onready var back_button: Button = $BackButton
@onready var flip_button: Button = %BoardControls/FlipButton
@onready var coord_toggle: OptionButton = %BoardControls/CoordToggle
@onready var sidebar: PanelContainer = %Sidebar
@onready var opening_heading: Label = %OpeningHeading
@onready var mode_heading: Label = %ModeHeading
@onready var notes_heading: Label = %NotesHeading
@onready var notes_card: PanelContainer = %NotesCard
@onready var prev_opening_button: Button = %PrevOpeningButton
@onready var opening_picker: OptionButton = %OpeningPicker
@onready var next_opening_button: Button = %NextOpeningButton
@onready var mode_toggle: OptionButton = %ModeToggle
@onready var guided_nav_row: HBoxContainer = %GuidedNavRow
@onready var prev_move_button: Button = %PrevMoveButton
@onready var next_move_button: Button = %NextMoveButton
@onready var restart_button: Button = %RestartButton
@onready var info_label: Label = %InfoLabel
@onready var board: BoardView = $BoardView

var trainer := OpeningTrainer.new()
var mode: int = Mode.GUIDED

func _ready() -> void:
	ScreenChrome.style_header_bar(header_bg, screen_title, back_button)
	ScreenChrome.style_board_controls(flip_button, coord_toggle)
	ScreenChrome.style_sidebar_panel(sidebar)
	ScreenChrome.style_inset_card(notes_card)
	ScreenChrome.style_section_label(opening_heading)
	ScreenChrome.style_section_label(mode_heading)
	ScreenChrome.style_section_label(notes_heading)
	ScreenChrome.style_icon_button(prev_opening_button, "prev", "Previous Opening")
	ScreenChrome.style_icon_button(next_opening_button, "next", "Next Opening")
	ScreenChrome.set_button_icon(prev_move_button, "prev")
	ScreenChrome.style_primary_button(next_move_button)
	ScreenChrome.set_button_icon(next_move_button, "next", true)
	ScreenChrome.set_button_icon(restart_button, "reset")

	info_label.add_theme_font_override("font", ScreenChrome.FONT_REGULAR)
	info_label.add_theme_font_size_override("font_size", 15)

	back_button.pressed.connect(func(): get_tree().change_scene_to_file("res://src/ui/MainMenu.tscn"))
	prev_opening_button.pressed.connect(func(): _step_opening(-1))
	next_opening_button.pressed.connect(func(): _step_opening(1))
	restart_button.pressed.connect(_start_selected_opening)
	prev_move_button.pressed.connect(_on_prev_move_pressed)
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
	guided_nav_row.visible = mode == Mode.GUIDED
	prev_move_button.disabled = true
	next_move_button.disabled = false

	var opening: Dictionary = trainer.current_opening
	if mode == Mode.GUIDED:
		info_label.text = "Guided Mode — %s (%s perspective).\n\nPress 'Next Move' to step through the book line with explanations." % [opening.get("name", ""), opening.get("perspective", "")]
	else:
		info_label.text = "Test Mode — %s (%s perspective).\n\nPlay %s's moves from memory." % [opening.get("name", ""), opening.get("perspective", ""), opening.get("perspective", "")]
	info_label.modulate = Palette.TEXT_PRIMARY
	_update_opening_nav_buttons()

func _step_opening(delta: int) -> void:
	var count := opening_picker.item_count
	if count == 0:
		return
	var current: int = opening_picker.selected if opening_picker.selected >= 0 else 0
	var next_idx := clampi(current + delta, 0, count - 1)
	if next_idx == current:
		return
	opening_picker.select(next_idx)
	_start_selected_opening()

func _update_opening_nav_buttons() -> void:
	var count := opening_picker.item_count
	var current: int = opening_picker.selected if opening_picker.selected >= 0 else 0
	prev_opening_button.disabled = count <= 1 or current <= 0
	next_opening_button.disabled = count <= 1 or current >= count - 1

func _on_prev_move_pressed() -> void:
	var step := trainer.guided_step_back()
	if step.is_empty():
		return
	board.load_position(trainer.state.to_fen())
	if step.get("at_start", false):
		board.clear_coach_overlays()
		var opening: Dictionary = trainer.current_opening
		info_label.text = "Guided Mode — %s (%s perspective).\n\nPress 'Next Move' to step through the book line with explanations." % [opening.get("name", ""), opening.get("perspective", "")]
	else:
		if step.has("move") and not step["move"].is_empty():
			board.set_coach_arrows([{"from": ChessBoardState.square_name(step["move"]["from"]), "to": ChessBoardState.square_name(step["move"]["to"]), "color": "green"}])
		else:
			board.clear_coach_overlays()
		var idea: String = step.get("key_idea", "")
		info_label.text = ("%s\n\n%s" % [step.get("san", ""), idea]) if idea != "" else ("%s" % step.get("san", ""))
	info_label.modulate = Palette.TEXT_PRIMARY
	prev_move_button.disabled = trainer.move_index <= 0
	next_move_button.disabled = trainer.is_finished()

func _on_next_move_pressed() -> void:
	if trainer.is_finished():
		return
	var step := trainer.guided_play_next()
	board.load_position(trainer.state.to_fen())
	if step.has("move") and not step["move"].is_empty():
		board.set_coach_arrows([{"from": ChessBoardState.square_name(step["move"]["from"]), "to": ChessBoardState.square_name(step["move"]["to"]), "color": "green"}])

	var idea: String = step.get("key_idea", "")
	if idea != "":
		info_label.text = "%s\n\n%s" % [step.get("san", ""), idea]
	else:
		info_label.text = "%s" % step.get("san", "")
	info_label.modulate = Palette.TEXT_PRIMARY

	prev_move_button.disabled = trainer.move_index <= 0
	if trainer.is_finished():
		info_label.text += "\n\n(Line complete!)"
		next_move_button.disabled = true

func _on_board_move_made(_move: Dictionary, san: String) -> void:
	if mode != Mode.TEST:
		return
	var result := trainer.test_attempt(san)
	board.load_position(trainer.state.to_fen())
	board.moves_enabled = true

	if result.get("finished", false) and result.get("correct", false):
		info_label.text = "Correct! Line complete — you know this opening."
		info_label.modulate = Palette.AI_EMERALD
	elif result.get("correct", false):
		info_label.text = "Correct! Opponent replied automatically."
		info_label.modulate = Palette.AI_EMERALD
	elif result.get("finished", false):
		info_label.text = "This line is already complete — restart to try again."
		info_label.modulate = Palette.TEXT_PRIMARY
	else:
		info_label.text = "Not quite.\n\nHint: %s" % result.get("hint", "")
		info_label.modulate = Palette.BLUNDER_RED
