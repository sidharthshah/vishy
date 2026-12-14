extends Button
class_name ModeCard

## Clickable menu card used on MainMenu. Supports two layouts:
## - Standard training card (2x2 grid): SVG piece badge, category pill,
##   keycap hint, bold title, 2-line description, and live stat footer.
## - Hero banner card (is_hero = true): full-width featured mode with larger
##   emblem, prominent title/description, and a high-contrast primary CTA pill.
##
## Children are built in code so the scene file stays declarative. All child
## containers use explicit anchors (0..1) and zero offsets to avoid the
## set_anchors_preset() stale-size gotcha documented in DEVNOTE.md.

@export var icon_texture: Texture2D
@export var icon_glyph: String = "♞"
@export var title_text: String = "Mode"
@export var badge_text: String = "BADGE"
@export_multiline var description_text: String = ""
@export var meta_text: String = ""
@export var shortcut_hint: String = ""
@export var cta_text: String = "Open Board"
@export var accent_color: Color = Palette.AI_EMERALD
@export var is_hero: bool = false

const CARD_HEIGHT := 152
const HERO_HEIGHT := 168
const CORNER_RADIUS := 16
const HERO_CORNER_RADIUS := 18

const FONT_REGULAR: Font = preload("res://assets/theme/JakartaRegular.tres")
const FONT_SEMIBOLD: Font = preload("res://assets/theme/JakartaSemiBold.tres")
const FONT_BOLD: Font = preload("res://assets/theme/JakartaBold.tres")
const FONT_MONO: Font = preload("res://assets/theme/SpaceMonoRegular.tres")
const FONT_MONO_BOLD: Font = preload("res://assets/theme/SpaceMonoBold.tres")

var _meta_label: Label
var _arrow_label: Label
var _cta_panel: PanelContainer
var _keycap_panel: PanelContainer
var _keycap_label: Label

func _ready() -> void:
	custom_minimum_size.y = HERO_HEIGHT if is_hero else CARD_HEIGHT
	text = ""
	focus_mode = FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	_apply_card_styles()
	if is_hero:
		_build_hero_content()
	else:
		_build_standard_content()

	mouse_entered.connect(_on_hover_changed.bind(true))
	mouse_exited.connect(_on_hover_changed.bind(false))

func set_meta_text(value: String) -> void:
	meta_text = value
	if _meta_label != null:
		_meta_label.text = value

