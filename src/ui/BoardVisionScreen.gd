extends Control

## Module 1 screen: timed (30/60/90/120s) and unlimited coordinate flash &
## color/rank flash drills, using the unified slim top bar + right-hand sidebar
## layout, 1-click setup card over the board, and persistent performance tracking.

enum Mode { COORDINATE, COLOR_RANK }
enum SessionState { SETUP, ACTIVE, FINISHED }

const EMPTY_FEN := "8/8/8/8/8/8/8/8 w - - 0 1"
const MODE_OPTIONS := [
	{"label": "Coordinate Flash", "id": Mode.COORDINATE},
	{"label": "Color / Rank Flash", "id": Mode.COLOR_RANK},
]
const QUEUE_OPTIONS := [
	{"label": "Adaptive Focus (SRS)", "key": "adaptive"},
	{"label": "Random", "key": "random"},
]
const DURATION_OPTIONS := [
	{"label": "30s", "seconds": 30},
	{"label": "60s", "seconds": 60},
	{"label": "90s", "seconds": 90},
	{"label": "120s", "seconds": 120},
	{"label": "No Limit", "seconds": 0},
]
const DEFAULT_DURATION_SECONDS := 60

@onready var header_bg: Panel = %HeaderBg
@onready var screen_title: Label = %ScreenTitle
@onready var back_button: Button = $BackButton
@onready var flip_button: Button = %BoardControls/FlipButton
@onready var coord_toggle: OptionButton = %BoardControls/CoordToggle
@onready var sidebar: PanelContainer = %Sidebar
@onready var perspective_pill: PanelContainer = %PerspectivePill
@onready var perspective_icon: TextureRect = %PerspectiveIcon
@onready var perspective_label: Label = %PerspectiveLabel
@onready var timer_pill: PanelContainer = %TimerPill
@onready var timer_label: Label = %TimerLabel
@onready var prompt_heading: Label = %PromptHeading
@onready var prompt_card: PanelContainer = %PromptCard
@onready var prompt_label: Label = %PromptLabel
@onready var feedback_label: Label = %FeedbackLabel
@onready var stats_heading: Label = %StatsHeading
@onready var stats_grid: GridContainer = %StatsGrid
@onready var active_controls: HBoxContainer = %ActiveControls
@onready var end_session_button: Button = %EndSessionButton
@onready var setup_button: Button = %SetupButton
@onready var history_button: Button = %HistoryButton
@onready var board: BoardView = $BoardView

var drill := BoardVisionDrill.new()
var metrics_store := BoardVisionMetricsStore.new()
var mastery_store := BoardVisionMasteryStore.new()
var mode: int = Mode.COORDINATE
var queue_mode: String = "adaptive"
var duration_limit_sec: int = DEFAULT_DURATION_SECONDS
var session_state: int = SessionState.SETUP
var session_elapsed_sec: float = 0.0
var timer_paused: bool = false
var current_prompt: Dictionary = {}
var prompt_start_ms: int = 0
var last_target_sq: int = -1
var micro_srs_queue: Array = []        # [{sq: int, due_after: int}] within-session retries

# Sidebar stat tiles
var stat_tiles: Dictionary = {}        # key -> {card, title, value}

# Setup card overlay references
var setup_layer: CenterContainer
var mode_buttons: Dictionary = {}      # Mode -> Button
var queue_buttons: Dictionary = {}     # queue_mode -> Button
var duration_buttons: Dictionary = {}  # seconds -> Button
var setup_meta_label: Label
var start_drill_button: Button

# Summary / Performance-over-time modal references
var overlay_backdrop: ColorRect
var overlay_title: Label
var overlay_subtitle: Label
var overlay_best_badge: PanelContainer
var overlay_best_badge_label: Label
var kpi_labels: Array = []
var history_chart: BoardVisionHistoryChart
var heatmap_widget: BoardVisionHeatmap
var heatmap_title_label: Label
var recent_list: VBoxContainer
var play_again_button: Button
var change_settings_button: Button
var close_overlay_button: Button

