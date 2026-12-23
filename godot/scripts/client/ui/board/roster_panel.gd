class_name RosterPanel
extends Control

## 左下角跟随当前操作席，其他旅者按座次排在左上角。

signal player_inspected(player_id: String)
signal trade_requested(player_id: String)
signal scroll_configure_requested(instance_id: String)
## 悬停或聚焦到某张手牌时给出它的说明，移开时给出空串。
signal card_peeked(detail: String)

const Trading = preload("res://scripts/shared/rules/trading.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const MapUse = preload("res://scripts/client/ui/board/map_scroll_use.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const TravelerStats = preload("res://scripts/client/ui/board/traveler_stats.gd")
const ScrollCardNode = preload("res://scripts/client/ui/common/scroll_card.gd")
const OpeningDeal = preload("res://scripts/client/ui/effects/opening_deal.gd")
const ScrollCast = preload("res://scripts/client/ui/effects/scroll_cast.gd")
const TargetCast = preload("res://scripts/client/ui/effects/target_cast.gd")
const StageProgress = preload("res://scripts/client/ui/board/stage_progress.gd")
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
var info_card := TravelerInfo.new()
var trade_button := Button.new()
var _trade_reasons := {}
var _expanded := ""
var _event: Dictionary = {}
var deal := OpeningDeal.new()
var cast := ScrollCast.new()
var target_cast := TargetCast.new()
var presentation_rate := 1.0:
	set(rate):
		presentation_rate = rate
		deal.set_paused(rate == 0.0)
		for card: PlayerCard in _cards.values():
			card.hp_bar.presentation_rate = rate


## 数值、头像和装饰分别绘制。切换回合只更新圆环内的图，不移动点击区域。
class PortraitRing extends Range:
	var texture: Texture2D
	var large := false
	var active := false
	var emphasis := 0.0
	var painted_ratio := 1.0
	var healing := 0.0
	var _tween: Tween
	var _initialized := false
	var presentation_rate := 1.0:
		set(rate):
			presentation_rate = rate
			if _tween != null and _tween.is_valid():
				_tween.set_speed_scale(rate)

	func present(color: Color, current: bool, hp: int, maximum: int, offline: bool) -> void:
		max_value = maxi(1, maximum)
		value = hp
		painted_ratio = ratio
		healing = 0.0
		texture = Sprites.map_portrait(color, false, offline)
		if not _initialized:
			_initialized = true
			emphasis = 1.0 if current else 0.0
		elif active != current:
			if _tween != null:
				_tween.kill()
			_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_tween.set_speed_scale(presentation_rate)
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
		var radius := 33.0 if large else 28.0
		var half := radius - 4.0
		draw_circle(center, half, Palette.INK)
		draw_texture_rect(texture, Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2), false)
		# 本席下沿给生命数字留空，其他旅者仅显示完整血环。
		var start := PI * 0.75 if large else -PI * 0.5
		var span := PI * 1.5 if large else TAU
		draw_arc(center, radius, start, start + span, 80, Palette.MAP_HP_TRACK, 4, true)
		if painted_ratio > 0:
			var ink := Palette.MAP_HP_LOW if ratio <= 0.25 else Palette.MAP_HP
			draw_arc(center, radius, start, start + span * painted_ratio, 80, ink.lerp(Palette.HEALING, healing), 4, true)
		if emphasis > 0.0:
			var r := 40.0 if large else 32.0
			draw_arc(center, r, 0, TAU, 80, Color(Palette.GOLD, 0.18 * emphasis), 4, true)
			draw_arc(center, r, 0, TAU, 80, Color(Palette.GOLD_BRIGHT, emphasis), 2, true)


class ProgressIcons extends Control:
	var progress: StageProgress

	func present(value: StageProgress) -> void:
		progress = value
		custom_minimum_size = Vector2(16 if progress.has_key else progress.target * 12, 16)
		visible = custom_minimum_size.x > 0
		queue_redraw()

	func _draw() -> void:
		if progress.has_key:
			draw_texture(Sprites.scaled("key", 12), Vector2(2, 2))
			return
		for i in progress.target:
			var filled := i < progress.laps
			for y in 5:
				var inset := absi(2 - y)
				var row := Rect2(i * 12 + inset * 2, 3 + y * 2, 10 - inset * 4, 2)
				draw_rect(row, Palette.GOLD_BRIGHT if filled else Palette.GOLD)
				if not filled and y in [1, 2, 3]:
					draw_rect(Rect2(row.position + Vector2(2, 0), row.size - Vector2(4, 0)), Palette.INK)


