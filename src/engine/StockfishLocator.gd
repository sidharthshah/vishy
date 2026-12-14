extends RefCounted
class_name StockfishLocator

## Finds a usable Stockfish binary: a bundled copy under bin/, common
## Homebrew/system install locations, or whatever `which stockfish` resolves
## to on PATH. Shared by every screen that spawns its own UciWorker.

static func find_path() -> String:
	var candidates := [
		"res://bin/stockfish",
		"/opt/homebrew/bin/stockfish",
		"/usr/local/bin/stockfish",
		"/usr/bin/stockfish",
	]
	for c in candidates:
		var p: String = ProjectSettings.globalize_path(c) if c.begins_with("res://") else c
		if FileAccess.file_exists(p):
			return p

	var output: Array = []
	OS.execute("which", ["stockfish"], output)
	if not output.is_empty():
		var found: String = String(output[0]).strip_edges()
		if found != "":
			return found
	return ""