func _ready() -> void:
	metrics_store.load_history()
	mastery_store.load_data()

	ScreenChrome.style_header_bar(header_bg, screen_title, back_button)
	ScreenChrome.style_board_controls(flip_button, coord_toggle)
	ScreenChrome.style_sidebar_panel(sidebar)
	ScreenChrome.set_button_icon(end_session_button, "stop")
	ScreenChrome.set_button_icon(setup_button, "settings")
	ScreenChrome.set_button_icon(history_button, "history")
	ScreenChrome.style_inset_card(prompt_card)
	ScreenChrome.style_section_label(prompt_heading)
	ScreenChrome.style_section_label(stats_heading)

	prompt_label.add_theme_font_override("font", ScreenChrome.FONT_BOLD)
	prompt_label.add_theme_font_size_override("font_size", 32)
	prompt_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)

	feedback_label.add_theme_font_override("font", ScreenChrome.FONT_SEMIBOLD)
	feedback_label.add_theme_font_size_override("font_size", 13)

	perspective_label.add_theme_font_override("font", ScreenChrome.FONT_MONO_BOLD)
	perspective_label.add_theme_font_size_override("font_size", 11)
	timer_label.add_theme_font_override("font", ScreenChrome.FONT_MONO_BOLD)
	timer_label.add_theme_font_size_override("font_size", 16)

	_build_sidebar_stats()

	back_button.pressed.connect(func(): get_tree().change_scene_to_file("res://src/ui/MainMenu.tscn"))
	history_button.pressed.connect(_on_history_pressed)
	flip_button.pressed.connect(_on_flip_pressed)
	BoardView.populate_coordinate_toggle(coord_toggle)
	coord_toggle.select(coord_toggle.get_item_index(BoardView.CoordinateMode.OFF))
	coord_toggle.item_selected.connect(func(idx): board.set_coordinate_mode(coord_toggle.get_item_id(idx)))

	end_session_button.pressed.connect(_on_end_session_pressed)
	setup_button.pressed.connect(_enter_setup)

	board.moves_enabled = false
	board.load_position(EMPTY_FEN)
	board.set_coordinate_mode(BoardView.CoordinateMode.OFF)
	board.set_show_side_bars(true)
	board.square_clicked.connect(_on_square_clicked)

	_build_setup_card()
	_build_summary_overlay()
	_update_perspective_indicator()
	_enter_setup()

func _build_sidebar_stats() -> void:
	for key_title in [
		["score", "SCORE"],
		["accuracy", "ACCURACY"],
		["reaction", "AVG REACTION"],
		["best", "BEST"],
	]:
		var tile := ScreenChrome.create_stat_tile(key_title[1], "--")
		stats_grid.add_child(tile["card"])
		stat_tiles[key_title[0]] = tile

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if overlay_backdrop.visible:
		if key_event.keycode == KEY_ESCAPE:
			_close_overlay()
		return
	if session_state == SessionState.SETUP and (key_event.keycode == KEY_ENTER or key_event.keycode == KEY_SPACE):
		_start_session()

func _process(delta: float) -> void:
	if session_state != SessionState.ACTIVE or timer_paused:
		return
	session_elapsed_sec += delta
	if duration_limit_sec > 0 and session_elapsed_sec >= float(duration_limit_sec):
		session_elapsed_sec = float(duration_limit_sec)
		_update_timer_display()
		_finish_session()
		return
	_update_timer_display()

func _on_flip_pressed() -> void:
	board.flip_board()
	_update_perspective_indicator()
	if session_state == SessionState.SETUP:
		_refresh_setup_card()

func _on_end_session_pressed() -> void:
	if session_state == SessionState.ACTIVE and drill.total_attempts() > 0:
		_finish_session()
	else:
		_enter_setup()

func _on_history_pressed() -> void:
	if overlay_backdrop.visible:
		_close_overlay()
		return
	if session_state == SessionState.ACTIVE:
		timer_paused = true
	_show_history_overlay()

func _enter_setup() -> void:
	drill.reset()
	session_state = SessionState.SETUP
	session_elapsed_sec = 0.0
	timer_paused = false
	overlay_backdrop.visible = false
	setup_layer.visible = true
	active_controls.visible = false
	prompt_label.text = "Ready"
	feedback_label.text = "Configure your drill and press Start."
	feedback_label.modulate = Palette.TEXT_MUTED
	_update_timer_display()
	_refresh_setup_card()
	_update_stats_panel()

func _start_session() -> void:
	drill.reset()
	micro_srs_queue.clear()
	last_target_sq = -1
	session_state = SessionState.ACTIVE
	session_elapsed_sec = 0.0
	timer_paused = false
	overlay_backdrop.visible = false
	setup_layer.visible = false
	active_controls.visible = true
	feedback_label.text = "Click the target square"
	feedback_label.modulate = Palette.TEXT_MUTED
	_update_timer_display()
	_update_controls_state()
	_update_stats_panel()
	_next_prompt()

