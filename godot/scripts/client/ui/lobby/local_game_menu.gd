extends ColorRect

## 独立于阶段弹层，打开时保留正在选择的卷轴、交易报价和领奖进度。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")

signal debug_requested
signal debug_closed

var resume := Button.new()
var settings := Palette.CenteredIconButton.new()
var restart := Button.new()
var leave := Button.new()
var debug_button: Button
var debug_panel: Variant
var _frame := PanelContainer.new()
var _column := VBoxContainer.new()


func _ready() -> void:
	color = Palette.OVERLAY_DIM
	add_child(_frame)
	_frame.set_anchors_and_offsets_preset(PRESET_CENTER)
	_frame.grow_horizontal = GROW_DIRECTION_BOTH
	_frame.grow_vertical = GROW_DIRECTION_BOTH
	_frame.add_theme_stylebox_override("panel", Palette.wood_panel(20))
	_frame.add_child(_column)
	_column.add_theme_constant_override("separation", 10)
	var heading := HBoxContainer.new()
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	heading.add_theme_constant_override("separation", 8)
	_column.add_child(heading)
	heading.add_child(Sprites.icon(Sprites.scaled("tent", 24)))
	var title := Label.new()
	title.text = "本机双人"
	title.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	title.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	heading.add_child(title)
	_column.add_child(Palette.make_divider(true))
	resume.text = "继续游戏"
	resume.custom_minimum_size = Vector2(228, 40)
	resume.size_flags_horizontal = SIZE_SHRINK_CENTER
	resume.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	Palette.style_primary_button(resume, Palette.FONT_SIZE)
	_column.add_child(resume)
	settings.text = "游戏设置"
	settings.custom_minimum_size = Vector2(228, 34)
	settings.size_flags_horizontal = SIZE_SHRINK_CENTER
	Palette.style_wood_button(settings, Palette.FONT_SIZE)
	_column.add_child(settings)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.add_child(actions)
	actions.add_theme_constant_override("separation", 8)
	restart.text = "重新开局"
	leave.text = "返回大厅"
	for button: Button in [restart, leave]:
		button.custom_minimum_size = Vector2(110, 32)
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		Palette.style_ghost_button(button, true)
		button.accessibility_description = "将丢失本局进度"
		actions.add_child(button)
	var hint := Label.new()
	hint.text = "重新开局或返回大厅将丢失本局进度"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", Palette.DANGER)
	_column.add_child(hint)


func enable_debug() -> void:
	if not OS.is_debug_build() or debug_button != null:
		return
	debug_button = Button.new()
	debug_button.text = "本机调试    F3"
	debug_button.custom_minimum_size = Vector2(228, 32)
	debug_button.size_flags_horizontal = SIZE_SHRINK_CENTER
	Palette.style_wood_button(debug_button, Palette.FONT_SIZE)
	debug_button.pressed.connect(debug_requested.emit)
	_column.add_child(debug_button)
	_column.move_child(debug_button, 3)


func show_debug(guard: Callable) -> void:
	if debug_button == null:
		return
	if debug_panel == null:
		debug_panel = load("res://scripts/debug/local_debug_panel.gd").new()
		add_child(debug_panel)
		debug_panel.closed.connect(debug_closed.emit)
	_frame.hide()
	debug_panel.open(guard)


func hide_debug() -> void:
	if debug_panel != null:
		debug_panel.hide()
	_frame.show()


func reset_debug() -> void:
	hide_debug()
	if debug_panel != null:
		debug_panel.queue_free()
		debug_panel = null
	if debug_button != null:
		debug_button.hide()
		debug_button.queue_free()
		debug_button = null
