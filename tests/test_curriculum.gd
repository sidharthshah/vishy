extends SceneTree

## Headless test runner for Phase 3 curriculum modules (BoardVisionDrill,
## OpeningTrainer, EndgameTrainer). Invoke with:
##   Godot --headless --script res://tests/test_curriculum.gd
## Exits 0 on success, 1 on any failure.
##
## EndgameTrainer verification is async (Stockfish round-trip), so this
## script drives a staged _process() loop the same way test_uci_worker.gd
## and smoke_mainmenu.gd do.

const STOCKFISH_PATH := "/opt/homebrew/bin/stockfish"

var failures := 0
var passed := 0

# --- Async endgame-trainer stage machine ---
var worker: UciWorker
var trainer: EndgameTrainer
var endgame_stage := 0
var frames_elapsed := 0
const MAX_FRAMES := 3000
var blunder_result: Dictionary = {}
var safe_result: Dictionary = {}

func _check(label: String, condition: bool, detail: String = "") -> void:
	if condition:
		passed += 1
		print("PASS: %s" % label)
	else:
		failures += 1
		print("FAIL: %s %s" % [label, detail])

func _initialize() -> void:
	_test_board_vision_coordinate_and_color()
	_test_board_vision_metrics_store()
	_test_board_vision_mastery_store()
	_test_board_vision_hanging_pieces()
	_test_board_vision_pins()
	_test_board_vision_checks_available()
	_test_board_vision_notation_sequence()
	_test_opening_trainer_guided_and_test_mode()
	_test_opening_trainer_dataset_is_legal()
	_test_puzzle_trainer_solve_flow()
	_test_puzzle_sampling_and_metrics()
	_test_puzzle_dataset_is_legal_and_mates()
	_test_endgame_dataset_loads_and_is_legal()
	_test_humanized_timestamps()

	# Kick off the async engine-dependent endgame classification tests.
	worker = UciWorker.new()
	root.add_child(worker)
	trainer = EndgameTrainer.new()
	root.add_child(trainer)
	trainer.attach_worker(worker)
	worker.uci_ready.connect(func(): endgame_stage = 1)

	var started := worker.start(STOCKFISH_PATH)
	_check("Endgame verification engine spawned", started)
	if not started:
		_finish()

## --- BoardVisionDrill ---

func _test_board_vision_coordinate_and_color() -> void:
	var drill := BoardVisionDrill.new()

	var prompt := drill.generate_coordinate_prompt()
	_check("Coordinate prompt has a valid target square", prompt["target_square"] >= 0 and prompt["target_square"] < 64)
	var ok := drill.answer_coordinate_prompt(prompt, prompt["target_square"], 1.2)
	_check("Correct coordinate answer recognized", ok)
	var wrong := drill.answer_coordinate_prompt(prompt, (prompt["target_square"] + 1) % 64, 0.8)
	_check("Incorrect coordinate answer recognized", not wrong)
	_check("Reaction times recorded", drill.reaction_times.size() == 2)
	_check("Average reaction time computed", abs(drill.average_reaction_time() - 1.0) < 0.001)

	_check("a1 is a dark square", BoardVisionDrill.is_dark_square(ChessBoardState.name_to_square("a1")))
	_check("h1 is a light square", not BoardVisionDrill.is_dark_square(ChessBoardState.name_to_square("h1")))

	var color_prompt := drill.generate_color_rank_prompt()
	_check("Color/rank prompt has valid rank", color_prompt["rank"] >= 0 and color_prompt["rank"] < 8)

	var summary := drill.build_session_summary("coordinate", 60, 60.0, "white", false)
	_check("Session summary tracks attempts and correct", summary["attempts"] == 2 and summary["correct"] == 1)
	_check("Session summary computes accuracy %", abs(float(summary["accuracy"]) - 50.0) < 0.01)
	drill.reset()
	_check("Drill reset clears attempts and reaction times", drill.total_attempts() == 0 and drill.reaction_times.is_empty())

