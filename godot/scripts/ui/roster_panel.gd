class_name RosterPanel
extends VBoxContainer

## 左栏的玩家卡，以及底栏里当前座位的手牌。

signal player_inspected(player_id: String)
signal scroll_configure_requested(instance_id: String)
## 悬停或聚焦到某张手牌时给出它的说明，移开时给出空串。
signal card_peeked(detail: String)

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const MapUse = preload("res://scripts/ui/map_scroll_use.gd")
const Catalog = preload("res://scripts/data/content_catalog.gd")
const Playback = preload("res://scripts/anim/playback_controller.gd")
const Visual = preload("res://scripts/anim/visual_state.gd")
const ScrollCardNode = preload("res://scripts/ui/scroll_card.gd")

@onready var players_list: VBoxContainer = $Players
@onready var journal: JournalPanel = $Journal
@onready var hand_list: Container = get_node("../../ActionDock/Margin/Content/HandArea/Hand")

var dispatch_callable: Callable
var _cards: Dictionary[String, PlayerCard] = {}
var _buttons: Dictionary[String, Button] = {}
var _direct_play: Dictionary[String, bool] = {}
var _details: Dictionary[String, String] = {}
var _empty_hand: Label
var _peeked := ""


class PlayerCard extends Button:
	var portrait := Sprites.icon()
	var portrait_frame := PanelContainer.new()
	var name_label := Label.new()
	var status_label := Label.new()
	var hp_bar := ProgressBar.new()
	var hp_text := Label.new()
	var attack_value := Label.new()
	var defense_value := Label.new()
	var gold_value := Label.new()
	var panel_style := StyleBoxFlat.new()
	var frame_style := StyleBoxFlat.new()
	var hp_fill := StyleBoxFlat.new()

	func _init() -> void:
		custom_minimum_size = Vector2(0, 56)
		for style: StyleBoxFlat in [panel_style, frame_style, hp_fill]:
			style.anti_aliasing = false
		panel_style.set_border_width_all(Palette.UNIT)
		frame_style.set_border_width_all(Palette.UNIT)
		for style in ["normal", "hover", "pressed", "disabled"]:
			add_theme_stylebox_override(style, panel_style)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 6
		row.offset_right = -6
		row.offset_top = 4
		row.offset_bottom = -4
		row.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		portrait_frame.add_theme_stylebox_override("panel", frame_style)
		portrait_frame.custom_minimum_size = Vector2(36, 36)
		portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		portrait_frame.add_child(portrait)
		row.add_child(portrait_frame)
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 0)
		row.add_child(column)
		var header := HBoxContainer.new()
		column.add_child(header)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		header.add_child(name_label)
		header.add_child(status_label)
		var health := HBoxContainer.new()
		health.add_theme_constant_override("separation", 3)
		column.add_child(health)
		health.add_child(Sprites.icon(Sprites.scaled("heart", 12)))
		hp_bar.custom_minimum_size = Vector2(0, 8)
		hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hp_bar.show_percentage = false
		hp_bar.add_theme_stylebox_override("fill", hp_fill)
		health.add_child(hp_bar)
		health.add_child(hp_text)
		var stats := HBoxContainer.new()
		stats.add_theme_constant_override("separation", 2)
		column.add_child(stats)
		for entry: Array in [["sword", attack_value], ["shield", defense_value], ["coin", gold_value]]:
			stats.add_child(Sprites.icon(Sprites.scaled(entry[0], 12)))
			var value: Label = entry[1]
			value.custom_minimum_size.x = 22
			value.add_theme_color_override("font_color", Palette.ROSTER_STATS)
			stats.add_child(value)
		gold_value.add_theme_color_override("font_color", Palette.GOLD)

	func update_player(player: Dictionary, id: String, viewer: String, active: bool, offline: bool, pending: Array) -> void:
		var color := Color.from_string(player.get("color", ""), Palette.ROSTER_PLAYER_FALLBACK)
		var player_name: String = player.get("name", id)
		panel_style.bg_color = Palette.ROSTER_ACTIVE_BG if active else Palette.ROSTER_IDLE_BG
		panel_style.border_color = Palette.GOLD if active else color.darkened(0.45)
		frame_style.bg_color = color.darkened(0.65)
		frame_style.border_color = color
		portrait.texture = Sprites.traveler(color, 32)
		name_label.text = player_name + (" · 你" if id == viewer else "")
		name_label.add_theme_color_override("font_color", color.lightened(0.25))
		status_label.text = "掉线" if offline else ("行动中" if active else "待机")
		status_label.add_theme_color_override("font_color", Palette.ROSTER_ACTIVE_STATUS if active else Palette.ROSTER_IDLE_STATUS)
		var hp := Visual.visual_hp(player, pending)
		var max_hp := Visual.visual_max_hp(player, pending)
		var attack := Visual.visual_base_stat(player, "attack", pending)
		var defense := Visual.visual_base_stat(player, "defense", pending)
		var gold := Visual.visual_gold(player, pending)
		hp_bar.max_value = maxi(1, max_hp)
		hp_bar.value = hp
		hp_fill.bg_color = Palette.HEALTH_FILL
		hp_text.text = "%d/%d" % [hp, max_hp]
		attack_value.text = str(int(attack))
		defense_value.text = str(int(defense))
		gold_value.text = str(int(gold))
		# 卡面只画图标和数字，名目写在悬停说明里
		tooltip_text = "查看%s的资源\nHP %d/%d · 攻 %d · 防 %d · 金币 %d" % [player_name, hp, max_hp, attack, defense, gold]


