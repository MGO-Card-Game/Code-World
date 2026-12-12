class_name RosterPanel
extends Control

## 棋盘四角的旅者，以及当前座位的手牌。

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

@onready var players_list: Control = $Players
@onready var journal: JournalPanel = $Journal
@onready var hand_list: HandRail = $"../ActionDock/Hand"

var dispatch_callable: Callable
var _cards: Dictionary[String, PlayerCard] = {}
var _buttons: Dictionary[String, Button] = {}
var _direct_play: Dictionary[String, bool] = {}
var _details: Dictionary[String, String] = {}
var _empty_hand: Label
var _peeked := ""
var _hand_owner := ""
var _first_seat := ""
var _event: Dictionary = {}


## 数值、头像和装饰分别绘制。切换回合只更新圆环内的图，不移动点击区域。
class PortraitRing extends Range:
	var texture: Texture2D
	var active := false
	var emphasis := 0.0
	var painted_ratio := 1.0
	var healing := 0.0
	var _tween: Tween
	var _initialized := false

	func present(color: Color, facing_left: bool, current: bool, hp: int, maximum: int, offline: bool) -> void:
		max_value = maxi(1, maximum)
		value = hp
		painted_ratio = ratio
		healing = 0.0
		texture = Sprites.map_portrait(color, facing_left, offline)
		if not _initialized:
			_initialized = true
			emphasis = 1.0 if current else 0.0
		elif active != current:
			if _tween != null:
				_tween.kill()
			_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_tween.tween_method(_animate, emphasis, 1.0 if current else 0.0, 0.24)
		active = current
		queue_redraw()

	## 数字和读屏立即给出本次事件后的生命，仅插值绘制的弧长。
	func animate_hp(before: float, progress: float) -> void:
		painted_ratio = lerpf(clampf(before / max_value, 0, 1), ratio, smoothstep(0.0, 0.8, progress))
		healing = sin(PI * progress) if before < value else 0.0
		queue_redraw()

	func _animate(amount: float) -> void:
		emphasis = amount
		queue_redraw()

	func finish_handoff() -> void:
		if _tween != null:
			_tween.kill()
		_animate(1.0 if active else 0.0)

	func _draw() -> void:
		if texture == null:
			return
		var center := size * 0.5
		var radius := 28.0 * (1.0 + 0.18 * emphasis)
		var half := roundf(radius - 4.0)
		draw_circle(center, half, Palette.INK)
		draw_texture_rect(texture, Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2), false)
		# 顺时针 270°，下沿给实际血量数字留空。
		var start := PI * 0.75
		var span := PI * 1.5
		draw_arc(center, radius, start, start + span, 80, Palette.MAP_HP_TRACK, 4, true)
		if painted_ratio > 0:
			var ink := Palette.MAP_HP_LOW if ratio <= 0.25 else Palette.MAP_HP
			draw_arc(center, radius, start, start + span * painted_ratio, 80, ink.lerp(Palette.HEALING, healing), 4, true)
		if emphasis > 0.0:
			var r := radius + 8.0
			draw_arc(center, r, 0.18, PI - 0.18, 56, Color(Palette.GOLD, 0.16 * emphasis), 6, true)
			draw_arc(center, r, 0, PI, 56, Color(Palette.GOLD_BRIGHT, emphasis), 1, true)
			draw_arc(center, r, 0.55, PI - 0.55, 48, Color(Palette.GOLD_BRIGHT, emphasis), 2, true)


