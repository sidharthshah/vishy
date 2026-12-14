extends Button
class_name ModeCard

## A clickable menu card: icon badge + title + small accent-colored badge
## pill, styled per the style guide's "glassmorphic card" look (surface-card
## background, subtle border, accent-colored border/glow on hover).
## Children are built in code rather than hand-authored in the .tscn so the
## same component can be instanced 4x with just exported-property overrides.

@export var icon_glyph: String = "♞"
@export var title_text: String = "Mode"
@export var badge_text: String = "BADGE"
@export var accent_color: Color = Palette.AI_EMERALD

const CARD_HEIGHT := 112
const CORNER_RADIUS := 16

func _ready() -> void:
	custom_minimum_size.y = CARD_HEIGHT
	text = ""
	focus_mode = FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	_apply_card_styles()
	_build_content()

func _apply_card_styles() -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Palette.SURFACE_CARD
	normal.border_color = Palette.RAISED_BORDER
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(CORNER_RADIUS)

	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Palette.SURFACE_CARD.lightened(0.05)
	hover.border_color = accent_color
	hover.shadow_color = Palette.with_alpha(accent_color, 0.35)
	hover.shadow_size = 10

	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Palette.SURFACE_CARD.darkened(0.05)
	pressed.border_color = accent_color
	pressed.set_border_width_all(2)

	add_theme_stylebox_override("normal", normal)
	add_theme_stylebox_override("hover", hover)
	add_theme_stylebox_override("pressed", pressed)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func _build_content() -> void:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	# Explicit anchors+zero offsets rather than set_anchors_preset(): at the
	# point _ready() runs, this Button may still report its pre-layout size,
	# and the preset helper bakes *pixel* offsets from that stale size —
	# anchors alone (offsets pinned to 0) always track the parent exactly.
	margin.anchor_left = 0.0
	margin.anchor_top = 0.0
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	margin.offset_left = 0.0
	margin.offset_top = 0.0
	margin.offset_right = 0.0
	margin.offset_bottom = 0.0

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 18)
	margin.add_child(hbox)

	var icon_panel := PanelContainer.new()
	icon_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_panel.custom_minimum_size = Vector2(56, 56)
	icon_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var icon_sb := StyleBoxFlat.new()
	icon_sb.bg_color = Palette.with_alpha(accent_color, 0.16)
	icon_sb.set_corner_radius_all(14)
	icon_panel.add_theme_stylebox_override("panel", icon_sb)

	var icon_label := Label.new()
	icon_label.text = icon_glyph
	icon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon_label.add_theme_font_size_override("font_size", 28)
	icon_label.add_theme_color_override("font_color", accent_color)
	icon_panel.add_child(icon_label)
	hbox.add_child(icon_panel)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 8)
	hbox.add_child(vbox)

	var title_label := Label.new()
	title_label.text = title_text
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.clip_text = true
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.add_theme_font_size_override("font_size", 18)
	title_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY)
	vbox.add_child(title_label)

	var badge_panel := PanelContainer.new()
	badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = Palette.with_alpha(accent_color, 0.15)
	badge_sb.set_corner_radius_all(6)
	badge_sb.content_margin_left = 10
	badge_sb.content_margin_right = 10
	badge_sb.content_margin_top = 3
	badge_sb.content_margin_bottom = 3
	badge_panel.add_theme_stylebox_override("panel", badge_sb)

	var badge_label := Label.new()
	badge_label.text = badge_text
	badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_label.add_theme_font_size_override("font_size", 11)
	badge_label.add_theme_color_override("font_color", accent_color)
	badge_panel.add_child(badge_label)
	vbox.add_child(badge_panel)
