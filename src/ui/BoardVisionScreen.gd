extends Control

## Module 1 screen: timed (30/60/90/120s) and unlimited coordinate flash &
## color/rank flash drills, with a clean setup-card workflow (1-click mode and
## duration pills + explicit Start Drill), end-of-session stats, and persistent
## performance-over-time tracking.

enum Mode { COORDINATE, COLOR_RANK }
enum SessionState { SETUP, ACTIVE, FINISHED }

const EMPTY_FEN := "8/8/8/8/8/8/8/8 w - - 0 1"
const MODE_OPTIONS := [
	{"label": "Coordinate Flash", "id": Mode.COORDINATE},
	{"label": "Color / Rank Flash", "id": Mode.COLOR_RANK},
]
const DURATION_OPTIONS := [
	{"label": "30s", "seconds": 30},
	{"label": "60s", "seconds": 60},
	{"label": "90s", "seconds": 90},
	{"label": "120s", "seconds": 120},
	{"label": "No Limit", "seconds": 0},
]
const DEFAULT_DURATION_SECONDS := 60

const FONT_REGULAR: Font = preload("res://assets/theme/JakartaRegular.tres")
const FONT_SEMIBOLD: Font = preload("res://assets/theme/JakartaSemiBold.tres")
const FONT_BOLD: Font = preload("res://assets/theme/JakartaBold.tres")
const FONT_MONO: Font = preload("res://assets/theme/SpaceMonoRegular.tres")
const FONT_MONO_BOLD: Font = preload("res://assets/theme/SpaceMonoBold.tres")

@onready var back_button: Button = $BackButton
@onready var history_button: Button = %HistoryButton
@onready var flip_button: Button = %BoardControls/FlipButton
@onready var coord_toggle: OptionButton = %BoardControls/CoordToggle
@onready var perspective_pill: PanelContainer = %PerspectivePill
@onready var perspective_icon: TextureRect = %PerspectiveIcon
@onready var perspective_label: Label = %PerspectiveLabel
@onready var active_controls: HBoxContainer = %ActiveControls
@onready var end_session_button: Button = %EndSessionButton
@onready var setup_button: Button = %SetupButton
@onready var timer_pill: PanelContainer = %TimerPill
@onready var timer_label: Label = %TimerLabel
@onready var prompt_label: Label = $PromptLabel
@onready var feedback_label: Label = $FeedbackLabel
@onready var stats_label: Label = $StatsLabel
@onready var board: BoardView = $BoardView

var drill := BoardVisionDrill.new()
var metrics_store := BoardVisionMetricsStore.new()
var mode: int = Mode.COORDINATE
var duration_limit_sec: int = DEFAULT_DURATION_SECONDS
var session_state: int = SessionState.SETUP
var session_elapsed_sec: float = 0.0
var timer_paused: bool = false
var current_prompt: Dictionary = {}
var prompt_start_ms: int = 0

# Setup card overlay references
var setup_layer: CenterContainer
var mode_buttons: Dictionary = {}      # Mode -> Button
var duration_buttons: Dictionary = {}  # seconds -> Button
var setup_meta_label: Label
var start_drill_button: Button

# Summary / Performance-over-time modal references
var overlay_backdrop: ColorRect
var overlay_title: Label
var overlay_subtitle: Label
var overlay_best_badge: PanelContainer
var overlay_best_badge_label: Label
var kpi_labels: Array = []             # [{title: Label, value: Label}]
var history_chart: BoardVisionHistoryChart
var recent_list: VBoxContainer
var play_again_button: Button
var change_settings_button: Button
var close_overlay_button: Button

func _ready() -> void:
	metrics_store.load_history()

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

	perspective_label.add_theme_font_override("font", FONT_MONO_BOLD)
	perspective_label.add_theme_font_size_override("font_size", 11)
	timer_label.add_theme_font_override("font", FONT_MONO_BOLD)
	timer_label.add_theme_font_size_override("font_size", 16)

	_build_setup_card()
	_build_summary_overlay()
	_update_perspective_indicator()
	_enter_setup()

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
	timer_pill.visible = false
	prompt_label.text = ""
	feedback_label.text = ""
	_refresh_setup_card()
	_update_stats_bar()

