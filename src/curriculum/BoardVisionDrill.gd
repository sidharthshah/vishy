extends RefCounted
class_name BoardVisionDrill

## Module 1 drills: coordinate/color flash, threat & hanging-piece scanning,
## and FEN/notation translation. UI-agnostic by design so it can be driven
## headlessly by tests and by whatever scene wires it to BoardView.

var attempts_heatmap: Array = []  # 64 ints, indexed by target square
var correct_heatmap: Array = []   # 64 ints, indexed by target square
var reaction_times: Array = []    # seconds, one per answered prompt

func _init() -> void:
	reset()

func reset() -> void:
	attempts_heatmap.resize(64)
	attempts_heatmap.fill(0)
	correct_heatmap.resize(64)
	correct_heatmap.fill(0)
	reaction_times.clear()

## --- Coordinate & Color Flash Drill ---

## Returns {"kind": "coordinate", "target_square": int, "text": "Find f6"}
func generate_coordinate_prompt() -> Dictionary:
	var sq := randi() % 64
	return {"kind": "coordinate", "target_square": sq, "text": "Find %s" % ChessBoardState.square_name(sq)}

## Returns {"kind": "color_rank", "is_dark": bool, "rank": int, "text": "..."}
## Multiple squares satisfy a color+rank prompt; any of them is a correct answer.
func generate_color_rank_prompt() -> Dictionary:
	var rank := randi() % 8
	var is_dark := randi() % 2 == 0
	var color_word := "dark" if is_dark else "light"
	return {"kind": "color_rank", "is_dark": is_dark, "rank": rank, "text": "Click a %s square on the %d%s rank" % [color_word, rank + 1, _ordinal_suffix(rank + 1)]}

static func _ordinal_suffix(n: int) -> String:
	if n % 10 == 1 and n != 11:
		return "st"
	if n % 10 == 2 and n != 12:
		return "nd"
	if n % 10 == 3 and n != 13:
		return "rd"
	return "th"

static func is_dark_square(sq: int) -> bool:
	return (sq % 8 + sq / 8) % 2 == 0

## Records the outcome (heatmap + reaction time) and returns whether it was correct.
func answer_coordinate_prompt(prompt: Dictionary, clicked_square: int, elapsed_seconds: float) -> bool:
	var target: int = prompt["target_square"]
	var correct := clicked_square == target
	_record(target, correct, elapsed_seconds)
	return correct

func answer_color_rank_prompt(prompt: Dictionary, clicked_square: int, elapsed_seconds: float) -> bool:
	var correct: bool = is_dark_square(clicked_square) == prompt["is_dark"] and (clicked_square / 8) == prompt["rank"]
	_record(clicked_square, correct, elapsed_seconds)
	return correct

func _record(sq: int, correct: bool, elapsed_seconds: float) -> void:
	attempts_heatmap[sq] += 1
	if correct:
		correct_heatmap[sq] += 1
	reaction_times.append(elapsed_seconds)

func average_reaction_time() -> float:
	if reaction_times.is_empty():
		return 0.0
	var total := 0.0
	for t in reaction_times:
		total += t
	return total / reaction_times.size()

func total_attempts() -> int:
	var total := 0
	for sq in range(64):
		total += attempts_heatmap[sq]
	return total

func total_correct() -> int:
	var total := 0
	for sq in range(64):
		total += correct_heatmap[sq]
	return total

func overall_accuracy() -> float:
	var attempts := total_attempts()
	return 0.0 if attempts == 0 else float(total_correct()) / attempts