## 数字和图标的提示由外层按钮提供，点击这些区域仍能展开或打开档案。
class StatButton extends Button:
	func _stat_hint(point: Vector2, attack: Label, defense: Label) -> String:
		for number: Label in [attack, defense]:
			if number.is_visible_in_tree() and number.get_global_rect().grow_side(SIDE_LEFT, 16).has_point(global_position + point):
				return number.tooltip_text
		return tooltip_text


class PlayerCard extends StatButton:
	const CARD_SIZE := Vector2(210, 88)
	const SLOT := 68
	var hp_bar := PortraitRing.new()
	var rank_label := Label.new()
	var hp_text := Label.new()
	var name_label := Label.new()
	var progress_icons := ProgressIcons.new()
	var focus_hint := Label.new()
	var attack_value := Label.new()
	var defense_value := Label.new()
	var gold_value := Label.new()
	var effect_line := Label.new()
	var _info := VBoxContainer.new()
	var _header := HBoxContainer.new()

	func _get_tooltip(at_position: Vector2) -> String:
		return _stat_hint(at_position, attack_value, defense_value)

	func _init() -> void:
		Palette.style_map_button(self)
		hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp_bar.focus_mode = Control.FOCUS_NONE
		add_child(hp_bar)
		hp_text.position = Vector2(0, 62)
		hp_text.size = Vector2(88, 16)
		hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hp_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Palette.apply_text_outline(hp_text, 1)
		hp_bar.add_child(hp_text)
		rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rank_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rank_label.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
		rank_label.add_theme_stylebox_override("normal", Palette.pixel_box(Palette.INK, Palette.GOLD, 2))
		add_child(rank_label)
		_info.size = Vector2(118, 48)
		_info.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		_info.add_theme_constant_override("separation", 7)
		add_child(_info)
		_header.add_theme_constant_override("separation", 2)
		_info.add_child(_header)
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		Palette.apply_text_shadow(name_label, 1)
		_header.add_child(name_label)
		_header.add_child(progress_icons)
		_info.position = Vector2(91, 22)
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
		focus_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_hint.add_theme_stylebox_override("normal", Palette.pixel_box(Palette.TOOLTIP_BG, Palette.BORDER_WARM, 6))
		focus_hint.hide()
		add_child(focus_hint)
		focus_entered.connect(func() -> void: focus_hint.visible = not is_hovered() and not focus_hint.text.is_empty())
		focus_exited.connect(focus_hint.hide)
		pressed.connect(focus_hint.hide)

	func place_at(local: bool, slot: int) -> void:
		hp_bar.large = local
		hp_text.visible = local
		_info.visible = local
		size = CARD_SIZE if local else Vector2.ONE * SLOT
		hp_bar.size = Vector2.ONE * size.y
		effect_line.size = Vector2(_info.size.x, 18)
		set_anchors_preset(PRESET_BOTTOM_LEFT if local else PRESET_TOP_LEFT)
		position = Vector2(10, get_parent_control().size.y - size.y - 8) if local else Vector2(12 + slot * SLOT, 4)
		focus_hint.position = Vector2(0, -28 if local else SLOT)

	func update_player(player: Dictionary, derived: Dictionary, active: bool, offline: bool, pending: Array, progress: StageProgress, playing: bool, rank := 0) -> void:
		var color := Color.from_string(player.get("color", ""), Palette.ROSTER_PLAYER_FALLBACK)
		var player_name: String = player.get("name", player.id)
		name_label.text = player_name
		name_label.add_theme_color_override("font_color", color.lightened(0.25))
		progress_icons.present(progress)
		var width := name_label.get_theme_font("font").get_string_size(player_name, HORIZONTAL_ALIGNMENT_LEFT, -1, Palette.FONT_SIZE).x
		name_label.custom_minimum_size.x = minf(width, _info.size.x - progress_icons.custom_minimum_size.x - 2)
		focus_hint.text = progress.hint
		focus_hint.reset_size()
		var hp := Visual.visual_hp(player, pending)
		var maximum := Visual.visual_max_hp(player, pending)
		hp_bar.present(color, active and rank == 0, hp, maximum, offline)
		rank_label.visible = rank > 0
		if rank > 0:
			rank_label.text = "冠军" if rank == 1 else "第 %d 名" % rank
			rank_label.position = Vector2(18, 0) if hp_bar.large else Vector2(8, 47)
			rank_label.size = Vector2(52, 18)
		hp_text.text = "%d/%d" % [hp, maximum]
		hp_text.add_theme_color_override("font_color", Palette.DANGER if hp_bar.ratio <= 0.25 else Palette.TEXT)
		var stats := TravelerStats.new(player, pending)
		var attack := stats.describe("attack", derived.get("attack", -1))
		var defense := stats.describe("defense", derived.get("defense", -1))
		attack_value.text = str(attack.value)
		defense_value.text = str(defense.value)
		attack_value.tooltip_text = attack.hint
		defense_value.tooltip_text = defense.hint
		gold_value.text = str(int(Visual.visual_gold(player, pending)))
		var status := "掉线" if offline else ("行动中" if active else "待机")
		if rank > 0:
			status = rank_label.text + (" · 已离开" if offline else " · 已登顶")
		tooltip_text = "%s · %s\n%s\nHP %s · 攻 %s · 防 %s · 金币 %s" % [
			player_name, status, progress.hint, hp_text.text, attack_value.text, defense_value.text, gold_value.text]
		tooltip_text += "\n" + attack.summary + "\n" + defense.summary
		for number: Label in [attack_value, defense_value, gold_value, hp_text, effect_line]:
			number.modulate = Color.WHITE
		# 这些状态没有单独的生效事件，等本次结算播完再展示，避免透露落点。
		var effects := PackedStringArray() if playing else _conditions(player, stats.held_attack_penalty)
		effect_line.visible = hp_bar.large and not effects.is_empty()
		effect_line.text = ""
		if not effects.is_empty():
			effect_line.text = effects[0] + (" +%d" % (effects.size() - 1) if effects.size() > 1 else "")
			effect_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			effect_line.position = Vector2(_info.position.x, 66)
			effect_line.add_theme_color_override("font_color", Palette.DANGER)
			tooltip_text += "\n" + "\n".join(effects)
		accessibility_name = ("本席 · " if hp_bar.large else "") + tooltip_text
		accessibility_description = "展开旅者信息"

	func _conditions(player: Dictionary, weakness: int) -> PackedStringArray:
		var hints := PackedStringArray()
		if player.has("skipNextMovement"):
			hints.append("跳过下次移动骰")
		if weakness:
			hints.append("虚弱 · 攻击 −%d" % weakness)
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
				if gain > 0 and hp_bar.large:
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


