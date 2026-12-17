extends Control

## Module 3 screen: pick an endgame scenario, play it out, and get each move
## checked against Stockfish at depth 20+ (EndgameTrainer handles the
## terminal-position special case itself).

@onready var header_bg: Panel = %HeaderBg
@onready var screen_title: Label = %ScreenTitle
@onready var back_button: Button = $BackButton
@onready var flip_button: Button = %BoardControls/FlipButton
@onready var coord_toggle: OptionButton = %BoardControls/CoordToggle
@onready var sidebar: PanelContainer = %Sidebar
@onready var scenario_heading: Label = %ScenarioHeading
@onready var principles_heading: Label = %PrinciplesHeading
@onready var current_scenario_label: Label = %CurrentScenarioLabel
@onready var feedback_heading: Label = %FeedbackHeading
@onready var principles_card: PanelContainer = %PrinciplesCard
@onready var feedback_card: PanelContainer = %FeedbackCard
@onready var prev_scenario_button: Button = %PrevScenarioButton
@onready var scenario_picker: OptionButton = %ScenarioPicker
@onready var next_scenario_button: Button = %NextScenarioButton
@onready var guided_nav_row: HBoxContainer = %GuidedNavRow
@onready var prev_move_button: Button = %PrevMoveButton
@onready var next_move_button: Button = %NextMoveButton
@onready var restart_button: Button = %RestartButton
@onready var info_label: Label = %InfoLabel
@onready var feedback_label: Label = %FeedbackLabel
@onready var board: BoardView = $BoardView

const RANDOM_PICKER_INDEX := 0

var worker: UciWorker
var trainer := EndgameTrainer.new()
var engine_ready := false
var _current_scenario_index: int = -1
var _random_bag: Array[int] = []
var _random_history: Array[int] = []
var _random_history_pos: int = -1

func _ready() -> void:
	ScreenChrome.style_header_bar(header_bg, screen_title, back_button)
	ScreenChrome.style_board_controls(flip_button, coord_toggle)
	ScreenChrome.style_sidebar_panel(sidebar)
	ScreenChrome.style_icon_button(prev_scenario_button, "prev", "Previous Scenario")
	ScreenChrome.style_icon_button(next_scenario_button, "next", "Next Scenario")
	ScreenChrome.set_button_icon(prev_move_button, "prev")
	ScreenChrome.style_primary_button(next_move_button)
	ScreenChrome.set_button_icon(next_move_button, "next", true)
	ScreenChrome.set_button_icon(restart_button, "reset")
	ScreenChrome.style_inset_card(principles_card)
	ScreenChrome.style_inset_card(feedback_card)
	ScreenChrome.style_section_label(scenario_heading)
	ScreenChrome.style_section_label(principles_heading)
	ScreenChrome.style_section_label(feedback_heading)

	current_scenario_label.add_theme_font_override("font", ScreenChrome.FONT_SEMIBOLD)
	current_scenario_label.add_theme_font_size_override("font_size", 15)
	current_scenario_label.add_theme_color_override("font_color", Palette.AI_EMERALD)

	info_label.add_theme_font_override("font", ScreenChrome.FONT_REGULAR)
	info_label.add_theme_font_size_override("font_size", 14)
	info_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)

	feedback_label.add_theme_font_override("font", ScreenChrome.FONT_SEMIBOLD)
	feedback_label.add_theme_font_size_override("font_size", 13)

	back_button.pressed.connect(func(): get_tree().change_scene_to_file("res://src/ui/MainMenu.tscn"))
	prev_scenario_button.pressed.connect(func(): _step_scenario(-1))
	next_scenario_button.pressed.connect(func(): _step_scenario(1))
	prev_move_button.pressed.connect(_on_prev_move_pressed)
	next_move_button.pressed.connect(_on_next_move_pressed)
	restart_button.pressed.connect(_restart_current_scenario)
	board.move_made.connect(_on_board_move_made)
	flip_button.pressed.connect(board.flip_board)
	BoardView.populate_coordinate_toggle(coord_toggle)
	coord_toggle.item_selected.connect(func(idx): board.set_coordinate_mode(coord_toggle.get_item_id(idx)))

	trainer.load_endgames()
	scenario_picker.add_item("Random")
	for scenario in trainer.scenarios:
		scenario_picker.add_item("%s — %s" % [scenario.get("category", ""), scenario.get("name", "")])
	scenario_picker.select(RANDOM_PICKER_INDEX)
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
		feedback_label.modulate = Palette.BLUNDER_RED
	elif worker.start(stockfish_path):
		worker.uci_ready.connect(_on_uci_ready)
	else:
		feedback_label.text = "Failed to start Stockfish."
		feedback_label.modulate = Palette.BLUNDER_RED

	if not trainer.scenarios.is_empty():
		_start_selected_scenario()

