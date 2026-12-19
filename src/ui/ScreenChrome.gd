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

static var ICONS: Dictionary = {
	"back": preload("res://assets/icons/back.svg"),
	"flip": preload("res://assets/icons/flip.svg"),
	"grid": preload("res://assets/icons/grid.svg"),
	"reset": preload("res://assets/icons/reset.svg"),
	"play": preload("res://assets/icons/play.svg"),
	"stop": preload("res://assets/icons/stop.svg"),
	"settings": preload("res://assets/icons/settings.svg"),
	"history": preload("res://assets/icons/history.svg"),
	"lightbulb": preload("res://assets/icons/lightbulb.svg"),
	"skip": preload("res://assets/icons/skip.svg"),
	"eye": preload("res://assets/icons/eye.svg"),
	"close": preload("res://assets/icons/close.svg"),
	"power": preload("res://assets/icons/power.svg"),
	"volume_on": preload("res://assets/icons/volume_on.svg"),
	"volume_off": preload("res://assets/icons/volume_off.svg"),
	"prev": preload("res://assets/icons/prev.svg"),
	"next": preload("res://assets/icons/next.svg"),
}

static func style_icon_button(btn: Button, icon_name: String, tooltip: String = "") -> void:
	btn.text = ""
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if tooltip != "":
		btn.tooltip_text = tooltip
	set_button_icon(btn, icon_name)
	btn.add_theme_constant_override("h_separation", 0)

static func set_button_icon(btn: Button, icon_name: String, primary: bool = false) -> void:
	if not ICONS.has(icon_name):
		return
	btn.icon = ICONS[icon_name]
	btn.add_theme_constant_override("h_separation", 8)
	if primary:
		btn.add_theme_color_override("icon_normal_color", Palette.BG_DEEP)
		btn.add_theme_color_override("icon_hover_color", Palette.BG_DEEP)
		btn.add_theme_color_override("icon_pressed_color", Palette.BG_DEEP)
		btn.add_theme_color_override("icon_focus_color", Palette.BG_DEEP)
		btn.add_theme_color_override("icon_disabled_color", Palette.with_alpha(Palette.BG_DEEP, 0.5))
	else:
		btn.add_theme_color_override("icon_normal_color", Palette.TEXT_MUTED)
		btn.add_theme_color_override("icon_hover_color", Palette.TEXT_PRIMARY)
		btn.add_theme_color_override("icon_pressed_color", Palette.TEXT_PRIMARY)
		btn.add_theme_color_override("icon_focus_color", Palette.TEXT_PRIMARY)
		btn.add_theme_color_override("icon_disabled_color", Palette.with_alpha(Palette.TEXT_MUTED, 0.35))

static func style_board_controls(flip_button: Button, coord_toggle: OptionButton) -> void:
	set_button_icon(flip_button, "flip")
	if coord_toggle != null:
		set_button_icon(coord_toggle, "grid")
	var parent := flip_button.get_parent()
	if parent is HBoxContainer and parent.get_node_or_null("MusicButton") == null:
		var music_btn := Button.new()
		music_btn.name = "MusicButton"
		music_btn.custom_minimum_size = Vector2(40, 36)
		music_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		parent.add_child(music_btn)
		parent.move_child(music_btn, 0)

		var vol_slider := HSlider.new()
		vol_slider.name = "VolumeSlider"
		vol_slider.custom_minimum_size = Vector2(78, 36)
		vol_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		parent.add_child(vol_slider)
		parent.move_child(vol_slider, 1)

		parent.offset_left -= 138.0
		wire_music_button(music_btn, false)
		wire_volume_slider(vol_slider)

static func wire_volume_slider(slider: HSlider) -> void:
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 5.0
	slider.focus_mode = Control.FOCUS_NONE
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slider.tooltip_text = "Background Music Volume"

	var track := StyleBoxFlat.new()
	track.bg_color = Palette.RAISED_BORDER
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	slider.add_theme_stylebox_override("slider", track)

	var fill := StyleBoxFlat.new()
	fill.bg_color = Palette.AI_EMERALD
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	slider.add_theme_stylebox_override("grabber_area", fill)
	var fill_hl: StyleBoxFlat = fill.duplicate()
	fill_hl.bg_color = Palette.BOARD_HIGHLIGHT
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_hl)

	var bgm: Node = slider.get_tree().root.get_node_or_null("BackgroundMusic") if slider.is_inside_tree() else null
	var init_pct: float = bgm.get_volume_percent() if (bgm != null and bgm.has_method("get_volume_percent")) else 65.0
	var init_on: bool = bgm.is_enabled() if (bgm != null and bgm.has_method("is_enabled")) else true
	slider.set_value_no_signal(init_pct)
	slider.modulate = Color(1, 1, 1, 1.0 if init_on else 0.45)

	slider.value_changed.connect(func(v: float):
		var m: Node = slider.get_tree().root.get_node_or_null("BackgroundMusic")
		if m != null and m.has_method("set_volume_percent"):
			m.set_volume_percent(v)
	)
	if bgm != null:
		if bgm.has_signal("volume_changed"):
			bgm.volume_changed.connect(func(v: float):
				if is_instance_valid(slider):
					slider.set_value_no_signal(v)
			)
		if bgm.has_signal("music_toggled"):
			bgm.music_toggled.connect(func(is_on: bool):
				if is_instance_valid(slider):
					slider.modulate = Color(1, 1, 1, 1.0 if is_on else 0.45)
			)

