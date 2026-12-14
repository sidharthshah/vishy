extends SceneTree

## One-off smoke test for BoardView.tscn: instantiate it, drive moves/flip/arrows
## programmatically (no real input events), and sanity-check resulting state.

func _initialize() -> void:
	var scene: PackedScene = load("res://src/ui/BoardView.tscn")
	var board: BoardView = scene.instantiate()
	board._ready()  # Manual call: avoids waiting on a live-tree frame to flush deferred readiness.

	assert(board.state.to_fen().begins_with("rnbqkbnr"), "initial FEN sane")
	assert(board.board_is_white_at_bottom == true, "white at bottom by default")

	board.flip_board()
	assert(board.board_is_white_at_bottom == false, "flip toggles orientation")
	board.flip_board()

	# Apply e2e4 via the internal move pipeline (bypassing real mouse events).
	var e2 := ChessBoardState.name_to_square("e2")
	var e4 := ChessBoardState.name_to_square("e4")
	board._attempt_move(e2, e4)
	assert(board.state.board[e4] == ChessBoardState.WP, "pawn moved to e4")
	assert(board.state.board[e2] == ChessBoardState.EMPTY, "e2 vacated")
	assert(board.last_move_from == e2 and board.last_move_to == e4, "last move tracked")

	# Coach overlay plumbing.
	board.set_coach_arrows([{"from": "d7", "to": "d5", "color": "red"}], ["c4", "e5"])
	assert(board.arrows.size() == 1, "arrow stored")
	assert(board.highlight_squares.size() == 2, "highlights stored")
	board.clear_coach_overlays()
	assert(board.arrows.is_empty() and board.highlight_squares.is_empty(), "overlays cleared")

	# Illegal move attempt should not mutate state.
	var fen_before := board.state.to_fen()
	board._attempt_move(e2, ChessBoardState.name_to_square("e5"))
	assert(board.state.to_fen() == fen_before, "illegal move rejected, state unchanged")

	print("SMOKE TEST: all assertions passed")
	quit(0)
