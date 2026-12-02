class_name LobbyScreen
extends Control

## 方案一「左景右板」开始界面：左侧展示暮色山峰标题舞台，右侧酒馆木牌承接建房、加房、本机与调试入口，
## 并支持整像素步进展开/收起以欣赏完整像素远山风景。

signal create_requested(player_name: String, capacity: int)
signal join_requested(code: String, player_name: String)
signal local_requested
signal solo_debug_requested
signal mute_toggled(muted: bool)
signal capacity_changed(capacity: int)

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")

const DRAWER_WIDTH := 364.0
const DRAWER_RIGHT_MARGIN := 12.0
const DRAWER_COLLAPSE_EXTRA := 16.0
const SLIDE_SPEED := 1800.0
const ROOM_CODE_LENGTH := 5

var player_name := LineEdit.new()
var room_code_input := LineEdit.new()
var create_button := Palette.CenteredIconButton.new()
var join_button := Palette.CenteredIconButton.new()
var local_button := Button.new()
var solo_debug_button := Button.new()
var mute_button := Button.new()
var collapse_button := Button.new()
var show_dev_tools := OS.is_debug_build() or OS.get_cmdline_user_args().has("--dev-tools"):
	set(value):
		show_dev_tools = value
		solo_debug_button.visible = value

var _drawer := Control.new()
var _board := PanelContainer.new()
var _tab_create := Palette.CenteredIconButton.new()
var _tab_join := Palette.CenteredIconButton.new()
var _panes := TabContainer.new()
var _create_pane := VBoxContainer.new()
var _join_pane := VBoxContainer.new()
var _capacity_buttons: Array[Button] = []
var _create_hint := Label.new()
var _local_content := HBoxContainer.new()
var _invalid_code_chars := RegEx.create_from_string("[^A-Za-z0-9]+")

var _selected_capacity := 4
var _die_face := 6
var _busy := false
var _request_button: Button
var _muted := false
var _collapsed := false
var _slide_x := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_left_stage()
	_build_right_drawer()
	_build_footer()
	_select_tab(true, false)
	_select_capacity(4)
	set_busy(_busy)
	_sync_mute_label()


func _process(delta: float) -> void:
	var target := DRAWER_WIDTH + DRAWER_RIGHT_MARGIN + DRAWER_COLLAPSE_EXTRA if _collapsed else 0.0
	if not is_equal_approx(_slide_x, target):
		_slide_x = move_toward(_slide_x, target, SLIDE_SPEED * delta)
		_apply_drawer_offsets()


func selected_capacity() -> int:
	return _selected_capacity


func set_player_name(value: String) -> void:
	player_name.text = value


func set_busy(busy: bool) -> void:
	_busy = busy
	if not busy:
		_request_button = null
	elif _request_button == null:
		_request_button = join_button if _tab_join.button_pressed else create_button
	create_button.disabled = busy
	_update_join_button()
	solo_debug_button.disabled = busy
	local_button.disabled = busy
	_local_content.modulate = Palette.CARD_UNUSABLE_TINT if busy else Color.WHITE
	create_button.text = "连接中…" if _request_button == create_button else "创建远征队"
	join_button.text = "连接中…" if _request_button == join_button else "加入远征"
	solo_debug_button.text = "连接中…" if _request_button == solo_debug_button else "单人双席调试"


func set_muted(value: bool) -> void:
	_muted = value
	_sync_mute_label()


func set_collapsed(value: bool, immediate := false) -> void:
	_collapsed = value
	_board.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if value else Control.FOCUS_BEHAVIOR_INHERITED
	_board.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if value else Control.MOUSE_BEHAVIOR_INHERITED
	if value and is_visible_in_tree():
		collapse_button.grab_focus()
	collapse_button.text = "◀" if _collapsed else "▶"
	collapse_button.tooltip_text = "展开远征板" if _collapsed else "收起远征板"
	if immediate:
		_slide_x = DRAWER_WIDTH + DRAWER_RIGHT_MARGIN + DRAWER_COLLAPSE_EXTRA if _collapsed else 0.0
		_apply_drawer_offsets()


