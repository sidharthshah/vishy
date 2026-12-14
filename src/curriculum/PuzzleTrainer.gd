extends RefCounted
class_name PuzzleTrainer

## Chess puzzle mode: loads forced-mate puzzles from puzzles.json (each one
## engine-verified at depth 20+ before being written down — see DEVNOTE.md)
## and asks the student to find their side's moves. Opponent replies in the
## solution are forced (they're part of a checkmate sequence) and auto-play,
## matching OpeningTrainer's Test Mode pattern.

var puzzles: Array = []
var current_puzzle: Dictionary = {}
var state: ChessBoardState
var move_index: int = 0
var perspective_color: int = ChessBoardState.WHITE

func load_puzzles(path: String = "res://assets/data/puzzles.json") -> bool:
	if not FileAccess.file_exists(path):
		push_error("PuzzleTrainer: puzzles file not found: %s" % path)
		return false
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_ARRAY:
		push_error("PuzzleTrainer: malformed puzzles JSON at %s" % path)
		return false
	puzzles = parsed
	return true

static func puzzle_mate_in(puzzle: Dictionary) -> int:
	if puzzle.has("mate_in"):
		return int(puzzle["mate_in"])
	var moves: Array = puzzle.get("solution_moves", [])
	return (moves.size() + 1) / 2

func filter_puzzles(mate_in_filter: int = 0) -> Array:
	if mate_in_filter <= 0:
		return puzzles.duplicate()
	var result: Array = []
	for p in puzzles:
		if puzzle_mate_in(p) == mate_in_filter:
			result.append(p)
	return result

## Returns a freshly shuffled copy of puzzles matching `mate_in_filter`
## (0 = all difficulties, 1/2/3 = Mate in 1/2/3).
func sample_random_queue(mate_in_filter: int = 0) -> Array:
	var pool := filter_puzzles(mate_in_filter)
	pool.shuffle()
	return pool

func start_puzzle(puzzle: Dictionary) -> void:
	current_puzzle = puzzle
	move_index = 0
	state = ChessBoardState.new()
	state.load_fen(puzzle["fen"])
	perspective_color = ChessBoardState.WHITE if puzzle.get("perspective", "White") == "White" else ChessBoardState.BLACK

func is_finished() -> bool:
	var moves: Array = current_puzzle.get("solution_moves", [])
	return move_index >= moves.size()

func is_solved() -> bool:
	return is_finished() and MoveValidator.is_checkmate(state)

## Returns the move dict ({from, to, promo}) for the expected solution move at
## the current ply, or {} if finished. Used by the UI to draw solution arrows.
func next_solution_move() -> Dictionary:
	if is_finished() or state == null:
		return {}
	var moves: Array = current_puzzle.get("solution_moves", [])
	var san: String = moves[move_index]
	var legal := MoveValidator.generate_legal_moves(state)
	var move: Variant = SanNotation.find_move_for_san(state, legal, san)
	return move if move is Dictionary else {}

## Formats the full solution line as a space-separated SAN string (e.g. "Bc3+ Ka4 Qb4#").
static func format_solution_line(puzzle: Dictionary) -> String:
	var moves: Array = puzzle.get("solution_moves", [])
	return " ".join(PackedStringArray(moves))

static func _side_to_move_for_index(i: int) -> int:
	return ChessBoardState.WHITE if i % 2 == 0 else ChessBoardState.BLACK

func _apply_solution_move_at_index(i: int) -> Dictionary:
	var moves: Array = current_puzzle["solution_moves"]
	var san: String = moves[i]
	var legal := MoveValidator.generate_legal_moves(state)
	var move: Variant = SanNotation.find_move_for_san(state, legal, san)
	if move == null:
		push_error("PuzzleTrainer: solution move '%s' is not legal in position %s" % [san, state.to_fen()])
		return {}
	state.apply_move(move)
	move_index += 1
	return move

## Auto-plays forced opponent replies until it's the student's turn or the puzzle ends.
func advance_opponent_moves() -> Array:
	var played: Array = []
	while not is_finished() and state.side_to_move != perspective_color:
		played.append(_apply_solution_move_at_index(move_index))
	return played

## Checks `user_san` against the solution move at the current ply. On a
## match, applies it and auto-plays any forced opponent reply. On a miss,
## state is left unchanged so the student can retry.
func attempt_move(user_san: String) -> Dictionary:
	if is_finished():
		return {"correct": false, "finished": true}

	var idx := move_index
	var legal := MoveValidator.generate_legal_moves(state)
	var expected_san: String = current_puzzle["solution_moves"][idx]
	var expected_move: Variant = SanNotation.find_move_for_san(state, legal, expected_san)
	var attempted_move: Variant = SanNotation.find_move_for_san(state, legal, user_san)

	var matches := false
	if attempted_move != null and expected_move != null:
		matches = attempted_move["from"] == expected_move["from"] \
			and attempted_move["to"] == expected_move["to"] \
			and attempted_move["promo"] == expected_move["promo"]

	if matches:
		_apply_solution_move_at_index(idx)
		var opponent_replies := advance_opponent_moves()
		return {"correct": true, "finished": is_finished(), "solved": is_solved(), "opponent_replies": opponent_replies}

	return {"correct": false, "finished": false}
