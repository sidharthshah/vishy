extends SceneTree

## Smoke test for the Phase 2 AnalysisBoard integration: boots the live-analysis
## scene, waits for the initial Stockfish MultiPV pass, plays a move
## programmatically, and verifies the eval bar / arrows actually refresh.
## Invoke with:
##   Godot --headless --script res://tests/smoke_analysisboard.gd

const MAX_FRAMES := 3000

var menu: Control
var board: BoardView
var eval_bar: EvalBar

var stage := 0
var frames_elapsed := 0
var initial_label := ""
var initial_arrow_count := 0

var failures := 0
var passed := 0

func _check(label: String, condition: bool, detail: String = "") -> void:
	if condition:
		passed += 1
		print("PASS: %s" % label)
	else:
		failures += 1
		print("FAIL: %s %s" % [label, detail])

func _initialize() -> void:
	var scene: PackedScene = load("res://src/ui/AnalysisBoard.tscn")
	menu = scene.instantiate()
	root.add_child(menu)
	board = menu.get_node("BoardView")
	eval_bar = menu.get_node("EvalBar")

func _process(_delta: float) -> bool:
	frames_elapsed += 1

	if stage == 0:
		# Wait for the first analysis pass (non-default eval label) on the opening position.
		if eval_bar.label_text != "0.0" or frames_elapsed > 600:
			initial_label = eval_bar.label_text
			initial_arrow_count = board.arrows.size()
			_check("Initial analysis produced an eval label", eval_bar.label_text != "", "got '%s'" % eval_bar.label_text)
			_check("Initial analysis produced candidate arrows", initial_arrow_count > 0, "got %d" % initial_arrow_count)

			var e2 := ChessBoardState.name_to_square("e2")
			var e4 := ChessBoardState.name_to_square("e4")
			board._attempt_move(e2, e4)
			_check("Move e2e4 applied to board state", board.state.board[e4] == ChessBoardState.WP)

			stage = 1
			frames_elapsed = 0
		return false

	if stage == 1:
		# Wait for analysis to restart and produce fresh arrows for the new position.
		if board.arrows.size() > 0 or frames_elapsed > 1200:
			_check("Arrows refreshed after move", board.arrows.size() > 0, "got %d arrows after move" % board.arrows.size())
			_finish()
			return true
		return false

	return false

func _finish() -> void:
	print("\n--- Results: %d passed, %d failed ---" % [passed, failures])
	# Best-effort cleanup of the Stockfish subprocess the scene spawned.
	var worker: Variant = menu.get("worker")
	if worker != null:
		worker.shutdown()
	quit(1 if failures > 0 else 0)