func _next_prompt() -> void:
	if mode == Mode.COORDINATE:
		var chosen_sq := _choose_next_coordinate_square()
		last_target_sq = chosen_sq
		current_prompt = {"kind": "coordinate", "target_square": chosen_sq, "text": "Find %s" % ChessBoardState.square_name(chosen_sq)}
		prompt_label.add_theme_font_size_override("font_size", 32)
	else:
		current_prompt = drill.generate_color_rank_prompt()
		prompt_label.add_theme_font_size_override("font_size", 19)
	prompt_label.text = current_prompt["text"]
	prompt_start_ms = Time.get_ticks_msec()

func _choose_next_coordinate_square() -> int:
	# Within-session micro-SRS: decrement counters and surface due retries first
	if queue_mode == "adaptive" and not micro_srs_queue.is_empty():
		var due_idx := -1
		for i in range(micro_srs_queue.size()):
			micro_srs_queue[i]["due_after"] = int(micro_srs_queue[i]["due_after"]) - 1
			if due_idx == -1 and int(micro_srs_queue[i]["due_after"]) <= 0 and int(micro_srs_queue[i]["sq"]) != last_target_sq:
				due_idx = i
		if due_idx != -1:
			var sq := int(micro_srs_queue[due_idx]["sq"])
			micro_srs_queue.remove_at(due_idx)
			return sq

	if queue_mode == "adaptive":
		return mastery_store.pick_adaptive_square(_perspective_key(), last_target_sq)

	var rsq := randi() % 64
	if rsq == last_target_sq:
		rsq = (rsq + 1 + randi() % 63) % 64
	return rsq

func _perspective_key() -> String:
	return "white" if board.board_is_white_at_bottom else "black"

func _on_square_clicked(sq: int) -> void:
	if overlay_backdrop.visible or session_state != SessionState.ACTIVE:
		return

	var elapsed := maxf(0.01, (Time.get_ticks_msec() - prompt_start_ms) / 1000.0)
	var correct: bool
	if mode == Mode.COORDINATE:
		correct = drill.answer_coordinate_prompt(current_prompt, sq, elapsed)
		var target_sq := int(current_prompt["target_square"])
		mastery_store.record_attempt(_perspective_key(), target_sq, correct, elapsed)
		if not correct and queue_mode == "adaptive":
			# Schedule a within-session micro-SRS retry 3-5 prompts later
			var already_queued := false
			for item in micro_srs_queue:
				if int(item["sq"]) == target_sq:
					already_queued = true
					break
			if not already_queued:
				micro_srs_queue.append({"sq": target_sq, "due_after": 3 + (randi() % 3)})
	else:
		correct = drill.answer_color_rank_prompt(current_prompt, sq, elapsed)
		mastery_store.record_attempt(_perspective_key(), sq, correct, elapsed)

	if correct:
		feedback_label.text = "Correct! (%.2fs)" % elapsed
		feedback_label.modulate = Palette.AI_EMERALD
	else:
		feedback_label.text = "Not quite — that was %s (%.2fs)" % [ChessBoardState.square_name(sq), elapsed]
		feedback_label.modulate = Palette.BLUNDER_RED

	_update_stats_panel()
	_update_controls_state()
	_next_prompt()

func _finish_session() -> void:
	session_state = SessionState.FINISHED
	timer_paused = false
	_update_controls_state()

	var mode_key := _mode_key()
	var prev_best := metrics_store.personal_best_correct(mode_key, duration_limit_sec, queue_mode)
	var prev_count := metrics_store.filter_sessions(mode_key, duration_limit_sec, queue_mode).size()
	var summary := drill.build_session_summary(
		mode_key,
		duration_limit_sec,
		session_elapsed_sec,
		_perspective_key(),
		board.coordinate_mode != BoardView.CoordinateMode.OFF
	)
	summary["queue_mode"] = queue_mode

	var is_new_best := false
	if drill.total_attempts() > 0:
		metrics_store.record_session(summary)
		mastery_store.save_data()
		is_new_best = prev_count > 0 and int(summary["correct"]) > prev_best

	_update_stats_panel()
	_show_session_summary_overlay(summary, is_new_best)

func _mode_key() -> String:
	return "coordinate" if mode == Mode.COORDINATE else "color_rank"

func _mode_display_name(key: String) -> String:
	return "Coordinate Flash" if key == "coordinate" else "Color / Rank Flash"

func _duration_display_name(seconds: int) -> String:
	return "No Limit" if seconds <= 0 else "%ds" % seconds

func _format_clock(seconds: float) -> String:
	var whole := maxi(0, int(ceil(seconds)))
	var mins := whole / 60
	var secs := whole % 60
	return "%02d:%02d" % [mins, secs]

