extends RefCounted
class_name BoardVisionMasteryStore

## Persistent per-square mastery store for Board Vision Drills, tracked
## separately for White's view and Black's view (64 squares each).
## Powers both Adaptive Weakness Focus sampling and the 8x8 Weakness Heatmap.

const DEFAULT_PATH := "user://board_vision_mastery.json"
const SLOW_REACTION_BASELINE_SEC := 1.25

var storage_path: String
var perspectives: Dictionary = {}  # "white" | "black" -> Array[64] of {attempts, correct, avg_reaction_sec, last_missed_ts}

func _init(path: String = DEFAULT_PATH) -> void:
	storage_path = path
	_init_empty()

func _init_empty() -> void:
	perspectives = {
		"white": _make_empty_board(),
		"black": _make_empty_board(),
	}

static func _make_empty_board() -> Array:
	var arr: Array = []
	for _i in range(64):
		arr.append({
			"attempts": 0,
			"correct": 0,
			"avg_reaction_sec": 0.0,
			"last_missed_ts": 0,
		})
	return arr

func load_data() -> void:
	_init_empty()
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
	if not (parsed is Dictionary):
		return
	var raw_p: Variant = parsed.get("perspectives", null)
	if not (raw_p is Dictionary):
		return
	for side in ["white", "black"]:
		if raw_p.get(side, null) is Array and raw_p[side].size() == 64:
			for sq in range(64):
				if raw_p[side][sq] is Dictionary:
					perspectives[side][sq] = raw_p[side][sq]

func save_data() -> bool:
	var payload := {
		"version": 1,
		"perspectives": perspectives,
	}
	var file := FileAccess.open(storage_path, FileAccess.WRITE)
	if file == null:
		push_warning("BoardVisionMasteryStore: could not open %s for writing" % storage_path)
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true

func record_attempt(perspective: String, sq: int, correct: bool, reaction_sec: float, now_ts: int = -1) -> void:
	if sq < 0 or sq >= 64:
		return
	var side := "black" if perspective == "black" else "white"
	var entry: Dictionary = perspectives[side][sq]
	var prev_attempts := int(entry.get("attempts", 0))
	var prev_avg := float(entry.get("avg_reaction_sec", 0.0))

	entry["attempts"] = prev_attempts + 1
	if correct:
		entry["correct"] = int(entry.get("correct", 0)) + 1
	else:
		entry["last_missed_ts"] = int(Time.get_unix_time_from_system()) if now_ts < 0 else now_ts

	# Exponential moving average after 5 attempts so recent improvement shows up quickly
	var clamped_react := clampf(reaction_sec, 0.05, 10.0)
	if prev_attempts == 0:
		entry["avg_reaction_sec"] = snappedf(clamped_react, 0.01)
	elif prev_attempts < 5:
		entry["avg_reaction_sec"] = snappedf((prev_avg * prev_attempts + clamped_react) / float(prev_attempts + 1), 0.01)
	else:
		entry["avg_reaction_sec"] = snappedf(prev_avg * 0.75 + clamped_react * 0.25, 0.01)

## Returns a normalized weakness score in [0.0, 1.0]:
##   0.0 = fast & accurate (mastered)
##   0.5 = unseen / neutral
##   1.0 = frequently missed and/or very slow
func square_weakness(perspective: String, sq: int) -> float:
	if sq < 0 or sq >= 64:
		return 0.5
	var side := "black" if perspective == "black" else "white"
	var entry: Dictionary = perspectives[side][sq]
	var attempts := int(entry.get("attempts", 0))
	if attempts == 0:
		return 0.55  # Slightly prioritize unseen squares over mastered ones
	var accuracy := float(entry.get("correct", 0)) / float(attempts)
	var avg_react := float(entry.get("avg_reaction_sec", SLOW_REACTION_BASELINE_SEC))
	var error_component := 1.0 - accuracy
	var speed_component := clampf((avg_react - 0.65) / 2.0, 0.0, 1.0)
	return clampf(error_component * 0.7 + speed_component * 0.3, 0.0, 1.0)

## Samples a target square weighted toward weaker / slower squares (~65% adaptive, ~35% uniform random).
func pick_adaptive_square(perspective: String, exclude_sq: int = -1) -> int:
	if randf() < 0.35:
		var rsq := randi() % 64
		if rsq == exclude_sq:
			rsq = (rsq + 1 + randi() % 63) % 64
		return rsq

	var weights: Array = []
	var total_weight := 0.0
	for sq in range(64):
		if sq == exclude_sq:
			weights.append(0.0)
			continue
		var w := 0.15 + pow(square_weakness(perspective, sq), 2.0) * 3.0
		weights.append(w)
		total_weight += w

	var roll := randf() * total_weight
	var acc := 0.0
	for sq in range(64):
		acc += weights[sq]
		if roll <= acc:
			return sq
	return randi() % 64

func weak_square_count(perspective: String, threshold: float = 0.58) -> int:
	var side := "black" if perspective == "black" else "white"
	var count := 0
	for sq in range(64):
		var entry: Dictionary = perspectives[side][sq]
		if int(entry.get("attempts", 0)) > 0 and square_weakness(side, sq) >= threshold:
			count += 1
	return count

func total_recorded_attempts(perspective: String) -> int:
	var side := "black" if perspective == "black" else "white"
	var total := 0
	for sq in range(64):
		total += int(perspectives[side][sq].get("attempts", 0))
	return total
