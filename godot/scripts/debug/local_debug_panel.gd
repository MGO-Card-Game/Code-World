extends PanelContainer

signal closed

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Client = preload("res://scripts/client/net/game_client.gd")
const Picker = preload("res://scripts/debug/debug_picker.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const CATEGORIES := {"weapon":"武器", "armor":"防具", "shoes":"鞋履", "accessory":"饰品"}
const SHORTCUTS := {"might":"力量", "guard":"护盾", "fate":"D20", "dragonStrike":"巨龙"}

@onready var _client: Client = get_node("/root/GameClient")

var target := ""
var scroll_kind := "might"
var tile_id := 0
var seats: Dictionary[String, Button] = {}
var commands: Dictionary[String, Button] = {}
var stats: Dictionary[String, Label] = {}
var picker := Picker.new()
var close_button := Button.new()
var scroll_select := Button.new()
var tile_select := Button.new()
var feedback := Label.new()
var warning := Label.new()
var _column := VBoxContainer.new()
var _form := VBoxContainer.new()
var _derived := Label.new()
var _guard: Callable
var _picking_tile := false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_CENTER)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(568, 442)
	add_theme_stylebox_override("panel", Palette.pixel_box(Palette.PANEL, Palette.BORDER_WARM, 16))
	_column.add_theme_constant_override("separation", 9)
	add_child(_column)
	var heading := _row(_column)
	heading.add_child(Sprites.icon(Sprites.scaled("d6", 24)))
	var title := _label(heading, "本机调试", Palette.GOLD_BRIGHT)
	title.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	_label(heading, "开发版  ·  离线双人", Palette.MUTED).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(heading, close_button, "收起    F3", 86)
	close_button.pressed.connect(closed.emit)

	var targets := _row(_column)
	for id: String in ["player1", "player2"]:
		var button := Palette.CenteredIconButton.new()
		seats[id] = button
		_button(targets, button, "", 0)
		Palette.style_tab_button(button)
		button.custom_minimum_size.y = 40
		button.pressed.connect(_set_target.bind(id))
	var background := PanelContainer.new()
	background.add_theme_stylebox_override("panel", Palette.flat_box(Palette.FIELD_BG, Palette.PANEL_RAISED, 1, 8))
	_column.add_child(background)
	var strip := _row(background)
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation", 14)
	for key: String in ["heart", "gate", "scroll", "bag"]:
		var cell := _row(strip)
		cell.add_child(Sprites.icon(Sprites.scaled(key, 16)))
		stats[key] = _label(cell, "", Palette.TEXT)

	for view: Control in [_form, picker]:
		_column.add_child(view)
		view.size_flags_vertical = SIZE_EXPAND_FILL
	_form.add_theme_constant_override("separation", 8)
	picker.cancelled.connect(cancel_picker)
	picker.chosen.connect(_pick)
	_build_form()
	_column.add_child(HSeparator.new())
	for label: Label in [feedback, warning]:
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_column.add_child(label)
	hide()