func _input(event: InputEvent) -> void:
	if _collapsed and is_visible_in_tree() and event is InputEventKey and event.is_action_pressed("ui_cancel"):
		set_collapsed(false)
		get_viewport().set_input_as_handled()


func _apply_drawer_offsets() -> void:
	var snapped := floorf(_slide_x / float(Palette.UNIT)) * float(Palette.UNIT)
	_drawer.offset_left = -DRAWER_WIDTH - DRAWER_RIGHT_MARGIN + snapped
	_drawer.offset_right = -DRAWER_RIGHT_MARGIN + snapped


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


func _build_right_drawer() -> void:
	_drawer.anchor_left = 1.0
	_drawer.anchor_right = 1.0
	_drawer.anchor_top = 0.0
	_drawer.anchor_bottom = 1.0
	_drawer.offset_top = 12.0
	_drawer.offset_bottom = -28.0
	_drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_drawer)
	_apply_drawer_offsets()

	# 外沿展开/收起折耳把手
	collapse_button.text = "▶"
	collapse_button.tooltip_text = "收起远征板"
	collapse_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	collapse_button.anchor_left = 0.0
	collapse_button.anchor_right = 0.0
	collapse_button.anchor_top = 0.5
	collapse_button.anchor_bottom = 0.5
	collapse_button.offset_left = -24.0
	collapse_button.offset_right = 2.0
	collapse_button.offset_top = -28.0
	collapse_button.offset_bottom = 28.0
	collapse_button.add_theme_stylebox_override("normal", Palette.pixel_box(Palette.WOOD, Palette.BORDER_WARM, 2, Palette.WOOD_DARK))
	collapse_button.add_theme_stylebox_override("hover", Palette.pixel_box(Palette.BUTTON_HOVER_BG, Palette.GOLD, 2, Palette.WOOD_DARK))
	collapse_button.add_theme_stylebox_override("pressed", Palette.pixel_box(Palette.WOOD_DARK, Palette.GOLD_BRIGHT, 2))
	collapse_button.add_theme_color_override("font_color", Palette.GOLD)
	collapse_button.add_theme_color_override("font_hover_color", Palette.GOLD_BRIGHT)
	collapse_button.pressed.connect(func() -> void: set_collapsed(not _collapsed))
	_drawer.add_child(collapse_button)

	# 右侧酒馆木框主面板
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.WOOD, Palette.BORDER_WARM, 12, Palette.WOOD_DARK))
	_drawer.add_child(_board)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 0)
	_board.add_child(content)
	content.add_spacer(false)

	var cards := VBoxContainer.new()
	cards.add_theme_constant_override("separation", 12)
	content.add_child(cards)
	cards.add_child(_build_nameplate())
	cards.add_child(_build_online_card())
	cards.add_child(_build_local_card())
	content.add_spacer(false)

	var toolbar := VBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 10)
	content.add_child(toolbar)
	var sep := ColorRect.new()
	sep.color = Palette.WOOD_DARK
	sep.custom_minimum_size = Vector2(0, 2)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toolbar.add_child(sep)

	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 6)
	toolbar.add_child(tools)

	solo_debug_button.visible = show_dev_tools
	solo_debug_button.icon = Sprites.scaled("scroll", 12)
	solo_debug_button.custom_minimum_size = Vector2(0, 26)
	solo_debug_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	solo_debug_button.tooltip_text = "连接房间服，单窗口自动切换两席调试完整 25 阶段"
	Palette.style_ghost_button(solo_debug_button)
	solo_debug_button.pressed.connect(_request_online.bind(solo_debug_button))
	tools.add_child(solo_debug_button)

	var tool_spacer := Control.new()
	tool_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tool_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tools.add_child(tool_spacer)

	mute_button.custom_minimum_size = Vector2(72, 26)
	mute_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Palette.style_ghost_button(mute_button)
	mute_button.pressed.connect(_on_mute_pressed)
	tools.add_child(mute_button)