func _start_session() -> void:
	drill.reset()
	session_state = SessionState.ACTIVE
	session_elapsed_sec = 0.0
	timer_paused = false
	overlay_backdrop.visible = false
	setup_layer.visible = false
	active_controls.visible = true
	timer_pill.visible = true
	feedback_label.text = ""
	_update_timer_display()
	_update_controls_state()
	_update_stats_bar()
	_next_prompt()

func _next_prompt() -> void:
	if mode == Mode.COORDINATE:
		current_prompt = drill.generate_coordinate_prompt()
	else:
		current_prompt = drill.generate_color_rank_prompt()
	prompt_label.text = current_prompt["text"]
	prompt_start_ms = Time.get_ticks_msec()

func _on_square_clicked(sq: int) -> void:
	if overlay_backdrop.visible or session_state != SessionState.ACTIVE:
		return

	var elapsed := maxf(0.01, (Time.get_ticks_msec() - prompt_start_ms) / 1000.0)
	var correct: bool
	if mode == Mode.COORDINATE:
		correct = drill.answer_coordinate_prompt(current_prompt, sq, elapsed)
	else:
		correct = drill.answer_color_rank_prompt(current_prompt, sq, elapsed)

	if correct:
		feedback_label.text = "Correct! (%.2fs)" % elapsed
		feedback_label.modulate = Palette.AI_EMERALD
	else:
		feedback_label.text = "Not quite — that was %s (%.2fs)" % [ChessBoardState.square_name(sq), elapsed]
		feedback_label.modulate = Palette.BLUNDER_RED

	_update_stats_bar()
	_update_controls_state()
	_next_prompt()

func _finish_session() -> void:
	session_state = SessionState.FINISHED
	timer_paused = false
	_update_controls_state()

	var mode_key := _mode_key()
	var prev_best := metrics_store.personal_best_correct(mode_key, duration_limit_sec)
	var prev_count := metrics_store.filter_sessions(mode_key, duration_limit_sec).size()
	var summary := drill.build_session_summary(
		mode_key,
		duration_limit_sec,
		session_elapsed_sec,
		"white" if board.board_is_white_at_bottom else "black",
		board.coordinate_mode != BoardView.CoordinateMode.OFF
	)

	var is_new_best := false
	if drill.total_attempts() > 0:
		metrics_store.record_session(summary)
		is_new_best = prev_count > 0 and int(summary["correct"]) > prev_best

	_update_stats_bar()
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
	var accent := Palette.TEXT_PRIMARY
	var border_col := Palette.RAISED_BORDER
	var bg_col := Palette.SURFACE_CARD

	if duration_limit_sec <= 0:
		timer_label.text = "∞  %s" % _format_clock(floor(session_elapsed_sec))
		accent = Palette.TACTICAL_BLUE
		border_col = Palette.with_alpha(Palette.TACTICAL_BLUE, 0.45)
	else:
		var remaining := maxf(0.0, float(duration_limit_sec) - session_elapsed_sec)
		timer_label.text = _format_clock(remaining)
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
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	timer_pill.add_theme_stylebox_override("panel", sb)

func _update_controls_state() -> void:
	end_session_button.disabled = (session_state == SessionState.ACTIVE and drill.total_attempts() == 0)

func _update_stats_bar() -> void:
	var attempts := drill.total_attempts()
	var correct := drill.total_correct()
	var acc_text := "--" if attempts == 0 else "%d%%" % int(round(drill.overall_accuracy() * 100.0))
	var react_text := "--" if attempts == 0 else "%.2fs" % drill.average_reaction_time()
	var best := metrics_store.personal_best_correct(_mode_key(), duration_limit_sec)
	var best_text := "--" if best == 0 else "%d" % best
	stats_label.text = "Score: %d/%d   Accuracy: %s   Avg reaction: %s   Best (%s): %s" % [
		correct,
		attempts,
		acc_text,
		react_text,
		_duration_display_name(duration_limit_sec),
		best_text,
	]

