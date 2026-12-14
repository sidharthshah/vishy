extends SceneTree

const CBS = preload("res://src/core/ChessBoardState.gd")
const MV = preload("res://src/core/MoveValidator.gd")

## Headless test runner. Invoke with:
##   Godot --headless --script res://tests/test_chess_rules.gd
## Exits with code 0 on success, 1 on any failure.

var failures: int = 0
var passed: int = 0

func _initialize() -> void:
	_test_perft_start_position()
	_test_perft_kiwipete()
	_test_fen_round_trip()
	_test_castling()
	_test_en_passant()
	_test_stalemate()
	_test_checkmate()
	_test_insufficient_material()

	print("\n--- Results: %d passed, %d failed ---" % [passed, failures])
	quit(1 if failures > 0 else 0)

func _check(label: String, condition: bool, detail: String = "") -> void:
	if condition:
		passed += 1
		print("PASS: %s" % label)
	else:
		failures += 1
		print("FAIL: %s %s" % [label, detail])

func _test_perft_start_position() -> void:
	var expected := [20, 400, 8902, 197281]
	var state := CBS.new()
	state.load_fen(CBS.START_FEN)
	for i in range(expected.size()):
		var depth := i + 1
		var result := state.perft(depth)
		_check("perft(%d) start position == %d" % [depth, expected[i]], result == expected[i], "got %d" % result)

func _test_perft_kiwipete() -> void:
	var kiwipete := "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1"
	var expected := [48, 2039, 97862, 4085603]
	var state := CBS.new()
	state.load_fen(kiwipete)
	for i in range(expected.size()):
		var depth := i + 1
		var result := state.perft(depth)
		_check("perft(%d) KiwiPete == %d" % [depth, expected[i]], result == expected[i], "got %d" % result)

func _test_fen_round_trip() -> void:
	var fens := [
		CBS.START_FEN,
		"r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
		"8/8/8/4k3/8/8/4P3/4K3 w - - 0 1",
		"rnbq1bnr/pppp1kpp/8/4pp2/4P3/8/PPPP1PPP/RNBQKBNR w KQ e6 0 3",
	]
	for fen in fens:
		var state := CBS.new()
		state.load_fen(fen)
		var out := state.to_fen()
		_check("FEN round-trip: %s" % fen, out == fen, "got %s" % out)

func _test_castling() -> void:
	# White to castle both sides available; kingside castle should be legal.
	var state := CBS.new()
	state.load_fen("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
	var moves := MV.generate_legal_moves(state)
	var has_kingside := false
	var has_queenside := false
	for m in moves:
		if m["flag"] == "castle_k":
			has_kingside = true
		if m["flag"] == "castle_q":
			has_queenside = true
	_check("Castling: kingside available", has_kingside)
	_check("Castling: queenside available", has_queenside)

	# King in check cannot castle.
	var state2 := CBS.new()
	state2.load_fen("r3k2r/8/8/8/4r3/8/8/R3K2R w KQkq - 0 1")
	var moves2 := MV.generate_legal_moves(state2)
	var illegal_castle := false
	for m in moves2:
		if m["flag"] in ["castle_k", "castle_q"]:
			illegal_castle = true
	_check("Castling: forbidden while in check", not illegal_castle)

	# Cannot castle through an attacked square.
	var state3 := CBS.new()
	state3.load_fen("r3k2r/8/8/8/5r2/8/8/R3K2R w KQkq - 0 1")  # rook attacks f-file (f1 is passed-through square)
	var moves3 := MV.generate_legal_moves(state3)
	var kingside_through_attack := false
	for m in moves3:
		if m["flag"] == "castle_k":
			kingside_through_attack = true
	_check("Castling: forbidden through attacked square", not kingside_through_attack)

func _test_en_passant() -> void:
	var state := CBS.new()
	state.load_fen("rnbqkbnr/ppp1pppp/8/3pP3/8/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 3")
	var moves := MV.generate_legal_moves(state)
	var ep_move = null
	for m in moves:
		if m["flag"] == "ep":
			ep_move = m
	_check("En passant: capture move generated", ep_move != null)
	if ep_move != null:
		var child := state.clone()
		child.apply_move(ep_move)
		var d5_sq: int = CBS.name_to_square("d5")
		var d6_sq: int = CBS.name_to_square("d6")
		var captured_pawn_gone: bool = (child.board[d5_sq] == CBS.EMPTY)
		var capturing_pawn_on_d6: bool = (child.board[d6_sq] == CBS.WP)
		_check("En passant: captured pawn removed", captured_pawn_gone)
		_check("En passant: capturing pawn relocated", capturing_pawn_on_d6)

func _test_stalemate() -> void:
	# Classic stalemate position: Black king a8, trapped, not in check, no legal moves.
	var state := CBS.new()
	state.load_fen("k7/8/1Q6/8/8/8/8/K7 b - - 0 1")
	_check("Stalemate detection", MV.is_stalemate(state))
	_check("Stalemate position is not check", not MV.is_in_check(state, CBS.BLACK))

func _test_checkmate() -> void:
	# Fool's mate final position.
	var state := CBS.new()
	state.load_fen("rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR w KQkq - 1 3")
	_check("Checkmate detection (fool's mate)", MV.is_checkmate(state))

func _test_insufficient_material() -> void:
	var cases := [
		["8/8/8/4k3/8/8/8/4K3 w - - 0 1", true],       # K vs K
		["8/8/8/4k3/8/3N4/8/4K3 w - - 0 1", true],     # K+N vs K
		["8/8/8/4k3/8/3B4/8/4K3 w - - 0 1", true],     # K+B vs K
		["8/8/8/4k3/8/3Q4/8/4K3 w - - 0 1", false],    # K+Q vs K sufficient
		["8/8/8/4k3/8/2n5/3p4/4K3 b - - 0 1", false],  # K+N+P vs K sufficient
	]
	for c in cases:
		var state := CBS.new()
		state.load_fen(c[0])
		var result := MV.is_insufficient_material(state)
		_check("Insufficient material: %s" % c[0], result == c[1], "got %s" % result)