func _on_uci_ready() -> void:
	engine_ready = true

func _is_random_mode() -> bool:
	return scenario_picker.selected == RANDOM_PICKER_INDEX

func _draw_random_scenario_index() -> int:
	var count := trainer.scenarios.size()
	if count <= 1:
		return 0
	if _random_bag.is_empty():
		for i in range(count):
			_random_bag.append(i)
		_random_bag.shuffle()
		if _random_bag[0] == _current_scenario_index and _random_bag.size() > 1:
			var swap_idx := _random_bag.size() - 1
			var tmp := _random_bag[0]
			_random_bag[0] = _random_bag[swap_idx]
			_random_bag[swap_idx] = tmp
	return _random_bag.pop_front()

func _start_selected_scenario() -> void:
	if trainer.scenarios.is_empty():
		return
	if _is_random_mode():
		var next_random := _draw_random_scenario_index()
		_random_history = [next_random]
		_random_history_pos = 0
		_start_scenario_at_index(next_random)
	else:
		var idx: int = clampi(scenario_picker.selected - 1, 0, trainer.scenarios.size() - 1)
		_start_scenario_at_index(idx)

func _restart_current_scenario() -> void:
	if trainer.scenarios.is_empty():
		return
	if _current_scenario_index < 0 or _current_scenario_index >= trainer.scenarios.size():
		_start_selected_scenario()
		return
	_start_scenario_at_index(_current_scenario_index)

func _start_scenario_at_index(idx: int) -> void:
	_current_scenario_index = idx
	var scenario: Dictionary = trainer.scenarios[idx]
	trainer.start_scenario(scenario)
	board.board_is_white_at_bottom = trainer.student_color == ChessBoardState.WHITE
	board.load_position(trainer.state.to_fen())
	board.clear_coach_overlays()
	board.moves_enabled = true

	current_scenario_label.text = "%s — %s" % [
		scenario.get("category", ""),
		scenario.get("name", ""),
	]
	_show_scenario_overview(scenario)
	feedback_label.text = "Play a move on the board to check it with Stockfish, or press 'Next Move' to step through the technique."
	feedback_label.modulate = Palette.TEXT_MUTED
	_update_scenario_nav_buttons()
	_update_move_nav_buttons()

func _show_scenario_overview(scenario: Dictionary) -> void:
	var principles: Array = scenario.get("key_principles", [])
	info_label.text = "%s\n(%s to play · Goal: %s)\n\n%s" % [
		scenario.get("name", ""),
		scenario.get("perspective", ""),
		scenario.get("outcome", ""),
		"\n\n".join(principles),
	]

func _has_next_scenario() -> bool:
	if _is_random_mode():
		return trainer.scenarios.size() > 1
	var count := scenario_picker.item_count
	var current: int = scenario_picker.selected if scenario_picker.selected >= 0 else 0
	return count > 1 and current < count - 1

func _step_scenario(delta: int) -> void:
	if trainer.scenarios.is_empty():
		return
	if _is_random_mode():
		if delta > 0:
			if _random_history_pos + 1 < _random_history.size():
				_random_history_pos += 1
				_start_scenario_at_index(_random_history[_random_history_pos])
			else:
				var next_random := _draw_random_scenario_index()
				_random_history.append(next_random)
				_random_history_pos = _random_history.size() - 1
				_start_scenario_at_index(next_random)
		elif delta < 0 and _random_history_pos > 0:
			_random_history_pos -= 1
			_start_scenario_at_index(_random_history[_random_history_pos])
		return
	var count := scenario_picker.item_count
	if count <= 1:
		return
	var current: int = scenario_picker.selected if scenario_picker.selected >= 0 else 1
	var next_idx := clampi(current + delta, 1, count - 1)
	if next_idx == current:
		return
	scenario_picker.select(next_idx)
	_start_selected_scenario()

