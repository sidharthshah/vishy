extends RefCounted
class_name ScreenChrome

## Shared styling helpers for the unified desktop chess screen layout:
## slim 56px top bar (< Menu + screen title on left, Flip/Coords on right)
## and a 380px right-hand sidebar card next to the chessboard.

const FONT_REGULAR: Font = preload("res://assets/theme/JakartaRegular.tres")
const FONT_SEMIBOLD: Font = preload("res://assets/theme/JakartaSemiBold.tres")
const FONT_BOLD: Font = preload("res://assets/theme/JakartaBold.tres")
const FONT_MONO: Font = preload("res://assets/theme/SpaceMonoRegular.tres")
const FONT_MONO_BOLD: Font = preload("res://assets/theme/SpaceMonoBold.tres")

static func style_header_bar(header_bg: Panel, title_label: Label, back_button: Button) -> void:
	var bar_sb := StyleBoxFlat.new()
	bar_sb.bg_color = Palette.SURFACE_CARD
	bar_sb.border_color = Palette.RAISED_BORDER
	bar_sb.border_width_bottom = 1
	header_bg.add_theme_stylebox_override("panel", bar_sb)

	title_label.add_theme_font_override("font", FONT_BOLD)
	title_label.add_theme_font_size_override("font_size", 16)
	title_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)

	back_button.focus_mode = Control.FOCUS_NONE
	back_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back_button.add_theme_font_override("font", FONT_SEMIBOLD)
	back_button.add_theme_font_size_override("font_size", 13)
	back_button.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	back_button.add_theme_color_override("font_hover_color", Palette.TEXT_PRIMARY)

	var back_sb := StyleBoxFlat.new()
	back_sb.bg_color = Palette.SURFACE_ELEVATED
	back_sb.border_color = Palette.RAISED_BORDER
	back_sb.set_border_width_all(1)
	back_sb.set_corner_radius_all(8)
	back_sb.content_margin_left = 12
	back_sb.content_margin_right = 12
	var back_hover: StyleBoxFlat = back_sb.duplicate()
	back_hover.border_color = Palette.with_alpha(Palette.AI_EMERALD, 0.55)
	back_button.add_theme_stylebox_override("normal", back_sb)
	back_button.add_theme_stylebox_override("hover", back_hover)
	back_button.add_theme_stylebox_override("pressed", back_hover)
	back_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

static func style_sidebar_panel(panel: PanelContainer) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Palette.SURFACE_CARD
	sb.border_color = Palette.RAISED_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", sb)

static func style_inset_card(panel: PanelContainer, border_alpha: float = 1.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Palette.SURFACE_ELEVATED
	sb.border_color = Palette.with_alpha(Palette.RAISED_BORDER, border_alpha)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", sb)

static func style_section_label(lbl: Label) -> void:
	lbl.add_theme_font_override("font", FONT_MONO_BOLD)
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Palette.TEXT_MUTED)

static func style_primary_button(btn: Button, font_size: int = 14) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Palette.AI_EMERALD
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	var hover_sb: StyleBoxFlat = sb.duplicate()
	hover_sb.bg_color = Palette.BOARD_HIGHLIGHT
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", Palette.BG_DEEP)
	btn.add_theme_color_override("font_hover_color", Palette.BG_DEEP)
	btn.add_theme_color_override("font_pressed_color", Palette.BG_DEEP)
	btn.add_theme_font_override("font", FONT_BOLD)
	btn.add_theme_font_size_override("font_size", font_size)

static func create_stat_tile(title: String, initial_value: String = "--") -> Dictionary:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	style_inset_card(card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	card.add_child(col)

	var t := Label.new()
	t.text = title
	t.add_theme_font_override("font", FONT_MONO_BOLD)
	t.add_theme_font_size_override("font_size", 10)
	t.add_theme_color_override("font_color", Palette.TEXT_MUTED)
	col.add_child(t)

	var v := Label.new()
	v.text = initial_value
	v.add_theme_font_override("font", FONT_BOLD)
	v.add_theme_font_size_override("font_size", 18)
	v.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
	col.add_child(v)

	return {"card": card, "title": t, "value": v}
