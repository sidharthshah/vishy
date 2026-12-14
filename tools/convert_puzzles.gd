extends SceneTree

## One-off helper: given engine-verified (FEN, UCI PV) pairs, replay the PV
## through our own ChessBoardState/MoveValidator and print the canonical SAN
## for each ply plus the resulting FEN after each move. Used to build
## assets/data/puzzles.json without trusting hand-typed SAN.

const CASES := [
	["8/K7/8/k7/3B4/8/8/1Q6 w - - 0 1", "d4c3 a5a4 b1b4"],
	["7R/8/8/K7/2k5/7R/8/8 w - - 0 1", "h8d8 c4c5 h3c3"],
	["8/8/3K4/5kQ1/8/4B3/8/8 w - - 0 1", "e3c1 f5e4 g5d5"],
	["8/8/3R4/8/3N4/8/K1k5/8 w - - 0 1", "d4b5 c2c1 a2b3 c1b1 d6d1"],
	["6R1/8/4Q3/8/2k5/8/3K4/8 w - - 0 1", "e6d6 c4b5 g8b8 b5a4 d6b4"],
	["8/2k5/8/3K4/R7/8/8/7Q w - - 0 1", "h1h7 c7b8 h7f7 b8c8 a4a8"],
]

func _initialize() -> void:
	for case in CASES:
		var fen: String = case[0]
		var uci_moves: Array = case[1].split(" ")
		print("=== FEN: %s ===" % fen)
		var state := ChessBoardState.new()
		state.load_fen(fen)
		var san_moves: Array = []
		for uci in uci_moves:
			var from_sq := ChessBoardState.name_to_square(uci.substr(0, 2))
			var to_sq := ChessBoardState.name_to_square(uci.substr(2, 2))
			var legal := MoveValidator.generate_legal_moves(state)
			var chosen = null
			for m in legal:
				if m["from"] == from_sq and m["to"] == to_sq:
					chosen = m
					break
			if chosen == null:
				print("  ILLEGAL MOVE at ply for uci=%s in fen=%s" % [uci, state.to_fen()])
				break
			var san := SanNotation.move_to_san(state, chosen)
			san_moves.append(san)
			state.apply_move(chosen)
		print("  SAN: ", san_moves)
		print("  Final in checkmate: ", MoveValidator.is_checkmate(state))
	quit(0)