func _apply_card_styles() -> void:
	var radius := HERO_CORNER_RADIUS if is_hero else CORNER_RADIUS

	var normal := StyleBoxFlat.new()
	normal.bg_color = Palette.SURFACE_CARD.lerp(accent_color, 0.06) if is_hero else Palette.SURFACE_CARD
	normal.border_color = Palette.with_alpha(accent_color, 0.42) if is_hero else Palette.RAISED_BORDER
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(radius)
	if is_hero:
		normal.shadow_color = Palette.with_alpha(accent_color, 0.14)
		normal.shadow_size = 18

	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Palette.SURFACE_ELEVATED.lerp(accent_color, 0.09) if is_hero else Palette.SURFACE_ELEVATED
	hover.border_color = accent_color if is_hero else Palette.with_alpha(accent_color, 0.85)
	hover.shadow_color = Palette.with_alpha(accent_color, 0.30 if is_hero else 0.24)
	hover.shadow_size = 20 if is_hero else 14

	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Palette.SURFACE_CARD.darkened(0.06)
	pressed.border_color = accent_color
	pressed.set_border_width_all(2)
	pressed.shadow_size = 6

	add_theme_stylebox_override("normal", normal)
	add_theme_stylebox_override("hover", hover)
	add_theme_stylebox_override("pressed", pressed)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func _build_hero_content() -> void:
	var margin := _make_full_margin(28, 28, 22, 22)
	add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 24)
	margin.add_child(hbox)

	hbox.add_child(_make_icon_tile(76, 16, 12))

	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 7)
	hbox.add_child(body)

	var top_meta := HBoxContainer.new()
	top_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_meta.add_theme_constant_override("separation", 12)
	top_meta.add_child(_make_badge_pill())

	_meta_label = Label.new()
	_meta_label.text = meta_text
	_meta_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meta_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_meta_label.add_theme_font_override("font", FONT_MONO)
	_meta_label.add_theme_font_size_override("font_size", 11)
	_meta_label.add_theme_color_override("font_color", Palette.with_alpha(Palette.TEXT_MUTED, 0.9))
	top_meta.add_child(_meta_label)
	body.add_child(top_meta)

	var title_label := Label.new()
	title_label.text = title_text
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.add_theme_font_override("font", FONT_BOLD)
	title_label.add_theme_font_size_override("font_size", 24)
	title_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
	body.add_child(title_label)

	if not description_text.is_empty():
		var desc := Label.new()
		desc.text = description_text
		desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc.add_theme_font_override("font", FONT_REGULAR)
		desc.add_theme_font_size_override("font_size", 14)
		desc.add_theme_color_override("font_color", Palette.TEXT_MUTED)
		body.add_child(desc)

	var right_col := VBoxContainer.new()
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.alignment = BoxContainer.ALIGNMENT_CENTER
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 8)
	hbox.add_child(right_col)

	_cta_panel = PanelContainer.new()
	_cta_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cta_panel.add_theme_stylebox_override("panel", _make_cta_stylebox(false))

	var cta_label := Label.new()
	cta_label.text = "%s  →" % cta_text
	cta_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cta_label.add_theme_font_override("font", FONT_BOLD)
	cta_label.add_theme_font_size_override("font_size", 14)
	cta_label.add_theme_color_override("font_color", Palette.BG_DEEP)
	_cta_panel.add_child(cta_label)
	right_col.add_child(_cta_panel)

	if not shortcut_hint.is_empty():
		var hint_row := HBoxContainer.new()
		hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hint_row.alignment = BoxContainer.ALIGNMENT_CENTER
		hint_row.add_theme_constant_override("separation", 6)

		var prefix := Label.new()
		prefix.text = "Shortcut"
		prefix.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prefix.add_theme_font_override("font", FONT_REGULAR)
		prefix.add_theme_font_size_override("font_size", 11)
		prefix.add_theme_color_override("font_color", Palette.with_alpha(Palette.TEXT_MUTED, 0.65))
		hint_row.add_child(prefix)
		hint_row.add_child(_make_keycap(shortcut_hint))
		right_col.add_child(hint_row)

func _build_standard_content() -> void:
	var margin := _make_full_margin(22, 22, 18, 16)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 14)
	vbox.add_child(header)

	header.add_child(_make_icon_tile(50, 12, 7))

	var title_stack := VBoxContainer.new()
	title_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_stack.add_theme_constant_override("separation", 4)
	header.add_child(title_stack)

	var badge_row := HBoxContainer.new()
	badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_row.add_theme_constant_override("separation", 8)
	badge_row.add_child(_make_badge_pill())

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	badge_row.add_child(spacer)

	if not shortcut_hint.is_empty():
		badge_row.add_child(_make_keycap(shortcut_hint))
	title_stack.add_child(badge_row)

	var title_label := Label.new()
	title_label.text = title_text
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.clip_text = true
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.add_theme_font_override("font", FONT_BOLD)
	title_label.add_theme_font_size_override("font_size", 18)
	title_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
	title_stack.add_child(title_label)

	if not description_text.is_empty():
		var desc := Label.new()
		desc.text = description_text
		desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc.add_theme_font_override("font", FONT_REGULAR)
		desc.add_theme_font_size_override("font_size", 13)
		desc.add_theme_color_override("font_color", Palette.TEXT_MUTED)
		vbox.add_child(desc)

	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(footer)

	_meta_label = Label.new()
	_meta_label.text = meta_text
	_meta_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meta_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_meta_label.add_theme_font_override("font", FONT_MONO)
	_meta_label.add_theme_font_size_override("font_size", 11)
	_meta_label.add_theme_color_override("font_color", Palette.with_alpha(Palette.TEXT_MUTED, 0.8))
	footer.add_child(_meta_label)

	_arrow_label = Label.new()
	_arrow_label.text = "→"
	_arrow_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow_label.add_theme_font_override("font", FONT_BOLD)
	_arrow_label.add_theme_font_size_override("font_size", 15)
	_arrow_label.add_theme_color_override("font_color", Palette.with_alpha(Palette.TEXT_MUTED, 0.55))
	footer.add_child(_arrow_label)

