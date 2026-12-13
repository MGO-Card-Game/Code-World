class_name LobbyScreen
extends Control

## 营地开局菜单。联机和本机共享一块木牌，邀请码在原位展开。

signal create_requested(player_name: String, capacity: int)
signal join_requested(code: String, player_name: String)
signal local_requested
signal solo_debug_requested
signal mute_toggled(muted: bool, music_muted: bool)
signal capacity_changed(capacity: int)
signal player_name_saved(value: String)

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const Drawer = preload("res://scenes/lobby_drawer.tscn")
const DRAWER_WIDTH := 352.0
const DRAWER_HEIGHT := 356.0
const INVITE_HEIGHT := 66.0
const RIGHT_MARGIN := 4.0
const HIDE_DISTANCE := DRAWER_WIDTH + RIGHT_MARGIN + 12.0
const SLIDE_SPEED := 1800.0
const ROOM_CODE_LENGTH := 5

@onready var _drawer: Control = Drawer.instantiate()
@onready var _board: Panel = _drawer.get_node("Board")
@onready var player_name: LineEdit = _drawer.get_node("%PlayerName")
@onready var room_code_input: LineEdit = _drawer.get_node("%RoomCode")
@onready var create_button: Button = _drawer.get_node("%Create")
@onready var join_button: Button = _drawer.get_node("%Join")
@onready var local_button: Button = _drawer.get_node("%Local")
@onready var solo_debug_button: Button = _drawer.get_node("%Debug")
@onready var mute_button: Button = _drawer.get_node("%Mute")
@onready var music_button: Button = _drawer.get_node("%MusicMute")
@onready var collapse_button: Button = _drawer.get_node("%Handle")
@onready var edit_button: Button = _drawer.get_node("%Edit")
@onready var done_button: Button = _drawer.get_node("%Done")
@onready var invite_toggle: Button = _drawer.get_node("%InviteToggle")
@onready var _invite: Panel = _board.get_node("Invite")
@onready var _invite_form: Control = _drawer.get_node("%InviteForm")
@onready var _settings: Control = _board.get_node("Settings")
@onready var _profile: Control = _board.get_node("Profile")
@onready var _summary: Label = _drawer.get_node("%Summary")
@onready var _capacity_buttons: Array[Button] = [
	_drawer.get_node("%Seats2"), _drawer.get_node("%Seats3"), _drawer.get_node("%Seats4"),
]

var show_dev_tools := OS.is_debug_build() or OS.get_cmdline_user_args().has("--dev-tools"):
	set(value):
		show_dev_tools = value
		if is_instance_valid(solo_debug_button):
			solo_debug_button.visible = value

var _invalid_code_chars := RegEx.create_from_string("[^A-Za-z0-9]+")
var _selected_capacity := 4
var _name_before_edit := ""
var _capacity_before_edit := 4
var _die_face := 6
var _busy := false
var _request_button: Button
var _muted := false
var _music_muted := false
var _collapsed := false
var _slide_x := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_left_stage()
	add_child(_drawer)
	_build_footer()
	_style_drawer()
	create_button.pressed.connect(_request_online.bind(create_button))
	join_button.pressed.connect(_request_online.bind(join_button))
	solo_debug_button.pressed.connect(_request_online.bind(solo_debug_button))
	local_button.pressed.connect(_start_local)
	edit_button.pressed.connect(_set_editing.bind(true))
	done_button.pressed.connect(_set_editing.bind(false))
	player_name.text_submitted.connect(func(_value: String) -> void: _set_editing(false))
	invite_toggle.pressed.connect(func() -> void: _set_invite_open(not _invite_form.visible))
	room_code_input.text_changed.connect(_on_room_code_changed)
	room_code_input.text_submitted.connect(func(_value: String) -> void: _request_online(join_button))
	create_button.mouse_entered.connect(_cycle_die_icon)
	mute_button.pressed.connect(func() -> void: mute_toggled.emit(not _muted, _music_muted))
	music_button.pressed.connect(func() -> void: mute_toggled.emit(_muted, not _music_muted))
	collapse_button.pressed.connect(func() -> void: set_collapsed(not _collapsed))
	for i in _capacity_buttons.size():
		_capacity_buttons[i].pressed.connect(_select_capacity.bind(i + 2))
	resized.connect(_layout_drawer)
	solo_debug_button.visible = show_dev_tools
	_select_capacity(4)
	set_muted(_muted, _music_muted)
	set_busy(_busy)
	_layout_drawer()


