extends SceneTree

## Drives the real button -> change_scene_to_file() code path for every menu
## button and every screen's Back button, verifying the active scene
## actually swaps. This is more reliable than simulated mouse clicks (which
## depend on OS-level window/display-scaling quirks unrelated to app
## correctness) and exercises the exact signal connections used in the app.
##
## Invoke with:
##   Godot --headless --script res://tests/test_navigation.gd

var failures := 0
var passed := 0
var frame_wait := 0
var pending_check: Callable = Callable()

func _check(label: String, condition: bool, detail: String = "") -> void:
	if condition:
		passed += 1
		print("PASS: %s" % label)
	else:
		failures += 1
		print("FAIL: %s %s" % [label, detail])

func _initialize() -> void:
	var menu_scene: PackedScene = load("res://src/ui/MainMenu.tscn")
	var menu: Control = menu_scene.instantiate()
	root.add_child(menu)
	current_scene = menu
	_defer_check(func():
		_check("App boots into MainMenu", current_scene.name == "MainMenu")
		_press(menu.get_node("%AnalysisCard"))
		_defer_check(func():
			_check("AnalysisButton navigates to AnalysisBoard", current_scene.name == "AnalysisBoard", "got %s" % current_scene.name)
			_press(current_scene.get_node("BackButton"))
			_defer_check(func():
				_check("AnalysisBoard's Back button returns to MainMenu", current_scene.name == "MainMenu", "got %s" % current_scene.name)
				_test_board_vision()
			)
		)
	)

func _test_board_vision() -> void:
	_press(current_scene.get_node("%BoardVisionCard"))
	_defer_check(func():
		_check("BoardVisionButton navigates to BoardVisionScreen", current_scene.name == "BoardVisionScreen", "got %s" % current_scene.name)
		_press(current_scene.get_node("BackButton"))
		_defer_check(func():
			_check("BoardVisionScreen's Back button returns to MainMenu", current_scene.name == "MainMenu", "got %s" % current_scene.name)
			_test_opening_trainer()
		)
	)

func _test_opening_trainer() -> void:
	_press(current_scene.get_node("%OpeningCard"))
	_defer_check(func():
		_check("OpeningTrainerButton navigates to OpeningTrainerScreen", current_scene.name == "OpeningTrainerScreen", "got %s" % current_scene.name)
		_press(current_scene.get_node("BackButton"))
		_defer_check(func():
			_check("OpeningTrainerScreen's Back button returns to MainMenu", current_scene.name == "MainMenu", "got %s" % current_scene.name)
			_test_endgame_trainer()
		)
	)

func _test_endgame_trainer() -> void:
	_press(current_scene.get_node("%EndgameCard"))
	_defer_check(func():
		_check("EndgameTrainerButton navigates to EndgameTrainerScreen", current_scene.name == "EndgameTrainerScreen", "got %s" % current_scene.name)
		_press(current_scene.get_node("BackButton"))
		_defer_check(func():
			_check("EndgameTrainerScreen's Back button returns to MainMenu", current_scene.name == "MainMenu", "got %s" % current_scene.name)
			_test_puzzle_trainer()
		)
	)

func _test_puzzle_trainer() -> void:
	_press(current_scene.get_node("%PuzzleCard"))
	_defer_check(func():
		_check("PuzzleCard navigates to PuzzleTrainerScreen", current_scene.name == "PuzzleTrainerScreen", "got %s" % current_scene.name)
		_press(current_scene.get_node("BackButton"))
		_defer_check(func():
			_check("PuzzleTrainerScreen's Back button returns to MainMenu", current_scene.name == "MainMenu", "got %s" % current_scene.name)
			_finish()
		)
	)

func _press(button: Button) -> void:
	button.pressed.emit()

## change_scene_to_file() defers the actual swap, so give it a few frames.
func _defer_check(callback: Callable) -> void:
	pending_check = callback
	frame_wait = 10

func _process(_delta: float) -> bool:
	if pending_check.is_valid():
		frame_wait -= 1
		if frame_wait <= 0:
			var cb := pending_check
			pending_check = Callable()
			cb.call()
	return false

func _finish() -> void:
	print("\n--- Results: %d passed, %d failed ---" % [passed, failures])
	quit(1 if failures > 0 else 0)
