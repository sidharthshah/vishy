extends Control

## Top-level navigation: routes to the live analysis board and each
## curriculum screen via scene changes.

@onready var analysis_button: Button = $Panel/VBox/AnalysisButton
@onready var board_vision_button: Button = $Panel/VBox/BoardVisionButton
@onready var opening_button: Button = $Panel/VBox/OpeningTrainerButton
@onready var endgame_button: Button = $Panel/VBox/EndgameTrainerButton
@onready var quit_button: Button = $Panel/VBox/QuitButton

func _ready() -> void:
	analysis_button.pressed.connect(func(): _go_to("res://src/ui/AnalysisBoard.tscn"))
	board_vision_button.pressed.connect(func(): _go_to("res://src/ui/BoardVisionScreen.tscn"))
	opening_button.pressed.connect(func(): _go_to("res://src/ui/OpeningTrainerScreen.tscn"))
	endgame_button.pressed.connect(func(): _go_to("res://src/ui/EndgameTrainerScreen.tscn"))
	quit_button.pressed.connect(func(): get_tree().quit())

func _go_to(path: String) -> void:
	get_tree().change_scene_to_file(path)