func _update_timer_display() -> void:
	var accent := Palette.TEXT_MUTED
	var border_col := Palette.RAISED_BORDER
	var bg_col := Palette.SURFACE_ELEVATED

	if duration_limit_sec <= 0:
		timer_label.text = "∞  %s" % _format_clock(floor(session_elapsed_sec))
		if session_state == SessionState.ACTIVE:
			accent = Palette.TACTICAL_BLUE
			border_col = Palette.with_alpha(Palette.TACTICAL_BLUE, 0.45)
	else:
		var remaining := maxf(0.0, float(duration_limit_sec) - session_elapsed_sec)
		timer_label.text = _format_clock(remaining)
		if session_state == SessionState.ACTIVE:
			if remaining <= 5.0:
				accent = Palette.BLUNDER_RED
				border_col = Palette.with_alpha(Palette.BLUNDER_RED, 0.7)
				bg_col = Palette.with_alpha(Palette.BLUNDER_RED, 0.14)
			elif remaining <= 10.0:
				accent = Palette.GOLD_WARNING
				border_col = Palette.with_alpha(Palette.GOLD_WARNING, 0.65)
				bg_col = Palette.with_alpha(Palette.GOLD_WARNING, 0.12)
			else:
				accent = Palette.AI_EMERALD
				border_col = Palette.with_alpha(Palette.AI_EMERALD, 0.45)

	timer_label.add_theme_color_override("font_color", accent)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	timer_pill.add_theme_stylebox_override("panel", sb)

func _update_controls_state() -> void:
	end_session_button.disabled = (session_state == SessionState.ACTIVE and drill.total_attempts() == 0)

func _update_stats_panel() -> void:
	var attempts := drill.total_attempts()
	var correct := drill.total_correct()
	var best := metrics_store.personal_best_correct(_mode_key(), duration_limit_sec, queue_mode)

	(stat_tiles["score"]["value"] as Label).text = "%d / %d" % [correct, attempts]
	(stat_tiles["score"]["value"] as Label).add_theme_color_override("font_color", Palette.AI_EMERALD if correct > 0 else Palette.TEXT_PRIMARY)

	(stat_tiles["accuracy"]["value"] as Label).text = "--" if attempts == 0 else "%d%%" % int(round(drill.overall_accuracy() * 100.0))
	(stat_tiles["accuracy"]["value"] as Label).add_theme_color_override("font_color", Palette.TACTICAL_BLUE if attempts > 0 else Palette.TEXT_MUTED)

	(stat_tiles["reaction"]["value"] as Label).text = "--" if attempts == 0 else "%.2fs" % drill.average_reaction_time()
	(stat_tiles["best"]["title"] as Label).text = "BEST (%s)" % _duration_display_name(duration_limit_sec).to_upper()
	(stat_tiles["best"]["value"] as Label).text = "--" if best == 0 else "%d" % best
	(stat_tiles["best"]["value"] as Label).add_theme_color_override("font_color", Palette.GOLD_WARNING if best > 0 else Palette.TEXT_MUTED)

func _update_perspective_indicator() -> void:
	var white_bottom := board.board_is_white_at_bottom
	perspective_icon.texture = BoardView.PIECE_TEXTURES[6 if white_bottom else -6]
	perspective_label.text = "WHITE'S VIEW" if white_bottom else "BLACK'S VIEW"

	var sb := StyleBoxFlat.new()
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	if white_bottom:
		sb.bg_color = Palette.with_alpha(Palette.TEXT_PRIMARY, 0.10)
		sb.border_color = Palette.with_alpha(Palette.TEXT_PRIMARY, 0.35)
		perspective_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
	else:
		sb.bg_color = Palette.SURFACE_ELEVATED
		sb.border_color = Palette.with_alpha(Palette.TEXT_MUTED, 0.40)
		perspective_label.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	perspective_pill.add_theme_stylebox_override("panel", sb)

## --- Setup Card (centered over the board column) ---