func _update_perspective_indicator() -> void:
	var white_bottom := board.board_is_white_at_bottom
	perspective_icon.texture = BoardView.PIECE_TEXTURES[6 if white_bottom else -6]
	perspective_label.text = "WHITE'S VIEW" if white_bottom else "BLACK'S VIEW"

	var sb := StyleBoxFlat.new()
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	if white_bottom:
		sb.bg_color = Palette.with_alpha(Palette.TEXT_PRIMARY, 0.10)
		sb.border_color = Palette.with_alpha(Palette.TEXT_PRIMARY, 0.35)
		perspective_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
	else:
		sb.bg_color = Palette.with_alpha(Palette.SURFACE_CARD, 0.90)
		sb.border_color = Palette.with_alpha(Palette.TEXT_MUTED, 0.40)
		perspective_label.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	perspective_pill.add_theme_stylebox_override("panel", sb)

## --- Setup Card (1-click Mode & Duration selector + Start Drill) ---

func _build_setup_card() -> void:
	setup_layer = CenterContainer.new()
	setup_layer.name = "SetupLayer"
	setup_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	setup_layer.offset_top = 72.0
	setup_layer.offset_bottom = -42.0
	setup_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(setup_layer)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 0)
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

	# Title + subtitle
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 4)
	col.add_child(title_box)

	var title := Label.new()
	title.text = "Board Vision Drill"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FONT_BOLD)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Pick your drill mode and duration, then press Start."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_override("font", FONT_REGULAR)
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	title_box.add_child(subtitle)

	# Mode pills
	var mode_section := VBoxContainer.new()
	mode_section.add_theme_constant_override("separation", 8)
	col.add_child(mode_section)

	var mode_heading := Label.new()
	mode_heading.text = "DRILL MODE"
	mode_heading.add_theme_font_override("font", FONT_MONO_BOLD)
	mode_heading.add_theme_font_size_override("font_size", 11)
	mode_heading.add_theme_color_override("font_color", Palette.TEXT_MUTED)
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

	# Duration pills
	var dur_section := VBoxContainer.new()
	dur_section.add_theme_constant_override("separation", 8)
	col.add_child(dur_section)

	var dur_heading := Label.new()
	dur_heading.text = "TIME LIMIT"
	dur_heading.add_theme_font_override("font", FONT_MONO_BOLD)
	dur_heading.add_theme_font_size_override("font_size", 11)
	dur_heading.add_theme_color_override("font_color", Palette.TEXT_MUTED)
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

	# Personal best / sessions summary line
	setup_meta_label = Label.new()
	setup_meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	setup_meta_label.add_theme_font_override("font", FONT_MONO)
	setup_meta_label.add_theme_font_size_override("font_size", 12)
	setup_meta_label.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	col.add_child(setup_meta_label)

	# Primary Start Drill button
	start_drill_button = Button.new()
	start_drill_button.text = "Start Drill  →"
	start_drill_button.custom_minimum_size = Vector2(0, 46)
	start_drill_button.focus_mode = Control.FOCUS_NONE
	start_drill_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	start_drill_button.pressed.connect(_start_session)
	_style_primary_button(start_drill_button)
	col.add_child(start_drill_button)

	# Subtle tip
	var tip := Label.new()
	tip.text = "Press Space / Enter to start  ·  Flip board or toggle coordinates anytime"
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_override("font", FONT_REGULAR)
	tip.add_theme_font_size_override("font_size", 11)
	tip.add_theme_color_override("font_color", Palette.with_alpha(Palette.TEXT_MUTED, 0.7))
	col.add_child(tip)

func _select_mode(new_mode: int) -> void:
	mode = new_mode
	_refresh_setup_card()
	_update_stats_bar()

