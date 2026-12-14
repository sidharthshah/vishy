extends RefCounted
class_name ChessBoardState

## Mailbox board state: 64-square array, FEN parser/exporter, and
## pseudo-legal move generation. King-safety filtering, checkmate/
## stalemate detection, and repetition hashing live in MoveValidator.

const EMPTY := 0
const WP := 1
const WN := 2
const WB := 3
const WR := 4
const WQ := 5
const WK := 6
const BP := -1
const BN := -2
const BB := -3
const BR := -4
const BQ := -5
const BK := -6

const WHITE := 1
const BLACK := -1

const CASTLE_WK := 1
const CASTLE_WQ := 2
const CASTLE_BK := 4
const CASTLE_BQ := 8

const START_FEN := "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

var board: Array = []           # 64 ints, index = rank*8+file (a1=0 .. h8=63)
var side_to_move: int = WHITE
var castling_rights: int = 0
var en_passant_square: int = -1  # -1 if none, else 0..63
var halfmove_clock: int = 0
var fullmove_number: int = 1

static func square_name(sq: int) -> String:
	var file := sq % 8
	var rank := sq / 8
	return char(97 + file) + str(rank + 1)

static func name_to_square(name: String) -> int:
	var file := name.unicode_at(0) - 97
	var rank := name.unicode_at(1) - 49
	return rank * 8 + file

static func piece_color(piece: int) -> int:
	if piece == EMPTY:
		return 0
	return WHITE if piece > 0 else BLACK

static func piece_type(piece: int) -> int:
	return abs(piece)

func _init() -> void:
	board.resize(64)
	board.fill(EMPTY)

func clone() -> ChessBoardState:
	var c := ChessBoardState.new()
	c.board = board.duplicate()
	c.side_to_move = side_to_move
	c.castling_rights = castling_rights
	c.en_passant_square = en_passant_square
	c.halfmove_clock = halfmove_clock
	c.fullmove_number = fullmove_number
	return c

func load_fen(fen: String) -> void:
	var parts := fen.strip_edges().split(" ")
	board.fill(EMPTY)
	var rows := parts[0].split("/")
	for r in range(8):
		var rank := 7 - r  # FEN rank 8 is first, maps to board rank index 7
		var file := 0
		for ch in rows[r]:
			if ch.is_valid_int():
				file += ch.to_int()
			else:
				board[rank * 8 + file] = _char_to_piece(ch)
				file += 1

	side_to_move = WHITE if parts[1] == "w" else BLACK

	castling_rights = 0
	if parts.size() > 2 and parts[2] != "-":
		for ch in parts[2]:
			match ch:
				"K": castling_rights |= CASTLE_WK
				"Q": castling_rights |= CASTLE_WQ
				"k": castling_rights |= CASTLE_BK
				"q": castling_rights |= CASTLE_BQ

	en_passant_square = -1
	if parts.size() > 3 and parts[3] != "-":
		en_passant_square = name_to_square(parts[3])

	halfmove_clock = parts[4].to_int() if parts.size() > 4 else 0
	fullmove_number = parts[5].to_int() if parts.size() > 5 else 1

func to_fen() -> String:
	var rows: Array = []
	for r in range(7, -1, -1):
		var row_str := ""
		var empty_run := 0
		for f in range(8):
			var piece: int = board[r * 8 + f]
			if piece == EMPTY:
				empty_run += 1
			else:
				if empty_run > 0:
					row_str += str(empty_run)
					empty_run = 0
				row_str += _piece_to_char(piece)
		if empty_run > 0:
			row_str += str(empty_run)
		rows.append(row_str)
	var placement := "/".join(rows)

	var stm := "w" if side_to_move == WHITE else "b"

	var castle_str := ""
	if castling_rights & CASTLE_WK: castle_str += "K"
	if castling_rights & CASTLE_WQ: castle_str += "Q"
	if castling_rights & CASTLE_BK: castle_str += "k"
	if castling_rights & CASTLE_BQ: castle_str += "q"
	if castle_str == "":
		castle_str = "-"

	var ep_str := "-" if en_passant_square == -1 else square_name(en_passant_square)

	return "%s %s %s %s %d %d" % [placement, stm, castle_str, ep_str, halfmove_clock, fullmove_number]

static func _char_to_piece(ch: String) -> int:
	match ch:
		"P": return WP
		"N": return WN
		"B": return WB
		"R": return WR
		"Q": return WQ
		"K": return WK
		"p": return BP
		"n": return BN
		"b": return BB
		"r": return BR
		"q": return BQ
		"k": return BK
	return EMPTY

static func _piece_to_char(piece: int) -> String:
	match piece:
		WP: return "P"
		WN: return "N"
		WB: return "B"
		WR: return "R"
		WQ: return "Q"
		WK: return "K"
		BP: return "p"
		BN: return "n"
		BB: return "b"
		BR: return "r"
		BQ: return "q"
		BK: return "k"
	return ""

