extends Control

## Top-level navigation: routes to the live analysis board and each
## curriculum screen via scene changes. Visual styling for the header badge
## and title/subtitle is applied here in code (kept out of the .tscn) so it
## stays in sync with Palette without duplicating style-guide colors there.

@onready var logo_badge: PanelContainer = %LogoBadge
@onready var title_label: Label = %Title
@onready var subtitle_label: Label = %Subtitle

@onready var analysis_card: ModeCard = %AnalysisCard
@onready var board_vision_card: ModeCard = %BoardVisionCard
@onready var opening_card: ModeCard = %OpeningCard
@onready var endgame_card: ModeCard = %EndgameCard
@onready var puzzle_card: ModeCard = %PuzzleCard
@onready var quit_button: Button = %QuitButton

func _ready() -> void:
	_style_header()

	analysis_card.pressed.connect(func(): _go_to("res://src/ui/AnalysisBoard.tscn"))
	board_vision_card.pressed.connect(func(): _go_to("res://src/ui/BoardVisionScreen.tscn"))
	opening_card.pressed.connect(func(): _go_to("res://src/ui/OpeningTrainerScreen.tscn"))
	endgame_card.pressed.connect(func(): _go_to("res://src/ui/EndgameTrainerScreen.tscn"))
	puzzle_card.pressed.connect(func(): _go_to("res://src/ui/PuzzleTrainerScreen.tscn"))
	quit_button.pressed.connect(func(): get_tree().quit())

func _style_header() -> void:
	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = Palette.with_alpha(Palette.AI_EMERALD, 0.18)
	badge_sb.border_color = Palette.AI_EMERALD
	badge_sb.set_border_width_all(1)
	badge_sb.set_corner_radius_all(12)
	logo_badge.add_theme_stylebox_override("panel", badge_sb)

	title_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
	subtitle_label.add_theme_color_override("font_color", Palette.with_alpha(Palette.TEXT_PRIMARY, 0.55))

func _go_to(path: String) -> void:
	get_tree().change_scene_to_file(path)