func _build_setup_card() -> void:
	setup_layer = CenterContainer.new()
	setup_layer.name = "SetupLayer"
	setup_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	setup_layer.offset_left = 24.0
	setup_layer.offset_top = 74.0
	setup_layer.offset_right = -420.0
	setup_layer.offset_bottom = -20.0
	setup_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(setup_layer)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(520, 0)
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = Palette.with_alpha(Palette.SURFACE_CARD, 0.96)
	card_sb.border_color = Palette.with_alpha(Palette.AI_EMERALD, 0.45)
	card_sb.set_border_width_all(1)
	card_sb.set_corner_radius_all(16)
	card_sb.shadow_color = Color(0, 0, 0, 0.55)
	card_sb.shadow_size = 24
	card_sb.content_margin_left = 28
	card_sb.content_margin_right = 28
	card_sb.content_margin_top = 26
	card_sb.content_margin_bottom = 24
	card.add_theme_stylebox_override("panel", card_sb)
	setup_layer.add_child(card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	card.add_child(col)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 4)
	col.add_child(title_box)

	var title := Label.new()
	title.text = "Board Vision Drill"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", ScreenChrome.FONT_BOLD)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Pick your drill mode and duration, then press Start."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_override("font", ScreenChrome.FONT_REGULAR)
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	title_box.add_child(subtitle)

	var mode_section := VBoxContainer.new()
	mode_section.add_theme_constant_override("separation", 8)
	col.add_child(mode_section)

	var mode_heading := Label.new()
	mode_heading.text = "DRILL MODE"
	ScreenChrome.style_section_label(mode_heading)
	mode_section.add_child(mode_heading)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	mode_section.add_child(mode_row)

	for opt in MODE_OPTIONS:
		var opt_id: int = opt["id"]
		var btn := Button.new()
		btn.text = opt["label"]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 40)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.pressed.connect(func(): _select_mode(opt_id))
		mode_row.add_child(btn)
		mode_buttons[opt_id] = btn

	var dur_section := VBoxContainer.new()
	dur_section.add_theme_constant_override("separation", 8)
	col.add_child(dur_section)

	var queue_section := VBoxContainer.new()
	queue_section.add_theme_constant_override("separation", 8)
	col.add_child(queue_section)

	var queue_heading := Label.new()
	queue_heading.text = "PRACTICE FOCUS"
	ScreenChrome.style_section_label(queue_heading)
	queue_section.add_child(queue_heading)

	var queue_row := HBoxContainer.new()
	queue_row.add_theme_constant_override("separation", 10)
	queue_section.add_child(queue_row)

	for opt in QUEUE_OPTIONS:
		var qkey: String = opt["key"]
		var btn := Button.new()
		btn.text = opt["label"]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 38)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.pressed.connect(func(): _select_queue_mode(qkey))
		queue_row.add_child(btn)
		queue_buttons[qkey] = btn

	var dur_heading := Label.new()
	dur_heading.text = "TIME LIMIT"
	ScreenChrome.style_section_label(dur_heading)
	dur_section.add_child(dur_heading)

	var dur_row := HBoxContainer.new()
	dur_row.add_theme_constant_override("separation", 8)
	dur_section.add_child(dur_row)

	for opt in DURATION_OPTIONS:
		var secs: int = opt["seconds"]
		var btn := Button.new()
		btn.text = opt["label"]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 40)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.pressed.connect(func(): _select_duration(secs))
		dur_row.add_child(btn)
		duration_buttons[secs] = btn

	setup_meta_label = Label.new()
	setup_meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	setup_meta_label.add_theme_font_override("font", ScreenChrome.FONT_MONO)
	setup_meta_label.add_theme_font_size_override("font_size", 12)
	setup_meta_label.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	col.add_child(setup_meta_label)

	start_drill_button = Button.new()
	start_drill_button.text = "Start Drill"
	start_drill_button.custom_minimum_size = Vector2(0, 46)
	start_drill_button.pressed.connect(_start_session)
	ScreenChrome.style_primary_button(start_drill_button, 15)
	ScreenChrome.set_button_icon(start_drill_button, "play", true)
	col.add_child(start_drill_button)

	var tip := Label.new()
	tip.text = "Press Space / Enter to start  ·  Flip board or toggle coordinates anytime"
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_override("font", ScreenChrome.FONT_REGULAR)
	tip.add_theme_font_size_override("font_size", 11)
	tip.add_theme_color_override("font_color", Palette.with_alpha(Palette.TEXT_MUTED, 0.7))
	col.add_child(tip)

func _select_mode(new_mode: int) -> void:
	mode = new_mode
	_refresh_setup_card()
	_update_stats_panel()

func _select_queue_mode(new_qmode: String) -> void:
	queue_mode = new_qmode
	_refresh_setup_card()
	_update_stats_panel()

func _select_duration(seconds: int) -> void:
	duration_limit_sec = seconds
	_update_timer_display()
	_refresh_setup_card()
	_update_stats_panel()

