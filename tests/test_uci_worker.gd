extends SceneTree

## Headless test runner for UciWorker. Invoke with:
##   Godot --headless --script res://tests/test_uci_worker.gd
## Exits with code 0 on success, 1 on any failure.
##
## Overrides _process() (the MainLoop tick) rather than doing everything in
## _initialize(), because UciWorker's reader thread reports back via
## call_deferred() — those deferred calls are only flushed between main-loop
## iterations, so the test has to actually let frames run while it waits.

const STOCKFISH_PATH := "/opt/homebrew/bin/stockfish"
const MATE_IN_2_FEN := "8/8/k7/2K5/8/8/2Q5/8 w - - 0 1"
const EXPECTED_BEST_MOVE := "c2h7"
const MAX_FRAMES := 3000

var worker: UciWorker
var pid_before_shutdown: int = -1

var got_uci_ready := false
var got_best_move := false
var best_move_result := ""
var evaluation_infos: Array = []

var frames_elapsed := 0
var finished := false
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
	worker = UciWorker.new()
	root.add_child(worker)
	worker.uci_ready.connect(_on_uci_ready)
	worker.best_move_ready.connect(_on_best_move_ready)
	worker.evaluation_updated.connect(func(info): evaluation_infos.append(info))

	var started := worker.start(STOCKFISH_PATH)
	_check("Stockfish process spawned", started)
	if not started:
		_finish()

func _on_uci_ready() -> void:
	got_uci_ready = true
	var fen_ok := worker.set_position_fen(MATE_IN_2_FEN)
	_check("Valid mate-in-2 FEN accepted", fen_ok)
	worker.set_multipv(1)
	worker.go_depth(18)

func _on_best_move_ready(best: String, _ponder: String) -> void:
	got_best_move = true
	best_move_result = best

func _process(_delta: float) -> bool:
	if finished:
		return true
	frames_elapsed += 1

	if got_best_move:
		_finish()
		return true

	if frames_elapsed > MAX_FRAMES:
		_check("Received bestmove before timeout", false, "(timed out waiting for engine)")
		_finish()
		return true

	return false

func _finish() -> void:
	finished = true

	_check("Received uciok", got_uci_ready)
	_check("Received bestmove", got_best_move)
	if got_best_move:
		_check("Best move matches verified mate-in-2 solution (%s)" % EXPECTED_BEST_MOVE,
			best_move_result == EXPECTED_BEST_MOVE, "got '%s'" % best_move_result)
	_check("Received at least one evaluation_updated info line", not evaluation_infos.is_empty())
	if not evaluation_infos.is_empty():
		var found_mate_score := false
		for info in evaluation_infos:
			if info.get("mate") == 2:
				found_mate_score = true
				break
		_check("At least one info line reported score mate 2", found_mate_score)

	# Strict input safety: a malformed FEN must be rejected, not forwarded to the engine.
	var rejected := worker.set_position_fen("not a real fen")
	_check("Malformed FEN rejected by set_position_fen", not rejected)

	# Clean shutdown: zero zombie processes.
	pid_before_shutdown = worker.get_pid()
	worker.shutdown()
	_check("Worker reports not running after shutdown", not worker.is_running())
	_check("Stockfish process no longer running after shutdown",
		pid_before_shutdown == -1 or not OS.is_process_running(pid_before_shutdown))

	print("\n--- Results: %d passed, %d failed ---" % [passed, failures])
	quit(1 if failures > 0 else 0)
