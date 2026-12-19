extends Control

## Chess Puzzle screen: unified slim top bar + right-hand sidebar layout,
## 1-click setup card over the board, randomized forced-mate queue, animated
## step-by-step solution playback, and persistent performance tracking.

enum SessionState { SETUP, ACTIVE, FINISHED }

const DIFFICULTY_OPTIONS := [
	{"label": "All Mates", "mate_in": 0, "key": "all"},
	{"label": "Mate in 1", "mate_in": 1, "key": "mate1"},
	{"label": "Mate in 2", "mate_in": 2, "key": "mate2"},
	{"label": "Mate in 3", "mate_in": 3, "key": "mate3"},
]
const QUEUE_OPTIONS := [
	{"label": "Smart Review (SRS)", "key": "srs"},
	{"label": "Random Mix", "key": "random"},
]
const DURATION_OPTIONS := [
	{"label": "60s", "seconds": 60},
	{"label": "3 min", "seconds": 180},
	{"label": "5 min", "seconds": 300},
	{"label": "10 min", "seconds": 600},
	{"label": "No Limit", "seconds": 0},
]
const DEFAULT_DURATION_SECONDS := 180
const AUTO_ADVANCE_DELAY_SEC := 0.85
const SOL_ARROW_PREVIEW_SEC := 0.38
const SOL_GLIDE_DURATION_SEC := 0.34
const SOL_POST_MOVE_PAUSE_SEC := 0.42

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
@onready var puzzle_heading: Label = %PuzzleHeading
@onready var puzzle_card: PanelContainer = %PuzzleCard
@onready var info_label: Label = %InfoLabel
@onready var feedback_label: Label = %FeedbackLabel
@onready var stats_heading: Label = %StatsHeading
@onready var stats_grid: GridContainer = %StatsGrid
@onready var puzzle_action_row: HBoxContainer = %PuzzleActionRow
@onready var solution_button: Button = %SolutionButton
@onready var skip_button: Button = %SkipButton
@onready var replay_button: Button = %ReplayButton
@onready var active_controls: HBoxContainer = %ActiveControls
@onready var end_session_button: Button = %EndSessionButton
@onready var setup_button: Button = %SetupButton
@onready var history_button: Button = %HistoryButton
@onready var board: BoardView = $BoardView

var trainer := PuzzleTrainer.new()
var metrics_store := PuzzleMetricsStore.new()
var srs_store := PuzzleSrsStore.new()

var selected_mate_in: int = 0
var queue_mode: String = "srs"
var duration_limit_sec: int = DEFAULT_DURATION_SECONDS
var session_state: int = SessionState.SETUP
var session_elapsed_sec: float = 0.0
var timer_paused: bool = false

# Sidebar stat tiles
var stat_tiles: Dictionary = {}

# Active session puzzle queue & per-session stats
var session_queue: Array = []
var queue_index: int = 0
var solved_count: int = 0
var attempted_count: int = 0
var clean_solves: int = 0
var current_streak: int = 0
var best_streak: int = 0
var current_puzzle_had_mistake: bool = false
var current_puzzle_solution_shown: bool = false
var current_puzzle_start_ms: int = 0
var solve_times: Array = []
var missed_puzzles: Array = []
var last_summary: Dictionary = {}
var last_is_new_best: bool = false
var pending_advance_timer: float = -1.0

# Animated step-by-step solution playback state
var sol_anim_active: bool = false
var sol_anim_start_fen: String = ""
var sol_anim_puzzle: Dictionary = {}
var sol_anim_state: ChessBoardState
var sol_anim_moves: Array = []
var sol_anim_step: int = 0
var sol_anim_phase: int = 0
var sol_anim_timer: float = 0.0

# Setup card overlay references
var setup_layer: CenterContainer
var difficulty_buttons: Dictionary = {}
var queue_buttons: Dictionary = {}
var duration_buttons: Dictionary = {}
var setup_meta_label: Label
var start_puzzles_button: Button

# Summary / Performance-over-time modal references
var overlay_backdrop: ColorRect
var overlay_title: Label
var overlay_subtitle: Label
var overlay_best_badge: PanelContainer
var overlay_best_badge_label: Label
var kpi_labels: Array = []
var history_chart: BoardVisionHistoryChart
var missed_section: VBoxContainer
var missed_list: VBoxContainer
var recent_title_label: Label
var recent_list: VBoxContainer
var play_again_button: Button
var change_settings_button: Button
var close_overlay_button: Button