func _select_duration(seconds: int) -> void:
	duration_limit_sec = seconds
	_refresh_setup_card()
	_update_stats_bar()

func _refresh_setup_card() -> void:
	for opt_id in mode_buttons:
		_style_chip_button(mode_buttons[opt_id], opt_id == mode)
	for secs in duration_buttons:
		_style_chip_button(duration_buttons[secs], secs == duration_limit_sec)

	var agg := metrics_store.aggregate_stats(_mode_key(), duration_limit_sec)
	var count := int(agg["session_count"])
	if count == 0:
		setup_meta_label.text = "%s · %s · No sessions recorded yet" % [
			_mode_display_name(_mode_key()),
			_duration_display_name(duration_limit_sec),
		]
	else:
		setup_meta_label.text = "Best: %d correct  ·  Avg accuracy: %.0f%%  ·  %d %s" % [
			int(agg["best_correct"]),
			float(agg["avg_accuracy"]),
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
		btn.add_theme_font_override("font", FONT_BOLD)
	else:
		sb.bg_color = Palette.SURFACE_ELEVATED
		sb.border_color = Palette.RAISED_BORDER
		btn.add_theme_color_override("font_color", Palette.TEXT_MUTED)
		btn.add_theme_color_override("font_hover_color", Palette.TEXT_PRIMARY)
		btn.add_theme_font_override("font", FONT_SEMIBOLD)

	var hover_sb: StyleBoxFlat = sb.duplicate()
	if not selected:
		hover_sb.border_color = Palette.with_alpha(Palette.AI_EMERALD, 0.55)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_font_size_override("font_size", 13)

func _style_primary_button(btn: Button) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Palette.AI_EMERALD
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	var hover_sb: StyleBoxFlat = sb.duplicate()
	hover_sb.bg_color = Palette.BOARD_HIGHLIGHT
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", Palette.BG_DEEP)
	btn.add_theme_color_override("font_hover_color", Palette.BG_DEEP)
	btn.add_theme_color_override("font_pressed_color", Palette.BG_DEEP)
	btn.add_theme_font_override("font", FONT_BOLD)
	btn.add_theme_font_size_override("font_size", 15)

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
	card.custom_minimum_size = Vector2(720, 520)
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = Palette.SURFACE_CARD
	card_sb.border_color = Palette.RAISED_BORDER
	card_sb.set_border_width_all(1)
	card_sb.set_corner_radius_all(16)
	card_sb.content_margin_left = 28
	card_sb.content_margin_right = 28
	card_sb.content_margin_top = 24
	card_sb.content_margin_bottom = 24
	card.add_theme_stylebox_override("panel", card_sb)
	center.add_child(card)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 16)
	card.add_child(root_box)

	# Header row
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 12)
	root_box.add_child(header_row)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	header_row.add_child(title_col)

	overlay_title = Label.new()
	overlay_title.add_theme_font_override("font", FONT_BOLD)
	overlay_title.add_theme_font_size_override("font_size", 22)
	overlay_title.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
	title_col.add_child(overlay_title)

	overlay_subtitle = Label.new()
	overlay_subtitle.add_theme_font_override("font", FONT_REGULAR)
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
	overlay_best_badge_label.add_theme_font_override("font", FONT_MONO_BOLD)
	overlay_best_badge_label.add_theme_font_size_override("font_size", 11)
	overlay_best_badge_label.add_theme_color_override("font_color", Palette.GOLD_WARNING)
	overlay_best_badge.add_child(overlay_best_badge_label)

	# 4 KPI cards
	var kpi_row := HBoxContainer.new()
	kpi_row.add_theme_constant_override("separation", 12)
	root_box.add_child(kpi_row)

	kpi_labels.clear()
	for i in range(4):
		var kpi_card := PanelContainer.new()
		kpi_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ksb := StyleBoxFlat.new()
		ksb.bg_color = Palette.SURFACE_ELEVATED
		ksb.border_color = Palette.RAISED_BORDER
		ksb.set_border_width_all(1)
		ksb.set_corner_radius_all(10)
		ksb.content_margin_left = 14
		ksb.content_margin_right = 14
		ksb.content_margin_top = 10
		ksb.content_margin_bottom = 10
		kpi_card.add_theme_stylebox_override("panel", ksb)
		kpi_row.add_child(kpi_card)

		var kcol := VBoxContainer.new()
		kcol.add_theme_constant_override("separation", 4)
		kpi_card.add_child(kcol)

		var ktitle := Label.new()
		ktitle.add_theme_font_override("font", FONT_MONO_BOLD)
		ktitle.add_theme_font_size_override("font_size", 10)
		ktitle.add_theme_color_override("font_color", Palette.TEXT_MUTED)
		kcol.add_child(ktitle)

		var kval := Label.new()
		kval.add_theme_font_override("font", FONT_BOLD)
		kval.add_theme_font_size_override("font_size", 20)
		kval.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
		kcol.add_child(kval)

		kpi_labels.append({"title": ktitle, "value": kval})

	# Performance Over Time section header + legend
	var chart_header := HBoxContainer.new()
	root_box.add_child(chart_header)

	var chart_title := Label.new()
	chart_title.text = "PERFORMANCE OVER TIME"
	chart_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart_title.add_theme_font_override("font", FONT_MONO_BOLD)
	chart_title.add_theme_font_size_override("font_size", 11)
	chart_title.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	chart_header.add_child(chart_title)

	var legend_pace := Label.new()
	legend_pace.text = "● Pace (/min)   "
	legend_pace.add_theme_font_override("font", FONT_MONO)
	legend_pace.add_theme_font_size_override("font_size", 11)
	legend_pace.add_theme_color_override("font_color", Palette.AI_EMERALD)
	chart_header.add_child(legend_pace)

	var legend_acc := Label.new()
	legend_acc.text = "● Accuracy (%)"
	legend_acc.add_theme_font_override("font", FONT_MONO)
	legend_acc.add_theme_font_size_override("font_size", 11)
	legend_acc.add_theme_color_override("font_color", Palette.TACTICAL_BLUE)
	chart_header.add_child(legend_acc)

	history_chart = BoardVisionHistoryChart.new()
	history_chart.custom_minimum_size = Vector2(0, 155)
	root_box.add_child(history_chart)

	# Recent sessions compact table
	var recent_title := Label.new()
	recent_title.text = "RECENT SESSIONS"
	recent_title.add_theme_font_override("font", FONT_MONO_BOLD)
	recent_title.add_theme_font_size_override("font_size", 11)
	recent_title.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	root_box.add_child(recent_title)

	recent_list = VBoxContainer.new()
	recent_list.add_theme_constant_override("separation", 4)
	root_box.add_child(recent_list)

	# Footer buttons
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 10)
	root_box.add_child(footer)

	close_overlay_button = Button.new()
	close_overlay_button.text = "Close"
	close_overlay_button.custom_minimum_size = Vector2(100, 38)
	close_overlay_button.pressed.connect(_close_overlay)
	footer.add_child(close_overlay_button)

	change_settings_button = Button.new()
	change_settings_button.text = "Change Settings"
	change_settings_button.custom_minimum_size = Vector2(150, 38)
	change_settings_button.pressed.connect(_enter_setup)
	footer.add_child(change_settings_button)

	play_again_button = Button.new()
	play_again_button.text = "Play Again"
	play_again_button.custom_minimum_size = Vector2(140, 38)
	play_again_button.pressed.connect(_start_session)
	_style_primary_button(play_again_button)
	footer.add_child(play_again_button)