## 整张信息卡都是进入档案的按钮。只复用头像上已公开、已播到的数据。
class TravelerInfo extends StatButton:
	var title := Label.new()
	var life := Label.new()
	var gold := Label.new()
	var attack := Label.new()
	var defense := Label.new()
	var task := Label.new()

	func _get_tooltip(at_position: Vector2) -> String:
		return _stat_hint(at_position, attack, defense)

	func _init() -> void:
		size = Vector2(156, 74)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for style: String in ["normal", "hover", "pressed"]:
			var line := Palette.BORDER_WARM if style == "normal" else Palette.GOLD
			add_theme_stylebox_override(style, Palette.pixel_box(Palette.PANEL if style != "pressed" else Palette.WOOD, line, 4))
		var link := Label.new()
		link.text = "档案 ▶"
		link.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
		_label(title, 8, 6, 94)
		_label(link, 108, 6, 42)
		_label(task, 8, 52, 142)
		task.add_theme_color_override("font_color", Palette.GOLD)
		for item: Array in [["heart", life, 8, 22], ["coin", gold, 82, 22],
				["sword", attack, 8, 37], ["shield", defense, 82, 37]]:
			var icon := Sprites.icon(Sprites.scaled(item[0], 12))
			icon.position = Vector2(item[2], item[3] + 2)
			add_child(icon)
			_label(item[1], item[2] + 16, item[3], 54)
		hide()

	func _label(label: Label, x: int, y: int, width: int) -> void:
		label.position = Vector2(x, y)
		label.size = Vector2(width, 16)
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)

	func present(card: PlayerCard, count: int) -> void:
		var local := card.hp_bar.large
		set_anchors_preset(PRESET_BOTTOM_LEFT if local else PRESET_TOP_LEFT)
		position = card.position + Vector2(88, 7) if local else Vector2(20 + (count - 1) * PlayerCard.SLOT, 4)
		title.text = card.name_label.text
		title.add_theme_color_override("font_color", card.name_label.get_theme_color("font_color"))
		life.text = card.hp_text.text
		life.add_theme_color_override("font_color", card.hp_text.get_theme_color("font_color"))
		attack.text = card.attack_value.text
		defense.text = card.defense_value.text
		attack.tooltip_text = card.attack_value.tooltip_text
		defense.tooltip_text = card.defense_value.tooltip_text
		gold.text = card.gold_value.text
		task.text = card.progress_icons.progress.short_hint
		tooltip_text = "查看旅者档案 · " + card.tooltip_text
		accessibility_name = "查看旅者档案 · " + card.accessibility_name
		show()