func _refresh_setup_card() -> void:
	for opt_id in mode_buttons:
		_style_chip_button(mode_buttons[opt_id], opt_id == mode)
	for qkey in queue_buttons:
		_style_chip_button(queue_buttons[qkey], qkey == queue_mode)
	for secs in duration_buttons:
		_style_chip_button(duration_buttons[secs], secs == duration_limit_sec)

	var agg := metrics_store.aggregate_stats(_mode_key(), duration_limit_sec, queue_mode)
	var count := int(agg["session_count"])
	var weak_count := mastery_store.weak_square_count(_perspective_key())
	var q_label := "Adaptive Focus" if queue_mode == "adaptive" else "Random"
	if count == 0:
		var weak_note := "  ·  %d weak sq" % weak_count if weak_count > 0 else ""
		setup_meta_label.text = "%s · %s · %s%s" % [
			_mode_display_name(_mode_key()),
			q_label,
			_duration_display_name(duration_limit_sec),
			weak_note,
		]
	else:
		setup_meta_label.text = "Best (%s): %d  ·  Avg acc: %.0f%%  ·  %d weak sq  ·  %d %s" % [
			q_label,
			int(agg["best_correct"]),
			float(agg["avg_accuracy"]),
			weak_count,
			count,
			"session" if count == 1 else "sessions",
		]

func _style_chip_button(btn: Button, selected: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	if selected:
		sb.bg_color = Palette.with_alpha(Palette.AI_EMERALD, 0.22)
		sb.border_color = Palette.AI_EMERALD
		btn.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
		btn.add_theme_color_override("font_hover_color", Palette.TEXT_PRIMARY)
		btn.add_theme_font_override("font", ScreenChrome.FONT_BOLD)
	else:
		sb.bg_color = Palette.SURFACE_ELEVATED
		sb.border_color = Palette.RAISED_BORDER
		btn.add_theme_color_override("font_color", Palette.TEXT_MUTED)
		btn.add_theme_color_override("font_hover_color", Palette.TEXT_PRIMARY)
		btn.add_theme_font_override("font", ScreenChrome.FONT_SEMIBOLD)

	var hover_sb: StyleBoxFlat = sb.duplicate()
	if not selected:
		hover_sb.border_color = Palette.with_alpha(Palette.AI_EMERALD, 0.55)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_font_size_override("font_size", 13)

## --- End-of-session summary & performance-over-time overlay ---

func _build_summary_overlay() -> void:
	overlay_backdrop = ColorRect.new()
	overlay_backdrop.name = "SummaryOverlay"
	overlay_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_backdrop.color = Color(0.04, 0.06, 0.04, 0.78)
	overlay_backdrop.visible = false
	add_child(overlay_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_backdrop.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(780, 540)
	ScreenChrome.style_sidebar_panel(card)
	center.add_child(card)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 16)
	card.add_child(root_box)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 12)
	root_box.add_child(header_row)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	header_row.add_child(title_col)

	overlay_title = Label.new()
	overlay_title.add_theme_font_override("font", ScreenChrome.FONT_BOLD)
	overlay_title.add_theme_font_size_override("font_size", 22)
	overlay_title.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
	title_col.add_child(overlay_title)

	overlay_subtitle = Label.new()
	overlay_subtitle.add_theme_font_override("font", ScreenChrome.FONT_REGULAR)
	overlay_subtitle.add_theme_font_size_override("font_size", 13)
	overlay_subtitle.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	title_col.add_child(overlay_subtitle)

	overlay_best_badge = PanelContainer.new()
	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = Palette.with_alpha(Palette.GOLD_WARNING, 0.16)
	badge_sb.border_color = Palette.with_alpha(Palette.GOLD_WARNING, 0.65)
	badge_sb.set_border_width_all(1)
	badge_sb.set_corner_radius_all(14)
	badge_sb.content_margin_left = 12
	badge_sb.content_margin_right = 12
	badge_sb.content_margin_top = 4
	badge_sb.content_margin_bottom = 4
	overlay_best_badge.add_theme_stylebox_override("panel", badge_sb)
	overlay_best_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	overlay_best_badge.visible = false
	header_row.add_child(overlay_best_badge)

	overlay_best_badge_label = Label.new()
	overlay_best_badge_label.text = "NEW PERSONAL BEST"
	overlay_best_badge_label.add_theme_font_override("font", ScreenChrome.FONT_MONO_BOLD)
	overlay_best_badge_label.add_theme_font_size_override("font_size", 11)
	overlay_best_badge_label.add_theme_color_override("font_color", Palette.GOLD_WARNING)
	overlay_best_badge.add_child(overlay_best_badge_label)

	var kpi_row := HBoxContainer.new()
	kpi_row.add_theme_constant_override("separation", 12)
	root_box.add_child(kpi_row)

	kpi_labels.clear()
	for i in range(4):
		var tile := ScreenChrome.create_stat_tile("--", "--")
		kpi_row.add_child(tile["card"])
		kpi_labels.append(tile)

	var visuals_row := HBoxContainer.new()
	visuals_row.add_theme_constant_override("separation", 18)
	root_box.add_child(visuals_row)

	var chart_col := VBoxContainer.new()
	chart_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart_col.add_theme_constant_override("separation", 6)
	visuals_row.add_child(chart_col)

	var chart_header := HBoxContainer.new()
	chart_col.add_child(chart_header)

	var chart_title := Label.new()
	chart_title.text = "PERFORMANCE OVER TIME"
	chart_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ScreenChrome.style_section_label(chart_title)
	chart_header.add_child(chart_title)

	var legend_pace := Label.new()
	legend_pace.text = "● Pace  "
	legend_pace.add_theme_font_override("font", ScreenChrome.FONT_MONO)
	legend_pace.add_theme_font_size_override("font_size", 10)
	legend_pace.add_theme_color_override("font_color", Palette.AI_EMERALD)
	chart_header.add_child(legend_pace)

	var legend_acc := Label.new()
	legend_acc.text = "● Acc%"
	legend_acc.add_theme_font_override("font", ScreenChrome.FONT_MONO)
	legend_acc.add_theme_font_size_override("font_size", 10)
	legend_acc.add_theme_color_override("font_color", Palette.TACTICAL_BLUE)
	chart_header.add_child(legend_acc)

	history_chart = BoardVisionHistoryChart.new()
	history_chart.custom_minimum_size = Vector2(0, 175)
	chart_col.add_child(history_chart)

	var heatmap_col := VBoxContainer.new()
	heatmap_col.custom_minimum_size = Vector2(195, 0)
	heatmap_col.add_theme_constant_override("separation", 6)
	visuals_row.add_child(heatmap_col)

	heatmap_title_label = Label.new()
	heatmap_title_label.text = "SQUARE HEATMAP"
	ScreenChrome.style_section_label(heatmap_title_label)
	heatmap_col.add_child(heatmap_title_label)

	heatmap_widget = BoardVisionHeatmap.new()
	heatmap_widget.custom_minimum_size = Vector2(180, 175)
	heatmap_col.add_child(heatmap_widget)

	var recent_title := Label.new()
	recent_title.text = "RECENT SESSIONS"
	ScreenChrome.style_section_label(recent_title)
	root_box.add_child(recent_title)

	recent_list = VBoxContainer.new()
	recent_list.add_theme_constant_override("separation", 4)
	root_box.add_child(recent_list)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 10)
	root_box.add_child(footer)

	close_overlay_button = Button.new()
	close_overlay_button.text = "Close"
	close_overlay_button.custom_minimum_size = Vector2(100, 38)
	close_overlay_button.pressed.connect(_close_overlay)
	ScreenChrome.set_button_icon(close_overlay_button, "close")
	footer.add_child(close_overlay_button)

	change_settings_button = Button.new()
	change_settings_button.text = "Change Settings"
	change_settings_button.custom_minimum_size = Vector2(165, 38)
	change_settings_button.pressed.connect(_enter_setup)
	ScreenChrome.set_button_icon(change_settings_button, "settings")
	footer.add_child(change_settings_button)

	play_again_button = Button.new()
	play_again_button.text = "Play Again"
	play_again_button.custom_minimum_size = Vector2(140, 38)
	play_again_button.pressed.connect(_start_session)
	ScreenChrome.style_primary_button(play_again_button)
	ScreenChrome.set_button_icon(play_again_button, "play", true)
	footer.add_child(play_again_button)

