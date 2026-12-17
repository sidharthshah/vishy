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
var move_index: int = 0
var _diverged_from_demo: bool = false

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
	move_index = 0
	_diverged_from_demo = false
	state = ChessBoardState.new()
	state.load_fen(scenario["fen"])
	student_color = ChessBoardState.WHITE if scenario.get("perspective", "White") == "White" else ChessBoardState.BLACK

func is_demo_finished() -> bool:
	var moves: Array = current_scenario.get("moves", [])
	return _diverged_from_demo or move_index >= moves.size()

func _apply_demo_move_at_index(i: int) -> Dictionary:
	var moves: Array = current_scenario.get("moves", [])
	if i < 0 or i >= moves.size():
		return {}
	var san: String = moves[i]
	var legal := MoveValidator.generate_legal_moves(state)
	var move: Variant = SanNotation.find_move_for_san(state, legal, san)
	if move == null:
		push_error("EndgameTrainer: demo move '%s' is not legal in position %s" % [san, state.to_fen()])
		return {}
	state.apply_move(move)
	move_index += 1
	return move

func _note_for_index(i: int) -> String:
	var notes: Array = current_scenario.get("move_notes", [])
	if i >= 0 and i < notes.size():
		return str(notes[i])
	var principles: Array = current_scenario.get("key_principles", [])
	if principles.is_empty():
		return ""
	return str(principles[i % principles.size()])

## Steps forward one ply in the scenario's guided demonstration line.
func demo_play_next() -> Dictionary:
	if is_demo_finished():
		return {}
	var idx := move_index
	var mover := state.side_to_move
	var san: String = current_scenario["moves"][idx]
	var move := _apply_demo_move_at_index(idx)
	if move.is_empty():
		return {}
	return {
		"san": san,
		"move": move,
		"is_student_move": mover == student_color,
		"note": _note_for_index(idx),
	}

## Steps back one ply in the scenario's guided demonstration line.
func demo_step_back() -> Dictionary:
	if move_index <= 0 or current_scenario.is_empty():
		return {}
	var target_index := move_index - 1
	state = ChessBoardState.new()
	state.load_fen(current_scenario["fen"])
	move_index = 0
	_diverged_from_demo = false
	if target_index == 0:
		return {"at_start": true}
	var last_move: Dictionary = {}
	var last_mover: int = state.side_to_move
	for i in range(target_index):
		last_mover = state.side_to_move
		last_move = _apply_demo_move_at_index(i)
	var idx := target_index - 1
	var san: String = current_scenario["moves"][idx]
	return {
		"at_start": false,
		"san": san,
		"move": last_move,
		"is_student_move": last_mover == student_color,
		"note": _note_for_index(idx),
	}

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

	# Keep demo cursor synchronized if the manual move matches the demo line;
	# otherwise mark the session as branched into free play.
	var demo_moves: Array = current_scenario.get("moves", [])
	if not _diverged_from_demo and move_index < demo_moves.size():
		var expected_move: Variant = SanNotation.find_move_for_san(state, legal, demo_moves[move_index])
		if expected_move != null and move["from"] == expected_move["from"] and move["to"] == expected_move["to"] and move["promo"] == expected_move["promo"]:
			move_index += 1
		else:
			_diverged_from_demo = true
	else:
		_diverged_from_demo = true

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
