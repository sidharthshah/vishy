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
@onready var feedback_heading: Label = %FeedbackHeading
@onready var principles_card: PanelContainer = %PrinciplesCard
@onready var feedback_card: PanelContainer = %FeedbackCard
@onready var prev_scenario_button: Button = %PrevScenarioButton
@onready var scenario_picker: OptionButton = %ScenarioPicker
@onready var next_scenario_button: Button = %NextScenarioButton
@onready var restart_button: Button = %RestartButton
@onready var info_label: Label = %InfoLabel
@onready var feedback_label: Label = %FeedbackLabel
@onready var board: BoardView = $BoardView

var worker: UciWorker
var trainer := EndgameTrainer.new()
var engine_ready := false

func _ready() -> void:
	ScreenChrome.style_header_bar(header_bg, screen_title, back_button)
	ScreenChrome.style_board_controls(flip_button, coord_toggle)
	ScreenChrome.style_sidebar_panel(sidebar)
	ScreenChrome.style_icon_button(prev_scenario_button, "prev", "Previous Scenario")
	ScreenChrome.style_icon_button(next_scenario_button, "next", "Next Scenario")
	ScreenChrome.set_button_icon(restart_button, "reset")
	ScreenChrome.style_inset_card(principles_card)
	ScreenChrome.style_inset_card(feedback_card)
	ScreenChrome.style_section_label(scenario_heading)
	ScreenChrome.style_section_label(principles_heading)
	ScreenChrome.style_section_label(feedback_heading)

	info_label.add_theme_font_override("font", ScreenChrome.FONT_REGULAR)
	info_label.add_theme_font_size_override("font_size", 14)
	info_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)

	feedback_label.add_theme_font_override("font", ScreenChrome.FONT_SEMIBOLD)
	feedback_label.add_theme_font_size_override("font_size", 13)

	back_button.pressed.connect(func(): get_tree().change_scene_to_file("res://src/ui/MainMenu.tscn"))
	prev_scenario_button.pressed.connect(func(): _step_scenario(-1))
	next_scenario_button.pressed.connect(func(): _step_scenario(1))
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
	info_label.text = "%s\n(%s to play · Goal: %s)\n\n%s" % [
		scenario.get("name", ""),
		scenario.get("perspective", ""),
		scenario.get("outcome", ""),
		"\n\n".join(principles),
	]
	feedback_label.text = "Play a move on the board to check it with Stockfish."
	feedback_label.modulate = Palette.TEXT_MUTED
	_update_scenario_nav_buttons()

func _step_scenario(delta: int) -> void:
	var count := scenario_picker.item_count
	if count == 0:
		return
	var current: int = scenario_picker.selected if scenario_picker.selected >= 0 else 0
	var next_idx := clampi(current + delta, 0, count - 1)
	if next_idx == current:
		return
	scenario_picker.select(next_idx)
	_start_selected_scenario()

func _update_scenario_nav_buttons() -> void:
	var count := scenario_picker.item_count
	var current: int = scenario_picker.selected if scenario_picker.selected >= 0 else 0
	prev_scenario_button.disabled = count <= 1 or current <= 0
	next_scenario_button.disabled = count <= 1 or current >= count - 1

func _on_board_move_made(_move: Dictionary, san: String) -> void:
	var accepted := trainer.attempt_move(san)
	board.load_position(trainer.state.to_fen())
	if accepted:
		feedback_label.text = "Checking with Stockfish..." if engine_ready else "(Engine unavailable — move applied without verification)"
		feedback_label.modulate = Palette.TEXT_MUTED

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
