extends RefCounted
class_name BoardVisionMetricsStore

## Persistent local storage for Board Vision Drill session metrics.
## Saves chronological session summaries as JSON so performance over time
## (pace, accuracy, reaction time, personal bests) survives app restarts.

const DEFAULT_PATH := "user://board_vision_history.json"
const MAX_STORED_SESSIONS := 500

var storage_path: String
var sessions: Array = []

func _init(path: String = DEFAULT_PATH) -> void:
	storage_path = path

func load_history() -> void:
	sessions.clear()
	if not FileAccess.file_exists(storage_path):
		return
	var file := FileAccess.open(storage_path, FileAccess.READ)
	if file == null:
		return
	var text := file.get_as_text()
	file.close()
	if text.strip_edges().is_empty():
		return
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary and parsed.get("sessions", null) is Array:
		for entry in parsed["sessions"]:
			if entry is Dictionary:
				sessions.append(entry)
	elif parsed is Array:
		for entry in parsed:
			if entry is Dictionary:
				sessions.append(entry)

func save_history() -> bool:
	var payload := {
		"version": 1,
		"sessions": sessions,
	}
	var file := FileAccess.open(storage_path, FileAccess.WRITE)
	if file == null:
		push_warning("BoardVisionMetricsStore: could not open %s for writing" % storage_path)
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true

func record_session(summary: Dictionary) -> bool:
	sessions.append(summary.duplicate(true))
	if sessions.size() > MAX_STORED_SESSIONS:
		sessions = sessions.slice(sessions.size() - MAX_STORED_SESSIONS)
	return save_history()

func filter_sessions(mode: String = "", duration_limit_sec: int = -1, queue_mode: String = "") -> Array:
	var result: Array = []
	for s in sessions:
		if not (s is Dictionary):
			continue
		if mode != "" and str(s.get("mode", "")) != mode:
			continue
		if duration_limit_sec >= 0 and int(s.get("duration_limit_sec", -1)) != duration_limit_sec:
			continue
		if queue_mode != "" and str(s.get("queue_mode", "random")) != queue_mode:
			continue
		result.append(s)
	return result

func recent_sessions(mode: String = "", duration_limit_sec: int = -1, limit: int = 12, queue_mode: String = "") -> Array:
	var filtered := filter_sessions(mode, duration_limit_sec, queue_mode)
	if filtered.size() <= limit:
		return filtered
	return filtered.slice(filtered.size() - limit)

func personal_best_correct(mode: String, duration_limit_sec: int, queue_mode: String = "") -> int:
	var best := 0
	for s in filter_sessions(mode, duration_limit_sec, queue_mode):
		var c := int(s.get("correct", 0))
		if c > best:
			best = c
	return best

func aggregate_stats(mode: String = "", duration_limit_sec: int = -1, queue_mode: String = "") -> Dictionary:
	var filtered := filter_sessions(mode, duration_limit_sec, queue_mode)
	var count := filtered.size()
	if count == 0:
		return {
			"session_count": 0,
			"best_correct": 0,
			"best_accuracy": 0.0,
			"best_cpm": 0.0,
			"avg_accuracy": 0.0,
			"avg_reaction_sec": 0.0,
			"avg_cpm": 0.0,
		}

	var best_correct := 0
	var best_accuracy := 0.0
	var best_cpm := 0.0
	var sum_accuracy := 0.0
	var sum_reaction := 0.0
	var sum_cpm := 0.0
	for s in filtered:
		var c := int(s.get("correct", 0))
		var acc := float(s.get("accuracy", 0.0))
		var react := float(s.get("avg_reaction_sec", 0.0))
		var cpm := float(s.get("correct_per_min", 0.0))
		if c > best_correct:
			best_correct = c
		if acc > best_accuracy:
			best_accuracy = acc
		if cpm > best_cpm:
			best_cpm = cpm
		sum_accuracy += acc
		sum_reaction += react
		sum_cpm += cpm

	return {
		"session_count": count,
		"best_correct": best_correct,
		"best_accuracy": snappedf(best_accuracy, 0.1),
		"best_cpm": snappedf(best_cpm, 0.1),
		"avg_accuracy": snappedf(sum_accuracy / count, 0.1),
		"avg_reaction_sec": snappedf(sum_reaction / count, 0.02),
		"avg_cpm": snappedf(sum_cpm / count, 0.1),
	}