class PlayerCard extends Button:
	const CARD_SIZE := Vector2(210, 88)
	var hp_bar := PortraitRing.new()
	var hp_text := Label.new()
	var name_label := Label.new()
	var viewer_tag := Label.new()
	var status_label := Label.new()
	var attack_value := Label.new()
	var defense_value := Label.new()
	var gold_value := Label.new()
	var effect_line := Label.new()
	var _info := VBoxContainer.new()
	var _header := HBoxContainer.new()

	func _init() -> void:
		custom_minimum_size = CARD_SIZE
		size = CARD_SIZE
		Palette.style_map_button(self)
		hp_bar.size = Vector2(88, 88)
		hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp_bar.focus_mode = Control.FOCUS_NONE
		add_child(hp_bar)
		hp_text.position = Vector2(0, 62)
		hp_text.size = Vector2(88, 16)
		hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hp_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Palette.apply_text_outline(hp_text, 1)
		hp_bar.add_child(hp_text)
		_info.size = Vector2(118, 48)
		_info.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		_info.add_theme_constant_override("separation", 7)
		add_child(_info)
		_header.add_theme_constant_override("separation", 2)
		_info.add_child(_header)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		Palette.apply_text_shadow(name_label, 1)
		_header.add_child(name_label)
		viewer_tag.text = "·你"
		viewer_tag.add_theme_color_override("font_color", Palette.MUTED)
		_header.add_child(viewer_tag)
		_header.add_child(status_label)
		var stats := HBoxContainer.new()
		# 两个三位属性与六位金币同时出现时，图标和数字仍能装进 118px。
		stats.add_theme_constant_override("separation", 2)
		_info.add_child(stats)
		for entry: Array in [["sword", attack_value], ["shield", defense_value], ["coin", gold_value]]:
			stats.add_child(Sprites.icon(Sprites.scaled(entry[0], 12)))
			var number: Label = entry[1]
			number.custom_minimum_size.x = 18
			number.add_theme_color_override("font_color", Palette.TEXT)
			Palette.apply_text_shadow(number, 1)
			stats.add_child(number)
		gold_value.add_theme_color_override("font_color", Palette.GOLD)
		effect_line.clip_text = true
		effect_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		effect_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Palette.apply_text_outline(effect_line, 1)
		add_child(effect_line)

	func place_at(corner: int) -> void:
		var right := corner >= 2
		var bottom := corner == 0 or corner == 3
		var anchor := Vector2(1 if right else 0, 1 if bottom else 0)
		set_anchors_preset([PRESET_BOTTOM_LEFT, PRESET_TOP_LEFT, PRESET_TOP_RIGHT, PRESET_BOTTOM_RIGHT][corner])
		position = (get_parent_control().size - CARD_SIZE) * anchor + Vector2(-10 if right else 10, -8 if bottom else 3)
		hp_bar.position.x = CARD_SIZE.x - hp_bar.size.x if right else 0.0
		_info.position = Vector2(4 if right else 91, 24)
		effect_line.size = Vector2(_info.size.x, 18)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
		_header.move_child(status_label, 0 if right else 2)

	func update_player(player: Dictionary, id: String, viewer: String, active: bool, offline: bool, pending: Array, laps: String, playing: bool) -> void:
		var color := Color.from_string(player.get("color", ""), Palette.ROSTER_PLAYER_FALLBACK)
		var player_name: String = player.get("name", id)
		name_label.text = player_name
		viewer_tag.visible = id == viewer
		name_label.add_theme_color_override("font_color", color.lightened(0.25))
		status_label.text = "掉线" if offline else laps
		status_label.add_theme_color_override("font_color", Palette.DANGER if offline else Palette.GOLD)
		var hp := Visual.visual_hp(player, pending)
		var maximum := Visual.visual_max_hp(player, pending)
		hp_bar.present(color, hp_bar.position.x > 0, active, hp, maximum, offline)
		hp_text.text = "%d/%d" % [hp, maximum]
		hp_text.add_theme_color_override("font_color", Palette.DANGER if hp_bar.ratio <= 0.25 else Palette.TEXT)
		attack_value.text = str(int(Visual.visual_base_stat(player, "attack", pending)))
		defense_value.text = str(int(Visual.visual_base_stat(player, "defense", pending)))
		gold_value.text = str(int(Visual.visual_gold(player, pending)))
		var status := "掉线" if offline else ("行动中" if active else "待机")
		tooltip_text = "查看%s的资源 · %s\nHP %s · 攻 %s · 防 %s · 金币 %s" % [
			player_name, status, hp_text.text, attack_value.text, defense_value.text, gold_value.text]
		for number: Label in [attack_value, defense_value, gold_value, hp_text, effect_line]:
			number.modulate = Color.WHITE
		# 这些状态没有单独的生效事件，等本次结算播完再展示，避免透露落点。
		var effects := PackedStringArray() if playing else _conditions(player)
		effect_line.visible = not effects.is_empty()
		effect_line.text = ""
		if not effects.is_empty():
			effect_line.text = effects[0] + (" +%d" % (effects.size() - 1) if effects.size() > 1 else "")
			effect_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			effect_line.position = Vector2(_info.position.x, 66)
			effect_line.add_theme_color_override("font_color", Palette.DANGER)
			tooltip_text += "\n" + "\n".join(effects)
		accessibility_name = tooltip_text

	func _conditions(player: Dictionary) -> PackedStringArray:
		var hints := PackedStringArray()
		if player.has("skipNextMovement"):
			hints.append("跳过下次移动")
		if player.has("forcedMovementRoll"):
			hints.append("下次移动骰固定")
		if player.get("nextMovementRollPenalty", 0) > 0:
			hints.append("下次移动骰 −%d" % int(player.nextMovementRollPenalty))
		for penalty: Dictionary in player.get("timedStatPenalties", []):
			if penalty.remainingTurns > 0:
				hints.append("攻−%d 防−%d · %d回合" % [penalty.attack, penalty.defense, penalty.remainingTurns])
		return hints

	func animate_event(event: Dictionary, progress: float) -> void:
		var flash := sin(progress * PI)
		var number: Label
		match event.type:
			"playerHpChanged":
				hp_bar.animate_hp(event.get("from", hp_bar.value), progress)
				return
			"maxHpChanged":
				number = hp_text
			"baseStatChanged":
				number = attack_value if event.stat == "attack" else defense_value
			"goldChanged":
				number = gold_value
				var gain := int(event.get("to", number.text)) - int(event.get("from", number.text))
				if gain > 0:
					effect_line.text = "+%d 金币" % gain
					effect_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
					effect_line.position = Vector2(_info.position.x, 70 - roundi(progress * 6))
					effect_line.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
					effect_line.modulate.a = 1.0 - smoothstep(0.72, 1.0, progress)
					effect_line.show()
			_:
				return
		var tint := Color(1.0, 1.25, 2.6) if number == gold_value else Palette.GOLD_BRIGHT
		number.modulate = Color.WHITE.lerp(tint, flash)


