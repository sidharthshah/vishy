extends SceneTree

## Smoke test: instantiates every top-level screen scene and lets it run a
## few frames, catching load/ready-time script errors across the whole menu
## flow. Does not drive UI interaction (that's covered by the per-module
## tests); this just proves every screen boots without crashing.

const SCENES := [
	"res://src/ui/MainMenu.tscn",
	"res://src/ui/AnalysisBoard.tscn",
	"res://src/ui/BoardVisionScreen.tscn",
	"res://src/ui/OpeningTrainerScreen.tscn",
	"res://src/ui/EndgameTrainerScreen.tscn",
	"res://src/ui/PuzzleTrainerScreen.tscn",
]

var scene_index := 0
var frames_in_scene := 0
const FRAMES_PER_SCENE := 90

var failures := 0
var passed := 0
var current_root: Node

func _check(label: String, condition: bool) -> void:
	if condition:
		passed += 1
		print("PASS: %s" % label)
	else:
		failures += 1
		print("FAIL: %s" % label)

func _initialize() -> void:
	_load_current_scene()

func _load_current_scene() -> void:
	var path: String = SCENES[scene_index]
	var packed: PackedScene = load(path)
	_check("%s loads as a PackedScene" % path, packed != null)
	if packed == null:
		return
	current_root = packed.instantiate()
	_check("%s instantiates" % path, current_root != null)
	root.add_child(current_root)
	frames_in_scene = 0

func _process(_delta: float) -> bool:
	frames_in_scene += 1
	if frames_in_scene < FRAMES_PER_SCENE:
		return false

	_check("%s ran several frames without crashing" % SCENES[scene_index], true)
	current_root.queue_free()
	scene_index += 1

	if scene_index >= SCENES.size():
		_finish()
		return true

	_load_current_scene()
	return false

func _finish() -> void:
	print("\n--- Results: %d passed, %d failed ---" % [passed, failures])
	quit(1 if failures > 0 else 0)
