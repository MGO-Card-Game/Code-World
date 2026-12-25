extends RefCounted

## 只负责开局木牌的外观，打开、折叠、输入和派发仍由 LobbyScreen 管理。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const INVITE_FILL := Color("332c3c")
const INVITE_EDGE := Color("615362")


static func entrances(create_button: Button, invite_toggle: Button, join_button: Button, local_button: Button) -> void:
	_style_button(create_button, Color("a33f35"), Color("753831"), 16, Color("fff0d0"), 3)
	_style_button(invite_toggle, INVITE_FILL, INVITE_EDGE, 16, Color("f1e5d7"))
	var invite_header := invite_toggle.get_theme_stylebox("normal") as StyleBoxFlat
	invite_header.draw_center = false
	invite_header.set_border_width_all(0)
	_shadow_caption(create_button, 2)
	_shadow_caption(invite_toggle, 1)
	_style_button(join_button, Color("d9aa63"), Color("906839"), 2, Color("30232a"))
	_style_button(local_button, Color("253b36"), Color("668574"), 2, Palette.TEXT)


static func profile(edit_button: Button, done_button: Button) -> void:
	_style_button(edit_button, Color("463335"), Color("463335"), 2, Color("ecd09e"), 0)
	_style_button(done_button, Palette.WOOD, Palette.BORDER_WARM, 2, Palette.GOLD_BRIGHT)


static func audio_buttons(mute_button: Button, music_button: Button) -> void:
	for button: Button in [mute_button, music_button]:
		button.add_theme_constant_override("h_separation", 4)
		var normal := Palette.flat_box(Color("241b1c"), Color("5a4435"), 1, 2)
		var hover := Palette.flat_box(Color("342520"), Palette.GOLD, 1, 2)
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", normal)
		button.add_theme_stylebox_override("hover_pressed", hover)
		button.add_theme_color_override("font_color", Color("c9bba8"))
		button.add_theme_color_override("font_pressed_color", Palette.GOLD_BRIGHT)
		button.add_theme_color_override("font_hover_color", Palette.GOLD_BRIGHT)
		button.add_theme_color_override("font_hover_pressed_color", Palette.GOLD_BRIGHT)


static func code_field(input: LineEdit) -> void:
	var field := Palette.flat_box(Color("211d2b"), Color("816b51"), 2, 0)
	field.content_margin_left = 6
	field.content_margin_right = 6
	var focused := field.duplicate() as StyleBoxFlat
	focused.border_color = Color("bb915c")
	input.add_theme_stylebox_override("normal", field)
	input.add_theme_stylebox_override("read_only", field)
	input.add_theme_stylebox_override("focus", focused)
	input.add_theme_constant_override("minimum_character_width", 0)


static func handle(collapse_button: Button) -> void:
	var wood_edge := Color("ab7950")
	_style_button(collapse_button, Color("5e3d31"), wood_edge, 2, Palette.GOLD)
	for state in [&"hover", &"pressed", &"hover_pressed"]:
		var surface := collapse_button.get_theme_stylebox(state) as StyleBoxFlat
		surface.border_color = wood_edge
	# 键盘焦点用木面提亮表示，保持把手本身的轮廓。
	var focus := Palette.flat_box(Color("ffe1bd24"), Color.TRANSPARENT, 0, 0)
	focus.set_corner_radius_all(3)
	focus.corner_detail = 1
	collapse_button.add_theme_stylebox_override("focus", focus)


static func invite_panel(panel: Panel, open: bool) -> void:
	var fill := Color("38303d") if open else INVITE_FILL
	var edge := Color("7d694e") if open else INVITE_EDGE
	var box := Palette.flat_box(fill, edge, 2, 0)
	box.set_corner_radius_all(2)
	box.corner_detail = 1
	panel.add_theme_stylebox_override("panel", box)


static func _style_button(button: Button, fill: Color, edge: Color, left: int, ink: Color, border := 2) -> void:
	var normal := Palette.flat_box(fill, edge, border, 0)
	normal.set_corner_radius_all(3)
	normal.corner_detail = 1
	normal.content_margin_left = left
	normal.content_margin_right = left
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = fill.lightened(0.12)
	hover.border_color = Palette.GOLD
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = fill.darkened(0.15)
	pressed.border_color = Palette.GOLD_BRIGHT
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Palette.BUTTON_DISABLED_BG
	disabled.border_color = Palette.BUTTON_DISABLED_BORDER
	if not button.has_theme_stylebox_override("normal"):
		button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", hover)
	button.add_theme_stylebox_override("disabled", disabled)
	for key in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color"]:
		button.add_theme_color_override(key, ink)


static func _shadow_caption(button: Button, pixels: int) -> void:
	var colors := {}
	for key in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color", &"font_disabled_color"]:
		colors[key] = button.get_theme_color(key)
	Palette.add_shadowed_caption(button, pixels, colors)
	button.get_node("Caption").horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