func _show_session_summary_overlay(summary: Dictionary, is_new_best: bool) -> void:
	var mode_key := str(summary.get("mode", _mode_key()))
	var dur_sec := int(summary.get("duration_limit_sec", duration_limit_sec))

	overlay_title.text = "Session Complete"
	overlay_subtitle.text = "%s  ·  %s  ·  %.1fs elapsed" % [
		_mode_display_name(mode_key),
		_duration_display_name(dur_sec),
		float(summary.get("elapsed_sec", 0.0)),
	]
	overlay_best_badge.visible = is_new_best

	_set_kpi(0, "SCORE", "%d / %d" % [int(summary.get("correct", 0)), int(summary.get("attempts", 0))], Palette.AI_EMERALD)
	_set_kpi(1, "ACCURACY", "%.0f%%" % float(summary.get("accuracy", 0.0)), Palette.TACTICAL_BLUE)
	_set_kpi(2, "AVG REACTION", "%.2fs" % float(summary.get("avg_reaction_sec", 0.0)), Palette.TEXT_PRIMARY)
	_set_kpi(3, "PACE", "%.1f / min" % float(summary.get("correct_per_min", 0.0)), Palette.GOLD_WARNING)

	history_chart.set_sessions(metrics_store.recent_sessions(mode_key, dur_sec, 12))
	_populate_recent_list(metrics_store.recent_sessions(mode_key, dur_sec, 5))

	close_overlay_button.visible = false
	change_settings_button.visible = true
	play_again_button.visible = true
	overlay_backdrop.visible = true

