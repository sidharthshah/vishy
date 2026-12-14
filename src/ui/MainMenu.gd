extends Control

## Top-level navigation: routes to the live analysis board and each
## curriculum screen via scene changes. Renders a subtle procedural chess
## atmosphere backdrop in _draw(), styles header/footer chrome from Palette,
## populates live dataset counts on the cards, and supports 1-5 / Esc hotkeys.

const FONT_REGULAR: Font = preload("res://assets/theme/JakartaRegular.tres")
const FONT_SEMIBOLD: Font = preload("res://assets/theme/JakartaSemiBold.tres")
const FONT_BOLD: Font = preload("res://assets/theme/JakartaBold.tres")
const FONT_MONO: Font = preload("res://assets/theme/SpaceMonoRegular.tres")
const FONT_MONO_BOLD: Font = preload("res://assets/theme/SpaceMonoBold.tres")

@onready var logo_badge: PanelContainer = %LogoBadge
@onready var title_label: Label = %Title
@onready var subtitle_label: Label = %Subtitle
@onready var engine_status_pill: PanelContainer = %EngineStatusPill
@onready var engine_dot: Panel = %EngineDot
@onready var engine_status_label: Label = %EngineStatusLabel

@onready var section_label: Label = %SectionLabel
@onready var section_line: ColorRect = %SectionLine
@onready var shortcut_legend: Label = %ShortcutLegend

@onready var analysis_card: ModeCard = %AnalysisCard
@onready var board_vision_card: ModeCard = %BoardVisionCard
@onready var opening_card: ModeCard = %OpeningCard
@onready var endgame_card: ModeCard = %EndgameCard
@onready var puzzle_card: ModeCard = %PuzzleCard
@onready var music_button: Button = %MusicButton
@onready var music_volume_slider: HSlider = %MusicVolumeSlider
@onready var quit_button: Button = %QuitButton

func _ready() -> void:
	_style_chrome()
	_update_engine_status()
	_populate_dataset_counts()

	analysis_card.pressed.connect(func(): _go_to("res://src/ui/AnalysisBoard.tscn"))
	board_vision_card.pressed.connect(func(): _go_to("res://src/ui/BoardVisionScreen.tscn"))
	opening_card.pressed.connect(func(): _go_to("res://src/ui/OpeningTrainerScreen.tscn"))
	endgame_card.pressed.connect(func(): _go_to("res://src/ui/EndgameTrainerScreen.tscn"))
	puzzle_card.pressed.connect(func(): _go_to("res://src/ui/PuzzleTrainerScreen.tscn"))
	quit_button.pressed.connect(func(): get_tree().quit())

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	match key_event.keycode:
		KEY_1:
			analysis_card.pressed.emit()
		KEY_2:
			board_vision_card.pressed.emit()
		KEY_3:
			opening_card.pressed.emit()
		KEY_4:
			endgame_card.pressed.emit()
		KEY_5:
			puzzle_card.pressed.emit()
		KEY_ESCAPE:
			get_tree().quit()

func _draw() -> void:
	var sz := size
	if sz.x <= 0.0 or sz.y <= 0.0:
		return

	# Deep canvas fill
	draw_rect(Rect2(Vector2.ZERO, sz), Palette.BG_DEEP, true)

	# Subtle ambient radial blooms (forest green behind hero, warm gold behind grid)
	_draw_soft_glow(Vector2(sz.x * 0.30, sz.y * 0.22), 420.0, Palette.BOARD_DARK, 0.085)
	_draw_soft_glow(Vector2(sz.x * 0.78, sz.y * 0.74), 380.0, Palette.GOLD_WARNING, 0.04)

	# Faint geometric chessboard corner motifs (top-right & bottom-left)
	var sq := 52.0
	var cols := int(ceil(sz.x / sq))
	var rows := int(ceil(sz.y / sq))
	for r in range(rows):
		for c in range(cols):
			if (r + c) % 2 != 0:
				continue
			var cx := (c + 0.5) * sq
			var cy := (r + 0.5) * sq
			var d_tr := Vector2(cx - sz.x, cy).length() / 520.0
			var d_bl := Vector2(cx, cy - sz.y).length() / 460.0
			var a_tr := clampf(1.0 - d_tr, 0.0, 1.0)
			var a_bl := clampf(1.0 - d_bl, 0.0, 1.0)
			var alpha := maxf(a_tr * a_tr, a_bl * a_bl) * 0.045
			if alpha > 0.002:
				draw_rect(
					Rect2(c * sq, r * sq, sq, sq),
					Palette.with_alpha(Palette.BOARD_LIGHT, alpha),
					true
				)

func _draw_soft_glow(center: Vector2, max_radius: float, color: Color, peak_alpha: float) -> void:
	const RINGS := 8
	for i in range(RINGS):
		var t := float(i + 1) / float(RINGS)
		var r := max_radius * t
		var a := peak_alpha * pow(1.0 - t * 0.85, 2.0) / float(RINGS) * 2.4
		draw_circle(center, r, Palette.with_alpha(color, a))