func _show_session_summary_overlay(summary: Dictionary, is_new_best: bool) -> void:
	var mode_key := str(summary.get("mode", _mode_key()))
	var dur_sec := int(summary.get("duration_limit_sec", duration_limit_sec))
	var qmode := str(summary.get("queue_mode", queue_mode))
	var q_label := "Adaptive Focus" if qmode == "adaptive" else "Random"

	overlay_title.text = "Session Complete"
	overlay_subtitle.text = "%s  ·  %s  ·  %s  ·  %.1fs elapsed" % [
		_mode_display_name(mode_key),
		q_label,
		_duration_display_name(dur_sec),
		float(summary.get("elapsed_sec", 0.0)),
	]
	overlay_best_badge.visible = is_new_best

	_set_kpi(0, "SCORE", "%d / %d" % [int(summary.get("correct", 0)), int(summary.get("attempts", 0))], Palette.AI_EMERALD)
	_set_kpi(1, "ACCURACY", "%.0f%%" % float(summary.get("accuracy", 0.0)), Palette.TACTICAL_BLUE)
	_set_kpi(2, "AVG REACTION", "%.2fs" % float(summary.get("avg_reaction_sec", 0.0)), Palette.TEXT_PRIMARY)
	_set_kpi(3, "PACE", "%.1f / min" % float(summary.get("correct_per_min", 0.0)), Palette.GOLD_WARNING)

	history_chart.set_sessions(metrics_store.recent_sessions(mode_key, dur_sec, 12, qmode))
	heatmap_title_label.text = "HEATMAP (%s)" % ("WHITE" if _perspective_key() == "white" else "BLACK")
	heatmap_widget.set_data(mastery_store, _perspective_key())
	_populate_recent_list(metrics_store.recent_sessions(mode_key, dur_sec, 5, qmode))

	close_overlay_button.visible = false
	change_settings_button.visible = true
	play_again_button.visible = true
	overlay_backdrop.visible = true