static func wire_music_button(btn: Button, show_label: bool = true) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var update_visuals := func(is_on: bool):
		btn.text = ("Music: On" if is_on else "Music: Off") if show_label else ""
		btn.tooltip_text = "Background Music: On (click to mute)" if is_on else "Background Music: Off (click to play)"
		btn.icon = ICONS["volume_on" if is_on else "volume_off"]
		btn.add_theme_constant_override("h_separation", 8 if show_label else 0)
		var icon_col := Palette.AI_EMERALD if is_on else Palette.TEXT_MUTED
		btn.add_theme_color_override("icon_normal_color", icon_col)
		btn.add_theme_color_override("icon_hover_color", Palette.TEXT_PRIMARY)
		btn.add_theme_color_override("icon_pressed_color", Palette.TEXT_PRIMARY)
		btn.add_theme_color_override("icon_focus_color", icon_col)

	var bgm: Node = btn.get_tree().root.get_node_or_null("BackgroundMusic") if btn.is_inside_tree() else null
	var initial_on: bool = bgm.is_enabled() if (bgm != null and bgm.has_method("is_enabled")) else true
	update_visuals.call(initial_on)

	btn.pressed.connect(func():
		var m: Node = btn.get_tree().root.get_node_or_null("BackgroundMusic")
		if m != null and m.has_method("toggle"):
			m.toggle()
		else:
			update_visuals.call(btn.icon == ICONS["volume_off"])
	)
	if bgm != null and bgm.has_signal("music_toggled"):
		bgm.music_toggled.connect(func(is_on: bool):
			if is_instance_valid(btn):
				update_visuals.call(is_on)
		)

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
	back_button.text = "Menu"
	set_button_icon(back_button, "back")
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

const _MONTH_NAMES: Array[String] = ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

static func format_session_timestamp(session: Dictionary, now_unix: int = -1, now_local: Dictionary = {}) -> String:
	var ts := int(session.get("timestamp", 0))
	var date_iso := str(session.get("date_iso", "")).strip_edges()
	if now_unix < 0:
		now_unix = int(Time.get_unix_time_from_system())
	if now_local.is_empty():
		now_local = Time.get_datetime_dict_from_system(false)

	if ts > 0:
		var diff := now_unix - ts
		if diff >= 0 and diff < 60:
			return "Just now"
		if diff >= 60 and diff < 3600:
			return "%dm ago" % int(diff / 60)
		if diff >= 3600 and diff < 21600:
			return "%dh ago" % int(diff / 3600)

	var dt: Dictionary = Time.get_datetime_dict_from_datetime_string(date_iso, false) if not date_iso.is_empty() else {}
	if dt.has("year") and dt.has("month") and dt.has("day"):
		var day_diff := _days_between_dates(dt, now_local)
		var time_str := _format_12h(int(dt.get("hour", 0)), int(dt.get("minute", 0)))
		if day_diff == 0:
			return "Today, %s" % time_str
		if day_diff == 1:
			return "Yesterday, %s" % time_str
		var month_name: String = _MONTH_NAMES[clampi(int(dt.get("month", 1)), 1, 12)]
		var day_num := int(dt.get("day", 1))
		var year_num := int(dt.get("year", 0))
		if year_num == int(now_local.get("year", 0)):
			return "%s %d, %s" % [month_name, day_num, time_str]
		return "%s %d, %d" % [month_name, day_num, year_num]

	if ts > 0:
		var diff := now_unix - ts
		if diff >= 3600 and diff < 86400:
			return "%dh ago" % int(diff / 3600)
		if diff >= 86400:
			return "%dd ago" % int(diff / 86400)

	return date_iso.substr(0, 16) if date_iso.length() >= 16 else date_iso

static func _format_12h(hour: int, minute: int) -> String:
	var suffix := "AM" if hour < 12 else "PM"
	var h12 := hour % 12
	if h12 == 0:
		h12 = 12
	return "%d:%02d %s" % [h12, minute, suffix]

static func _days_between_dates(from_date: Dictionary, to_date: Dictionary) -> int:
	var from_midnight := int(Time.get_unix_time_from_datetime_dict({
		"year": int(from_date.get("year", 1970)),
		"month": int(from_date.get("month", 1)),
		"day": int(from_date.get("day", 1)),
		"hour": 0, "minute": 0, "second": 0,
	}))
	var to_midnight := int(Time.get_unix_time_from_datetime_dict({
		"year": int(to_date.get("year", 1970)),
		"month": int(to_date.get("month", 1)),
		"day": int(to_date.get("day", 1)),
		"hour": 0, "minute": 0, "second": 0,
	}))
	return int((to_midnight - from_midnight) / 86400)