func _style_chrome() -> void:
	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = Palette.with_alpha(Palette.AI_EMERALD, 0.16)
	badge_sb.border_color = Palette.with_alpha(Palette.AI_EMERALD, 0.65)
	badge_sb.set_border_width_all(1)
	badge_sb.set_corner_radius_all(12)
	badge_sb.content_margin_left = 7
	badge_sb.content_margin_right = 7
	badge_sb.content_margin_top = 7
	badge_sb.content_margin_bottom = 7
	logo_badge.add_theme_stylebox_override("panel", badge_sb)

	title_label.add_theme_font_override("font", FONT_BOLD)
	title_label.add_theme_font_size_override("font_size", 24)
	title_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)

	subtitle_label.add_theme_font_override("font", FONT_REGULAR)
	subtitle_label.add_theme_font_size_override("font_size", 13)
	subtitle_label.add_theme_color_override("font_color", Palette.TEXT_MUTED)

	section_label.add_theme_font_override("font", FONT_MONO_BOLD)
	section_label.add_theme_font_size_override("font_size", 11)
	section_label.add_theme_color_override("font_color", Palette.with_alpha(Palette.TEXT_MUTED, 0.8))
	section_line.color = Palette.RAISED_BORDER

	shortcut_legend.add_theme_font_override("font", FONT_MONO)
	shortcut_legend.add_theme_font_size_override("font_size", 11)
	shortcut_legend.add_theme_color_override("font_color", Palette.with_alpha(Palette.TEXT_MUTED, 0.55))

	# Refined ghost-style Quit button
	quit_button.focus_mode = FOCUS_NONE
	quit_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	quit_button.add_theme_font_override("font", FONT_SEMIBOLD)
	quit_button.add_theme_font_size_override("font_size", 13)
	quit_button.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	quit_button.add_theme_color_override("font_hover_color", Palette.TEXT_PRIMARY)
	quit_button.add_theme_color_override("font_pressed_color", Palette.TEXT_PRIMARY)

	var quit_normal := StyleBoxFlat.new()
	quit_normal.bg_color = Palette.with_alpha(Palette.SURFACE_CARD, 0.65)
	quit_normal.border_color = Palette.RAISED_BORDER
	quit_normal.set_border_width_all(1)
	quit_normal.set_corner_radius_all(10)
	quit_normal.content_margin_left = 18
	quit_normal.content_margin_right = 18
	quit_normal.content_margin_top = 8
	quit_normal.content_margin_bottom = 8

	var quit_hover: StyleBoxFlat = quit_normal.duplicate()
	quit_hover.bg_color = Palette.with_alpha(Palette.BLUNDER_RED, 0.14)
	quit_hover.border_color = Palette.with_alpha(Palette.BLUNDER_RED, 0.65)

	var quit_pressed: StyleBoxFlat = quit_hover.duplicate()
	quit_pressed.bg_color = Palette.with_alpha(Palette.BLUNDER_RED, 0.24)

	quit_button.add_theme_stylebox_override("normal", quit_normal)
	quit_button.add_theme_stylebox_override("hover", quit_hover)
	quit_button.add_theme_stylebox_override("pressed", quit_pressed)
	quit_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	ScreenChrome.set_button_icon(quit_button, "power")

	# Matching ghost-style Music toggle button
	music_button.add_theme_font_override("font", FONT_SEMIBOLD)
	music_button.add_theme_font_size_override("font_size", 13)
	music_button.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	music_button.add_theme_color_override("font_hover_color", Palette.TEXT_PRIMARY)
	music_button.add_theme_color_override("font_pressed_color", Palette.TEXT_PRIMARY)
	var music_hover: StyleBoxFlat = quit_normal.duplicate()
	music_hover.border_color = Palette.with_alpha(Palette.AI_EMERALD, 0.55)
	music_button.add_theme_stylebox_override("normal", quit_normal)
	music_button.add_theme_stylebox_override("hover", music_hover)
	music_button.add_theme_stylebox_override("pressed", music_hover)
	music_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	ScreenChrome.wire_music_button(music_button, true)
	ScreenChrome.wire_volume_slider(music_volume_slider)

func _update_engine_status() -> void:
	var has_engine := not StockfishLocator.find_path().is_empty()
	var accent := Palette.AI_EMERALD if has_engine else Palette.GOLD_WARNING

	var pill_sb := StyleBoxFlat.new()
	pill_sb.bg_color = Palette.with_alpha(accent, 0.10)
	pill_sb.border_color = Palette.with_alpha(accent, 0.32)
	pill_sb.set_border_width_all(1)
	pill_sb.set_corner_radius_all(20)
	pill_sb.content_margin_left = 14
	pill_sb.content_margin_right = 14
	pill_sb.content_margin_top = 7
	pill_sb.content_margin_bottom = 7
	engine_status_pill.add_theme_stylebox_override("panel", pill_sb)

	var dot_sb := StyleBoxFlat.new()
	dot_sb.bg_color = accent
	dot_sb.set_corner_radius_all(4)
	engine_dot.add_theme_stylebox_override("panel", dot_sb)
	engine_status_label.text = "STOCKFISH READY" if has_engine else "ENGINE OFFLINE"
	engine_status_label.add_theme_font_override("font", FONT_MONO_BOLD)
	engine_status_label.add_theme_font_size_override("font_size", 11)
	engine_status_label.add_theme_color_override("font_color", accent)

func _populate_dataset_counts() -> void:
	var openings_count := _json_array_count("res://assets/data/openings.json")
	if openings_count > 0:
		opening_card.set_meta_text("%d book lines · Guided & Test" % openings_count)

	var endgames_count := _json_array_count("res://assets/data/endgames.json")
	if endgames_count > 0:
		endgame_card.set_meta_text("%d scenarios · Engine-verified" % endgames_count)

	var puzzles_count := _json_array_count("res://assets/data/puzzles.json")
	if puzzles_count > 0:
		puzzle_card.set_meta_text("%d forced mates · Mate in 1–3" % puzzles_count)

static func _json_array_count(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed.size() if parsed is Array else 0

func _go_to(path: String) -> void:
	get_tree().change_scene_to_file(path)