func _test_board_vision_metrics_store() -> void:
	var tmp_path := "/tmp/vishy_test_board_vision_metrics.json"
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

	var store := BoardVisionMetricsStore.new(tmp_path)
	store.load_history()
	_check("Empty metrics store starts with 0 sessions", store.sessions.is_empty())

	var saved1 := store.record_session({
		"timestamp": 1700000000,
		"date_iso": "2026-12-14 14:00:00",
		"mode": "coordinate",
		"duration_limit_sec": 60,
		"elapsed_sec": 60.0,
		"attempts": 20,
		"correct": 18,
		"accuracy": 90.0,
		"avg_reaction_sec": 1.2,
		"correct_per_min": 18.0,
		"perspective": "white",
		"coords_enabled": false,
	})
	var saved2 := store.record_session({
		"timestamp": 1700000100,
		"date_iso": "2026-12-14 14:05:00",
		"mode": "coordinate",
		"duration_limit_sec": 60,
		"elapsed_sec": 60.0,
		"attempts": 25,
		"correct": 24,
		"accuracy": 96.0,
		"avg_reaction_sec": 0.9,
		"correct_per_min": 24.0,
		"perspective": "black",
		"coords_enabled": false,
	})
	var saved3 := store.record_session({
		"timestamp": 1700000200,
		"date_iso": "2026-12-14 14:10:00",
		"mode": "color_rank",
		"duration_limit_sec": 30,
		"elapsed_sec": 30.0,
		"attempts": 10,
		"correct": 10,
		"accuracy": 100.0,
		"avg_reaction_sec": 1.0,
		"correct_per_min": 20.0,
		"perspective": "white",
		"coords_enabled": false,
	})
	_check("Metrics store saves sessions to disk", saved1 and saved2 and saved3)

	var reloaded := BoardVisionMetricsStore.new(tmp_path)
	reloaded.load_history()
	_check("Reloaded metrics store restores all 3 sessions", reloaded.sessions.size() == 3)
	_check("Filtering by mode and duration works", reloaded.filter_sessions("coordinate", 60).size() == 2)
	_check("Personal best computed for mode+duration", reloaded.personal_best_correct("coordinate", 60) == 24)
	var agg := reloaded.aggregate_stats("coordinate", 60)
	_check("Aggregate stats compute avg accuracy", abs(float(agg["avg_accuracy"]) - 93.0) < 0.1)

	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

func _test_board_vision_mastery_store() -> void:
	var tmp_path := "/tmp/vishy_test_bv_mastery.json"
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

	var store := BoardVisionMasteryStore.new(tmp_path)
	store.load_data()
	for _i in range(4):
		store.record_attempt("white", 28, true, 0.55)
		store.record_attempt("white", 49, false, 2.4)
	_check("Missed/slow square has much higher weakness than mastered square",
		store.square_weakness("white", 49) > store.square_weakness("white", 28) + 0.4)
	_check("Black perspective remains independent of White perspective",
		store.total_recorded_attempts("black") == 0 and store.total_recorded_attempts("white") == 8)
	_check("Weak square count detects b7", store.weak_square_count("white") >= 1)
	_check("Mastery store saves to disk", store.save_data())

	var reloaded := BoardVisionMasteryStore.new(tmp_path)
	reloaded.load_data()
	_check("Reloaded mastery store preserves attempts", reloaded.total_recorded_attempts("white") == 8)
	var picked := reloaded.pick_adaptive_square("white", 28)
	_check("Adaptive picker respects exclude_sq and returns valid square", picked >= 0 and picked < 64 and picked != 28)

	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

func _test_board_vision_hanging_pieces() -> void:
	# White queen on d5 is attacked by Black's knight on f6 and defended by nothing.
	var state := ChessBoardState.new()
	state.load_fen("4k3/8/5n2/3Q4/8/8/8/4K3 w - - 0 1")
	var hanging := BoardVisionDrill.find_hanging_pieces(state, ChessBoardState.WHITE)
	_check("Hanging queen on d5 detected", hanging.has(ChessBoardState.name_to_square("d5")), "got %s" % [hanging])

	# Defended version: a white rook now guards d5.
	var state2 := ChessBoardState.new()
	state2.load_fen("4k3/8/5n2/3Q4/8/8/3R4/4K3 w - - 0 1")
	var hanging2 := BoardVisionDrill.find_hanging_pieces(state2, ChessBoardState.WHITE)
	_check("Defended queen on d5 not flagged as hanging", not hanging2.has(ChessBoardState.name_to_square("d5")))

