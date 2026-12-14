extends RefCounted
class_name MoveValidator

## King-safety filter on top of ChessBoardState's pseudo-legal generator,
## plus checkmate/stalemate/insufficient-material detection and a
## position-history repetition tracker.

static func is_square_attacked(state: ChessBoardState, sq: int, by_color: int) -> bool:
	var fr := Vector2i(sq % 8, sq / 8)

	# Pawn attacks: a pawn of by_color attacks sq if it sits one diagonal step
	# "behind" sq from that pawn's own forward direction.
	var pawn_dir := 1 if by_color == ChessBoardState.WHITE else -1
	var pawn_piece := ChessBoardState.WP if by_color == ChessBoardState.WHITE else ChessBoardState.BP
	for df in [-1, 1]:
		var pf: int = fr.x + df
		var pr: int = fr.y - pawn_dir
		if ChessBoardState._on_board(pf, pr):
			if state.board[pr * 8 + pf] == pawn_piece:
				return true

	# Knight attacks.
	for off in ChessBoardState.KNIGHT_OFFSETS:
		var nf: int = fr.x + off[0]
		var nr: int = fr.y + off[1]
		if ChessBoardState._on_board(nf, nr):
			var p: int = state.board[nr * 8 + nf]
			if p != ChessBoardState.EMPTY and ChessBoardState.piece_color(p) == by_color and ChessBoardState.piece_type(p) == 2:
				return true

	# King attacks (adjacency).
	for off in ChessBoardState.KING_OFFSETS:
		var nf2: int = fr.x + off[0]
		var nr2: int = fr.y + off[1]
		if ChessBoardState._on_board(nf2, nr2):
			var p2: int = state.board[nr2 * 8 + nf2]
			if p2 != ChessBoardState.EMPTY and ChessBoardState.piece_color(p2) == by_color and ChessBoardState.piece_type(p2) == 6:
				return true

	# Sliding attacks: bishop/queen on diagonals, rook/queen on files/ranks.
	for d in ChessBoardState.BISHOP_DIRS:
		var nf3: int = fr.x + d[0]
		var nr3: int = fr.y + d[1]
		while ChessBoardState._on_board(nf3, nr3):
			var p3: int = state.board[nr3 * 8 + nf3]
			if p3 != ChessBoardState.EMPTY:
				if ChessBoardState.piece_color(p3) == by_color and (ChessBoardState.piece_type(p3) == 3 or ChessBoardState.piece_type(p3) == 5):
					return true
				break
			nf3 += d[0]
			nr3 += d[1]

	for d2 in ChessBoardState.ROOK_DIRS:
		var nf4: int = fr.x + d2[0]
		var nr4: int = fr.y + d2[1]
		while ChessBoardState._on_board(nf4, nr4):
			var p4: int = state.board[nr4 * 8 + nf4]
			if p4 != ChessBoardState.EMPTY:
				if ChessBoardState.piece_color(p4) == by_color and (ChessBoardState.piece_type(p4) == 4 or ChessBoardState.piece_type(p4) == 5):
					return true
				break
			nf4 += d2[0]
			nr4 += d2[1]

	return false

static func is_in_check(state: ChessBoardState, color: int) -> bool:
	var ksq := state.king_square(color)
	if ksq == -1:
		return false
	return is_square_attacked(state, ksq, -color)

## Pseudo-legal moves filtered to only those that do not leave the mover's own king in check.
static func generate_legal_moves(state: ChessBoardState) -> Array:
	var pseudo := state.generate_pseudo_legal_moves()
	var legal: Array = []
	var mover := state.side_to_move
	for m in pseudo:
		var child := state.clone()
		child.apply_move(m)
		if not is_in_check(child, mover):
			legal.append(m)
	return legal

static func is_checkmate(state: ChessBoardState) -> bool:
	return is_in_check(state, state.side_to_move) and generate_legal_moves(state).is_empty()

static func is_stalemate(state: ChessBoardState) -> bool:
	return not is_in_check(state, state.side_to_move) and generate_legal_moves(state).is_empty()

## Simplified FIDE insufficient-material check: K vs K, K+N vs K, K+B vs K,
## and K+B vs K+B with same-colored bishops.
static func is_insufficient_material(state: ChessBoardState) -> bool:
	var minor_white: Array = []
	var minor_black: Array = []
	for sq in range(64):
		var p: int = state.board[sq]
		if p == ChessBoardState.EMPTY:
			continue
		var ptype := ChessBoardState.piece_type(p)
		if ptype == 6:
			continue
		if ptype == 1 or ptype == 4 or ptype == 5:
			return false
		# ptype is knight (2) or bishop (3).
		if ChessBoardState.piece_color(p) == ChessBoardState.WHITE:
			minor_white.append({"type": ptype, "sq": sq})
		else:
			minor_black.append({"type": ptype, "sq": sq})

	if minor_white.is_empty() and minor_black.is_empty():
		return true
	if minor_white.size() + minor_black.size() == 1:
		return true
	if minor_white.size() == 1 and minor_black.size() == 1:
		var a = minor_white[0]
		var b = minor_black[0]
		if a["type"] == 3 and b["type"] == 3:
			var a_sq: int = a["sq"]
			var b_sq: int = b["sq"]
			var a_dark: int = (a_sq % 8 + a_sq / 8) % 2
			var b_dark: int = (b_sq % 8 + b_sq / 8) % 2
			return a_dark == b_dark
	return false

static func is_fifty_move_rule(state: ChessBoardState) -> bool:
	return state.halfmove_clock >= 100

## Tracks position_key() history for threefold-repetition detection across a game.
class RepetitionTracker:
	var counts: Dictionary = {}

	func record(state: ChessBoardState) -> void:
		var key := state.position_key()
		counts[key] = counts.get(key, 0) + 1

	func is_threefold(state: ChessBoardState) -> bool:
		return counts.get(state.position_key(), 0) >= 3
