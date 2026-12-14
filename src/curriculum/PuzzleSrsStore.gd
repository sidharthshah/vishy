extends RefCounted
class_name PuzzleSrsStore

## Spaced-Repetition (Leitner-style) scheduler & persistence for Chess Puzzles.
## Automatically grades each puzzle attempt without manual self-rating:
##   - "clean":   1st-try solve -> advance box (1d -> 3d -> 7d -> 14d -> 30d)
##   - "mistake": solved after >=1 wrong move -> keep short interval (1d)
##   - "missed":  skipped, solution shown, or time up -> reset to box 0 (due now)

const DEFAULT_PATH := "user://puzzle_srs.json"
const BOX_INTERVAL_DAYS := [0, 1, 3, 7, 14, 30]
const SECONDS_PER_DAY := 86400

var storage_path: String
var cards: Dictionary = {}  # puzzle_id -> {box, next_due_ts, reviews, lapses, last_result, last_seen_ts}

func _init(path: String = DEFAULT_PATH) -> void:
	storage_path = path

func load_data() -> void:
	cards.clear()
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
	if parsed is Dictionary and parsed.get("cards", null) is Dictionary:
		cards = parsed["cards"]

func save_data() -> bool:
	var payload := {
		"version": 1,
		"cards": cards,
	}
	var file := FileAccess.open(storage_path, FileAccess.WRITE)
	if file == null:
		push_warning("PuzzleSrsStore: could not open %s for writing" % storage_path)
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true

func record_outcome(puzzle_id: String, outcome: String, now_ts: int = -1) -> Dictionary:
	if now_ts < 0:
		now_ts = int(Time.get_unix_time_from_system())

	var card: Dictionary = cards.get(puzzle_id, {
		"box": 0,
		"next_due_ts": 0,
		"reviews": 0,
		"lapses": 0,
		"last_result": "",
		"last_seen_ts": 0,
	}).duplicate(true)

	var box := int(card.get("box", 0))
	var lapses := int(card.get("lapses", 0))

	match outcome:
		"clean":
			box = mini(box + 1, BOX_INTERVAL_DAYS.size() - 1)
		"mistake":
			box = 1
		_:  # "missed" (skipped, solution shown, time up)
			box = 0
			lapses += 1

	var interval_days: int = BOX_INTERVAL_DAYS[box]
	card["box"] = box
	card["next_due_ts"] = now_ts + interval_days * SECONDS_PER_DAY
	card["reviews"] = int(card.get("reviews", 0)) + 1
	card["lapses"] = lapses
	card["last_result"] = outcome
	card["last_seen_ts"] = now_ts

	cards[puzzle_id] = card
	save_data()
	return card

func is_due(puzzle_id: String, now_ts: int = -1) -> bool:
	if not cards.has(puzzle_id):
		return false
	if now_ts < 0:
		now_ts = int(Time.get_unix_time_from_system())
	return int(cards[puzzle_id].get("next_due_ts", 0)) <= now_ts

func count_due(puzzle_pool: Array, now_ts: int = -1) -> int:
	if now_ts < 0:
		now_ts = int(Time.get_unix_time_from_system())
	var due := 0
	for p in puzzle_pool:
		var pid := str(p.get("id", ""))
		if is_due(pid, now_ts):
			due += 1
	return due

func count_mastered(puzzle_pool: Array) -> int:
	var mastered := 0
	for p in puzzle_pool:
		var pid := str(p.get("id", ""))
		if cards.has(pid) and int(cards[pid].get("box", 0)) >= 3:
			mastered += 1
	return mastered

## Builds a smart SRS queue from `puzzle_pool`:
##   1. Due cards first (most overdue / lowest box first)
##   2. Unseen (new) puzzles shuffled
##   3. Remaining future-scheduled puzzles (soonest due first) so long sessions never run dry
func build_smart_queue(puzzle_pool: Array, now_ts: int = -1) -> Array:
	if now_ts < 0:
		now_ts = int(Time.get_unix_time_from_system())

	var due_items: Array = []
	var unseen_items: Array = []
	var future_items: Array = []

	for p in puzzle_pool:
		var pid := str(p.get("id", ""))
		if not cards.has(pid):
			unseen_items.append(p)
		else:
			var due_ts := int(cards[pid].get("next_due_ts", 0))
			if due_ts <= now_ts:
				due_items.append({"puzzle": p, "box": int(cards[pid].get("box", 0)), "due_ts": due_ts})
			else:
				future_items.append({"puzzle": p, "due_ts": due_ts})

	due_items.sort_custom(func(a, b):
		if a["box"] != b["box"]:
			return a["box"] < b["box"]
		return a["due_ts"] < b["due_ts"]
	)
	unseen_items.shuffle()
	future_items.sort_custom(func(a, b): return a["due_ts"] < b["due_ts"])

	var queue: Array = []
	for item in due_items:
		queue.append(item["puzzle"])
	for p in unseen_items:
		queue.append(p)
	for item in future_items:
		queue.append(item["puzzle"])
	return queue
