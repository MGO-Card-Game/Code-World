extends ColorRect

## 大厅、本机暂停菜单和联机菜单共用。只处理界面输入，不改变对局进度。
signal setting_changed(key: String, value: Variant)
signal defaults_requested
signal close_requested
signal preview_requested

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const CHANNELS := {"master": "总音量", "music": "音乐", "sfx": "音效"}
const SWITCHES := {"fullscreen": "全屏显示", "integer_scale": "整数倍缩放", "mute_unfocused": "窗口失焦时静音"}

var frame := PanelContainer.new()
var sliders: Dictionary[String, HSlider] = {}
var switches: Dictionary[String, Button] = {}
var defaults := Button.new()
var done := Button.new()
var _values: Dictionary[String, Label] = {}
var _preview_delay := Timer.new()


func _ready() -> void:
	color = Palette.OVERLAY_DIM
	texture_filter = TEXTURE_FILTER_NEAREST
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_ENABLED
	add_child(frame)
	frame.set_anchors_and_offsets_preset(PRESET_CENTER)
	frame.grow_horizontal = GROW_DIRECTION_BOTH
	frame.grow_vertical = GROW_DIRECTION_BOTH
	frame.custom_minimum_size.x = 448
	frame.add_theme_stylebox_override("panel", Palette.wood_panel(22))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	frame.add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	var title := _label("游戏设置", Palette.GOLD_BRIGHT)
	title.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	Palette.apply_text_shadow(title, 2)
	heading.add_child(title)
	heading.add_spacer(false)
	heading.add_child(_label("Esc  关闭", Palette.MUTED))
	_section(column, "声音")
	var grip := Palette.kit_texture(&"slider_grip")
	var bright := Palette.kit_texture(&"slider_grip_hi")
	for key: String in CHANNELS:
		_volume_row(column, key, grip, bright)
	_section(column, "窗口")
	for key: String in SWITCHES:
		_switch_row(column, key)
	var actions := HBoxContainer.new()
	column.add_child(actions)
	actions.custom_minimum_size.y = 48
	defaults.text = "恢复默认"
	Palette.style_wood_button(defaults, Palette.FONT_SIZE)
	done.text = "完成"
	Palette.style_primary_button(done, Palette.FONT_SIZE)
	for button: Button in [defaults, done]:
		button.custom_minimum_size = Vector2(124, 38)
		button.size_flags_vertical = SIZE_SHRINK_END
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		actions.add_child(button)
		if button == defaults:
			actions.add_spacer(false)
	defaults.pressed.connect(defaults_requested.emit)
	done.pressed.connect(close_requested.emit)
	_preview_delay.one_shot = true
	_preview_delay.wait_time = 0.13
	_preview_delay.timeout.connect(preview_requested.emit)
	add_child(_preview_delay)
	visibility_changed.connect(_preview_delay.stop)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# 在下层的大厅编辑、战报和翻页快捷键之前处理。
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_requested.emit()
	elif event is InputEventKey and event.keycode in [KEY_F3, KEY_PAGEUP, KEY_PAGEDOWN]:
		get_viewport().set_input_as_handled()


func sync(settings: Dictionary) -> void:
	for key: String in sliders:
		var amount: int = settings[key]
		if (key == "sfx" and settings.muted) or (key == "music" and settings.music_muted):
			amount = 0
		sliders[key].set_value_no_signal(amount)
		_values[key].text = "%d%%" % amount
		_values[key].add_theme_color_override("font_color", Palette.GOLD_BRIGHT if amount else Palette.MUTED)
	for key: String in switches:
		var active: bool = settings[key]
		var button := switches[key]
		button.set_pressed_no_signal(active)
		button.text = "开" if active else "关"
		button.icon = Palette.kit_texture(&"switch_on" if active else &"switch_off")
		button.accessibility_name = SWITCHES[key] + "，" + button.text


func _volume_row(column: VBoxContainer, key: String, grip: Texture2D, bright: Texture2D) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	var caption := _label(CHANNELS[key], Palette.TEXT)
	caption.custom_minimum_size.x = 58
	row.add_child(caption)
	var slider := HSlider.new()
	slider.accessibility_name = CHANNELS[key]
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.custom_minimum_size.y = 30
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var track := Palette.kit_box(&"slider_track", 6, 4, 6, 4, 0)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	var fill := Palette.kit_box(&"slider_fill", 4, 4, 4, 4, 0)
	fill.content_margin_top = 6
	fill.content_margin_bottom = 6
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	slider.add_theme_stylebox_override("focus", Palette.flat_box(Color.TRANSPARENT, Palette.GOLD_BRIGHT, 2, 0))
	slider.add_theme_icon_override("grabber", grip)
	slider.add_theme_icon_override("grabber_highlight", bright)
	slider.value_changed.connect(func(value: float) -> void:
		setting_changed.emit(key, int(value))
		if key == "sfx":
			_preview_delay.start())
	row.add_child(slider)
	sliders[key] = slider
	var value := _label("", Palette.GOLD_BRIGHT)
	value.custom_minimum_size.x = 40
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	_values[key] = value


func _switch_row(column: VBoxContainer, key: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	row.add_child(_label(SWITCHES[key], Palette.TEXT))
	if key == "fullscreen":
		row.add_child(_label("F11", Palette.MUTED))
	elif key == "integer_scale":
		row.add_child(_label("像素等宽，画面可能留边", Palette.MUTED))
	row.add_spacer(false)
	var button := Button.new()
	button.toggle_mode = true
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(64, 30)
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("h_separation", 6)
	Palette.style_wood_button(button, Palette.FONT_SIZE)
	button.add_theme_color_override("font_pressed_color", Palette.GOLD_BRIGHT)
	button.add_theme_color_override("font_hover_pressed_color", Palette.GOLD_BRIGHT)
	button.toggled.connect(func(active: bool) -> void: setting_changed.emit(key, active))
	row.add_child(button)
	switches[key] = button


func _section(column: VBoxContainer, text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	row.add_child(_label(text, Palette.GOLD))
	var rule := Palette.make_divider(true)
	rule.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(rule)


func _label(text: String, tint: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", tint)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label