func king_square(color: int) -> int:
	var target := WK if color == WHITE else BK
	for sq in range(64):
		if board[sq] == target:
			return sq
	return -1

## --- Pseudo-legal move generation (does not check king safety) ---

const KNIGHT_OFFSETS := [[1, 2], [2, 1], [2, -1], [1, -2], [-1, -2], [-2, -1], [-2, 1], [-1, 2]]
const KING_OFFSETS := [[1, 0], [1, 1], [0, 1], [-1, 1], [-1, 0], [-1, -1], [0, -1], [1, -1]]
const BISHOP_DIRS := [[1, 1], [1, -1], [-1, 1], [-1, -1]]
const ROOK_DIRS := [[1, 0], [-1, 0], [0, 1], [0, -1]]

func generate_pseudo_legal_moves() -> Array:
	var moves: Array = []
	for sq in range(64):
		var piece: int = board[sq]
		if piece == EMPTY or piece_color(piece) != side_to_move:
			continue
		var ptype := piece_type(piece)
		match ptype:
			1: _gen_pawn_moves(sq, moves)
			2: _gen_offset_moves(sq, KNIGHT_OFFSETS, moves)
			3: _gen_sliding_moves(sq, BISHOP_DIRS, moves)
			4: _gen_sliding_moves(sq, ROOK_DIRS, moves)
			5:
				_gen_sliding_moves(sq, BISHOP_DIRS, moves)
				_gen_sliding_moves(sq, ROOK_DIRS, moves)
			6:
				_gen_offset_moves(sq, KING_OFFSETS, moves)
				_gen_castle_moves(sq, moves)
	return moves

static func _file_rank(sq: int) -> Vector2i:
	return Vector2i(sq % 8, sq / 8)

static func _on_board(file: int, rank: int) -> bool:
	return file >= 0 and file < 8 and rank >= 0 and rank < 8

func _make_move_dict(frm: int, to: int, piece: int, captured: int, promo: int, flag: String) -> Dictionary:
	return {"from": frm, "to": to, "piece": piece, "captured": captured, "promo": promo, "flag": flag}

func _gen_pawn_moves(sq: int, moves: Array) -> void:
	var piece: int = board[sq]
	var color := piece_color(piece)
	var fr := _file_rank(sq)
	var dir := 1 if color == WHITE else -1
	var start_rank := 1 if color == WHITE else 6
	var promo_rank := 7 if color == WHITE else 0

	var one_rank := fr.y + dir
	if _on_board(fr.x, one_rank):
		var one_sq := one_rank * 8 + fr.x
		if board[one_sq] == EMPTY:
			_add_pawn_move(sq, one_sq, piece, EMPTY, "normal", one_rank == promo_rank, moves)
			if fr.y == start_rank:
				var two_rank := fr.y + dir * 2
				var two_sq := two_rank * 8 + fr.x
				if board[two_sq] == EMPTY:
					moves.append(_make_move_dict(sq, two_sq, piece, EMPTY, 0, "double"))

	for df in [-1, 1]:
		var cap_file: int = fr.x + df
		var cap_rank: int = fr.y + dir
		if not _on_board(cap_file, cap_rank):
			continue
		var cap_sq: int = cap_rank * 8 + cap_file
		var target: int = board[cap_sq]
		if target != EMPTY and piece_color(target) == -color:
			_add_pawn_move(sq, cap_sq, piece, target, "normal", cap_rank == promo_rank, moves)
		elif cap_sq == en_passant_square and target == EMPTY:
			moves.append(_make_move_dict(sq, cap_sq, piece, (EMPTY if color == WHITE else EMPTY), 0, "ep"))

func _add_pawn_move(frm: int, to: int, piece: int, captured: int, flag: String, is_promo: bool, moves: Array) -> void:
	if is_promo:
		var color := piece_color(piece)
		var promo_pieces := [WQ, WR, WB, WN] if color == WHITE else [BQ, BR, BB, BN]
		for pp in promo_pieces:
			moves.append(_make_move_dict(frm, to, piece, captured, pp, "promotion"))
	else:
		moves.append(_make_move_dict(frm, to, piece, captured, 0, flag))

func _gen_offset_moves(sq: int, offsets: Array, moves: Array) -> void:
	var piece: int = board[sq]
	var color := piece_color(piece)
	var fr := _file_rank(sq)
	for off in offsets:
		var nf: int = fr.x + off[0]
		var nr: int = fr.y + off[1]
		if not _on_board(nf, nr):
			continue
		var nsq: int = nr * 8 + nf
		var target: int = board[nsq]
		if target == EMPTY or piece_color(target) == -color:
			moves.append(_make_move_dict(sq, nsq, piece, target, 0, "normal"))

