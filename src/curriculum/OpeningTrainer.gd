extends RefCounted
class_name OpeningTrainer

## Module 2: move-tree guided repertoire trainer. Loads structured lines from
## openings.json and drives them against a ChessBoardState — Guided Mode
## auto-plays the whole line with commentary on the student's side's moves;
## Test Mode asks the student to supply their side's moves from memory,
## auto-playing the opponent's replies, and hints (rather than reveals) on
## a wrong guess.

var openings: Array = []
var current_opening: Dictionary = {}
var state: ChessBoardState
var move_index: int = 0
var perspective_color: int = ChessBoardState.WHITE

func load_openings(path: String = "res://assets/data/openings.json") -> bool:
	if not FileAccess.file_exists(path):
		push_error("OpeningTrainer: openings file not found: %s" % path)
		return false
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_ARRAY:
		push_error("OpeningTrainer: malformed openings JSON at %s" % path)
		return false
	openings = parsed
	return true

func start_opening(opening: Dictionary) -> void:
	current_opening = opening
	move_index = 0
	state = ChessBoardState.new()
	state.load_fen(ChessBoardState.START_FEN)
	perspective_color = ChessBoardState.WHITE if opening.get("perspective", "White") == "White" else ChessBoardState.BLACK

func is_finished() -> bool:
	var moves: Array = current_opening.get("moves", [])
	return move_index >= moves.size()

static func _side_to_move_for_index(i: int) -> int:
	return ChessBoardState.WHITE if i % 2 == 0 else ChessBoardState.BLACK

## Applies the book move at ply `i` (assumed legal; caller is responsible for
## only calling this against a well-formed opening line). Returns the move
## dict, or {} if the book SAN could not be resolved to a legal move.
func _apply_book_move_at_index(i: int) -> Dictionary:
	var moves: Array = current_opening["moves"]
	var san: String = moves[i]
	var legal := MoveValidator.generate_legal_moves(state)
	var move: Variant = SanNotation.find_move_for_san(state, legal, san)
	if move == null:
		push_error("OpeningTrainer: book move '%s' is not legal in position %s" % [san, state.to_fen()])
		return {}
	state.apply_move(move)
	move_index += 1
	return move

func _key_idea_for_index(i: int) -> String:
	var ideas: Array = current_opening.get("key_ideas", [])
	if ideas.is_empty():
		return ""
	return ideas[i % ideas.size()]

## --- Guided Mode ---

## Auto-plays the next ply regardless of side.
## Returns {"san": String, "move": Dictionary, "is_perspective_move": bool, "key_idea": String}.
func guided_play_next() -> Dictionary:
	if is_finished():
		return {}
	var idx := move_index
	var mover := _side_to_move_for_index(idx)
	var san: String = current_opening["moves"][idx]
	var move := _apply_book_move_at_index(idx)
	var is_perspective_move := mover == perspective_color
	return {
		"san": san,
		"move": move,
		"is_perspective_move": is_perspective_move,
		"key_idea": _key_idea_for_index(idx) if is_perspective_move else "",
	}

## Steps back one ply in Guided Mode by replaying from the starting position.
## Returns {"at_start": true} when returning to ply 0, or the previous ply's
## step dictionary (matching guided_play_next) with "at_start": false.
func guided_step_back() -> Dictionary:
	if move_index <= 0 or current_opening.is_empty():
		return {}
	var target_index := move_index - 1
	state = ChessBoardState.new()
	state.load_fen(ChessBoardState.START_FEN)
	move_index = 0
	if target_index == 0:
		return {"at_start": true}
	var last_move: Dictionary = {}
	for i in range(target_index):
		last_move = _apply_book_move_at_index(i)
	var idx := target_index - 1
	var mover := _side_to_move_for_index(idx)
	var san: String = current_opening["moves"][idx]
	var is_perspective_move := mover == perspective_color
	return {
		"at_start": false,
		"san": san,
		"move": last_move,
		"is_perspective_move": is_perspective_move,
		"key_idea": _key_idea_for_index(idx) if is_perspective_move else "",
	}

## --- Test Mode ---

## Auto-plays opponent moves until it's the student's turn or the line ends.
func advance_opponent_moves() -> Array:
	var played: Array = []
	while not is_finished() and _side_to_move_for_index(move_index) != perspective_color:
		played.append(_apply_book_move_at_index(move_index))
	return played

## Checks `user_san` against the book move at the current ply. On a match,
## applies it and auto-plays any opponent reply. On a miss, state is left
## unchanged so the student can retry.
func test_attempt(user_san: String) -> Dictionary:
	if is_finished():
		return {"correct": false, "finished": true}

	var idx := move_index
	var legal := MoveValidator.generate_legal_moves(state)
	var expected_san: String = current_opening["moves"][idx]
	var expected_move: Variant = SanNotation.find_move_for_san(state, legal, expected_san)
	var attempted_move: Variant = SanNotation.find_move_for_san(state, legal, user_san)

	var matches := false
	if attempted_move != null and expected_move != null:
		matches = attempted_move["from"] == expected_move["from"] \
			and attempted_move["to"] == expected_move["to"] \
			and attempted_move["promo"] == expected_move["promo"]

	if matches:
		_apply_book_move_at_index(idx)
		var opponent_replies := advance_opponent_moves()
		return {"correct": true, "finished": is_finished(), "opponent_replies": opponent_replies}

	return {
		"correct": false,
		"finished": false,
		"expected_san": expected_san,
		"hint": _key_idea_for_index(idx) if not _key_idea_for_index(idx).is_empty() else "Think about this opening's main plan before guessing again.",
	}