func _ready() -> void:
	trainer.load_puzzles()
	metrics_store.load_history()
	srs_store.load_data()

	ScreenChrome.style_header_bar(header_bg, screen_title, back_button)
	ScreenChrome.style_board_controls(flip_button, coord_toggle)
	ScreenChrome.style_sidebar_panel(sidebar)
	ScreenChrome.set_button_icon(solution_button, "lightbulb")
	ScreenChrome.set_button_icon(skip_button, "skip")
	ScreenChrome.set_button_icon(replay_button, "reset")
	ScreenChrome.set_button_icon(end_session_button, "stop")
	ScreenChrome.set_button_icon(setup_button, "settings")
	ScreenChrome.set_button_icon(history_button, "history")
	ScreenChrome.style_inset_card(puzzle_card)
	ScreenChrome.style_section_label(puzzle_heading)
	ScreenChrome.style_section_label(stats_heading)

	info_label.add_theme_font_override("font", ScreenChrome.FONT_BOLD)
	info_label.add_theme_font_size_override("font_size", 18)
	info_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)

	feedback_label.add_theme_font_override("font", ScreenChrome.FONT_SEMIBOLD)
	feedback_label.add_theme_font_size_override("font_size", 13)

	perspective_label.add_theme_font_override("font", ScreenChrome.FONT_MONO_BOLD)
	perspective_label.add_theme_font_size_override("font_size", 11)
	timer_label.add_theme_font_override("font", ScreenChrome.FONT_MONO_BOLD)
	timer_label.add_theme_font_size_override("font_size", 16)

	_build_sidebar_stats()

	back_button.pressed.connect(func(): get_tree().change_scene_to_file("res://src/ui/MainMenu.tscn"))
	history_button.pressed.connect(_on_history_pressed)
	flip_button.pressed.connect(board.flip_board)
	BoardView.populate_coordinate_toggle(coord_toggle)
	coord_toggle.item_selected.connect(func(idx): board.set_coordinate_mode(coord_toggle.get_item_id(idx)))

	end_session_button.pressed.connect(_on_end_session_pressed)
	setup_button.pressed.connect(_enter_setup)
	skip_button.pressed.connect(_on_skip_pressed)
	solution_button.pressed.connect(_on_solution_pressed)
	replay_button.pressed.connect(_on_replay_pressed)
	board.move_made.connect(_on_board_move_made)
	board.move_animation_finished.connect(_on_solution_glide_finished)

	_build_setup_card()
	_build_summary_overlay()
	_update_perspective_pill(true)
	_enter_setup()