func _gen_sliding_moves(sq: int, dirs: Array, moves: Array) -> void:
	var piece: int = board[sq]
	var color := piece_color(piece)
	var fr := _file_rank(sq)
	for d in dirs:
		var nf: int = fr.x + d[0]
		var nr: int = fr.y + d[1]
		while _on_board(nf, nr):
			var nsq: int = nr * 8 + nf
			var target: int = board[nsq]
			if target == EMPTY:
				moves.append(_make_move_dict(sq, nsq, piece, EMPTY, 0, "normal"))
			else:
				if piece_color(target) == -color:
					moves.append(_make_move_dict(sq, nsq, piece, target, 0, "normal"))
				break
			nf += d[0]
			nr += d[1]

func _gen_castle_moves(king_sq: int, moves: Array) -> void:
	var color := piece_color(board[king_sq])
	var home_rank := 0 if color == WHITE else 7
	if king_sq != home_rank * 8 + 4:
		return
	var kside_flag := CASTLE_WK if color == WHITE else CASTLE_BK
	var qside_flag := CASTLE_WQ if color == WHITE else CASTLE_BQ

	if castling_rights & kside_flag:
		var f_sq := home_rank * 8 + 5
		var g_sq := home_rank * 8 + 6
		var h_sq := home_rank * 8 + 7
		var rook := WR if color == WHITE else BR
		if board[f_sq] == EMPTY and board[g_sq] == EMPTY and board[h_sq] == rook:
			if not MoveValidator.is_square_attacked(self, king_sq, -color) \
					and not MoveValidator.is_square_attacked(self, f_sq, -color) \
					and not MoveValidator.is_square_attacked(self, g_sq, -color):
				moves.append(_make_move_dict(king_sq, g_sq, board[king_sq], EMPTY, 0, "castle_k"))

	if castling_rights & qside_flag:
		var d_sq := home_rank * 8 + 3
		var c_sq := home_rank * 8 + 2
		var b_sq := home_rank * 8 + 1
		var a_sq := home_rank * 8 + 0
		var rook2 := WR if color == WHITE else BR
		if board[d_sq] == EMPTY and board[c_sq] == EMPTY and board[b_sq] == EMPTY and board[a_sq] == rook2:
			if not MoveValidator.is_square_attacked(self, king_sq, -color) \
					and not MoveValidator.is_square_attacked(self, d_sq, -color) \
					and not MoveValidator.is_square_attacked(self, c_sq, -color):
				moves.append(_make_move_dict(king_sq, c_sq, board[king_sq], EMPTY, 0, "castle_q"))

## Applies a move (as produced by generate_pseudo_legal_moves) to this state in place.
func apply_move(move: Dictionary) -> void:
	var frm: int = move["from"]
	var to: int = move["to"]
	var piece: int = move["piece"]
	var flag: String = move["flag"]
	var color := piece_color(piece)

	var is_capture: bool = (move["captured"] != EMPTY) or flag == "ep"
	var is_pawn_move: bool = piece_type(piece) == 1

	board[frm] = EMPTY
	board[to] = piece

	match flag:
		"ep":
			var captured_sq := to - 8 if color == WHITE else to + 8
			board[captured_sq] = EMPTY
		"castle_k":
			var home_rank := 0 if color == WHITE else 7
			board[home_rank * 8 + 5] = board[home_rank * 8 + 7]
			board[home_rank * 8 + 7] = EMPTY
		"castle_q":
			var home_rank2 := 0 if color == WHITE else 7
			board[home_rank2 * 8 + 3] = board[home_rank2 * 8 + 0]
			board[home_rank2 * 8 + 0] = EMPTY
		"promotion":
			board[to] = move["promo"]

	# Update castling rights if king or rook moved, or rook captured.
	if piece_type(piece) == 6:
		if color == WHITE:
			castling_rights &= ~(CASTLE_WK | CASTLE_WQ)
		else:
			castling_rights &= ~(CASTLE_BK | CASTLE_BQ)
	_clear_castle_right_for_square(frm)
	_clear_castle_right_for_square(to)

	# Update en passant target.
	if flag == "double":
		en_passant_square = (frm + to) / 2
	else:
		en_passant_square = -1

	# Halfmove clock.
	if is_pawn_move or is_capture:
		halfmove_clock = 0
	else:
		halfmove_clock += 1

	if color == BLACK:
		fullmove_number += 1

	side_to_move = -side_to_move

func _clear_castle_right_for_square(sq: int) -> void:
	match sq:
		0: castling_rights &= ~CASTLE_WQ    # a1
		7: castling_rights &= ~CASTLE_WK    # h1
		56: castling_rights &= ~CASTLE_BQ   # a8
		63: castling_rights &= ~CASTLE_BK   # h8

## Zobrist-style position signature for repetition detection (board + stm + castling + ep).
func position_key() -> String:
	return "%s|%d|%d|%d" % [",".join(board.map(func(p): return str(p))), side_to_move, castling_rights, en_passant_square]

func perft(depth: int) -> int:
	if depth == 0:
		return 1
	var moves := MoveValidator.generate_legal_moves(self)
	if depth == 1:
		return moves.size()
	var nodes := 0
	for m in moves:
		var child := clone()
		child.apply_move(m)
		nodes += child.perft(depth - 1)
	return nodes
