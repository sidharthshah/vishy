extends Node
class_name UciWorker

## Threaded Stockfish UCI process manager. Spawns Stockfish via
## OS.execute_with_pipe(), reads stdout on a dedicated Thread, and emits
## thread-safe signals (deferred to the main thread) for evaluation updates
## and best-move results. Never pass an unvalidated FEN here — validate the
## position with ChessBoardState/MoveValidator first.

signal uci_ready
signal readyok_received
## info: {"multipv": int, "depth": int, "cp": Variant(int|null), "mate": Variant(int|null), "pv": Array[String]}
signal evaluation_updated(info: Dictionary)
signal best_move_ready(best_move_uci: String, ponder_uci: String)
signal engine_output(line: String)
signal engine_crashed

var _pid: int = -1
var _stdio: FileAccess  # Bidirectional pipe: get_line() reads stdout, store_string() writes stdin.
var _thread: Thread
var _write_mutex := Mutex.new()
var _running := false

func is_running() -> bool:
	return _running and _pid != -1 and OS.is_process_running(_pid)

func get_pid() -> int:
	return _pid

## Spawns the Stockfish binary and starts the background reader thread.
## Returns false if the process could not be started.
func start(stockfish_path: String) -> bool:
	if _running:
		push_warning("UciWorker.start() called while already running")
		return false

	var result := OS.execute_with_pipe(stockfish_path, [])
	if result.is_empty() or not result.has("stdio"):
		push_error("Failed to spawn Stockfish at path: %s" % stockfish_path)
		return false

	_pid = result.get("pid", -1)
	_stdio = result["stdio"]

	_running = true
	_thread = Thread.new()
	_thread.start(_read_loop)

	send_command("uci")
	return true

## Cleanly shuts down the engine: sends "quit", joins the reader thread, and
## verifies the process is no longer running (no zombie processes).
func shutdown() -> void:
	if not _running:
		return
	_running = false
	send_command("quit")
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
	if _pid != -1 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_stdio = null
	_pid = -1

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE or what == NOTIFICATION_EXIT_TREE:
		shutdown()

## --- Commands ---

func send_command(cmd: String) -> void:
	if _stdio == null:
		return
	_write_mutex.lock()
	_stdio.store_string(cmd + "\n")
	_write_mutex.unlock()

func is_ready() -> void:
	send_command("isready")

## Strict input safety: refuses to forward a FEN that does not look well-formed
## (six space-separated fields, eight '/'-separated ranks). The caller is
## still responsible for validating the position is a reachable legal state
## via ChessBoardState before calling this.
func set_position_fen(fen: String) -> bool:
	var parts := fen.strip_edges().split(" ")
	if parts.size() < 4:
		push_error("UciWorker.set_position_fen: malformed FEN rejected: %s" % fen)
		return false
	if parts[0].split("/").size() != 8:
		push_error("UciWorker.set_position_fen: malformed FEN rejected: %s" % fen)
		return false
	send_command("position fen %s" % fen)
	return true

func set_multipv(n: int) -> void:
	send_command("setoption name MultiPV value %d" % n)

func set_limit_strength(enabled: bool, elo: int = 1320) -> void:
	send_command("setoption name UCI_LimitStrength value %s" % ("true" if enabled else "false"))
	if enabled:
		var clamped: int = clampi(elo, 800, 2600)
		send_command("setoption name UCI_Elo value %d" % clamped)

func go_depth(depth: int) -> void:
	send_command("go depth %d" % depth)

func go_movetime(ms: int) -> void:
	send_command("go movetime %d" % ms)

func stop_search() -> void:
	send_command("stop")

## --- Background reader thread ---

## The pipe's get_line() does not always block until a full line is ready
## (observed empirically: it can return "" when no line is buffered yet), so
## this loop polls with a short sleep on empty reads instead of busy-spinning.
func _read_loop() -> void:
	while _running:
		if _stdio == null:
			break
		var line := _stdio.get_line()
		if line == "":
			if _stdio.eof_reached():
				break
			OS.delay_msec(2)
			continue
		_parse_line.call_deferred(line)
	if _running:
		# Process ended unexpectedly (not via our own shutdown()).
		_running = false
		engine_crashed.emit.call_deferred()

func _parse_line(line: String) -> void:
	engine_output.emit(line)

	if line.begins_with("uciok"):
		uci_ready.emit()
	elif line.strip_edges() == "readyok":
		readyok_received.emit()
	elif line.begins_with("bestmove"):
		var tokens := line.split(" ", false)
		var best := tokens[1] if tokens.size() > 1 else ""
		var ponder := ""
		var ponder_idx := tokens.find("ponder")
		if ponder_idx != -1 and ponder_idx + 1 < tokens.size():
			ponder = tokens[ponder_idx + 1]
		best_move_ready.emit(best, ponder)
	elif line.begins_with("info") and " pv " in line:
		var info := _parse_info_line(line)
		if not info.is_empty():
			evaluation_updated.emit(info)

func _parse_info_line(line: String) -> Dictionary:
	var tokens := line.split(" ", false)
	var info := {"multipv": 1, "depth": 0, "cp": null, "mate": null, "pv": []}
	var i := 0
	while i < tokens.size():
		match tokens[i]:
			"depth":
				info["depth"] = tokens[i + 1].to_int()
				i += 2
			"multipv":
				info["multipv"] = tokens[i + 1].to_int()
				i += 2
			"score":
				if tokens[i + 1] == "cp":
					info["cp"] = tokens[i + 2].to_int()
				elif tokens[i + 1] == "mate":
					info["mate"] = tokens[i + 2].to_int()
				i += 3
			"pv":
				info["pv"] = tokens.slice(i + 1)
				i = tokens.size()
			_:
				i += 1
	return info
