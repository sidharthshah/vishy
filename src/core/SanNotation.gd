extends RefCounted
class_name SanNotation

## Standard Algebraic Notation generator shared by the board UI and the
## curriculum modules (opening/notation drills need to match user input
## against book SAN strings, so this logic must live in one place).

const PIECE_LETTERS := {2: "N", 3: "B", 4: "R", 5: "Q", 6: "K"}

## `state` must be the position BEFORE `move` is applied.
static func move_to_san(state: ChessBoardState, move: Dictionary) -> String:
	if move["flag"] == "castle_k":
		return _with_check_suffix(state, move, "O-O")
	if move["flag"] == "castle_q":
		return _with_check_suffix(state, move, "O-O-O")

	var ptype: int = ChessBoardState.piece_type(move["piece"])
	var is_capture: bool = move["captured"] != ChessBoardState.EMPTY or move["flag"] == "ep"
	var dest := ChessBoardState.square_name(move["to"])

	var base := ""
	if ptype == 1:
		if is_capture:
			base += ChessBoardState.square_name(move["from"])[0]
		base += ("x" if is_capture else "") + dest
		if move["flag"] == "promotion":
			base += "=" + PIECE_LETTERS.get(ChessBoardState.piece_type(move["promo"]), "Q")
	else:
		var legal_moves := MoveValidator.generate_legal_moves(state)
		base += PIECE_LETTERS.get(ptype, "") + _disambiguation(move, legal_moves) + ("x" if is_capture else "") + dest

	return _with_check_suffix(state, move, base)

static func _with_check_suffix(state: ChessBoardState, move: Dictionary, base: String) -> String:
	var child := state.clone()
	child.apply_move(move)
	var opponent := -ChessBoardState.piece_color(move["piece"])
	if MoveValidator.is_checkmate(child):
		return base + "#"
	if MoveValidator.is_in_check(child, opponent):
		return base + "+"
	return base

static func _disambiguation(move: Dictionary, legal_moves: Array) -> String:
	var ptype: int = ChessBoardState.piece_type(move["piece"])
	var color: int = ChessBoardState.piece_color(move["piece"])
	var sharing_origin: Array = []
	for m in legal_moves:
		if m["from"] == move["from"]:
			continue
		if m["to"] != move["to"]:
			continue
		if ChessBoardState.piece_type(m["piece"]) != ptype or ChessBoardState.piece_color(m["piece"]) != color:
			continue
		sharing_origin.append(m["from"])

	if sharing_origin.is_empty():
		return ""

	var from_name := ChessBoardState.square_name(move["from"])
	var from_file := from_name[0]
	var from_rank := from_name[1]

	var file_conflict := false
	var rank_conflict := false
	for s in sharing_origin:
		var name := ChessBoardState.square_name(s)
		if name[0] == from_file:
			file_conflict = true
		if name[1] == from_rank:
			rank_conflict = true

	if not file_conflict:
		return from_file
	if not rank_conflict:
		return from_rank
	return from_file + from_rank

## Finds the legal move (from a pre-generated list) whose SAN matches `san`,
## accepting the book string with or without a trailing +/#/!/? annotation.
static func find_move_for_san(state: ChessBoardState, legal_moves: Array, san: String) -> Variant:
	var cleaned := san.strip_edges().rstrip("+#!?")
	for m in legal_moves:
		if move_to_san(state, m).rstrip("+#") == cleaned:
			return m
	return null