func _style_drawer() -> void:
	_board.get_node("Profile/Portrait").texture = Sprites.traveler(Palette.SEAT_COLORS[0], 16)
	_board.get_node("Local/Slime").texture = Sprites.scaled("slime", 32)
	Palette.apply_text_shadow(_board.get_node("Header"), 2)
	Palette.apply_text_shadow(local_button.get_node("Title"), 1)
	create_button.icon = Sprites.scaled("d6", 24)
	invite_toggle.icon = Sprites.scaled("key", 24)
	_style_button(create_button, Color("a33f35"), Color("753831"), 16, Color("fff0d0"), 3)
	_style_button(invite_toggle, Color("332c3c"), Color("615362"), 16, Color("f1e5d7"))
	var invite_header := invite_toggle.get_theme_stylebox("normal") as StyleBoxFlat
	invite_header.draw_center = false
	invite_header.set_border_width_all(0)
	_shadow_caption(create_button, 2)
	_shadow_caption(invite_toggle, 1)
	_style_button(join_button, Color("d9aa63"), Color("906839"), 2, Color("30232a"))
	_style_button(local_button, Color("253b36"), Color("668574"), 2, Palette.TEXT)
	_style_button(edit_button, Color("463335"), Color("463335"), 2, Color("ecd09e"), 0)
	_style_button(done_button, Palette.WOOD, Palette.BORDER_WARM, 2, Palette.GOLD_BRIGHT)
	_style_handle()
	for button: Button in [mute_button, music_button]:
		_style_button(button, Color("36463d"), Color("665b50"), 4, Color("e6dcb8"))
		button.add_theme_stylebox_override("pressed", button.get_theme_stylebox("normal"))
	solo_debug_button.tooltip_text = "连接房间服，单窗口自动切换两个席位"
	Palette.style_ghost_button(solo_debug_button)
	for button in _capacity_buttons:
		Palette.style_tab_button(button, Palette.WOOD)
	var field := Palette.flat_box(Color("211d2b"), Color("816b51"), 2, 0)
	field.content_margin_left = 6
	field.content_margin_right = 6
	var focused := field.duplicate() as StyleBoxFlat
	focused.border_color = Color("bb915c")
	room_code_input.add_theme_stylebox_override("normal", field)
	room_code_input.add_theme_stylebox_override("read_only", field)
	room_code_input.add_theme_stylebox_override("focus", focused)
	room_code_input.add_theme_constant_override("minimum_character_width", 0)
	_style_invite_panel(false)


func _style_handle() -> void:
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


func _style_invite_panel(open: bool) -> void:
	var fill := Color("38303d") if open else Color("332c3c")
	var edge := Color("7d694e") if open else Color("615362")
	var box := Palette.flat_box(fill, edge, 2, 0)
	box.set_corner_radius_all(2)
	box.corner_detail = 1
	_invite.add_theme_stylebox_override("panel", box)


func _style_button(button: Button, fill: Color, edge: Color, left: int, ink: Color, border := 2) -> void:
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


func _shadow_caption(button: Button, pixels: int) -> void:
	var colors := {}
	for key in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color", &"font_disabled_color"]:
		colors[key] = button.get_theme_color(key)
	Palette.add_shadowed_caption(button, pixels, colors)
	button.get_node("Caption").horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _layout_drawer() -> void:
	var top := maxf(0.0, floorf((size.y - DRAWER_HEIGHT) * 0.5) - 5.0)
	_drawer.offset_top = top
	_drawer.offset_bottom = top + DRAWER_HEIGHT + (INVITE_HEIGHT if _invite_form.visible else 0.0)
	_apply_drawer_offsets()