func _build_nameplate() -> PanelContainer:
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.PARCHMENT, Palette.PARCHMENT_LINE, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	plate.add_child(row)

	var avatar_box := PanelContainer.new()
	avatar_box.custom_minimum_size = Vector2(40, 40)
	avatar_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avatar_box.add_theme_stylebox_override("panel", Palette.flat_box(Palette.SEAT_PORTRAIT_BG[0], Palette.SEAT_COLORS[0], Palette.UNIT, 2))
	avatar_box.add_child(Sprites.icon(Sprites.traveler(Palette.SEAT_COLORS[0], 32)))
	row.add_child(avatar_box)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	row.add_child(col)

	var caption := Label.new()
	caption.text = "旅者名号（跨局保存）"
	caption.add_theme_color_override("font_color", Palette.PARCHMENT_TEXT)
	caption.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	col.add_child(caption)

	player_name.custom_minimum_size = Vector2(0, 28)
	player_name.placeholder_text = "输入旅者名称"
	player_name.max_length = 16
	player_name.text_submitted.connect(_on_name_submitted)
	col.add_child(player_name)
	return plate


func _build_online_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.PANEL, Palette.BORDER, 10))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	# 分页切换：创建远征队 / 输入码加入
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	box.add_child(tabs)

	_tab_create.text = "建队"
	_tab_create.icon = Sprites.scaled("crown", 12)
	_tab_create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_create.custom_minimum_size = Vector2(0, 28)
	_tab_create.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Palette.style_tab_button(_tab_create, Palette.WOOD)
	_tab_create.pressed.connect(func() -> void: _select_tab(true))
	tabs.add_child(_tab_create)

	_tab_join.text = "入队"
	_tab_join.icon = Sprites.scaled("key", 12)
	_tab_join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_join.custom_minimum_size = Vector2(0, 28)
	_tab_join.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Palette.style_tab_button(_tab_join, Palette.WOOD)
	_tab_join.pressed.connect(func() -> void: _select_tab(false))
	tabs.add_child(_tab_join)

	# 两页共用较高一页的最小尺寸，切换时下方的本机卡保持原位。
	_panes.tabs_visible = false
	_panes.use_hidden_tabs_for_min_size = true
	_panes.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	box.add_child(_panes)

	_create_pane.add_theme_constant_override("separation", 9)
	_panes.add_child(_create_pane)

	var cap_row := HBoxContainer.new()
	cap_row.add_theme_constant_override("separation", 6)
	_create_pane.add_child(cap_row)
	var cap_label := Label.new()
	cap_label.text = "远征人数"
	cap_label.theme_type_variation = &"SubtleLabel"
	cap_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cap_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap_row.add_child(cap_label)

	_capacity_buttons.clear()
	for count: int in [2, 3, 4]:
		var btn := Button.new()
		btn.text = "%d 人" % count
		btn.custom_minimum_size = Vector2(56, 28)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		Palette.style_tab_button(btn, Palette.PANEL_RAISED)
		btn.pressed.connect(_select_capacity.bind(count))
		cap_row.add_child(btn)
		_capacity_buttons.append(btn)

	_create_hint.theme_type_variation = &"HintLabel"
	_create_pane.add_child(_create_hint)

	create_button.icon = Sprites.scaled("d6", 24)
	create_button.custom_minimum_size = Vector2(0, 44)
	create_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Palette.style_primary_button(create_button, Palette.FONT_SIZE_TITLE)
	create_button.mouse_entered.connect(_cycle_die_icon)
	create_button.pressed.connect(_request_online.bind(create_button))
	_create_pane.add_child(create_button)

	# 加入页签内容
	_join_pane.add_theme_constant_override("separation", 9)
	_panes.add_child(_join_pane)

	var code_head := HBoxContainer.new()
	_join_pane.add_child(code_head)
	var code_label := Label.new()
	code_label.text = "5 位邀请房间码"
	code_label.theme_type_variation = &"SubtleLabel"
	code_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_head.add_child(code_label)
	var case_hint := Label.new()
	case_hint.text = "不区分大小写"
	case_hint.theme_type_variation = &"HintLabel"
	code_head.add_child(case_hint)

	room_code_input.custom_minimum_size = Vector2(0, 36)
	room_code_input.placeholder_text = "例如 K7M4Q"
	room_code_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_code_input.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	room_code_input.keep_editing_on_text_submit = true
	room_code_input.text_changed.connect(_on_room_code_changed)
	room_code_input.text_submitted.connect(func(_text: String) -> void: _request_online(join_button))
	_join_pane.add_child(room_code_input)

	join_button.icon = Sprites.scaled("gate", 24)
	join_button.custom_minimum_size = Vector2(0, 44)
	join_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Palette.style_primary_button(join_button, Palette.FONT_SIZE_TITLE)
	join_button.pressed.connect(_request_online.bind(join_button))
	_join_pane.add_child(join_button)

	return card