func _test_board_vision_pins() -> void:
	# White bishop on c4 pins Black's knight on e6 to the king on g8 (c4-e6-g8 diagonal).
	var state := ChessBoardState.new()
	state.load_fen("6k1/8/4n3/8/2B5/8/8/4K3 b - - 0 1")
	var pinned := BoardVisionDrill.find_pinned_pieces(state, ChessBoardState.BLACK)
	_check("Knight pinned on e6 detected", pinned.has(ChessBoardState.name_to_square("e6")), "got %s" % [pinned])

func _test_board_vision_checks_available() -> void:
	# White queen on h4 can check the king on e8 via Qe4+ (down the e-file).
	var state := ChessBoardState.new()
	state.load_fen("4k3/8/8/8/7Q/8/8/4K3 w - - 0 1")
	var checks := BoardVisionDrill.find_available_checks(state, ChessBoardState.WHITE)
	_check("At least one check found for White", not checks.is_empty())
	var found_e4_check := false
	for m in checks:
		if m["to"] == ChessBoardState.name_to_square("e4"):
			found_e4_check = true
	_check("Qe4+ identified among available checks", found_e4_check)

func _test_board_vision_notation_sequence() -> void:
	var fen := ChessBoardState.START_FEN
	var book := ["e4", "e5", "Nf3"]
	var correct := BoardVisionDrill.check_notation_sequence(fen, book, ["e4", "e5", "Nf3"])
	_check("Correct notation sequence accepted", correct["correct"])

	var wrong := BoardVisionDrill.check_notation_sequence(fen, book, ["e4", "e5", "Nc3"])
	_check("Incorrect notation sequence rejected at the right ply", not wrong["correct"] and wrong["first_wrong_index"] == 2)

	var incomplete := BoardVisionDrill.check_notation_sequence(fen, book, ["e4"])
	_check("Incomplete notation sequence rejected", not incomplete["correct"] and incomplete["first_wrong_index"] == 1)

## --- OpeningTrainer ---

func _test_opening_trainer_guided_and_test_mode() -> void:
	var trainer_o := OpeningTrainer.new()
	var italian := {
		"name": "Test Italian",
		"perspective": "White",
		"moves": ["e4", "e5", "Nf3", "Nc6", "Bc4"],
		"key_ideas": ["Control the center."],
	}
	trainer_o.start_opening(italian)

	# Guided mode: play through the whole line.
	var guided_moves: Array = []
	while not trainer_o.is_finished():
		var step := trainer_o.guided_play_next()
		_check("Guided step resolved to a real move", not step.get("move", {}).is_empty())
		guided_moves.append(step["san"])
	_check("Guided mode played the full book line", guided_moves == italian["moves"], "got %s" % [guided_moves])
	_check("Guided mode reaches the expected final FEN",
		trainer_o.state.to_fen().begins_with("r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R"))

	# Test mode: wrong guess should hint without advancing; correct guess should
	# advance and auto-play Black's reply.
	var trainer_t := OpeningTrainer.new()
	trainer_t.start_opening(italian)

	var wrong := trainer_t.test_attempt("d4")
	_check("Wrong test-mode guess rejected with a hint", not wrong["correct"] and wrong.has("hint"))
	_check("Wrong guess does not advance the line", trainer_t.move_index == 0)

	var right := trainer_t.test_attempt("e4")
	_check("Correct test-mode guess accepted", right["correct"])
	_check("Correct guess auto-plays Black's reply", trainer_t.move_index == 2, "move_index=%d" % trainer_t.move_index)

	trainer_t.test_attempt("Nf3")
	trainer_t.test_attempt("Bc4")
	_check("Test mode finishes after the full line", trainer_t.is_finished())

func _test_opening_trainer_dataset_is_legal() -> void:
	var trainer_o := OpeningTrainer.new()
	var loaded := trainer_o.load_openings("res://assets/data/openings.json")
	_check("openings.json loads", loaded)
	_check("openings.json has >= 20 comprehensive entries", trainer_o.openings.size() >= 20, "got %d" % trainer_o.openings.size())

	for opening in trainer_o.openings:
		var t := OpeningTrainer.new()
		t.start_opening(opening)
		var ok := true
		while not t.is_finished():
			var step: Dictionary = t.guided_play_next()
			if step.get("move", {}).is_empty():
				ok = false
				break
		_check("Opening '%s' book line is fully legal" % opening.get("name", "?"), ok)