func build_session_summary(
	mode_name: String,
	duration_limit_sec: int,
	elapsed_sec: float,
	perspective: String = "white",
	coords_enabled: bool = false
) -> Dictionary:
	var attempts := total_attempts()
	var correct := total_correct()
	var safe_elapsed := maxf(elapsed_sec, 0.1)
	var cpm := (float(correct) / safe_elapsed) * 60.0 if attempts > 0 else 0.0
	return {
		"timestamp": int(Time.get_unix_time_from_system()),
		"date_iso": Time.get_datetime_string_from_system(false, true),
		"mode": mode_name,
		"duration_limit_sec": duration_limit_sec,
		"elapsed_sec": snappedf(elapsed_sec, 0.1),
		"attempts": attempts,
		"correct": correct,
		"accuracy": snappedf(overall_accuracy() * 100.0, 0.1),
		"avg_reaction_sec": snappedf(average_reaction_time(), 0.01),
		"correct_per_min": snappedf(cpm, 0.1),
		"perspective": perspective,
		"coords_enabled": coords_enabled,
	}

## --- Threat & Hanging-Piece Scanner ---

## Squares holding a `color` piece that is attacked by the opponent and not
## defended by any `color` piece. Deliberately simple (no value/overload
## weighting) to match the drill's "spot the undefended piece" framing.
static func find_hanging_pieces(state: ChessBoardState, color: int) -> Array:
	var hanging: Array = []
	for sq in range(64):
		var p: int = state.board[sq]
		if p == ChessBoardState.EMPTY or ChessBoardState.piece_color(p) != color:
			continue
		var attacked := MoveValidator.is_square_attacked(state, sq, -color)
		var defended := MoveValidator.is_square_attacked(state, sq, color)
		if attacked and not defended:
			hanging.append(sq)
	return hanging

## Squares holding a `color` piece that is pinned to its own king (removing
## it would expose the king to check).
static func find_pinned_pieces(state: ChessBoardState, color: int) -> Array:
	var pinned: Array = []
	var king_sq := state.king_square(color)
	if king_sq == -1:
		return pinned
	for sq in range(64):
		var p: int = state.board[sq]
		if p == ChessBoardState.EMPTY or ChessBoardState.piece_color(p) != color or ChessBoardState.piece_type(p) == 6:
			continue
		var probe := state.clone()
		probe.board[sq] = ChessBoardState.EMPTY
		if MoveValidator.is_square_attacked(probe, king_sq, -color):
			pinned.append(sq)
	return pinned

## Legal moves available to `color` (regardless of whose turn it technically
## is in `state`) that deliver check to the opposing king. Used to pose
## "find all the checks" puzzles from a static diagram.
static func find_available_checks(state: ChessBoardState, color: int) -> Array:
	var probe := state.clone()
	probe.side_to_move = color
	probe.en_passant_square = -1
	var checks: Array = []
	for m in MoveValidator.generate_legal_moves(probe):
		var child := probe.clone()
		child.apply_move(m)
		if MoveValidator.is_in_check(child, -color):
			checks.append(m)
	return checks

## --- FEN / Notation Translator ---

## Plays `attempted_san` moves one at a time against the book `san_sequence`
## starting from `fen`. Returns {"correct": bool, "first_wrong_index": int}
## (index == san_sequence.size() means the full sequence matched).
static func check_notation_sequence(fen: String, san_sequence: Array, attempted_san: Array) -> Dictionary:
	var state := ChessBoardState.new()
	state.load_fen(fen)

	for i in range(san_sequence.size()):
		if i >= attempted_san.size():
			return {"correct": false, "first_wrong_index": i}

		var legal := MoveValidator.generate_legal_moves(state)
		var expected_move: Variant = SanNotation.find_move_for_san(state, legal, san_sequence[i])
		if expected_move == null:
			push_error("check_notation_sequence: book move '%s' is not legal in position %s" % [san_sequence[i], state.to_fen()])
			return {"correct": false, "first_wrong_index": i}

		var attempted_move: Variant = SanNotation.find_move_for_san(state, legal, attempted_san[i])
		if attempted_move == null or attempted_move["from"] != expected_move["from"] or attempted_move["to"] != expected_move["to"] or attempted_move["promo"] != expected_move["promo"]:
			return {"correct": false, "first_wrong_index": i}

		state.apply_move(expected_move)

	return {"correct": true, "first_wrong_index": san_sequence.size()}