func _apply_drawer_offsets() -> void:
	var snapped := floorf(_slide_x / Palette.UNIT) * Palette.UNIT
	_drawer.offset_left = -DRAWER_WIDTH - RIGHT_MARGIN + snapped
	_drawer.offset_right = -RIGHT_MARGIN + snapped


func _process(delta: float) -> void:
	var target := HIDE_DISTANCE if _collapsed else 0.0
	if _slide_x != target:
		_slide_x = move_toward(_slide_x, target, SLIDE_SPEED * delta)
		_apply_drawer_offsets()


func set_collapsed(value: bool, immediate := false) -> void:
	_collapsed = value
	_board.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if value else Control.FOCUS_BEHAVIOR_INHERITED
	_board.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if value else Control.MOUSE_BEHAVIOR_INHERITED
	if value and is_visible_in_tree():
		collapse_button.grab_focus()
	collapse_button.get_node("Arrow").visible = not value
	collapse_button.get_node("LeftIcon").visible = value
	collapse_button.position.x = -30.0 if value else -22.0
	collapse_button.tooltip_text = "展开开局菜单" if value else "收起开局菜单"
	collapse_button.accessibility_name = collapse_button.tooltip_text
	if immediate:
		_slide_x = HIDE_DISTANCE if value else 0.0
		_apply_drawer_offsets()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed("ui_cancel"):
		return
	if _collapsed:
		set_collapsed(false)
	elif _settings.visible:
		_cancel_editing()
	elif _invite_form.visible and not _busy:
		_set_invite_open(false)
	else:
		return
	get_viewport().set_input_as_handled()


func _set_editing(editing: bool) -> void:
	if _busy:
		return
	_profile.visible = not editing
	_settings.visible = editing
	if editing:
		_name_before_edit = player_name.text
		_capacity_before_edit = _selected_capacity
		player_name.grab_focus()
		player_name.select_all()
	else:
		player_name.text = player_name.text.strip_edges()
		_update_summary()
		player_name_saved.emit(player_name.text)
		edit_button.grab_focus()


func _cancel_editing() -> void:
	if _busy:
		return
	player_name.text = _name_before_edit
	_select_capacity(_capacity_before_edit)
	_settings.hide()
	_profile.show()
	edit_button.grab_focus()


func _set_invite_open(open: bool) -> void:
	if _busy:
		return
	_invite_form.visible = open
	_style_invite_panel(open)
	_invite.size.y = 50.0 + (INVITE_HEIGHT if open else 0.0)
	invite_toggle.get_node("Arrow").visible = not open
	invite_toggle.get_node("Up").visible = open
	invite_toggle.tooltip_text = "收起邀请码输入" if open else "展开邀请码输入"
	_layout_drawer()
	if open:
		room_code_input.grab_focus()
	else:
		invite_toggle.grab_focus()


func set_player_name(value: String) -> void:
	player_name.text = value
	_update_summary()


func _update_summary() -> void:
	var nickname := player_name.text.strip_edges()
	_summary.text = nickname if not nickname.is_empty() else "无名旅者"
	_summary.tooltip_text = _summary.text
	var name_width := _summary.get_theme_font("font").get_string_size(_summary.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, Palette.FONT_SIZE).x
	_summary.custom_minimum_size.x = minf(146, ceilf(name_width))
	_profile.get_node("Details/Capacity").text = "·  %d 人远征" % _selected_capacity


func selected_capacity() -> int:
	return _selected_capacity


func _select_capacity(count: int) -> void:
	_selected_capacity = clampi(count, 2, 4)
	for i in _capacity_buttons.size():
		_capacity_buttons[i].set_pressed_no_signal(i + 2 == _selected_capacity)
	_update_summary()
	capacity_changed.emit(_selected_capacity)