func _build_sidebar_stats() -> void:
	for key_title in [
		["solved", "SOLVED"],
		["streak", "STREAK"],
		["accuracy", "1ST-TRY ACC"],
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
	if sol_anim_active and not overlay_backdrop.visible:
		_step_solution_animation(delta)

	if session_state != SessionState.ACTIVE or timer_paused:
		return

	if pending_advance_timer > 0.0:
		pending_advance_timer -= delta
		if pending_advance_timer <= 0.0:
			pending_advance_timer = -1.0
			_load_next_puzzle()

	session_elapsed_sec += delta
	if duration_limit_sec > 0 and session_elapsed_sec >= float(duration_limit_sec):
		session_elapsed_sec = float(duration_limit_sec)
		_update_timer_display()
		_finish_session(true)
		return
	_update_timer_display()

func _on_end_session_pressed() -> void:
	_stop_solution_animation()
	if session_state == SessionState.FINISHED and not last_summary.is_empty():
		_show_session_summary_overlay(last_summary, last_is_new_best)
		return
	if session_state == SessionState.ACTIVE and (attempted_count > 0 or not missed_puzzles.is_empty()):
		_finish_session(false)
	else:
		_enter_setup()

func _on_skip_pressed() -> void:
	if session_state != SessionState.ACTIVE:
		return
	_stop_solution_animation()
	pending_advance_timer = -1.0
	if not current_puzzle_solution_shown:
		_record_missed_puzzle("Skipped")
		attempted_count += 1
		current_streak = 0
		_update_stats_panel()
	_load_next_puzzle()

func _on_solution_pressed() -> void:
	if session_state != SessionState.ACTIVE:
		return
	if current_puzzle_solution_shown:
		_stop_solution_animation()
		_load_next_puzzle()
		return

	pending_advance_timer = -1.0
	current_puzzle_solution_shown = true
	_record_missed_puzzle("Solution shown")
	attempted_count += 1
	current_streak = 0
	board.moves_enabled = false

	solution_button.text = "Next Puzzle"
	ScreenChrome.set_button_icon(solution_button, "skip")
	skip_button.visible = false
	replay_button.visible = true
	_update_stats_panel()
	_start_solution_animation(trainer.current_puzzle, trainer.state.to_fen(), trainer.move_index)

func _on_replay_pressed() -> void:
	if sol_anim_puzzle.is_empty():
		return
	var start_idx := 0 if sol_anim_start_fen == str(sol_anim_puzzle.get("fen", "")) else trainer.move_index
	_start_solution_animation(sol_anim_puzzle, sol_anim_start_fen, start_idx)

func _start_solution_animation(puzzle: Dictionary, start_fen: String, start_move_index: int) -> void:
	_stop_solution_animation()
	sol_anim_puzzle = puzzle.duplicate(true)
	sol_anim_start_fen = start_fen
	sol_anim_state = ChessBoardState.new()
	sol_anim_state.load_fen(start_fen)

	var player_color := ChessBoardState.WHITE if str(puzzle.get("perspective", "White")) == "White" else ChessBoardState.BLACK
	var all_sans: Array = puzzle.get("solution_moves", [])
	sol_anim_moves.clear()

	var probe := sol_anim_state.clone()
	for i in range(start_move_index, all_sans.size()):
		var san: String = all_sans[i]
		var legal := MoveValidator.generate_legal_moves(probe)
		var m: Variant = SanNotation.find_move_for_san(probe, legal, san)
		if m == null:
			break
		sol_anim_moves.append({
			"move": m,
			"san": san,
			"is_player": probe.side_to_move == player_color,
		})
		probe.apply_move(m)

	board.load_position(start_fen)
	board.moves_enabled = false
	board.clear_coach_overlays()

	if sol_anim_moves.is_empty():
		feedback_label.text = "Solution: %s" % PuzzleTrainer.format_solution_line(puzzle)
		feedback_label.modulate = Palette.GOLD_WARNING
		return

	sol_anim_step = 0
	sol_anim_active = true
	_begin_solution_step()

func _stop_solution_animation() -> void:
	sol_anim_active = false
	board.cancel_animation()

func _begin_solution_step() -> void:
	if not sol_anim_active or sol_anim_step >= sol_anim_moves.size():
		sol_anim_active = false
		board.clear_coach_overlays()
		feedback_label.text = "Solution: %s  (Checkmate)" % PuzzleTrainer.format_solution_line(sol_anim_puzzle)
		feedback_label.modulate = Palette.AI_EMERALD
		return

	var step_info: Dictionary = sol_anim_moves[sol_anim_step]
	var m: Dictionary = step_info["move"]
	var arrow_color := "green" if bool(step_info["is_player"]) else "blue"
	board.set_coach_arrows([{"from": m["from"], "to": m["to"], "color": arrow_color}])
	feedback_label.text = _format_highlighted_solution(sol_anim_step)
	feedback_label.modulate = Palette.GOLD_WARNING

	sol_anim_phase = 0
	sol_anim_timer = SOL_ARROW_PREVIEW_SEC

func _step_solution_animation(delta: float) -> void:
	if sol_anim_phase == 0:
		sol_anim_timer -= delta
		if sol_anim_timer <= 0.0:
			var m: Dictionary = sol_anim_moves[sol_anim_step]["move"]
			sol_anim_phase = 1
			board.animate_piece_move(m["from"], m["to"], SOL_GLIDE_DURATION_SEC)
	elif sol_anim_phase == 2:
		sol_anim_timer -= delta
		if sol_anim_timer <= 0.0:
			sol_anim_step += 1
			_begin_solution_step()

func _on_solution_glide_finished() -> void:
	if not sol_anim_active or sol_anim_phase != 1:
		return
	var m: Dictionary = sol_anim_moves[sol_anim_step]["move"]
	sol_anim_state.apply_move(m)
	board.load_position(sol_anim_state.to_fen())
	board.moves_enabled = false
	board.last_move_from = m["from"]
	board.last_move_to = m["to"]
	board.clear_coach_overlays()
	board.queue_redraw()

	sol_anim_phase = 2
	sol_anim_timer = SOL_POST_MOVE_PAUSE_SEC

func _format_highlighted_solution(active_rel_idx: int) -> String:
	var parts: Array = []
	for i in range(sol_anim_moves.size()):
		var san: String = sol_anim_moves[i]["san"]
		if i == active_rel_idx:
			parts.append("[%s]" % san)
		else:
			parts.append(san)
	return "Playing: %s" % " ".join(PackedStringArray(parts))

func _record_missed_puzzle(reason: String) -> void:
	if trainer.current_puzzle.is_empty():
		return
	var pid := str(trainer.current_puzzle.get("id", ""))
	if pid != "":
		srs_store.record_outcome(pid, "missed")
	missed_puzzles.append({
		"puzzle": trainer.current_puzzle.duplicate(true),
		"mate_in": PuzzleTrainer.puzzle_mate_in(trainer.current_puzzle),
		"perspective": str(trainer.current_puzzle.get("perspective", "White")),
		"solution": PuzzleTrainer.format_solution_line(trainer.current_puzzle),
		"reason": reason,
	})

func _on_history_pressed() -> void:
	if overlay_backdrop.visible:
		_close_overlay()
		return
	if session_state == SessionState.ACTIVE:
		timer_paused = true
	_show_history_overlay()

func _enter_setup() -> void:
	_stop_solution_animation()
	session_state = SessionState.SETUP
	session_elapsed_sec = 0.0
	timer_paused = false
	pending_advance_timer = -1.0
	overlay_backdrop.visible = false
	setup_layer.visible = true
	puzzle_action_row.visible = false
	active_controls.visible = false
	replay_button.visible = false
	info_label.text = "Ready"
	feedback_label.text = "Pick difficulty & time limit, then press Start."
	feedback_label.modulate = Palette.TEXT_MUTED
	board.moves_enabled = false
	board.load_position(ChessBoardState.START_FEN)
	board.clear_coach_overlays()
	_update_timer_display()
	_refresh_setup_card()
	_update_stats_panel()

func _build_session_queue() -> Array:
	var pool := trainer.filter_puzzles(selected_mate_in)
	if queue_mode == "srs":
		return srs_store.build_smart_queue(pool)
	return trainer.sample_random_queue(selected_mate_in)

func _start_session() -> void:
	session_queue = _build_session_queue()
	if session_queue.is_empty():
		return

	queue_index = 0
	solved_count = 0
	attempted_count = 0
	clean_solves = 0
	current_streak = 0
	best_streak = 0
	solve_times.clear()
	missed_puzzles.clear()
	last_summary = {}
	last_is_new_best = false
	session_elapsed_sec = 0.0
	timer_paused = false
	pending_advance_timer = -1.0
	session_state = SessionState.ACTIVE

	overlay_backdrop.visible = false
	setup_layer.visible = false
	puzzle_action_row.visible = true
	active_controls.visible = true
	end_session_button.text = "End Session"
	ScreenChrome.set_button_icon(end_session_button, "stop")
	skip_button.visible = true
	solution_button.visible = true
	solution_button.text = "Show Solution"
	ScreenChrome.set_button_icon(solution_button, "lightbulb")
	replay_button.visible = false

	_update_timer_display()
	_load_next_puzzle()
	_update_stats_panel()

func _load_next_puzzle() -> void:
	if session_queue.is_empty():
		return
	if queue_index >= session_queue.size():
		session_queue = _build_session_queue()
		queue_index = 0

	var puzzle: Dictionary = session_queue[queue_index]
	queue_index += 1
	current_puzzle_had_mistake = false
	current_puzzle_solution_shown = false
	current_puzzle_start_ms = Time.get_ticks_msec()
	skip_button.visible = true
	solution_button.visible = true
	solution_button.text = "Show Solution"
	ScreenChrome.set_button_icon(solution_button, "lightbulb")
	replay_button.visible = false
	_stop_solution_animation()

	trainer.start_puzzle(puzzle)
	board.load_position(trainer.state.to_fen())
	board.clear_coach_overlays()
	board.moves_enabled = true

	var white_to_move := trainer.perspective_color == ChessBoardState.WHITE
	if board.board_is_white_at_bottom != white_to_move:
		board.flip_board()
	_update_perspective_pill(white_to_move)

	var mate_n := PuzzleTrainer.puzzle_mate_in(puzzle)
	var side_label := "White" if white_to_move else "Black"
	info_label.text = "Mate in %d  ·  %s to move" % [mate_n, side_label]
	feedback_label.text = str(puzzle.get("description", "Find the forcing checkmate"))
	feedback_label.modulate = Palette.TEXT_MUTED

func _on_board_move_made(_move: Dictionary, san: String) -> void:
	if session_state != SessionState.ACTIVE or overlay_backdrop.visible or pending_advance_timer > 0.0:
		return

	var result := trainer.attempt_move(san)
	board.load_position(trainer.state.to_fen())
	board.moves_enabled = true

	if result.get("solved", false):
		var solve_sec := maxf(0.1, (Time.get_ticks_msec() - current_puzzle_start_ms) / 1000.0)
		solve_times.append(solve_sec)
		solved_count += 1
		attempted_count += 1
		var pid := str(trainer.current_puzzle.get("id", ""))
		if not current_puzzle_had_mistake:
			clean_solves += 1
			current_streak += 1
			if current_streak > best_streak:
				best_streak = current_streak
			if pid != "":
				srs_store.record_outcome(pid, "clean")
		else:
			current_streak = 0
			if pid != "":
				srs_store.record_outcome(pid, "mistake")
		feedback_label.text = "Solved in %.1fs! Loading next puzzle..." % solve_sec
		feedback_label.modulate = Palette.AI_EMERALD
		board.moves_enabled = false
		pending_advance_timer = AUTO_ADVANCE_DELAY_SEC
		_update_stats_panel()
	elif result.get("correct", false):
		feedback_label.text = "Correct — keep going!"
		feedback_label.modulate = Palette.AI_EMERALD
	else:
		current_puzzle_had_mistake = true
		feedback_label.text = "Not quite — that's not the forced mate. Try again."
		feedback_label.modulate = Palette.BLUNDER_RED

func _finish_session(timed_out: bool = false) -> void:
	_stop_solution_animation()
	if timed_out and not trainer.current_puzzle.is_empty() and not trainer.is_solved() and not current_puzzle_solution_shown:
		_record_missed_puzzle("Time up")

	session_state = SessionState.FINISHED
	timer_paused = false
	pending_advance_timer = -1.0
	board.moves_enabled = false

	var diff_key := _difficulty_key()
	var prev_best := metrics_store.personal_best_solved(diff_key, duration_limit_sec, queue_mode)
	var prev_count := metrics_store.filter_sessions(diff_key, duration_limit_sec, queue_mode).size()

	var avg_solve := 0.0
	if not solve_times.is_empty():
		var total := 0.0
		for t in solve_times:
			total += float(t)
		avg_solve = total / solve_times.size()

	var accuracy := 0.0 if attempted_count == 0 else (float(clean_solves) / float(attempted_count)) * 100.0
	var safe_elapsed := maxf(session_elapsed_sec, 0.1)
	var cpm := (float(solved_count) / safe_elapsed) * 60.0 if solved_count > 0 else 0.0

	var summary := {
		"timestamp": int(Time.get_unix_time_from_system()),
		"date_iso": Time.get_datetime_string_from_system(false, true),
		"difficulty": diff_key,
		"queue_mode": queue_mode,
		"duration_limit_sec": duration_limit_sec,
		"elapsed_sec": snappedf(session_elapsed_sec, 0.1),
		"solved": solved_count,
		"attempts": attempted_count,
		"clean_solves": clean_solves,
		"accuracy": snappedf(accuracy, 0.1),
		"avg_solve_sec": snappedf(avg_solve, 0.1),
		"best_streak": best_streak,
		"correct_per_min": snappedf(cpm, 0.1),
	}

	var is_new_best := false
	if attempted_count > 0:
		metrics_store.record_session(summary)
		is_new_best = prev_count > 0 and solved_count > prev_best

	last_summary = summary
	last_is_new_best = is_new_best
	_update_stats_panel()
	_show_session_summary_overlay(summary, is_new_best)

func _difficulty_key() -> String:
	for opt in DIFFICULTY_OPTIONS:
		if int(opt["mate_in"]) == selected_mate_in:
			return str(opt["key"])
	return "all"

func _difficulty_display_name(key: String) -> String:
	for opt in DIFFICULTY_OPTIONS:
		if str(opt["key"]) == key:
			return str(opt["label"])
	return "All Mates"

func _duration_display_name(seconds: int) -> String:
	if seconds <= 0:
		return "No Limit"
	if seconds >= 60 and seconds % 60 == 0:
		return "%dm" % (seconds / 60)
	return "%ds" % seconds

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
			elif remaining <= 15.0:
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

func _update_perspective_pill(white_to_move: bool) -> void:
	perspective_icon.texture = BoardView.PIECE_TEXTURES[6 if white_to_move else -6]
	perspective_label.text = "WHITE TO MOVE" if white_to_move else "BLACK TO MOVE"

	var sb := StyleBoxFlat.new()
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	if white_to_move:
		sb.bg_color = Palette.with_alpha(Palette.TEXT_PRIMARY, 0.10)
		sb.border_color = Palette.with_alpha(Palette.TEXT_PRIMARY, 0.35)
		perspective_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
	else:
		sb.bg_color = Palette.SURFACE_ELEVATED
		sb.border_color = Palette.with_alpha(Palette.TEXT_MUTED, 0.40)
		perspective_label.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	perspective_pill.add_theme_stylebox_override("panel", sb)

func _update_stats_panel() -> void:
	var best := metrics_store.personal_best_solved(_difficulty_key(), duration_limit_sec, queue_mode)

	(stat_tiles["solved"]["value"] as Label).text = "%d" % solved_count
	(stat_tiles["solved"]["value"] as Label).add_theme_color_override("font_color", Palette.AI_EMERALD if solved_count > 0 else Palette.TEXT_PRIMARY)

	(stat_tiles["streak"]["value"] as Label).text = "%d" % current_streak
	(stat_tiles["accuracy"]["value"] as Label).text = "--" if attempted_count == 0 else "%d%%" % int(round(float(clean_solves) / float(attempted_count) * 100.0))
	(stat_tiles["accuracy"]["value"] as Label).add_theme_color_override("font_color", Palette.TACTICAL_BLUE if attempted_count > 0 else Palette.TEXT_MUTED)

	(stat_tiles["best"]["title"] as Label).text = "BEST (%s)" % _duration_display_name(duration_limit_sec).to_upper()
	(stat_tiles["best"]["value"] as Label).text = "--" if best == 0 else "%d" % best
	(stat_tiles["best"]["value"] as Label).add_theme_color_override("font_color", Palette.GOLD_WARNING if best > 0 else Palette.TEXT_MUTED)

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

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 4)
	col.add_child(title_box)

	var title := Label.new()
	title.text = "Chess Puzzles"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", ScreenChrome.FONT_BOLD)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Randomly sampled forced-mate puzzles — pick difficulty & duration."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_override("font", ScreenChrome.FONT_REGULAR)
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	title_box.add_child(subtitle)

	var diff_section := VBoxContainer.new()
	diff_section.add_theme_constant_override("separation", 8)
	col.add_child(diff_section)

	var diff_heading := Label.new()
	diff_heading.text = "DIFFICULTY"
	ScreenChrome.style_section_label(diff_heading)
	diff_section.add_child(diff_heading)

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 8)
	diff_section.add_child(diff_row)

	for opt in DIFFICULTY_OPTIONS:
		var mate_n: int = opt["mate_in"]
		var btn := Button.new()
		btn.text = opt["label"]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 40)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.pressed.connect(func(): _select_difficulty(mate_n))
		diff_row.add_child(btn)
		difficulty_buttons[mate_n] = btn

	var queue_section := VBoxContainer.new()
	queue_section.add_theme_constant_override("separation", 8)
	col.add_child(queue_section)

	var queue_heading := Label.new()
	queue_heading.text = "REVIEW ORDER"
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

	var dur_section := VBoxContainer.new()
	dur_section.add_theme_constant_override("separation", 8)
	col.add_child(dur_section)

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

	start_puzzles_button = Button.new()
	start_puzzles_button.text = "Start Puzzles"
	start_puzzles_button.custom_minimum_size = Vector2(0, 46)
	start_puzzles_button.pressed.connect(_start_session)
	ScreenChrome.style_primary_button(start_puzzles_button, 15)
	ScreenChrome.set_button_icon(start_puzzles_button, "play", true)
	col.add_child(start_puzzles_button)

	var tip := Label.new()
	tip.text = "Press Space / Enter to start  ·  Fresh random shuffle every session"
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_override("font", ScreenChrome.FONT_REGULAR)
	tip.add_theme_font_size_override("font_size", 11)
	tip.add_theme_color_override("font_color", Palette.with_alpha(Palette.TEXT_MUTED, 0.7))
	col.add_child(tip)

