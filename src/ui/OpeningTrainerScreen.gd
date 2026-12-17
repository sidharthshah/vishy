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
@onready var current_opening_label: Label = %CurrentOpeningLabel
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

const RANDOM_PICKER_INDEX := 0

var trainer := OpeningTrainer.new()
var mode: int = Mode.GUIDED
var _current_opening_index: int = -1
var _random_bag: Array[int] = []
var _random_history: Array[int] = []
var _random_history_pos: int = -1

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

	current_opening_label.add_theme_font_override("font", ScreenChrome.FONT_SEMIBOLD)
	current_opening_label.add_theme_font_size_override("font_size", 15)
	current_opening_label.add_theme_color_override("font_color", Palette.AI_EMERALD)

	info_label.add_theme_font_override("font", ScreenChrome.FONT_REGULAR)
	info_label.add_theme_font_size_override("font_size", 15)

	back_button.pressed.connect(func(): get_tree().change_scene_to_file("res://src/ui/MainMenu.tscn"))
	prev_opening_button.pressed.connect(func(): _step_opening(-1))
	next_opening_button.pressed.connect(func(): _step_opening(1))
	restart_button.pressed.connect(_restart_current_opening)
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
	opening_picker.add_item("Random")
	for opening in trainer.openings:
		opening_picker.add_item("%s — %s" % [opening.get("eco", ""), opening.get("name", "")])
	opening_picker.select(RANDOM_PICKER_INDEX)
	opening_picker.item_selected.connect(func(_i): _start_selected_opening())

	if not trainer.openings.is_empty():
		_start_selected_opening()

func _on_mode_selected(idx: int) -> void:
	mode = mode_toggle.get_item_id(idx)
	_restart_current_opening()

func _is_random_mode() -> bool:
	return opening_picker.selected == RANDOM_PICKER_INDEX

func _draw_random_opening_index() -> int:
	var count := trainer.openings.size()
	if count <= 1:
		return 0
	if _random_bag.is_empty():
		for i in range(count):
			_random_bag.append(i)
		_random_bag.shuffle()
		if _random_bag[0] == _current_opening_index and _random_bag.size() > 1:
			var swap_idx := _random_bag.size() - 1
			var tmp := _random_bag[0]
			_random_bag[0] = _random_bag[swap_idx]
			_random_bag[swap_idx] = tmp
	return _random_bag.pop_front()

func _start_selected_opening() -> void:
	if trainer.openings.is_empty():
		return
	if _is_random_mode():
		var next_random := _draw_random_opening_index()
		_random_history = [next_random]
		_random_history_pos = 0
		_start_opening_at_index(next_random)
	else:
		var idx: int = clampi(opening_picker.selected - 1, 0, trainer.openings.size() - 1)
		_start_opening_at_index(idx)

func _restart_current_opening() -> void:
	if trainer.openings.is_empty():
		return
	if _current_opening_index < 0 or _current_opening_index >= trainer.openings.size():
		_start_selected_opening()
		return
	_start_opening_at_index(_current_opening_index)

func _start_opening_at_index(idx: int) -> void:
	_current_opening_index = idx
	trainer.start_opening(trainer.openings[idx])
	board.board_is_white_at_bottom = trainer.perspective_color == ChessBoardState.WHITE
	if mode == Mode.TEST:
		trainer.advance_opponent_moves()
	board.load_position(trainer.state.to_fen())
	board.clear_coach_overlays()
	board.moves_enabled = mode == Mode.TEST

	var opening: Dictionary = trainer.current_opening
	current_opening_label.text = "%s — %s (%s)" % [
		opening.get("eco", ""),
		opening.get("name", ""),
		opening.get("perspective", ""),
	]
	if mode == Mode.GUIDED:
		info_label.text = "Guided Mode — %s (%s perspective).\n\nPress 'Next Move' to step through the book line with explanations." % [opening.get("name", ""), opening.get("perspective", "")]
	else:
		info_label.text = "Test Mode — %s (%s perspective).\n\nPlay %s's moves from memory." % [opening.get("name", ""), opening.get("perspective", ""), opening.get("perspective", "")]
	info_label.modulate = Palette.TEXT_PRIMARY
	_update_opening_nav_buttons()
	_update_move_nav_buttons()

func _has_next_opening() -> bool:
	if _is_random_mode():
		return trainer.openings.size() > 1
	var count := opening_picker.item_count
	var current: int = opening_picker.selected if opening_picker.selected >= 0 else 0
	return count > 1 and current < count - 1

func _step_opening(delta: int) -> void:
	if trainer.openings.is_empty():
		return
	if _is_random_mode():
		if delta > 0:
			if _random_history_pos + 1 < _random_history.size():
				_random_history_pos += 1
				_start_opening_at_index(_random_history[_random_history_pos])
			else:
				var next_random := _draw_random_opening_index()
				_random_history.append(next_random)
				_random_history_pos = _random_history.size() - 1
				_start_opening_at_index(next_random)
		elif delta < 0 and _random_history_pos > 0:
			_random_history_pos -= 1
			_start_opening_at_index(_random_history[_random_history_pos])
		return
	var count := opening_picker.item_count
	if count <= 1:
		return
	var current: int = opening_picker.selected if opening_picker.selected >= 0 else 1
	var next_idx := clampi(current + delta, 1, count - 1)
	if next_idx == current:
		return
	opening_picker.select(next_idx)
	_start_selected_opening()

func _update_opening_nav_buttons() -> void:
	if _is_random_mode():
		prev_opening_button.disabled = _random_history_pos <= 0
		next_opening_button.disabled = trainer.openings.size() <= 1
		return
	var count := opening_picker.item_count
	var current: int = opening_picker.selected if opening_picker.selected >= 0 else 1
	prev_opening_button.disabled = count <= 2 or current <= 1
	next_opening_button.disabled = count <= 2 or current >= count - 1

func _update_move_nav_buttons() -> void:
	if mode == Mode.GUIDED:
		guided_nav_row.visible = true
		prev_move_button.visible = true
		prev_move_button.disabled = trainer.move_index <= 0
		if trainer.is_finished():
			next_move_button.text = "Next"
			next_move_button.disabled = not _has_next_opening()
		else:
			next_move_button.text = "Next Move"
			next_move_button.disabled = false
	else:
		prev_move_button.visible = false
		if trainer.is_finished():
			guided_nav_row.visible = true
			next_move_button.text = "Next"
			next_move_button.disabled = not _has_next_opening()
		else:
			guided_nav_row.visible = false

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
	_update_move_nav_buttons()

func _on_next_move_pressed() -> void:
	if trainer.is_finished():
		if _has_next_opening():
			_step_opening(1)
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

	if trainer.is_finished():
		info_label.text += "\n\n(Line complete!)"
	_update_move_nav_buttons()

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
	_update_move_nav_buttons()