func _ready() -> void:
	if not dispatch_callable.is_valid():
		dispatch_callable = get_node("/root/GameClient").dispatch


func set_game_state(state: Dictionary, viewer: String, playback: Playback = null) -> void:
	var pending: Array = playback.queue.pending_events() if playback != null else []
	var players: Dictionary = state.get("players", {})
	var order: Array = state.get("turnOrder", [])
	var active: String = state.get("activePlayerId", "")
	var unavailable: Array = state.get("unavailablePlayerIds", [])
	for id: String in _cards.keys():
		if not order.has(id):
			_retire(_cards[id])
			_cards.erase(id)
	for index in order.size():
		var id: String = order[index]
		if not _cards.has(id):
			_cards[id] = PlayerCard.new()
			players_list.add_child(_cards[id])
			_cards[id].pressed.connect(player_inspected.emit.bind(id))
		var card := _cards[id]
		card.update_player(players.get(id, {}), id, viewer, id == active, id in unavailable, pending)
		card.disabled = state.phase.kind == "scrollTargetChoice"
		if card.get_index() != index:
			players_list.move_child(card, index)

	_update_hand(state, viewer, playback != null and playback.is_playing(), pending)


func _update_hand(state: Dictionary, viewer: String, playing: bool, pending: Array) -> void:
	var scrolls: Array = state.players[viewer].scrolls
	_direct_play.clear()
	_details.clear()
	var present := {}
	var visible_count := 0
	for scroll: Dictionary in scrolls:
		var id: String = scroll.instanceId
		present[id] = true
		if not Visual.is_revealed(id, pending):
			if _buttons.has(id):
				_buttons[id].hide()
				_buttons[id].disabled = true
			continue
		if not _buttons.has(id):
			var new_button := ScrollCardNode.new()
			new_button.pressed.connect(_play_scroll.bind(id))
			new_button.mouse_entered.connect(_peek.bind(id))
			new_button.focus_entered.connect(_peek.bind(id))
			new_button.mouse_exited.connect(_unpeek.bind(id))
			new_button.focus_exited.connect(_unpeek.bind(id))
			_buttons[id] = new_button
			hand_list.add_child(new_button)
		var button: ScrollCardNode = _buttons[id]
		button.show()
		var kind: String = scroll.get("kind", "")
		var hidden: bool = scroll.get("hidden", false)
		button.disabled = hidden or state.phase.kind == "scrollTargetChoice"
		if not hidden:
			var info := Catalog.scroll_info(kind)
			var reason := MapUse.disabled_reason(state, viewer, id, info, playing)
			_direct_play[id] = reason.is_empty() and info.mapConfig == "none"
			var hint: String = reason if not reason.is_empty() else ("立即使用" if _direct_play[id] else "选择使用参数")
			button.tooltip_text = hint
			button.show_card(info, reason.is_empty(), kind)
			button.accessibility_name = "%s · %s" % [info.name, info.categoryName]
			_details[id] = "%s：%s（%s）" % [info.name, info.description, hint]
			button.accessibility_description = _details[id]
		else:
			button.tooltip_text = ""
			button.show_card({}, false)
			button.accessibility_name = button.card_name
			button.accessibility_description = ""
		if button.get_index() != visible_count:
			hand_list.move_child(button, visible_count)
		visible_count += 1
	for id: String in _buttons.keys():
		if not present.has(id):
			_retire(_buttons[id])
			_buttons.erase(id)

	if visible_count == 0 and _empty_hand == null:
		_empty_hand = Label.new()
		_empty_hand.text = "暂无卷轴"
		_empty_hand.modulate = Palette.EMPTY_HAND_TINT
		_empty_hand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_empty_hand.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hand_list.add_child(_empty_hand)
	elif visible_count > 0 and _empty_hand != null:
		_retire(_empty_hand)
		_empty_hand = null

	if not _peeked.is_empty():
		card_peeked.emit(_details.get(_peeked, ""))


func _peek(id: String) -> void:
	_peeked = id
	card_peeked.emit(_details.get(id, ""))


func _unpeek(id: String) -> void:
	if _peeked == id:
		_peeked = ""
		card_peeked.emit("")


func _play_scroll(id: String) -> void:
	if not _direct_play.has(id) or _buttons[id].disabled or not _buttons[id].is_visible_in_tree():
		return
	if _direct_play[id]:
		dispatch_callable.call({"type": "useMapScroll", "instanceId": id})
	else:
		scroll_configure_requested.emit(id)


func _retire(node: Control) -> void:
	if node is ScrollCardNode:
		_unpeek(_buttons.find_key(node))
	node.get_parent().remove_child(node)
	node.queue_free()