func _update_scenario_nav_buttons() -> void:
	if _is_random_mode():
		prev_scenario_button.disabled = _random_history_pos <= 0
		next_scenario_button.disabled = trainer.scenarios.size() <= 1
		return
	var count := scenario_picker.item_count
	var current: int = scenario_picker.selected if scenario_picker.selected >= 0 else 1
	prev_scenario_button.disabled = count <= 2 or current <= 1
	next_scenario_button.disabled = count <= 2 or current >= count - 1

func _update_move_nav_buttons() -> void:
	prev_move_button.disabled = trainer.move_index <= 0
	if trainer.is_demo_finished():
		next_move_button.text = "Next"
		next_move_button.disabled = not _has_next_scenario()
	else:
		next_move_button.text = "Next Move"
		next_move_button.disabled = false

func _on_prev_move_pressed() -> void:
	var step := trainer.demo_step_back()
	if step.is_empty():
		return
	board.load_position(trainer.state.to_fen())
	if step.get("at_start", false):
		board.clear_coach_overlays()
		_show_scenario_overview(trainer.current_scenario)
	else:
		if step.has("move") and not step["move"].is_empty():
			var arrow_color := "green" if step.get("is_student_move", true) else "blue"
			board.set_coach_arrows([{"from": ChessBoardState.square_name(step["move"]["from"]), "to": ChessBoardState.square_name(step["move"]["to"]), "color": arrow_color}])
		else:
			board.clear_coach_overlays()
		var note: String = step.get("note", "")
		info_label.text = ("%s\n\n%s" % [step.get("san", ""), note]) if note != "" else ("%s" % step.get("san", ""))
	_update_move_nav_buttons()

func _on_next_move_pressed() -> void:
	if trainer.is_demo_finished():
		if _has_next_scenario():
			_step_scenario(1)
		return
	var step := trainer.demo_play_next()
	if step.is_empty():
		_update_move_nav_buttons()
		return
	board.load_position(trainer.state.to_fen())
	if step.has("move") and not step["move"].is_empty():
		var arrow_color := "green" if step.get("is_student_move", true) else "blue"
		board.set_coach_arrows([{"from": ChessBoardState.square_name(step["move"]["from"]), "to": ChessBoardState.square_name(step["move"]["to"]), "color": arrow_color}])

	var note: String = step.get("note", "")
	if note != "":
		info_label.text = "%s\n\n%s" % [step.get("san", ""), note]
	else:
		info_label.text = "%s" % step.get("san", "")

	if trainer.is_demo_finished():
		info_label.text += "\n\n(Line complete!)"
	_update_move_nav_buttons()

func _on_board_move_made(_move: Dictionary, san: String) -> void:
	var accepted := trainer.attempt_move(san)
	board.load_position(trainer.state.to_fen())
	if accepted:
		feedback_label.text = "Checking with Stockfish..." if engine_ready else "(Engine unavailable — move applied without verification)"
		feedback_label.modulate = Palette.TEXT_MUTED
		_update_move_nav_buttons()

func _on_move_rejected(reason: String) -> void:
	feedback_label.text = reason
	feedback_label.modulate = Palette.BLUNDER_RED

func _on_move_evaluated(result: Dictionary) -> void:
	board.load_position(trainer.state.to_fen())
	if result.get("still_on_track", false):
		feedback_label.text = "On track! (%s)" % _format_eval(result)
		feedback_label.modulate = Palette.AI_EMERALD
	else:
		feedback_label.text = "That let the result slip. (%s)" % _format_eval(result)
		feedback_label.modulate = Palette.GOLD_WARNING

func _format_eval(result: Dictionary) -> String:
	var mate: Variant = result.get("mate")
	var cp: Variant = result.get("cp")
	if mate != null:
		return "mate in %d" % abs(int(mate)) if int(mate) != 0 else "checkmate delivered"
	if cp != null:
		return "%+.2f" % (int(cp) / 100.0)
	return "draw"