func _show_history_overlay() -> void:
	var mode_key := _mode_key()
	var agg := metrics_store.aggregate_stats(mode_key, duration_limit_sec, queue_mode)
	var session_count := int(agg["session_count"])
	var q_label := "Adaptive Focus" if queue_mode == "adaptive" else "Random"

	overlay_title.text = "Performance Over Time"
	overlay_subtitle.text = "%s  ·  %s  ·  %s  ·  %d recorded %s" % [
		_mode_display_name(mode_key),
		q_label,
		_duration_display_name(duration_limit_sec),
		session_count,
		"session" if session_count == 1 else "sessions",
	]
	overlay_best_badge.visible = false

	_set_kpi(0, "BEST SCORE", "--" if session_count == 0 else "%d" % int(agg["best_correct"]), Palette.AI_EMERALD)
	_set_kpi(1, "AVG ACCURACY", "--" if session_count == 0 else "%.0f%%" % float(agg["avg_accuracy"]), Palette.TACTICAL_BLUE)
	_set_kpi(2, "AVG REACTION", "--" if session_count == 0 else "%.2fs" % float(agg["avg_reaction_sec"]), Palette.TEXT_PRIMARY)
	_set_kpi(3, "BEST PACE", "--" if session_count == 0 else "%.1f / min" % float(agg["best_cpm"]), Palette.GOLD_WARNING)

	history_chart.set_sessions(metrics_store.recent_sessions(mode_key, duration_limit_sec, 12, queue_mode))
	heatmap_title_label.text = "HEATMAP (%s)" % ("WHITE" if _perspective_key() == "white" else "BLACK")
	heatmap_widget.set_data(mastery_store, _perspective_key())
	_populate_recent_list(metrics_store.recent_sessions(mode_key, duration_limit_sec, 5, queue_mode))

	close_overlay_button.visible = true
	change_settings_button.visible = false
	play_again_button.visible = false
	overlay_backdrop.visible = true

func _set_kpi(index: int, title: String, value: String, value_color: Color) -> void:
	var item: Dictionary = kpi_labels[index]
	(item["title"] as Label).text = title
	var val_lbl := item["value"] as Label
	val_lbl.text = value
	val_lbl.add_theme_color_override("font_color", value_color)

func _populate_recent_list(items: Array) -> void:
	for child in recent_list.get_children():
		child.queue_free()

	if items.is_empty():
		var empty := Label.new()
		empty.text = "No sessions recorded yet for this mode & duration."
		empty.add_theme_font_override("font", ScreenChrome.FONT_REGULAR)
		empty.add_theme_font_size_override("font_size", 12)
		empty.add_theme_color_override("font_color", Palette.TEXT_MUTED)
		recent_list.add_child(empty)
		return

	for i in range(items.size() - 1, -1, -1):
		var s: Dictionary = items[i]
		var date_str := ScreenChrome.format_session_timestamp(s)
		var row := Label.new()
		row.text = "%s   ·   Score %d/%d   ·   %.0f%%   ·   %.2fs avg   ·   %.1f/min" % [
			date_str,
			int(s.get("correct", 0)),
			int(s.get("attempts", 0)),
			float(s.get("accuracy", 0.0)),
			float(s.get("avg_reaction_sec", 0.0)),
			float(s.get("correct_per_min", 0.0)),
		]
		var raw_iso := str(s.get("date_iso", ""))
		if raw_iso != "":
			row.tooltip_text = raw_iso
			row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_theme_font_override("font", ScreenChrome.FONT_MONO)
		row.add_theme_font_size_override("font_size", 11)
		row.add_theme_color_override("font_color", Palette.TEXT_PRIMARY if i == items.size() - 1 else Palette.TEXT_MUTED)
		recent_list.add_child(row)

func _close_overlay() -> void:
	overlay_backdrop.visible = false
	if session_state == SessionState.ACTIVE:
		timer_paused = false
		prompt_start_ms = Time.get_ticks_msec()