func _make_full_margin(left: int, right: int, top: int, bottom: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", left)
	margin.add_theme_constant_override("margin_right", right)
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_bottom", bottom)
	margin.anchor_left = 0.0
	margin.anchor_top = 0.0
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	margin.offset_left = 0.0
	margin.offset_top = 0.0
	margin.offset_right = 0.0
	margin.offset_bottom = 0.0
	return margin

func _make_icon_tile(size_px: int, radius: int, inner_pad: int) -> PanelContainer:
	var icon_panel := PanelContainer.new()
	icon_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_panel.custom_minimum_size = Vector2(size_px, size_px)
	icon_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var icon_sb := StyleBoxFlat.new()
	icon_sb.bg_color = Palette.with_alpha(accent_color, 0.14)
	icon_sb.border_color = Palette.with_alpha(accent_color, 0.32)
	icon_sb.set_border_width_all(1)
	icon_sb.set_corner_radius_all(radius)
	icon_sb.content_margin_left = inner_pad
	icon_sb.content_margin_right = inner_pad
	icon_sb.content_margin_top = inner_pad
	icon_sb.content_margin_bottom = inner_pad
	icon_panel.add_theme_stylebox_override("panel", icon_sb)

	if icon_texture != null:
		var tex_rect := TextureRect.new()
		tex_rect.texture = icon_texture
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tex_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
		icon_panel.add_child(tex_rect)
	else:
		var icon_label := Label.new()
		icon_label.text = icon_glyph
		icon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_label.add_theme_font_size_override("font_size", int(size_px * 0.5))
		icon_label.add_theme_color_override("font_color", accent_color)
		icon_panel.add_child(icon_label)

	return icon_panel

func _make_badge_pill() -> PanelContainer:
	var badge_panel := PanelContainer.new()
	badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = Palette.with_alpha(accent_color, 0.15)
	badge_sb.set_corner_radius_all(6)
	badge_sb.content_margin_left = 8
	badge_sb.content_margin_right = 8
	badge_sb.content_margin_top = 2
	badge_sb.content_margin_bottom = 2
	badge_panel.add_theme_stylebox_override("panel", badge_sb)

	var badge_label := Label.new()
	badge_label.text = badge_text
	badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_label.add_theme_font_override("font", FONT_MONO_BOLD)
	badge_label.add_theme_font_size_override("font_size", 10)
	badge_label.add_theme_color_override("font_color", accent_color)
	badge_panel.add_child(badge_label)
	return badge_panel

func _make_keycap(key_str: String) -> PanelContainer:
	_keycap_panel = PanelContainer.new()
	_keycap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keycap_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_keycap_panel.add_theme_stylebox_override("panel", _make_keycap_stylebox(false))

	_keycap_label = Label.new()
	_keycap_label.text = key_str
	_keycap_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keycap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_keycap_label.add_theme_font_override("font", FONT_MONO_BOLD)
	_keycap_label.add_theme_font_size_override("font_size", 10)
	_keycap_label.add_theme_color_override("font_color", Palette.with_alpha(Palette.TEXT_MUTED, 0.75))
	_keycap_panel.add_child(_keycap_label)
	return _keycap_panel

func _make_keycap_stylebox(hovered: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Palette.with_alpha(accent_color, 0.18) if hovered else Palette.with_alpha(Palette.BG_DEEP, 0.65)
	sb.border_color = Palette.with_alpha(accent_color, 0.65) if hovered else Palette.RAISED_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	return sb

func _make_cta_stylebox(hovered: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = accent_color.lightened(0.12) if hovered else accent_color
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

func _on_hover_changed(hovered: bool) -> void:
	if _arrow_label != null:
		_arrow_label.add_theme_color_override(
			"font_color",
			accent_color if hovered else Palette.with_alpha(Palette.TEXT_MUTED, 0.55)
		)
	if _cta_panel != null:
		_cta_panel.add_theme_stylebox_override("panel", _make_cta_stylebox(hovered))
	if _keycap_panel != null:
		_keycap_panel.add_theme_stylebox_override("panel", _make_keycap_stylebox(hovered))
	if _keycap_label != null:
		_keycap_label.add_theme_color_override(
			"font_color",
			accent_color if hovered else Palette.with_alpha(Palette.TEXT_MUTED, 0.75)
		)
