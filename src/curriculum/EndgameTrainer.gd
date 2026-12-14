extends Node
class_name EndgameTrainer

## Module 3: categorized endgame drills, engine-verified at high depth.
## Loads scenarios from endgames.json, plays the student's moves, and asks a
## Stockfish UciWorker (depth 20+) whether the position is still winning/
## drawing per the scenario's stated outcome — catching the moment a student
## converts a theoretical win into merely a draw, or a draw into a loss.

signal move_rejected(reason: String)
signal move_evaluated(result: Dictionary)  # {"san": String, "still_on_track": bool, "cp": Variant, "mate": Variant}

const VERIFY_DEPTH := 20
const WIN_THRESHOLD_CP := 150
const LOSS_THRESHOLD_CP := -150

var scenarios: Array = []
var current_scenario: Dictionary = {}
var state: ChessBoardState
var student_color: int = ChessBoardState.WHITE

var worker: UciWorker
var _pending_san: String = ""
var _latest_info: Dictionary = {}

func load_endgames(path: String = "res://assets/data/endgames.json") -> bool:
	if not FileAccess.file_exists(path):
		push_error("EndgameTrainer: endgames file not found: %s" % path)
		return false
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_ARRAY:
		push_error("EndgameTrainer: malformed endgames JSON at %s" % path)
		return false
	scenarios = parsed
	return true

func start_scenario(scenario: Dictionary) -> void:
	current_scenario = scenario
	state = ChessBoardState.new()
	state.load_fen(scenario["fen"])
	student_color = ChessBoardState.WHITE if scenario.get("perspective", "White") == "White" else ChessBoardState.BLACK

## Must be called once with a started UciWorker before attempt_move() is used.
func attach_worker(w: UciWorker) -> void:
	worker = w
	if not worker.evaluation_updated.is_connected(_on_evaluation_updated):
		worker.evaluation_updated.connect(_on_evaluation_updated)
	if not worker.best_move_ready.is_connected(_on_best_move_ready):
		worker.best_move_ready.connect(_on_best_move_ready)

## Validates and applies `san` for the student's side, then kicks off async
## engine verification (result arrives via the move_evaluated signal).
## Returns false immediately (synchronously) if the move is illegal.
func attempt_move(san: String) -> bool:
	var legal := MoveValidator.generate_legal_moves(state)
	var move: Variant = SanNotation.find_move_for_san(state, legal, san)
	if move == null:
		move_rejected.emit("'%s' is not a legal move here." % san)
		return false

	_pending_san = san
	state.apply_move(move)
	_latest_info = {}

	# Terminal positions (checkmate/stalemate) are decided by our own
	# validated rules engine, not Stockfish: Stockfish reports a bare
	# "bestmove (none)" with no pv/score line for these, which would
	# otherwise leave the engine round-trip waiting for data that never
	# arrives.
	if MoveValidator.is_checkmate(state):
		move_evaluated.emit({"san": san, "still_on_track": true, "cp": null, "mate": 0})
		return true
	if MoveValidator.is_stalemate(state):
		var on_track: bool = current_scenario.get("outcome", "win") == "draw"
		move_evaluated.emit({"san": san, "still_on_track": on_track, "cp": 0, "mate": null})
		return true

	if worker == null or not worker.is_running():
		push_warning("EndgameTrainer: no engine attached; skipping verification.")
		return true

	worker.stop_search()
	worker.set_position_fen(state.to_fen())
	worker.go_depth(VERIFY_DEPTH)
	return true

func _on_evaluation_updated(info: Dictionary) -> void:
	if info.get("multipv", 1) == 1:
		_latest_info = info

func _on_best_move_ready(_best: String, _ponder: String) -> void:
	if _latest_info.is_empty():
		return
	var result := _classify(_latest_info)
	result["san"] = _pending_san
	move_evaluated.emit(result)

## `info`'s cp/mate are reported from the side-to-move's perspective (the
## opponent, since the student just moved) — flip sign to view it from the
## student's perspective before judging against the scenario's outcome.
func _classify(info: Dictionary) -> Dictionary:
	var cp: Variant = info.get("cp")
	var mate: Variant = info.get("mate")
	var student_cp: Variant = null if cp == null else -int(cp)
	var student_mate: Variant = null if mate == null else -int(mate)

	var outcome: String = current_scenario.get("outcome", "win")
	var on_track: bool

	if student_mate != null:
		on_track = int(student_mate) > 0
	elif outcome == "win":
		on_track = student_cp != null and int(student_cp) >= WIN_THRESHOLD_CP
	else:  # "draw"
		on_track = student_cp == null or int(student_cp) > LOSS_THRESHOLD_CP

	return {"still_on_track": on_track, "cp": student_cp, "mate": student_mate}