## --- PuzzleTrainer ---

func _test_puzzle_trainer_solve_flow() -> void:
	var trainer_p := PuzzleTrainer.new()
	var loaded := trainer_p.load_puzzles("res://assets/data/puzzles.json")
	_check("puzzles.json loads", loaded)
	_check("puzzles.json has entries", trainer_p.puzzles.size() > 0)

	# Solve the first puzzle (mate-in-2: Bc3+ Ka4 Qb4#) to exercise the full
	# correct/incorrect/auto-reply/solved pipeline end to end.
	var puzzle: Dictionary = trainer_p.puzzles[0]
	trainer_p.start_puzzle(puzzle)

	var wrong := trainer_p.attempt_move("Qb2")
	_check("Wrong puzzle guess rejected", not wrong["correct"])
	_check("Wrong guess does not advance the puzzle", trainer_p.move_index == 0)

	var first := trainer_p.attempt_move("Bc3+")
	_check("Correct first move accepted", first["correct"])
	_check("Forced opponent reply auto-played", trainer_p.move_index == 2, "move_index=%d" % trainer_p.move_index)
	_check("Puzzle not yet solved", not first.get("solved", false))

	var second := trainer_p.attempt_move("Qb4#")
	_check("Final mating move accepted", second["correct"])
	_check("Puzzle reports solved", second.get("solved", false))
	_check("Board is actually in checkmate", MoveValidator.is_checkmate(trainer_p.state))

func _test_puzzle_sampling_and_metrics() -> void:
	var trainer_p := PuzzleTrainer.new()
	trainer_p.load_puzzles("res://assets/data/puzzles.json")
	_check("Expanded puzzle pool has >= 40 puzzles", trainer_p.puzzles.size() >= 40, "got %d" % trainer_p.puzzles.size())
	_check("Mate-in-1 filter returns puzzles", trainer_p.filter_puzzles(1).size() >= 10)
	_check("Mate-in-2 filter returns puzzles", trainer_p.filter_puzzles(2).size() >= 10)
	_check("Mate-in-3 filter returns puzzles", trainer_p.filter_puzzles(3).size() >= 10)

	var q := trainer_p.sample_random_queue(2)
	_check("Random queue matches Mate-in-2 pool size", q.size() == trainer_p.filter_puzzles(2).size())

	# Verify Black-to-move puzzles solve cleanly through attempt_move()
	var black_puzzle: Dictionary = {}
	for p in trainer_p.puzzles:
		if str(p.get("perspective", "")) == "Black" and PuzzleTrainer.puzzle_mate_in(p) >= 2:
			black_puzzle = p
			break
	_check("Dataset includes Black-to-move multi-move puzzles", not black_puzzle.is_empty())
	if not black_puzzle.is_empty():
		trainer_p.start_puzzle(black_puzzle)
		var moves: Array = black_puzzle["solution_moves"]
		var last_res: Dictionary = {}
		for i in range(0, moves.size(), 2):
			last_res = trainer_p.attempt_move(moves[i])
		_check("Black-to-move puzzle solves via attempt_move()", last_res.get("solved", false))

	# Verify PuzzleMetricsStore persistence
	var tmp_path := "/tmp/vishy_test_puzzle_metrics.json"
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)
	var store := PuzzleMetricsStore.new(tmp_path)
	store.load_history()
	_check("Empty puzzle metrics store starts with 0 sessions", store.sessions.is_empty())
	var ok := store.record_session({
		"timestamp": 1700000000,
		"date_iso": "2026-12-14 15:00:00",
		"difficulty": "all",
		"duration_limit_sec": 180,
		"elapsed_sec": 180.0,
		"solved": 9,
		"attempts": 10,
		"clean_solves": 8,
		"accuracy": 80.0,
		"avg_solve_sec": 18.0,
		"best_streak": 5,
		"correct_per_min": 3.0,
	})
	_check("Puzzle metrics store saves session", ok)
	var reloaded := PuzzleMetricsStore.new(tmp_path)
	reloaded.load_history()
	_check("Reloaded puzzle metrics store restores session", reloaded.sessions.size() == 1)
	_check("Puzzle personal best solved computed", reloaded.personal_best_solved("all", 180) == 9)
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

	# Verify PuzzleSrsStore scheduling and persistence
	var srs_path := "/tmp/vishy_test_puzzle_srs.json"
	if FileAccess.file_exists(srs_path):
		DirAccess.remove_absolute(srs_path)
	var srs := PuzzleSrsStore.new(srs_path)
	srs.load_data()
	var t0 := 1700000000
	var c1 := srs.record_outcome("p1", "clean", t0)
	_check("Clean solve advances SRS box to 1 (1 day interval)", int(c1["box"]) == 1 and int(c1["next_due_ts"]) == t0 + 86400)
	var c1b := srs.record_outcome("p1", "clean", t0 + 86400)
	_check("Second clean solve advances SRS box to 2 (3 day interval)", int(c1b["box"]) == 2 and int(c1b["next_due_ts"]) == t0 + 86400 + 3 * 86400)
	var c2 := srs.record_outcome("p2", "missed", t0)
	_check("Missed puzzle resets to box 0 (due immediately)", int(c2["box"]) == 0 and int(c2["lapses"]) == 1)
	var c3 := srs.record_outcome("p3", "mistake", t0)
	_check("Mistake solve sets box 1 (short 1-day review)", int(c3["box"]) == 1)

	var pool := [{"id": "p1"}, {"id": "p2"}, {"id": "p3"}, {"id": "p4"}]
	var smart_q := srs.build_smart_queue(pool, t0 + 10)
	_check("Smart queue puts due missed puzzle first", str(smart_q[0]["id"]) == "p2")
	_check("Smart queue puts unseen puzzle before future-scheduled ones", str(smart_q[1]["id"]) == "p4")

	var srs_reloaded := PuzzleSrsStore.new(srs_path)
	srs_reloaded.load_data()
	_check("Reloaded SRS store preserves due count", srs_reloaded.count_due(pool, t0 + 10) == 1)
	if FileAccess.file_exists(srs_path):
		DirAccess.remove_absolute(srs_path)