func _select_difficulty(mate_n: int) -> void:
	selected_mate_in = mate_n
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
	for mate_n in difficulty_buttons:
		_style_chip_button(difficulty_buttons[mate_n], mate_n == selected_mate_in)
	for qkey in queue_buttons:
		_style_chip_button(queue_buttons[qkey], qkey == queue_mode)
	for secs in duration_buttons:
		_style_chip_button(duration_buttons[secs], secs == duration_limit_sec)

	var pool := trainer.filter_puzzles(selected_mate_in)
	var pool_size := pool.size()
	var due_count := srs_store.count_due(pool)
	var mastered_count := srs_store.count_mastered(pool)
	var agg := metrics_store.aggregate_stats(_difficulty_key(), duration_limit_sec, queue_mode)
	var count := int(agg["session_count"])
	var due_note := "%d due  ·  %d mastered" % [due_count, mastered_count] if queue_mode == "srs" else "%d puzzles in pool" % pool_size
	if count == 0:
		setup_meta_label.text = "%s  ·  %s  ·  No sessions yet" % [
			due_note,
			_duration_display_name(duration_limit_sec),
		]
	else:
		setup_meta_label.text = "%s  ·  Best: %d  ·  Avg acc: %.0f%%" % [
			due_note,
			int(agg["best_solved"]),
			float(agg["avg_accuracy"]),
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
	card.custom_minimum_size = Vector2(720, 520)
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

	var chart_header := HBoxContainer.new()
	root_box.add_child(chart_header)

	var chart_title := Label.new()
	chart_title.text = "PERFORMANCE OVER TIME"
	chart_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ScreenChrome.style_section_label(chart_title)
	chart_header.add_child(chart_title)

	var legend_pace := Label.new()
	legend_pace.text = "● Pace (/min)   "
	legend_pace.add_theme_font_override("font", ScreenChrome.FONT_MONO)
	legend_pace.add_theme_font_size_override("font_size", 11)
	legend_pace.add_theme_color_override("font_color", Palette.AI_EMERALD)
	chart_header.add_child(legend_pace)

	var legend_acc := Label.new()
	legend_acc.text = "● Accuracy (%)"
	legend_acc.add_theme_font_override("font", ScreenChrome.FONT_MONO)
	legend_acc.add_theme_font_size_override("font_size", 11)
	legend_acc.add_theme_color_override("font_color", Palette.TACTICAL_BLUE)
	chart_header.add_child(legend_acc)

	history_chart = BoardVisionHistoryChart.new()
	history_chart.custom_minimum_size = Vector2(0, 135)
	root_box.add_child(history_chart)

	missed_section = VBoxContainer.new()
	missed_section.add_theme_constant_override("separation", 6)
	missed_section.visible = false
	root_box.add_child(missed_section)

	var missed_title := Label.new()
	missed_title.text = "MISSED / SKIPPED SOLUTIONS"
	missed_title.add_theme_font_override("font", ScreenChrome.FONT_MONO_BOLD)
	missed_title.add_theme_font_size_override("font_size", 11)
	missed_title.add_theme_color_override("font_color", Palette.GOLD_WARNING)
	missed_section.add_child(missed_title)

	missed_list = VBoxContainer.new()
	missed_list.add_theme_constant_override("separation", 5)
	missed_section.add_child(missed_list)

	recent_title_label = Label.new()
	recent_title_label.text = "RECENT SESSIONS"
	ScreenChrome.style_section_label(recent_title_label)
	root_box.add_child(recent_title_label)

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
	var diff_key := str(summary.get("difficulty", _difficulty_key()))
	var dur_sec := int(summary.get("duration_limit_sec", duration_limit_sec))
	var qmode := str(summary.get("queue_mode", queue_mode))
	var q_label := "Smart Review" if qmode == "srs" else "Random Mix"

	overlay_title.text = "Puzzle Session Complete"
	overlay_subtitle.text = "%s  ·  %s  ·  %s  ·  %.1fs elapsed" % [
		_difficulty_display_name(diff_key),
		q_label,
		_duration_display_name(dur_sec),
		float(summary.get("elapsed_sec", 0.0)),
	]
	overlay_best_badge.visible = is_new_best

	_set_kpi(0, "SOLVED", "%d" % int(summary.get("solved", 0)), Palette.AI_EMERALD)
	_set_kpi(1, "1ST-TRY ACC", "%.0f%%" % float(summary.get("accuracy", 0.0)), Palette.TACTICAL_BLUE)
	_set_kpi(2, "AVG TIME", "%.1fs" % float(summary.get("avg_solve_sec", 0.0)), Palette.TEXT_PRIMARY)
	_set_kpi(3, "BEST STREAK", "%d" % int(summary.get("best_streak", 0)), Palette.GOLD_WARNING)

	history_chart.set_sessions(metrics_store.recent_sessions(diff_key, dur_sec, 12, qmode))
	_populate_missed_list()
	_populate_recent_list(metrics_store.recent_sessions(diff_key, dur_sec, 3 if not missed_puzzles.is_empty() else 5, qmode))

	close_overlay_button.visible = false
	change_settings_button.visible = true
	play_again_button.visible = true
	overlay_backdrop.visible = true

func _show_history_overlay() -> void:
	var diff_key := _difficulty_key()
	var agg := metrics_store.aggregate_stats(diff_key, duration_limit_sec, queue_mode)
	var session_count := int(agg["session_count"])
	var q_label := "Smart Review" if queue_mode == "srs" else "Random Mix"

	overlay_title.text = "Puzzle Performance Over Time"
	overlay_subtitle.text = "%s  ·  %s  ·  %s  ·  %d recorded %s" % [
		_difficulty_display_name(diff_key),
		q_label,
		_duration_display_name(duration_limit_sec),
		session_count,
		"session" if session_count == 1 else "sessions",
	]
	overlay_best_badge.visible = false

	_set_kpi(0, "BEST SOLVED", "--" if session_count == 0 else "%d" % int(agg["best_solved"]), Palette.AI_EMERALD)
	_set_kpi(1, "AVG ACCURACY", "--" if session_count == 0 else "%.0f%%" % float(agg["avg_accuracy"]), Palette.TACTICAL_BLUE)
	_set_kpi(2, "AVG TIME", "--" if session_count == 0 else "%.1fs" % float(agg["avg_solve_sec"]), Palette.TEXT_PRIMARY)
	_set_kpi(3, "BEST STREAK", "--" if session_count == 0 else "%d" % int(agg["best_streak"]), Palette.GOLD_WARNING)

	history_chart.set_sessions(metrics_store.recent_sessions(diff_key, duration_limit_sec, 12, queue_mode))
	missed_section.visible = false
	_populate_recent_list(metrics_store.recent_sessions(diff_key, duration_limit_sec, 5, queue_mode))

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

func _populate_missed_list() -> void:
	for child in missed_list.get_children():
		child.queue_free()

	if missed_puzzles.is_empty():
		missed_section.visible = false
		return

	missed_section.visible = true
	var limit := mini(missed_puzzles.size(), 4)
	for i in range(limit):
		var item: Dictionary = missed_puzzles[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		missed_list.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "Mate in %d (%s)  ·  %s   [%s]" % [
			int(item["mate_in"]),
			str(item["perspective"]),
			str(item["solution"]),
			str(item["reason"]),
		]
		lbl.add_theme_font_override("font", ScreenChrome.FONT_MONO)
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
		row.add_child(lbl)

		var inspect_btn := Button.new()
		inspect_btn.text = "View Board"
		inspect_btn.custom_minimum_size = Vector2(106, 26)
		inspect_btn.add_theme_font_size_override("font_size", 11)
		ScreenChrome.set_button_icon(inspect_btn, "eye")
		inspect_btn.pressed.connect(func(): _inspect_missed_puzzle(item))
		row.add_child(inspect_btn)

func _inspect_missed_puzzle(item: Dictionary) -> void:
	var puzzle: Dictionary = item["puzzle"]
	trainer.start_puzzle(puzzle)
	var white_to_move := trainer.perspective_color == ChessBoardState.WHITE
	if board.board_is_white_at_bottom != white_to_move:
		board.flip_board()
	_update_perspective_pill(white_to_move)

	info_label.text = "Review  ·  Mate in %d (%s)" % [int(item["mate_in"]), str(item["perspective"])]

	overlay_backdrop.visible = false
	puzzle_action_row.visible = true
	active_controls.visible = true
	end_session_button.text = "Back to Summary"
	ScreenChrome.set_button_icon(end_session_button, "back")
	skip_button.visible = false
	solution_button.visible = false
	replay_button.visible = true

	_start_solution_animation(puzzle, str(puzzle["fen"]), 0)

func _populate_recent_list(items: Array) -> void:
	for child in recent_list.get_children():
		child.queue_free()

	if items.is_empty():
		var empty := Label.new()
		empty.text = "No puzzle sessions recorded yet for this difficulty & duration."
		empty.add_theme_font_override("font", ScreenChrome.FONT_REGULAR)
		empty.add_theme_font_size_override("font_size", 12)
		empty.add_theme_color_override("font_color", Palette.TEXT_MUTED)
		recent_list.add_child(empty)
		return

	for i in range(items.size() - 1, -1, -1):
		var s: Dictionary = items[i]
		var date_str := ScreenChrome.format_session_timestamp(s)
		var row := Label.new()
		row.text = "%s   ·   Solved %d   ·   %.0f%% acc   ·   %.1fs avg   ·   Streak %d" % [
			date_str,
			int(s.get("solved", 0)),
			float(s.get("accuracy", 0.0)),
			float(s.get("avg_solve_sec", 0.0)),
			int(s.get("best_streak", 0)),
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
		current_puzzle_start_ms = Time.get_ticks_msec()