func reset_seating() -> void:
	_first_seat = ""
	_hand_owner = ""


func _lap_marks(state: Dictionary, player: Dictionary, pending: Array) -> String:
	var tile := Visual.visual_position(player, pending)
	for region: Dictionary in state.get("map", {}).get("regions", []):
		if tile < int(region.startIndex) or tile > int(region.endIndex):
			continue
		var progress: Dictionary = player.get("stageProgress", {}).get(region.id, {})
		if progress.get("bossKeyPurchased", false):
			return "钥匙"
		for requirement: Dictionary in region.get("requirements", []):
			if requirement.type == "laps":
				var target := int(requirement.target)
				var done := clampi(int(progress.get("laps", 0)), 0, target)
				return "◆".repeat(done) + "◇".repeat(target - done)
	return ""


func _ready() -> void:
	if not dispatch_callable.is_valid():
		dispatch_callable = get_node("/root/GameClient").dispatch


func set_game_state(state: Dictionary, viewer: String, playback: Playback = null) -> void:
	var pending: Array = playback.queue.pending_events() if playback != null else []
	var playing := playback != null and playback.is_playing()
	_event = playback.queue.current_event() if playing else {}
	var players: Dictionary = state.get("players", {})
	var order: Array = state.get("turnOrder", [])
	var active: String = state.get("activePlayerId", "")
	var unavailable: Array = state.get("unavailablePlayerIds", [])
	# 用首次入座的本地玩家固定左下角，本机双席交接时不调换座位。
	if not order.is_empty() and _first_seat not in order:
		_first_seat = viewer if viewer in order else str(order.front())
	var start := order.find(_first_seat)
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
		var seat := posmod(index - start, order.size())
		card.place_at(2 if order.size() == 2 and seat == 1 else seat)
		var player: Dictionary = players.get(id, {})
		card.update_player(player, id, viewer, id == active, id in unavailable, pending, _lap_marks(state, player, pending), playing)
		card.disabled = state.phase.kind == "scrollTargetChoice"
		if card.get_index() != index:
			players_list.move_child(card, index)

	hand_list.modulate.a = 1.0
	if playing:
		animate(playback.queue.progress())
	_update_hand(state, viewer, playing, pending)


## 与棋盘共用回放进度，重复广播不重开动画，跳过或换席不遗留旧反馈。
func animate(progress: float) -> void:
	if _event.get("type") == "turnStarted":
		hand_list.modulate.a = 0.42 + 0.58 * smoothstep(0.0, 0.75, progress)
	var id: String = _event.get("playerId", "")
	if _cards.has(id):
		_cards[id].animate_event(_event, progress)


func finish_handoff() -> void:
	for card: PlayerCard in _cards.values():
		card.hp_bar.finish_handoff()


func _update_hand(state: Dictionary, viewer: String, playing: bool, pending: Array) -> void:
	if viewer != _hand_owner:
		_hand_owner = viewer
		var focus := get_viewport().gui_get_focus_owner()
		if focus != null and hand_list.is_ancestor_of(focus):
			focus.release_focus()
		if not _peeked.is_empty():
			_unpeek(_peeked)
		hand_list.page = 0
		hand_list.queue_sort()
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