func _test_humanized_timestamps() -> void:
	var now_unix := 1797650000
	var now_local := {"year": 2026, "month": 12, "day": 19, "hour": 10, "minute": 30, "second": 0}
	_check("Just now (<60s)", ScreenChrome.format_session_timestamp({"timestamp": now_unix - 20}, now_unix, now_local) == "Just now")
	_check("Minutes ago", ScreenChrome.format_session_timestamp({"timestamp": now_unix - 300}, now_unix, now_local) == "5m ago")
	_check("Hours ago (<6h)", ScreenChrome.format_session_timestamp({"timestamp": now_unix - 7200}, now_unix, now_local) == "2h ago")
	_check("Today with 12h time (>=6h)", ScreenChrome.format_session_timestamp({"timestamp": now_unix - 28800, "date_iso": "2026-12-19 02:30:00"}, now_unix, now_local) == "Today, 2:30 AM")
	_check("Yesterday with 12h time", ScreenChrome.format_session_timestamp({"timestamp": now_unix - 86400, "date_iso": "2026-12-18 16:15:00"}, now_unix, now_local) == "Yesterday, 4:15 PM")
	_check("Same year date", ScreenChrome.format_session_timestamp({"timestamp": now_unix - 5 * 86400, "date_iso": "2026-12-14 14:00:00"}, now_unix, now_local) == "Dec 14, 2:00 PM")
	_check("Previous year date", ScreenChrome.format_session_timestamp({"timestamp": now_unix - 400 * 86400, "date_iso": "2025-11-15 09:05:00"}, now_unix, now_local) == "Nov 15, 2025")
	_check("Fallback when timestamp missing", ScreenChrome.format_session_timestamp({"date_iso": "2026-12-18 12:00:00"}, now_unix, now_local) == "Yesterday, 12:00 PM")