func _row(parent: Control, caption := "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	if not caption.is_empty():
		_label(row, caption, Palette.GOLD).custom_minimum_size.x = 42
	return row


func _label(row: Control, text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	row.add_child(label)
	return label


func _button(row: Control, button: Button, text: String, width: int) -> void:
	button.text = text
	button.custom_minimum_size = Vector2(width, 32)
	if width == 0:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	Palette.style_ghost_button(button)
	row.add_child(button)


func _action(row: Control, key: String, text: String, width := 0) -> Button:
	var button := Palette.CenteredIconButton.new()
	_button(row, button, text, width)
	button.pressed.connect(_apply.bind(key))
	commands[key] = button
	return button


func _build_form() -> void:
	var cards := _row(_form, "卷轴")
	_button(cards, scroll_select, "", 0)
	scroll_select.pressed.connect(_open_picker.bind(false))
	Palette.style_primary_button(_action(cards, "grant", "发 1 张", 74), Palette.FONT_SIZE)
	_action(cards, "stock", "每种各发 3 张", 116)
	_action(cards, "clear", "清空", 64).add_theme_color_override("font_color", Palette.DANGER)
	var quick := _row(_form, "快捷")
	for kind: String in SHORTCUTS:
		var shortcut := _action(quick, kind, "+ " + SHORTCUTS[kind])
		shortcut.custom_minimum_size.y = 44
		shortcut.icon = Sprites.scroll_thumbnail(kind)
	var gear := _row(_form, "装备")
	for category: String in CATEGORIES:
		var add_item := _action(gear, category, CATEGORIES[category])
		add_item.custom_minimum_size.y = 36
		add_item.icon = Sprites.equipment_icon(category)
	_action(gear, "fill", "补齐空槽", 90)
	var hp := _row(_form, "生命")
	_action(hp, "one", "设为 1", 92)
	_action(hp, "heal", "回满", 92)
	_derived.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_derived.size_flags_horizontal = SIZE_EXPAND_FILL
	_derived.add_theme_color_override("font_color", Palette.MUTED)
	hp.add_child(_derived)
	var travel := _row(_form, "地图")
	_button(travel, tile_select, "", 0)
	tile_select.pressed.connect(_open_picker.bind(true))
	_action(travel, "move", "直接定位", 116)
	for button: Button in [scroll_select, tile_select]:
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_stylebox_override("normal", Palette.pixel_box(Palette.FIELD_BG, Palette.BORDER_WARM, 6))


func open(guard: Callable) -> void:
	if not _client.can_debug_local():
		return
	_guard = guard
	picker.hide()
	_form.show()
	show()
	if not seats.has(target):
		target = _client.room.seat
	_set_target(target)
	close_button.grab_focus()


func _set_target(seat: String) -> void:
	target = seat
	tile_id = _client.room.state.players[seat].position
	cancel_picker()
	_refresh()


func _open_picker(tiles: bool) -> void:
	_picking_tile = tiles
	_form.hide()
	if tiles:
		picker.tiles(_client.room.state.map)
	else:
		picker.scrolls()
	feedback.text = "选中后点「直接定位」，不触发落点结算。" if tiles else "选中后点「发 1 张」，可连续发放。"
	warning.text = "按 Enter 选择第一项，按 Esc 返回。"


func _pick(value: Variant) -> void:
	if _picking_tile:
		tile_id = value
	else:
		scroll_kind = value
	cancel_picker()


func cancel_picker() -> bool:
	if not picker.is_visible_in_tree():
		return false
	picker.hide()
	_form.show()
	_refresh()
	var button := tile_select if _picking_tile else scroll_select
	button.grab_focus()
	return true


func _command(key: String) -> String:
	if key in SHORTCUTS:
		return "grant"
	return "fill" if key in CATEGORIES else key


func _argument(key: String) -> Variant:
	match key:
		"grant": return scroll_kind
		"move": return tile_id
	return key if key in SHORTCUTS or key in CATEGORIES else null


func _reason(key: String) -> String:
	var command := _command(key)
	var reason := _client.local_debug_reason(target, command, _argument(key))
	if reason.is_empty() and _guard.is_valid():
		reason = _guard.call(target, command)
	return reason


func _apply(key: String) -> void:
	if not is_visible_in_tree() or not _form.visible:
		return
	var reason := _reason(key)
	if reason.is_empty():
		reason = _client.edit_local_game(target, _command(key), _argument(key))
	if not reason.is_empty():
		warning.text = reason
		return
	var message := ""
	match _command(key):
		"grant": message = "已发放「%s」" % Catalog.scroll_name(_argument(key))
		"stock": message = "已发放 %d 张卷轴，每种 3 张" % (Catalog.load_catalog().scrolls.size() * 3)
		"clear": message = "手牌已清空"
		"fill": message = "已补齐%s空槽" % CATEGORIES.get(key, "全部")
		"one": message = "生命已设为 1"
		"heal": message = "生命已回满"
		"move": message = "已定位到 %02d 号格，跳过落点结算" % tile_id
	_refresh(message)


func _refresh(message := "") -> void:
	var state: Dictionary = _client.room.state
	var player: Dictionary = state.players[target]
	for id: String in seats:
		var button := seats[id]
		var name_text := "一席" if id == "player1" else "二席"
		button.text = "%s  %s%s" % [name_text, state.players[id].name, "  ·  操作中" if id == _client.room.seat else ""]
		button.icon = Sprites.traveler(Color.from_string(state.players[id].color, Palette.PIECE_FALLBACK), 32)
		button.set_pressed_no_signal(id == target)
	var tile: Dictionary = state.map.tiles[player.position]
	var hp := Visual.visual_hp(player, [], state.phase.get("battle", {}))
	stats.heart.text = "生命 %d/%d" % [hp, player.maxHp]
	stats.gate.text = "%02d  %s" % [player.position, tile.label]
	stats.scroll.text = "手牌 %d" % player.scrolls.size()
	stats.bag.text = "装备 %d/5" % player.equipment.size()
	var derived: Dictionary = state.playerDerived[target]
	_derived.text = "攻击 %d    防御 %d    移动 %dD%d" % [derived.attack, derived.defense, derived.movementDiceCount, derived.movementSides]
	scroll_select.icon = Sprites.scroll_badge(Catalog.scroll_info(scroll_kind))
	scroll_select.text = "%s    ▾" % Catalog.scroll_name(scroll_kind)
	scroll_select.tooltip_text = "搜索全部 %d 种卷轴" % Catalog.load_catalog().scrolls.size()
	tile_select.text = "%s    ▾" % Picker.tile_label(state.map, state.map.tiles[tile_id])
	tile_select.tooltip_text = "按编号、格名或地区搜索 %d 个格子" % state.map.tiles.size()
	var reasons := PackedStringArray()
	for key: String in commands:
		var reason := _reason(key)
		commands[key].disabled = not reason.is_empty()
		commands[key].tooltip_text = reason
		if reason != "" and reason not in ["目标已在该格", "手牌已空", "装备槽已满"] and reason not in reasons:
			reasons.append(reason)
	feedback.text = "只修改目标旅者，保留当前操作席位。" if message.is_empty() else "%s · %s" % [player.name, message]
	feedback.add_theme_color_override("font_color", Palette.MUTED if message.is_empty() else Palette.HEALING)
	warning.text = "直接定位不会发奖或开战。按 F3 或 Esc 收起面板。" if reasons.is_empty() else " · ".join(reasons)
	warning.tooltip_text = warning.text
	warning.add_theme_color_override("font_color", Palette.MUTED if reasons.is_empty() else Palette.GOLD_BRIGHT)
