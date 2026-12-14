extends SceneTree

## One-off generator for assets/theme/AppTheme.tres. Re-run this whenever the
## style guide's type/color tokens change:
##   Godot --headless --script res://tools/build_theme.gd
##
## Builds the theme programmatically (FontVariation weight axes, StyleBoxFlat
## cards) rather than hand-authoring the .tres text format, which is fragile
## for embedded sub-resources.

const C_BG_DEEP := Color("090d16")
const C_SURFACE_CARD := Color("151e2e")
const C_RAISED_BORDER := Color("1d293e")
const C_TEXT_PRIMARY := Color("f8fafc")
const C_EMERALD := Color("10b981")
const C_TACTICAL_BLUE := Color("3b82f6")
const C_GOLD_WARNING := Color("f59e0b")
const C_BLUNDER_RED := Color("ef4444")

func _initialize() -> void:
	var jakarta: FontFile = load("res://assets/fonts/PlusJakartaSans.ttf")
	var space_mono_regular: FontFile = load("res://assets/fonts/SpaceMono-Regular.ttf")
	var space_mono_bold: FontFile = load("res://assets/fonts/SpaceMono-Bold.ttf")

	var jakarta_regular := _weight(jakarta, 400)
	var jakarta_medium := _weight(jakarta, 500)
	var jakarta_semibold := _weight(jakarta, 600)
	var jakarta_bold := _weight(jakarta, 700)

	var theme := Theme.new()
	theme.default_font = jakarta_regular
	theme.default_font_size = 16

	# --- Button: 14px SemiBold, 48px min height, rounded-xl (12px) ---
	theme.set_font("font", "Button", jakarta_semibold)
	theme.set_font_size("font_size", "Button", 14)
	theme.set_color("font_color", "Button", C_TEXT_PRIMARY)
	theme.set_color("font_hover_color", "Button", C_TEXT_PRIMARY)
	theme.set_color("font_pressed_color", "Button", C_TEXT_PRIMARY)
	theme.set_color("font_disabled_color", "Button", C_TEXT_PRIMARY.darkened(0.4))
	theme.set_constant("h_separation", "Button", 8)

	var btn_normal := _card_stylebox(C_SURFACE_CARD, C_RAISED_BORDER, 1)
	var btn_hover := _card_stylebox(C_SURFACE_CARD.lightened(0.06), C_EMERALD, 1)
	var btn_pressed := _card_stylebox(C_SURFACE_CARD.darkened(0.1), C_EMERALD, 2)
	var btn_disabled := _card_stylebox(C_SURFACE_CARD.darkened(0.2), C_RAISED_BORDER, 1)
	for sb in [btn_normal, btn_hover, btn_pressed, btn_disabled]:
		sb.content_margin_left = 20
		sb.content_margin_right = 20
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
	theme.set_stylebox("normal", "Button", btn_normal)
	theme.set_stylebox("hover", "Button", btn_hover)
	theme.set_stylebox("pressed", "Button", btn_pressed)
	theme.set_stylebox("disabled", "Button", btn_disabled)

	# --- OptionButton shares Button's look ---
	theme.set_font("font", "OptionButton", jakarta_semibold)
	theme.set_font_size("font_size", "OptionButton", 14)
	theme.set_color("font_color", "OptionButton", C_TEXT_PRIMARY)
	theme.set_color("font_hover_color", "OptionButton", C_TEXT_PRIMARY)
	theme.set_stylebox("normal", "OptionButton", btn_normal)
	theme.set_stylebox("hover", "OptionButton", btn_hover)
	theme.set_stylebox("pressed", "OptionButton", btn_pressed)
	theme.set_stylebox("disabled", "OptionButton", btn_disabled)

	# --- Label: 16px Medium default ---
	theme.set_font("font", "Label", jakarta_medium)
	theme.set_font_size("font_size", "Label", 16)
	theme.set_color("font_color", "Label", C_TEXT_PRIMARY)

	# --- PanelContainer: surface card look (used for menu panel, modals) ---
	theme.set_stylebox("panel", "PanelContainer", _card_stylebox(C_SURFACE_CARD, C_RAISED_BORDER, 1))

	ResourceSaver.save(theme, "res://assets/theme/AppTheme.tres")
	print("AppTheme.tres written.")

	# --- Companion font-variation resources other scripts load directly for
	# one-off overrides (display headings, coordinate labels) the Theme
	# type system above doesn't cover. ---
	ResourceSaver.save(jakarta_regular, "res://assets/theme/JakartaRegular.tres")
	ResourceSaver.save(jakarta_medium, "res://assets/theme/JakartaMedium.tres")
	ResourceSaver.save(jakarta_semibold, "res://assets/theme/JakartaSemiBold.tres")
	ResourceSaver.save(jakarta_bold, "res://assets/theme/JakartaBold.tres")
	ResourceSaver.save(space_mono_regular, "res://assets/theme/SpaceMonoRegular.tres")
	ResourceSaver.save(space_mono_bold, "res://assets/theme/SpaceMonoBold.tres")
	print("Font variation resources written.")

	quit(0)

static func _weight(base: FontFile, wght: int) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = base
	fv.variation_opentype = {"wght": wght}
	return fv

static func _card_stylebox(bg: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(12)
	return sb