func _test_puzzle_dataset_is_legal_and_mates() -> void:
	var t := PuzzleTrainer.new()
	var loaded := t.load_puzzles("res://assets/data/puzzles.json")
	_check("puzzles.json loads for dataset check", loaded)

	for puzzle in t.puzzles:
		var pt := PuzzleTrainer.new()
		pt.puzzles = t.puzzles
		pt.start_puzzle(puzzle)
		var ok := true
		while not pt.is_finished():
			var move: Dictionary = pt._apply_solution_move_at_index(pt.move_index)
			if move.is_empty():
				ok = false
				break
		_check("Puzzle '%s' solution line is fully legal" % puzzle.get("id", "?"), ok)
		if ok:
			_check("Puzzle '%s' solution line ends in checkmate" % puzzle.get("id", "?"), MoveValidator.is_checkmate(pt.state))

## --- EndgameTrainer (sync dataset check; async classification below) ---

func _test_endgame_dataset_loads_and_is_legal() -> void:
	var t := EndgameTrainer.new()
	var loaded := t.load_endgames("res://assets/data/endgames.json")
	_check("endgames.json loads", loaded)
	_check("endgames.json has >= 20 comprehensive entries", t.scenarios.size() >= 20, "got %d" % t.scenarios.size())

	for scenario in t.scenarios:
		var state := ChessBoardState.new()
		state.load_fen(scenario["fen"])
		var round_trip_ok: bool = state.to_fen().split(" ")[0] == scenario["fen"].split(" ")[0]
		_check("Endgame '%s' FEN parses sanely" % scenario.get("name", "?"), round_trip_ok)

		var demo_moves: Array = scenario.get("moves", [])
		_check("Endgame '%s' has demo moves" % scenario.get("name", "?"), not demo_moves.is_empty())
		var et := EndgameTrainer.new()
		et.start_scenario(scenario)
		var played := 0
		var ok := true
		while not et.is_demo_finished():
			var step: Dictionary = et.demo_play_next()
			if step.get("move", {}).is_empty():
				ok = false
				break
			played += 1
		_check("Endgame '%s' demo line is fully legal (%d plies)" % [scenario.get("name", "?"), demo_moves.size()], ok and played == demo_moves.size())
		if ok and played > 0:
			var back := et.demo_step_back()
			_check("Endgame '%s' supports stepping back" % scenario.get("name", "?"), not back.is_empty() and et.move_index == played - 1)

