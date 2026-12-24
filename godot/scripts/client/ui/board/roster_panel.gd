class_name RosterPanel
extends Control

## 左下角跟随当前操作席，其他旅者按座次排在左上角。

signal player_inspected(player_id: String)
signal trade_requested(player_id: String)
signal scroll_configure_requested(instance_id: String)
## 悬停或聚焦到某张手牌时给出它的说明，移开时给出空串。
signal card_peeked(detail: String)

const Cards = preload("res://scripts/client/ui/board/roster_cards.gd")
const PlayerCard = Cards.PlayerCard
const Trading = preload("res://scripts/shared/rules/trading.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const MapUse = preload("res://scripts/client/ui/board/map_scroll_use.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const ScrollCardNode = preload("res://scripts/client/ui/common/scroll_card.gd")
const OpeningDeal = preload("res://scripts/client/ui/effects/opening_deal.gd")
const ScrollCast = preload("res://scripts/client/ui/effects/scroll_cast.gd")
const TargetCast = preload("res://scripts/client/ui/effects/target_cast.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")

@onready var players_list: Control = $Players
@onready var journal: JournalPanel = $Journal
@onready var hand_list: HandRail = $"../ActionDock/Hand"
@onready var hand_count: Label = $"../ActionDock/HandCount"

var dispatch_callable: Callable
var _cards: Dictionary[String, PlayerCard] = {}
var _buttons: Dictionary[String, Button] = {}
var _direct_actions: Dictionary[String, Dictionary] = {}
var _details: Dictionary[String, String] = {}
var _empty_hand: Label
var _peeked := ""
var _hand_owner := ""
var _picking_movement := false
var info_card := Cards.TravelerInfo.new()
var trade_button := Button.new()
var _trade_reasons := {}
var _expanded := ""
var _event: Dictionary = {}
var _traders: Array = []
var deal := OpeningDeal.new()
var cast := ScrollCast.new()
var target_cast := TargetCast.new()
var presentation_rate := 1.0:
	set(rate):
		presentation_rate = rate
		for card: PlayerCard in _cards.values():
			card.hp_bar.presentation_rate = rate


func reset_seating() -> void:
	_traders.clear()
	set_movement_pick(false)
	deal.finish()
	cast.clear()
	target_cast.hide()
	close_info()
	_hand_owner = ""


func _toggle_info(id: String) -> void:
	var closing := id == _expanded
	close_info()
	var card := _cards[id]
	if closing or card.disabled or not card.is_visible_in_tree():
		return
	_expanded = id
	card.focus_next = card.get_path_to(info_card)
	info_card.focus_previous = info_card.get_path_to(card)
	_sync_info()


func _sync_info() -> void:
	if _expanded.is_empty():
		return
	var card := _cards[_expanded]
	card.accessibility_description = "收起旅者信息"
	info_card.present(card, _cards.size())
	trade_button.visible = _trade_reasons.has(_expanded)
	info_card.focus_next = info_card.get_path_to(trade_button) if trade_button.visible else NodePath("")
	if trade_button.visible:
		var reason: String = _trade_reasons[_expanded]
		trade_button.position = info_card.position + Vector2(0, info_card.size.y + 4)
		trade_button.disabled = not reason.is_empty()
		trade_button.text = reason if trade_button.disabled else "发起交易"
		trade_button.tooltip_text = reason if trade_button.disabled else "向%s报价或赠送物品" % card.name_label.text
		trade_button.accessibility_description = trade_button.tooltip_text


func close_info() -> void:
	if _cards.has(_expanded):
		var card := _cards[_expanded]
		card.focus_next = NodePath("")
		card.accessibility_description = "展开旅者信息"
	_expanded = ""
	info_card.hide()
	trade_button.hide()


func _inspect_expanded() -> void:
	if info_card.is_visible_in_tree() and _cards.has(_expanded):
		var id := _expanded
		close_info()
		# 展开卡会隐藏，关闭档案时应返回仍在棋盘上的旅者。
		_cards[id].grab_focus()
		player_inspected.emit(id)


func _input(event: InputEvent) -> void:
	if not info_card.is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if trade_button.visible and trade_button.get_global_rect().has_point(event.position):
			return
		if not info_card.get_global_rect().has_point(event.position) and not _cards[_expanded].get_global_rect().has_point(event.position):
			close_info()


func _ready() -> void:
	hand_count.add_theme_stylebox_override("normal", Palette.pixel_box(Palette.FIELD_BG, Palette.BORDER_WARM, 5))
	hand_count.tooltip_text = "常驻卷轴 / 手牌上限，战斗临时牌不占位置。\n地图用牌默认保留移动骰，例外见牌面和装备说明。"
	add_child(deal)
	add_child(cast)
	add_child(target_cast)
	# 允许从背包直接出牌，亮牌位于档案上方、暂停菜单下方。
	cast.z_index = 19
	target_cast.z_index = cast.z_index
	add_child(info_card)
	info_card.pressed.connect(_inspect_expanded)
	add_child(trade_button)
	trade_button.hide()
	trade_button.size = Vector2(156, 32)
	trade_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Palette.style_primary_button(trade_button, Palette.FONT_SIZE)
	trade_button.focus_previous = trade_button.get_path_to(info_card)
	trade_button.pressed.connect(func() -> void:
		if trade_button.is_visible_in_tree() and not trade_button.disabled:
			var id := _expanded
			close_info()
			trade_requested.emit(id))
	players_list.visibility_changed.connect(close_info)


func set_game_state(state: Dictionary, viewer: String, playback: Playback = null) -> void:
	var pending: Array = playback.queue.pending_events() if playback != null else []
	var playing := playback != null and playback.is_playing()
	_event = playback.queue.current_event() if playing else {}
	_traders = _trade_participants(playback) if _event.get("type") == "narration" and not _event.get("hidden", false) else []
	var dealing := playing and (playback.queue.preparing_deal() or playback.queue.is_dealing())
	if not dealing or viewer != _hand_owner:
		deal.finish()
	var players: Dictionary = state.get("players", {})
	if _event.get("type") == "scrollTargeted" and not _event.get("hidden", false):
		target_cast.present(_event, players)
	else:
		target_cast.hide()
	# 战斗卷轴只在战场亮牌，旁观者收起战场后仍可查看棋盘上的旅者。
	var map_cast := ScrollCast.public_batch(_event) and playback.lingering_battle.is_empty()
	var locked: bool = dealing or map_cast or target_cast.visible or state.phase.kind == "scrollTargetChoice" \
		or (_event.get("type") in Visual.MAP_ROLL_TYPES and _event.get("playerId") == viewer)
	_sync_seats(state, viewer, pending, playing, locked)
	hand_list.modulate.a = 1.0
	if map_cast and _cards.has(_event.playerId):
		cast.sync(state, viewer, playback, hand_list, _buttons, {_event.playerId: _cards[_event.playerId].hp_bar})
	else:
		cast.clear()
	_update_hand(state, viewer, playing, pending, dealing)
	if playing:
		animate(playback.queue.progress())


func _sync_seats(state: Dictionary, viewer: String, pending: Array, playing: bool, locked: bool) -> void:
	var order: Array = state.get("turnOrder", [])
	var active: String = state.get("activePlayerId", "")
	# turnOrder 是先攻顺序。头像按座号排列，行动人、调试目标和预览地区不影响位置。
	var others := order.duplicate()
	others.erase(viewer)
	others.sort()
	_trade_reasons.clear()
	if viewer == active and state.phase.kind in ["awaitingRoll", "turnComplete"] and not playing:
		for id: String in others:
			_trade_reasons[id] = Trading.start_error(state, viewer, id)
	if not _expanded.is_empty() and (viewer != _hand_owner or _expanded not in order or locked):
		close_info()
	for id: String in _cards.keys():
		if not order.has(id):
			_retire(_cards[id])
			_cards.erase(id)
	for index in order.size():
		var id: String = order[index]
		if not _cards.has(id):
			_cards[id] = PlayerCard.new()
			_cards[id].hp_bar.presentation_rate = presentation_rate
			players_list.add_child(_cards[id])
			_cards[id].pressed.connect(_toggle_info.bind(id))
		var card := _cards[id]
		card.place_at(id == viewer, others.find(id))
		card.bind_seat(state, id, pending, playing)
		card.disabled = locked
		if card.get_index() != index:
			players_list.move_child(card, index)

	_sync_info()


## 批量物品移交没有时长，只在紧随的公开旁白标出参与席。不读取交易内容。
func _trade_participants(playback: Playback) -> Array:
	var last := playback.queue.previous_event()
	if last.get("hidden", false) or last.get("reason") != "trade":
		return []
	if last.get("type") in ["scrollTransferred", "equipmentTransferred"]:
		return [last.get("fromId"), last.get("toId")]
	if last.get("type") == "goldChanged":
		for other: Dictionary in playback.queue.seen_events():
			if int(other.id) == int(last.id) - 1 and other.get("type") == "goldChanged" \
					and other.get("reason") == "trade" and not other.get("hidden", false):
				return [other.get("playerId"), last.get("playerId")]
	return []


## 与棋盘共用回放进度，重复广播不重开动画，跳过或换席不遗留旧反馈。
func animate(progress: float) -> void:
	cast.animate(progress)
	if target_cast.visible:
		target_cast.animate(progress)
	if deal.visible:
		deal.animate(0.0 if _event.type == "gameStarted" else progress)
	if _event.get("type") == "turnStarted":
		hand_list.modulate.a = 0.42 + 0.58 * smoothstep(0.0, 0.75, progress)
	var id: String = _event.get("playerId", "")
	if _cards.has(id) and not _event.get("hidden", false):
		_cards[id].animate_event(_event, progress)
	for trader in _traders:
		if _cards.has(trader):
			_cards[trader].hp_bar.receipt(&"trade", progress)


func finish_handoff() -> void:
	for card: PlayerCard in _cards.values():
		card.hp_bar.finish_handoff()


func _bind_owner(viewer: String) -> void:
	if viewer == _hand_owner:
		return
	_hand_owner = viewer
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and hand_list.is_ancestor_of(focus):
		focus.release_focus()
	if not _peeked.is_empty():
		_unpeek(_peeked)
	hand_list.page = 0
	hand_list.queue_sort()


func _update_hand(state: Dictionary, viewer: String, playing: bool, pending: Array, dealing: bool) -> void:
	_bind_owner(viewer)
	var scrolls: Array = state.players[viewer].scrolls
	_direct_actions.clear()
	_details.clear()
	var present := {}
	var single: bool = dealing and _event.type == "scrollGranted"
	# 交接、单抽、轮到本席的旁白连续播放，保持同一套明暗，结束后再开放操作。
	var handing_off: bool = playing and state.get("lastEvents", []).any(func(ev: Dictionary) -> bool: return ev.type == "turnStarted")
	var locked: bool = dealing or cast.visible or target_cast.visible or handing_off or state.phase.kind == "scrollTargetChoice"
	var waiting := playing and not dealing and not handing_off
	var dealt_cards: Array[ScrollCardNode] = []
	var visible_count := 0
	var permanent := 0
	for scroll: Dictionary in scrolls:
		var id: String = scroll.instanceId
		present[id] = true
		if not Visual.is_revealed(id, pending):
			if _buttons.has(id):
				_buttons[id].hide()
				_buttons[id].disabled = true
			continue
		var button := _button_for(id)
		button.show()
		_bind_scroll(button, scroll, state, viewer, locked, waiting)
		if dealing and not scroll.get("hidden", false) and (not single or id == _event.instanceId):
			dealt_cards.append(button)
		if button.get_index() != visible_count:
			hand_list.move_child(button, visible_count)
		visible_count += 1
		permanent += int(not scroll.get("temporary", false))
	_sync_hand_size(present, visible_count, permanent)
	if dealing:
		_prepare_deal(viewer, single, dealt_cards)
	elif not _peeked.is_empty():
		card_peeked.emit(_details.get(_peeked, ""))


func _button_for(id: String) -> ScrollCardNode:
	if not _buttons.has(id):
		var new_button := ScrollCardNode.new()
		new_button.pressed.connect(_play_scroll.bind(id))
		new_button.mouse_entered.connect(_peek.bind(id))
		new_button.focus_entered.connect(_peek.bind(id))
		new_button.mouse_exited.connect(_unpeek.bind(id))
		new_button.focus_exited.connect(_unpeek.bind(id))
		_buttons[id] = new_button
		hand_list.add_child(new_button)
	return _buttons[id]


func _bind_scroll(button: ScrollCardNode, scroll: Dictionary, state: Dictionary, viewer: String, locked: bool, waiting: bool) -> void:
	var id: String = scroll.instanceId
	var kind: String = scroll.get("kind", "")
	var hidden: bool = scroll.get("hidden", false)
	button.disabled = locked or hidden
	if not hidden:
		var info := Catalog.held_scroll_info(scroll)
		var reason := MapUse.disabled_reason(state, viewer, id, info, waiting)
		var use := MapUse.new(id, info)
		_direct_actions[id] = use.action if reason.is_empty() and use.mode == MapUse.Mode.DIRECT else {}
		var hint := reason
		if hint.is_empty():
			hint = "点击后在地图选择落点" if use.mode == MapUse.Mode.PICK_TILE else "立即使用"
			if info.mapConfig == "placeTrap":
				hint = "点击选格放置"
			elif info.needsTarget:
				hint = "点击后选择玩家"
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


func _sync_hand_size(present: Dictionary, visible_count: int, permanent: int) -> void:
	var limit := int(Rules.load_rules().limits.scrollHand)
	hand_count.text = "手牌  %d / %d" % [permanent, limit]
	hand_count.add_theme_color_override("font_color", Palette.hand_color(permanent, limit))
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


func _prepare_deal(viewer: String, single: bool, dealt_cards: Array[ScrollCardNode]) -> void:
	var recipient: Control = null
	if single and viewer != _event.playerId:
		if _event.get("hidden", false) or _event.get("kind", "").is_empty():
			deal.finish()
			return
		recipient = _cards[_event.playerId].hp_bar
	elif single and not dealt_cards.is_empty():
		hand_list.show_newest_card()
	deal.prepare(hand_list, dealt_cards, recipient, _event.get("kind", ""))
	if not _peeked.is_empty():
		_unpeek(_peeked)


func set_movement_pick(picking: bool, id := "") -> void:
	if _picking_movement == picking:
		return
	_picking_movement = picking
	close_info()
	for area: Control in [players_list, hand_list]:
		area.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED if picking else MOUSE_BEHAVIOR_INHERITED
		area.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED if picking else FOCUS_BEHAVIOR_INHERITED
	for key: String in _buttons:
		var card: ScrollCardNode = _buttons[key]
		card.modulate = Color(0.58, 0.58, 0.66) if picking and key != id else Color.WHITE
		card.show_targeting(picking and key == id)
	if picking and not _peeked.is_empty():
		_unpeek(_peeked)


func _peek(id: String) -> void:
	if _picking_movement:
		return
	_peeked = id
	card_peeked.emit(_details.get(id, ""))


func _unpeek(id: String) -> void:
	if _peeked == id:
		_peeked = ""
		card_peeked.emit("")


func _play_scroll(id: String) -> void:
	if _picking_movement or not _direct_actions.has(id) or _buttons[id].disabled or not _buttons[id].is_visible_in_tree():
		return
	if not _direct_actions[id].is_empty():
		dispatch_callable.call(_direct_actions[id])
	else:
		scroll_configure_requested.emit(id)


func _retire(node: Control) -> void:
	if node is ScrollCardNode:
		_unpeek(_buttons.find_key(node))
	node.get_parent().remove_child(node)
	node.queue_free()
