class_name WaitingRoomPanel
extends PanelContainer

## 远征队集结等待室：木框面板 + 羊皮纸邀请码（支持一键复制）+ 2–4 人像素旅者席位槽。

signal start_requested
signal leave_requested
signal copy_code_requested(code: String)

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")

var code_label := Label.new()
var members_row := HBoxContainer.new()
var start_button := Palette.CenteredIconButton.new()
var leave_button := Button.new()

var _subtitle := Label.new()
var _readiness := Label.new()
var _copy_button := Button.new()


class SeatSlot extends PanelContainer:
	var seat_label := Label.new()
	var badge_label := Label.new()
	var badge_panel := PanelContainer.new()
	var portrait_frame := PanelContainer.new()
	var portrait := Sprites.icon()
	var name_label := Label.new()

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(0, 146)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		add_child(col)

		var top := HBoxContainer.new()
		col.add_child(top)
		seat_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(seat_label)
		badge_panel.add_child(badge_label)
		top.add_child(badge_panel)

		var center := CenterContainer.new()
		center.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(center)
		portrait_frame.custom_minimum_size = Vector2(56, 56)
		portrait_frame.add_child(portrait)
		center.add_child(portrait_frame)

		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.clip_text = true
		name_label.mouse_filter = MOUSE_FILTER_PASS
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(name_label)

	func bind_member(index: int, member: Dictionary, is_host: bool) -> void:
		var color := Palette.SEAT_COLORS[index % Palette.SEAT_COLORS.size()]
		var bg := Palette.SEAT_PORTRAIT_BG[index % Palette.SEAT_PORTRAIT_BG.size()]
		var online := bool(member.get("connected", false))
		add_theme_stylebox_override("panel", Palette.pixel_box(Palette.WOOD_GROUND, Palette.GOLD if is_host else color, 10))
		seat_label.text = "%d 席" % (index + 1)
		seat_label.add_theme_color_override("font_color", color)
		if is_host:
			var host_box := Palette.flat_box(Palette.GOLD if online else Palette.BOSS_CRIMSON, Palette.GOLD_BRIGHT if online else Palette.BOSS_CRIMSON_RIM, 1, 2)
			host_box.content_margin_left = 5
			host_box.content_margin_right = 5
			badge_panel.add_theme_stylebox_override("panel", host_box)
			badge_label.text = "房主" if online else "房主掉线"
			badge_label.add_theme_color_override("font_color", Palette.INK if online else Palette.DANGER)
			badge_label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		else:
			var state_box := Palette.flat_box(Color("1c3324") if online else Palette.BOSS_CRIMSON, Palette.HEALING if online else Palette.BOSS_CRIMSON_RIM, 1, 2)
			state_box.content_margin_left = 5
			state_box.content_margin_right = 5
			badge_panel.add_theme_stylebox_override("panel", state_box)
			badge_label.text = "在线" if online else "掉线"
			badge_label.add_theme_color_override("font_color", Palette.HEALING if online else Palette.DANGER)
			badge_label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		portrait_frame.add_theme_stylebox_override("panel", Palette.flat_box(bg, color, Palette.UNIT, 2))
		portrait.texture = Sprites.traveler(color, 48)
		portrait.modulate = Color.WHITE if online else Color(0.65, 0.65, 0.72, 0.85)
		name_label.text = str(member.get("name", "旅者"))
		name_label.accessibility_name = name_label.text
		name_label.tooltip_text = name_label.text
		name_label.add_theme_color_override("font_color", Palette.TEXT)

	func bind_empty(index: int) -> void:
		var color := Palette.SEAT_COLORS[index % Palette.SEAT_COLORS.size()]
		add_theme_stylebox_override("panel", Palette.inset_panel(10))
		seat_label.text = "%d 席" % (index + 1)
		seat_label.add_theme_color_override("font_color", Palette.MUTED)
		badge_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		badge_label.text = "空席"
		badge_label.add_theme_color_override("font_color", Palette.MUTED)
		badge_label.add_theme_color_override("font_shadow_color", Palette.TEXT_SHADOW)
		portrait_frame.add_theme_stylebox_override("panel", Palette.socket_box(2))
		portrait.texture = Sprites.traveler(color, 32)
		portrait.modulate = Palette.LOBBY_SILHOUETTE
		name_label.text = "等待旅者入席…"
		name_label.accessibility_name = name_label.text
		name_label.tooltip_text = ""
		name_label.add_theme_color_override("font_color", Palette.MUTED)