func _build_local_card() -> Button:
	local_button.custom_minimum_size = Vector2(0, 60)
	local_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	local_button.add_theme_stylebox_override("normal", Palette.pixel_box(Palette.PANEL, Palette.BORDER, 8, Palette.INK))
	local_button.add_theme_stylebox_override("hover", Palette.pixel_box(Palette.PANEL_RAISED, Palette.GOLD, 8, Palette.INK))
	local_button.add_theme_stylebox_override("pressed", Palette.pixel_box(Palette.WOOD, Palette.GOLD_BRIGHT, 8))
	local_button.add_theme_stylebox_override("disabled", Palette.pixel_box(Palette.BUTTON_DISABLED_BG, Palette.BUTTON_DISABLED_BORDER, 8))
	local_button.pressed.connect(local_requested.emit)

	_local_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_local_content.offset_left = 10.0
	_local_content.offset_right = -10.0
	_local_content.offset_top = 8.0
	_local_content.offset_bottom = -10.0
	_local_content.add_theme_constant_override("separation", 10)
	_local_content.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	local_button.add_child(_local_content)

	var icon_box := PanelContainer.new()
	icon_box.custom_minimum_size = Vector2(40, 40)
	icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_box.add_theme_stylebox_override("panel", Palette.flat_box(Palette.LOBBY_LOCAL_BADGE_BG, Palette.INK, Palette.UNIT, 2))
	icon_box.add_child(Sprites.icon(Sprites.scaled("slime", 32)))
	_local_content.add_child(icon_box)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	text_col.add_theme_constant_override("separation", 2)
	_local_content.add_child(text_col)

	var title := Label.new()
	title.text = "本机双席 · 史莱姆首战"
	title.theme_type_variation = &"HeadingLabel"
	text_col.add_child(title)

	var desc := Label.new()
	desc.text = "同屏双人 · 无需联网"
	desc.theme_type_variation = &"SubtleLabel"
	text_col.add_child(desc)

	var go := Label.new()
	go.text = "进入 ▶"
	go.theme_type_variation = &"HighlightLabel"
	go.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_local_content.add_child(go)

	return local_button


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


func _select_tab(create_mode: bool, focus_input := true) -> void:
	_tab_create.set_pressed_no_signal(create_mode)
	_tab_join.set_pressed_no_signal(not create_mode)
	_panes.current_tab = 0 if create_mode else 1
	if focus_input:
		var field := player_name if create_mode else room_code_input
		field.grab_focus()


func _select_capacity(count: int) -> void:
	_selected_capacity = clampi(count, 2, 4)
	for index in _capacity_buttons.size():
		_capacity_buttons[index].set_pressed_no_signal(index + 2 == _selected_capacity)
	var party_size := "满 2 人" if _selected_capacity == 2 else "2–%d 人" % _selected_capacity
	_create_hint.text = "创建后生成 5 位邀请码，%s即可开局。" % party_size
	capacity_changed.emit(_selected_capacity)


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


func _on_name_submitted(_text: String) -> void:
	if _busy:
		return
	if _tab_create.button_pressed:
		_request_online(create_button)
	elif join_button.disabled:
		room_code_input.grab_focus()
	else:
		_request_online(join_button)


func _request_online(button: Button) -> void:
	if button.disabled:
		return
	_request_button = button
	if button == create_button:
		create_requested.emit(player_name.text, _selected_capacity)
	elif button == join_button:
		join_requested.emit(room_code_input.text, player_name.text)
	else:
		solo_debug_requested.emit()


func _on_mute_pressed() -> void:
	_muted = not _muted
	_sync_mute_label()
	mute_toggled.emit(_muted)


func _sync_mute_label() -> void:
	mute_button.text = "音效：关" if _muted else "音效：开"