func _test_next_move_button_advances_to_next_instance() -> void:
	# OpeningTrainerScreen: defaults to Random; Next advances to a fresh random opening;
	# specific picker selection advances sequentially.
	var opening_scene: PackedScene = load("res://src/ui/OpeningTrainerScreen.tscn")
	var os := opening_scene.instantiate()
	root.add_child(os)
	var o_next: Button = os.get_node("%NextMoveButton")
	var o_picker: OptionButton = os.get_node("%OpeningPicker")
	var o_label: Label = os.get_node("%CurrentOpeningLabel")
	_check("OpeningTrainer defaults to 'Random' with 'Next Move'", o_picker.selected == 0 and o_picker.get_item_text(0) == "Random" and o_next.text == "Next Move", "sel=%d text='%s'" % [o_picker.selected, o_next.text])
	_check("OpeningTrainer displays current opening name label", o_label.text.contains(os.trainer.current_opening.get("name", "")), "got '%s'" % o_label.text)
	var first_random_opening: int = os._current_opening_index
	while not os.trainer.is_finished():
		o_next.pressed.emit()
	_check("OpeningTrainer button switches to 'Next' when line finishes", o_next.text == "Next" and not o_next.disabled, "text='%s' disabled=%s" % [o_next.text, str(o_next.disabled)])
	o_next.pressed.emit()
	_check("OpeningTrainer 'Next' in Random deals a different opening and resets to 'Next Move'", o_picker.selected == 0 and os._current_opening_index != first_random_opening and o_next.text == "Next Move", "sel=%d idx=%d prev=%d text='%s'" % [o_picker.selected, os._current_opening_index, first_random_opening, o_next.text])
	o_picker.select(1)
	o_picker.item_selected.emit(1)
	while not os.trainer.is_finished():
		o_next.pressed.emit()
	o_next.pressed.emit()
	_check("OpeningTrainer 'Next' on specific opening advances sequentially to index 2", o_picker.selected == 2 and o_next.text == "Next Move", "sel=%d text='%s'" % [o_picker.selected, o_next.text])
	os.queue_free()

	# EndgameTrainerScreen: defaults to Random; Next advances to a fresh random scenario;
	# specific picker selection advances sequentially.
	var endgame_scene: PackedScene = load("res://src/ui/EndgameTrainerScreen.tscn")
	var es := endgame_scene.instantiate()
	root.add_child(es)
	var e_next: Button = es.get_node("%NextMoveButton")
	var e_picker: OptionButton = es.get_node("%ScenarioPicker")
	var e_label: Label = es.get_node("%CurrentScenarioLabel")
	_check("EndgameTrainer defaults to 'Random' with 'Next Move'", e_picker.selected == 0 and e_picker.get_item_text(0) == "Random" and e_next.text == "Next Move", "sel=%d text='%s'" % [e_picker.selected, e_next.text])
	_check("EndgameTrainer displays current scenario name label", e_label.text.contains(es.trainer.current_scenario.get("name", "")), "got '%s'" % e_label.text)
	var first_random_scenario: int = es._current_scenario_index
	while not es.trainer.is_demo_finished():
		e_next.pressed.emit()
	_check("EndgameTrainer button switches to 'Next' when demo finishes", e_next.text == "Next" and not e_next.disabled, "text='%s' disabled=%s" % [e_next.text, str(e_next.disabled)])
	e_next.pressed.emit()
	_check("EndgameTrainer 'Next' in Random deals a different scenario and resets to 'Next Move'", e_picker.selected == 0 and es._current_scenario_index != first_random_scenario and e_next.text == "Next Move", "sel=%d idx=%d prev=%d text='%s'" % [e_picker.selected, es._current_scenario_index, first_random_scenario, e_next.text])
	e_picker.select(1)
	e_picker.item_selected.emit(1)
	while not es.trainer.is_demo_finished():
		e_next.pressed.emit()
	e_next.pressed.emit()
	_check("EndgameTrainer 'Next' on specific scenario advances sequentially to index 2", e_picker.selected == 2 and e_next.text == "Next Move", "sel=%d text='%s'" % [e_picker.selected, e_next.text])
	if es.worker != null:
		es.worker.shutdown()
	es.queue_free()

## --- Async engine-verified EndgameTrainer classification ---

func _process(_delta: float) -> bool:
	frames_elapsed += 1
	if frames_elapsed == 1:
		_test_next_move_button_advances_to_next_instance()
	if frames_elapsed > MAX_FRAMES and endgame_stage < 10:
		_check("Endgame classification stages completed before timeout", false, "(stuck at stage %d)" % endgame_stage)
		_finish()
		return true

	match endgame_stage:
		1:
			# Stalemate blunder: White Kg6, Qg1, Black Kh8; Kh6?? stalemates Black.
			trainer.start_scenario({"fen": "7k/8/6K1/8/8/8/8/6Q1 w - - 0 1", "perspective": "White", "outcome": "win"})
			trainer.move_evaluated.connect(_on_blunder_evaluated, CONNECT_ONE_SHOT)
			trainer.attempt_move("Kh6")
			if endgame_stage == 1:  # attempt_move resolves synchronously for terminal positions
				endgame_stage = 2
		3:
			# Safe move from the same starting position should stay clearly winning.
			trainer.start_scenario({"fen": "7k/8/6K1/8/8/8/8/6Q1 w - - 0 1", "perspective": "White", "outcome": "win"})
			trainer.move_evaluated.connect(_on_safe_evaluated, CONNECT_ONE_SHOT)
			trainer.attempt_move("Kf7")
			endgame_stage = 4
		5:
			_check("Stalemate blunder correctly flagged as off-track", blunder_result.get("still_on_track") == false, "got %s" % [blunder_result])
			_check("Safe move correctly flagged as still on-track", safe_result.get("still_on_track") == true, "got %s" % [safe_result])
			_finish()
			return true

	return false

func _on_blunder_evaluated(result: Dictionary) -> void:
	blunder_result = result
	endgame_stage = 3

func _on_safe_evaluated(result: Dictionary) -> void:
	safe_result = result
	endgame_stage = 5

func _finish() -> void:
	if worker != null:
		worker.shutdown()
	print("\n--- Results: %d passed, %d failed ---" % [passed, failures])
	quit(1 if failures > 0 else 0)