func set_busy(busy: bool) -> void:
	_busy = busy
	if not busy:
		_request_button = null
	for button: Button in [create_button, local_button, invite_toggle, edit_button, done_button, solo_debug_button]:
		button.disabled = busy
	for button in _capacity_buttons:
		button.disabled = busy
	room_code_input.editable = not busy
	player_name.editable = not busy
	_update_join_button()
	local_button.modulate = Palette.CARD_UNUSABLE_TINT if busy else Color.WHITE
	create_button.text = "连接中…" if _request_button == create_button else "创建远征队"
	join_button.text = "连接中…" if _request_button == join_button else "加入"
	solo_debug_button.text = "连接中…" if _request_button == solo_debug_button else "单人双席调试"


func _request_online(button: Button) -> void:
	if _busy or button.disabled:
		return
	if _settings.visible:
		_set_editing(false)
	_request_button = button
	if button == create_button:
		create_requested.emit(player_name.text, _selected_capacity)
	elif button == join_button:
		join_requested.emit(room_code_input.text, player_name.text)
	else:
		solo_debug_requested.emit()


func _start_local() -> void:
	if _settings.visible:
		_set_editing(false)
	local_requested.emit()


func set_muted(muted: bool, music_muted: bool) -> void:
	_muted = muted
	_music_muted = music_muted
	_set_audio_switch(mute_button, "音效", muted)
	_set_audio_switch(music_button, "音乐", music_muted)


func _set_audio_switch(button: Button, label: String, muted: bool) -> void:
	button.set_pressed_no_signal(not muted)
	button.text = "关" if muted else "开"
	button.alignment = HORIZONTAL_ALIGNMENT_RIGHT if muted else HORIZONTAL_ALIGNMENT_LEFT
	button.get_node("Thumb").position.x = 5 if muted else 22
	button.accessibility_name = label + "：" + button.text
	button.tooltip_text = button.accessibility_name


func _cycle_die_icon() -> void:
	if create_button.disabled:
		return
	_die_face = (_die_face % 6) + 1
	create_button.icon = Sprites.scaled("d%d" % _die_face, 24)


func _on_room_code_changed(value: String) -> void:
	# 先过滤再限长，粘贴时保留光标后的原文，分隔符不占邀请码位数。
	var caret := room_code_input.caret_column
	var suffix := _invalid_code_chars.sub(value.substr(caret), "", true).left(ROOM_CODE_LENGTH)
	var prefix := _invalid_code_chars.sub(value.left(caret), "", true).left(ROOM_CODE_LENGTH - suffix.length())
	var code := (prefix + suffix).to_upper()
	if value != code:
		# 直接设置 text 不会再次发出 text_changed。
		room_code_input.text = code
		room_code_input.caret_column = prefix.length()
	_update_join_button()


func _update_join_button() -> void:
	join_button.disabled = _busy or room_code_input.text.length() != ROOM_CODE_LENGTH


func _build_left_stage() -> void:
	var stage := VBoxContainer.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	stage.offset_left = 18.0
	stage.offset_top = 56.0
	stage.offset_right = 518.0
	stage.add_theme_constant_override("separation", 6)
	add_child(stage)

	# 英文小标与皇冠
	var eyebrow := HBoxContainer.new()
	eyebrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	eyebrow.add_theme_constant_override("separation", 8)
	stage.add_child(eyebrow)
	eyebrow.add_child(Sprites.icon(Sprites.scaled("crown", 24)))
	var kicker := Label.new()
	kicker.text = "DICEBOUND SUMMIT"
	kicker.theme_type_variation = &"KickerLabel"
	kicker.add_theme_font_size_override("font_size", Palette.FONT_SIZE)
	kicker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	eyebrow.add_child(kicker)
	var line := ColorRect.new()
	line.color = Palette.LOBBY_TITLE_LINE
	line.custom_minimum_size = Vector2(120, 2)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	eyebrow.add_child(line)

	# 48px 像素大标题
	var title := Label.new()
	title.text = "骰境登峰"
	title.theme_type_variation = &"BrandTitleLabel"
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_outline_color", Palette.INK)
	title.add_theme_constant_override("outline_size", 6)
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 4)
	stage.add_child(title)


func _build_footer() -> void:
	var footer := Label.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_right = -12.0
	footer.offset_top = -18.0
	footer.text = "F11 切换全屏"
	footer.theme_type_variation = &"SubtleLabel"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(footer)