func reset_seating() -> void:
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
	hand_count.tooltip_text = "常驻卷轴 / 手牌上限，战斗临时牌不占位置"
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
	var dealing := playing and (playback.queue.preparing_deal() or playback.queue.is_dealing())
	if not dealing or viewer != _hand_owner:
		deal.finish()
	var players: Dictionary = state.get("players", {})
	var order: Array = state.get("turnOrder", [])
	var active: String = state.get("activePlayerId", "")
	var unavailable: Array = state.get("unavailablePlayerIds", [])
	# turnOrder 是先攻顺序。头像按座号排列，行动人、调试目标和预览地区不影响位置。
	var others := order.duplicate()
	others.erase(viewer)
	others.sort()
	_trade_reasons.clear()
	if viewer == active and state.phase.kind in ["awaitingRoll", "turnComplete"] and not playing:
		for id: String in others:
			_trade_reasons[id] = Trading.start_error(state, viewer, id)
	if _event.get("type") == "scrollTargeted":
		target_cast.present(_event, players)
	else:
		target_cast.hide()
	# 战斗卷轴只在战场亮牌，旁观者收起战场后仍可查看棋盘上的旅者。
	var map_cast := _event.has("castCards") and playback.lingering_battle.is_empty()
	var locked: bool = dealing or map_cast or target_cast.visible or state.phase.kind == "scrollTargetChoice" \
		or (_event.get("type") in Visual.MAP_ROLL_TYPES and _event.get("playerId") == viewer)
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
		var player: Dictionary = players[id]
		var tile := Visual.visual_position(player, pending)
		var region := {}
		for area: Dictionary in state.get("map", {}).get("regions", []):
			if tile >= int(area.startIndex) and tile <= int(area.endIndex):
				region = area
				break
		var derived: Dictionary = state.get("playerDerived", {}).get(id, {})
		card.update_player(player, derived, id == active, id in unavailable, pending, StageProgress.new(region, player), playing,
			state.get("finishOrder", []).find(id) + 1)
		card.disabled = locked
		if card.get_index() != index:
			players_list.move_child(card, index)

	_sync_info()
	hand_list.modulate.a = 1.0
	if map_cast and _cards.has(_event.playerId):
		cast.sync(state, viewer, playback, hand_list, _buttons, {_event.playerId: _cards[_event.playerId].hp_bar})
	else:
		cast.clear()
	_update_hand(state, viewer, playing, pending, dealing)
	if playing:
		animate(playback.queue.progress())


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
	if _cards.has(id):
		_cards[id].animate_event(_event, progress)


func finish_handoff() -> void:
	for card: PlayerCard in _cards.values():
		card.hp_bar.finish_handoff()


func _update_hand(state: Dictionary, viewer: String, playing: bool, pending: Array, dealing: bool) -> void:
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
	_direct_actions.clear()
	_details.clear()
	var present := {}
	var single: bool = dealing and _event.type == "scrollGranted"
	# 交接、单抽、轮到本席的旁白连续播放，保持同一套明暗，结束后再开放操作。
	var handing_off: bool = playing and state.get("lastEvents", []).any(func(ev: Dictionary) -> bool: return ev.type == "turnStarted")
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
		button.disabled = dealing or cast.visible or target_cast.visible or handing_off or hidden or state.phase.kind == "scrollTargetChoice"
		if not hidden:
			var info := Catalog.scroll_info(kind)
			var reason := MapUse.disabled_reason(state, viewer, id, info, playing and not dealing and not handing_off)
			var use := MapUse.new(id, info)
			_direct_actions[id] = use.action if reason.is_empty() and use.mode == MapUse.Mode.DIRECT else {}
			var hint := reason
			if hint.is_empty():
				hint = "点击后在地图选择落点" if use.mode == MapUse.Mode.PICK_TILE else "立即使用"
				if info.mapConfig == "placeTrap":
					hint = "点击选格放置 · 不消耗移动"
			button.tooltip_text = hint
			button.show_card(info, reason.is_empty(), kind)
			if dealing and (not single or id == _event.instanceId):
				dealt_cards.append(button)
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
		permanent += int(not scroll.get("temporary", false))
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

	if dealing:
		var recipient: Control = null
		if single and viewer != _event.playerId:
			recipient = _cards[_event.playerId].hp_bar
		elif single and not dealt_cards.is_empty():
			hand_list.show_newest_card()
		deal.prepare(hand_list, dealt_cards, recipient, _event.get("kind", ""))
		if not _peeked.is_empty():
			_unpeek(_peeked)
	elif not _peeked.is_empty():
		card_peeked.emit(_details.get(_peeked, ""))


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