func _show_history_overlay() -> void:
	var mode_key := _mode_key()
	var agg := metrics_store.aggregate_stats(mode_key, duration_limit_sec)
	var session_count := int(agg["session_count"])

	overlay_title.text = "Performance Over Time"
	overlay_subtitle.text = "%s  ·  %s  ·  %d recorded %s" % [
		_mode_display_name(mode_key),
		_duration_display_name(duration_limit_sec),
		session_count,
		"session" if session_count == 1 else "sessions",
	]
	overlay_best_badge.visible = false

	_set_kpi(0, "BEST SCORE", "--" if session_count == 0 else "%d" % int(agg["best_correct"]), Palette.AI_EMERALD)
	_set_kpi(1, "AVG ACCURACY", "--" if session_count == 0 else "%.0f%%" % float(agg["avg_accuracy"]), Palette.TACTICAL_BLUE)
	_set_kpi(2, "AVG REACTION", "--" if session_count == 0 else "%.2fs" % float(agg["avg_reaction_sec"]), Palette.TEXT_PRIMARY)
	_set_kpi(3, "BEST PACE", "--" if session_count == 0 else "%.1f / min" % float(agg["best_cpm"]), Palette.GOLD_WARNING)

	history_chart.set_sessions(metrics_store.recent_sessions(mode_key, duration_limit_sec, 12))
	_populate_recent_list(metrics_store.recent_sessions(mode_key, duration_limit_sec, 5))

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
		empty.add_theme_font_override("font", FONT_REGULAR)
		empty.add_theme_font_size_override("font_size", 12)
		empty.add_theme_color_override("font_color", Palette.TEXT_MUTED)
		recent_list.add_child(empty)
		return

	# Show newest first
	for i in range(items.size() - 1, -1, -1):
		var s: Dictionary = items[i]
		var date_str := str(s.get("date_iso", ""))
		if date_str.length() >= 16:
			date_str = date_str.substr(0, 16)
		var row := Label.new()
		row.text = "%s   ·   Score %d/%d   ·   %.0f%%   ·   %.2fs avg   ·   %.1f/min" % [
			date_str,
			int(s.get("correct", 0)),
			int(s.get("attempts", 0)),
			float(s.get("accuracy", 0.0)),
			float(s.get("avg_reaction_sec", 0.0)),
			float(s.get("correct_per_min", 0.0)),
		]
		row.add_theme_font_override("font", FONT_MONO)
		row.add_theme_font_size_override("font_size", 11)
		row.add_theme_color_override("font_color", Palette.TEXT_PRIMARY if i == items.size() - 1 else Palette.TEXT_MUTED)
		recent_list.add_child(row)

func _close_overlay() -> void:
	overlay_backdrop.visible = false
	if session_state == SessionState.ACTIVE:
		timer_paused = false
		prompt_start_ms = Time.get_ticks_msec()