func _ready() -> void:
	add_theme_stylebox_override("panel", Palette.wood_panel(18))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	add_child(root)

	# 顶行：标题 + 羊皮纸房间码
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root.add_child(header)

	var left_head := HBoxContainer.new()
	left_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_head.add_theme_constant_override("separation", 10)
	header.add_child(left_head)
	left_head.add_child(Sprites.icon(Sprites.scaled("tent", 36)))

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.alignment = BoxContainer.ALIGNMENT_CENTER
	title_col.add_theme_constant_override("separation", 2)
	left_head.add_child(title_col)

	var heading := Label.new()
	heading.text = "远征队集结中"
	heading.theme_type_variation = &"HeadingLabel"
	heading.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	title_col.add_child(heading)

	_subtitle.theme_type_variation = &"SubtleLabel"
	_subtitle.text = "把 5 位房间码分享给好友，2–4 人可随时出发。"
	title_col.add_child(_subtitle)

	var code_plate := PanelContainer.new()
	code_plate.add_theme_stylebox_override("panel", Palette.parchment_panel(8))
	header.add_child(code_plate)
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 10)
	code_plate.add_child(code_row)

	var code_col := VBoxContainer.new()
	code_col.add_theme_constant_override("separation", 0)
	code_row.add_child(code_col)
	var code_caption := Label.new()
	code_caption.text = "邀请房间码"
	code_caption.add_theme_color_override("font_color", Palette.PARCHMENT_MUTED)
	code_caption.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	code_col.add_child(code_caption)

	code_label.text = "-----"
	code_label.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	code_label.add_theme_color_override("font_color", Palette.PARCHMENT_CRIMSON)
	code_label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	code_col.add_child(code_label)

	_copy_button.text = "复制"
	_copy_button.custom_minimum_size = Vector2(54, 30)
	_copy_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_copy_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Palette.style_wood_button(_copy_button, Palette.FONT_SIZE)
	_copy_button.pressed.connect(func() -> void: copy_code_requested.emit(code_label.text))
	code_row.add_child(_copy_button)

	# 中部：旅者席位槽
	members_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	members_row.add_theme_constant_override("separation", 10)
	root.add_child(members_row)

	# 底部：离开 + 就绪状态 + 开始登山
	root.add_child(Palette.make_divider(true))

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	root.add_child(footer)

	leave_button.custom_minimum_size = Vector2(104, 38)
	leave_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	leave_button.pressed.connect(leave_requested.emit)
	footer.add_child(leave_button)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(spacer)

	_readiness.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_readiness)

	start_button.text = "开始登山"
	start_button.icon = Sprites.scaled("sword", 24)
	start_button.custom_minimum_size = Vector2(160, 42)
	start_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Palette.style_primary_button(start_button, Palette.FONT_SIZE_TITLE)
	start_button.pressed.connect(start_requested.emit)
	footer.add_child(start_button)


func sync_room(room: Dictionary) -> void:
	code_label.text = str(room.get("code", "-----"))
	var members: Array = room.get("members", [])
	var by_seat := {}
	for member in members:
		if member is Dictionary:
			by_seat[member.get("seat", "")] = member
	var cap := maxi(int(room.get("capacity", members.size())), members.size())
	cap = clampi(cap, members.size(), 4)
	_subtitle.text = "把 5 位房间码分享给好友 · 2–%d 人可随时出发" % maxi(cap, 2)

	while members_row.get_child_count() > cap:
		var last := members_row.get_child(-1)
		members_row.remove_child(last)
		last.queue_free()
	for index in cap:
		var slot: SeatSlot
		if index == members_row.get_child_count():
			slot = SeatSlot.new()
			members_row.add_child(slot)
		else:
			slot = members_row.get_child(index)
		var seat := "player%d" % (index + 1)
		if by_seat.has(seat):
			var member: Dictionary = by_seat[seat]
			var is_host := str(member.get("seat", "")) == str(room.get("hostSeat", ""))
			slot.bind_member(index, member, is_host)
		else:
			slot.bind_empty(index)

	var viewer_is_host := str(room.get("seat", "")) == str(room.get("hostSeat", ""))
	# 开局前房主离开会解散整队，来客离开只腾出自己的席位。
	var exit_label := "解散远征队" if viewer_is_host else "离开远征队"
	if leave_button.text != exit_label:
		leave_button.text = exit_label
		leave_button.tooltip_text = "房间将关闭，所有人返回大厅" if viewer_is_host else "退出队伍并腾出自己的席位"
		leave_button.accessibility_description = leave_button.tooltip_text
		Palette.style_ghost_button(leave_button, viewer_is_host)
	var everyone_online := true
	for member in members:
		if member is Dictionary and not bool(member.get("connected", false)):
			everyone_online = false
	var can_start := members.size() >= 2 and everyone_online
	start_button.visible = viewer_is_host
	start_button.disabled = not viewer_is_host or not can_start
	if not everyone_online:
		_readiness.text = "有旅者暂时掉线，等待重连…"
		_readiness.add_theme_color_override("font_color", Palette.DANGER)
	elif members.size() < 2:
		_readiness.text = "至少需要 2 名在线旅者"
		_readiness.add_theme_color_override("font_color", Palette.MUTED)
	elif not viewer_is_host:
		_readiness.text = "等待房主开始登山…"
		_readiness.add_theme_color_override("font_color", Palette.MUTED)
	else:
		_readiness.text = "已集结 %d / %d 人 · 随时出发" % [members.size(), cap]
		_readiness.add_theme_color_override("font_color", Palette.HEALING)
	start_button.accessibility_description = _readiness.text if viewer_is_host else ""
