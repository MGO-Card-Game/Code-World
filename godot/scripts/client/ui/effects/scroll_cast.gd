extends Control

## 地图和战斗共用的亮牌层。所有位置由事件进度计算，不另开定时器或提交操作。
const Card = preload("res://scripts/client/ui/common/scroll_card.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Queue = preload("res://scripts/client/playback/event_queue.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const HALF := Card.CARD_SIZE
const SPACING := 170.0
const BADGE_STEP := 70.0

var cards: Array[Card] = []
var effects: Array[Label] = []
var caster := Label.new()
var badges := {}
var _actors := {}
var _origins := {}
var _event: Dictionary = {}
var _viewer := ""
var _battle := false
var _arena := ""
var _accent := Palette.GOLD
var _elapsed := 0.0
var _fade := 0.0


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	texture_filter = TEXTURE_FILTER_NEAREST
	for i in Queue.CAST_BATCH:
		var card := Card.new(2)
		card.pivot_offset = HALF
		card.focus_mode = FOCUS_NONE
		card.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(card)
		cards.append(card)
		var effect := Label.new()
		_label(effect)
		effect.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		effects.append(effect)
	_label(caster)
	caster.add_theme_font_size_override("font_size", 24)
	caster.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	resized.connect(_layout)


func _label(label: Label) -> void:
	add_child(label)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.clip_text = true
	Palette.apply_text_outline(label, 2)


func clear() -> void:
	hide()
	_event = {}
	_actors = {}
	_origins.clear()
	badges.clear()
	_viewer = ""
	caster.text = ""
	for i in cards.size():
		cards[i].hide()
		effects[i].text = ""


## 在真实手牌按钮被移除前，记录本席可见牌的起点。跨页或已交接的牌从公共位置入场。
func sync(state: Dictionary, viewer: String, playback: Playback, hand: Control, buttons: Dictionary,
		actors: Dictionary, battle := false, arena := "") -> void:
	var current := playback.queue.current_event()
	if current.is_empty() or current.type in ["battleStarted", "battleEnded", "battleRoundAdvanced", "initiativeRolled", "initiativeGranted"]:
		clear()
		return
	if viewer != _viewer:
		clear()
	_viewer = viewer
	_actors = actors
	_battle = battle
	_arena = arena
	var batch: Array = current.get("castCards", [])
	remember_origins(state, hand, buttons)
	_event = current if not batch.is_empty() else {}
	if battle:
		_collect_badges(playback.queue.seen_events(), int(current.id if batch.is_empty() else batch[0].id))
	visible = not batch.is_empty() or not badges.is_empty()
	caster.visible = not batch.is_empty()
	for i in cards.size():
		cards[i].visible = i < batch.size()
		effects[i].visible = i < batch.size()
		if i < batch.size():
			var kind: String = batch[i].kind
			var info := Catalog.scroll_info(kind)
			cards[i].show_card(info, true, kind)
			var text := _effect_text(kind, info, state, playback, batch[i])
			effects[i].text = text
			var width := 126 if current.castCount == 3 else (158 if battle else 246)
			var large := Palette.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x <= width
			effects[i].add_theme_font_size_override("font_size", 24 if large else 12)
			effects[i].size = Vector2(width, 58)
	if not batch.is_empty():
		var player: Dictionary = state.players.get(current.playerId, {})
		caster.text = player.get("name", "旅者")
		if current.type == "trapTriggered":
			caster.text = "踩中 · " + caster.text
		var font_size := 24
		if not battle and Palette.FONT.get_string_size(caster.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > 228:
			font_size = 12
		caster.add_theme_font_size_override("font_size", font_size)
		_accent = Color.from_string(player.get("color", ""), Palette.GOLD).lightened(0.22)
		caster.add_theme_color_override("font_color", _accent)


func remember_origins(state: Dictionary, hand: Control, buttons: Dictionary) -> void:
	if not hand.is_visible_in_tree() or buttons.is_empty():
		return
	for ev: Dictionary in state.get("lastEvents", []):
		if ev.type != "scrollConsumed" or ev.get("playerId") != _viewer:
			continue
		var id: String = ev.get("instanceId", "")
		var button := buttons.get(id) as Card
		if button != null and button.visible and hand.get_global_rect().has_point(button.get_global_rect().get_center()):
			_origins[id] = (button.face.get_global_rect().get_center() - global_position) / size.max(Vector2.ONE)


func _effect_text(kind: String, info: Dictionary, state: Dictionary, playback: Playback, cast: Dictionary = {}) -> String:
	if info.get("mapConfig") == "placeTrap":
		if cast.get("type") == "trapTriggered":
			return Catalog.trap_effect(info).replace("。", "\n")
		for ev: Dictionary in playback.queue.pending_events():
			if ev.type == "trapPlaced" and ev.kind == kind:
				return "放在第 %d 格 · %s" % [ev.tileIndex, state.map.tiles[ev.tileIndex].label]
	if not _battle and info.get("group") == "movement":
		for ev: Dictionary in playback.queue.pending_events():
			if ev.type == "playerMoved" and ev.playerId == _event.playerId:
				var tile: Dictionary = state.map.tiles[int(ev.to)]
				var verb := "传送至" if "skipsPath" in info.get("keywords", []) else "前往"
				return verb + str(tile.label)
	# 三张同时亮牌时每张只有 126 像素，跨阶段代价按当前场景显示。
	var rules: Array = Rules.load_rules().scrolls.get(kind, {}).get("effects", [])
	if info.get("forfeitsMovement", false):
		var cost := "跳过下次移动骰" if _battle else "放弃本回合的移动骰"
		return "恢复 %d 点生命，%s" % [rules[0].amount, cost]
	if rules.size() == 2 and rules[0].type == "heal" and rules[1].type == "dieSidesBonus":
		var role := "攻击" if info.category == "attack" else "防御"
		return "恢复 %d 点生命\n本回合%s骰上限 +%d" % [rules[0].amount, role, rules[1].value]
	if rules.size() == 2 and rules[0].type == "dieSidesBonus" and rules[1].type == "postRoundSelfHpLoss":
		return "本次骰子上限 +%d\n轮末若战斗继续\n自损 %d 点生命" % [rules[0].value, rules[1].amount]
	if rules.size() == 2 and rules[0].type == "extraDice" and rules[1].type == "bonusDamageOnMaxRoll":
		return "攻击骰 +%d 颗\n任一骰掷出最高面\n额外伤害 +%d（一次）" % [rules[0].count, rules[1].amount]
	if rules.size() == 2 and rules[0].type == "maxRoll" and rules[1].type == "flatBonus":
		return "攻击或防御 +%d\n首颗骰取最高面" % rules[1].value
	if rules.size() == 1:
		var rule: Dictionary = rules[0]
		match rule.type:
			"heal": return "恢复 %d 点生命" % rule.amount
			"rollTwice": return "每颗骰取高，黑铁巨剑仍取低" if "takeLow" in info.keywords else "每颗骰取高"
			"extraDice": return "多掷 %d 颗骰" % rule.count
			"minimumRoll": return "每颗骰保底 %d" % rule.value
			"fixedRoll": return "首颗骰定点 %d" % rule.value
			"maxRoll": return "首颗骰取最高面"
			"damageReduction": return "攻防伤害 −%d" % rule.amount
			"directDamage", "preRollDamage": return "%s %d" % [Catalog.keyword_info(rule.type).label, rule.amount]
			"weaponThrow":
				var player: Dictionary = state.get("players", {}).get(cast.get("playerId", ""), {})
				var hit := Catalog.Progress.weapon_throw(player, rule, Rules.load_rules())
				if hit.is_empty():
					return "需装备武器"
				return "%s · %s\n直接伤害 %d，保留武器" % [Catalog.equipment_info(hit.kind).name, hit.rarity, hit.amount]
			"mutualHpLoss": return "双方各扣 %d 点生命" % rule.amount
			"dieSides": return "基础面数改为 %d" % rule.sides
			"targetPlayer":
				match rule.apply.type:
					"pushBack": return "后退 %d 格，触发落点" % rule.apply.distance
					"forceDiscardScroll": return "令对手弃一张牌"
					"stealRandomScroll": return "随机抽取对手一张牌"
					"swapPositions": return "与对手交换位置"
					"startPvpBattle": return "向对手发起决斗"
					"stealGold": return "抢走对手 %d 金币" % rule.apply.amount
	var text: String = info.get("description", "")
	return text.replace("\n", "").trim_prefix("本次").trim_suffix("。")


## 从当前回合已经播完的事件还原，长帧跨牌、重复广播都不会增减张数。
func _collect_badges(seen: Array, before: int) -> void:
	badges.clear()
	for i in range(seen.size() - 1, -1, -1):
		var ev: Dictionary = seen[i]
		if int(ev.id) >= before:
			continue
		if ev.type in ["battleStarted", "battleRoundAdvanced", "battleEnded", "initiativeRolled", "initiativeGranted"]:
			break
		if ev.has("castCards") and _actors.has(ev.playerId):
			if not badges.has(ev.playerId):
				badges[ev.playerId] = []
			badges[ev.playerId].push_front(ev.kind)


func animate(progress: float) -> void:
	if not visible:
		return
	if not _event.is_empty():
		var n: int = _event.castCards.size()
		var duration := Queue.CAST_MS if n == _event.castCount else Queue.CAST_STAGGER_MS
		_elapsed = (n - 1) * Queue.CAST_STAGGER_MS + duration * progress
	_layout()


func _actor_center(id: String) -> Vector2:
	var actor := _actors.get(id) as Control
	if actor == null:
		return size * 0.5
	return actor.get_global_rect().get_center() - global_position


func _dock(id: String) -> Vector2:
	if _arena == "dragon":
		# 旅者突刺会横跨战场，缩略图固定在首领血条下面。
		return Vector2(136, 116)
	if _arena == "frostFang":
		return Vector2(size.x * 0.17, size.y - 72).round()
	return Vector2(clampf(_actor_center(id).x, 130, size.x - 130), minf(92, size.y * 0.155)).round()


func _layout() -> void:
	if not visible:
		return
	queue_redraw()
	if _event.is_empty():
		return
	var count: int = _event.castCount
	var tail := _elapsed - (count - 1) * Queue.CAST_STAGGER_MS
	var leaving := smoothstep(690.0, float(Queue.CAST_MS), tail)
	_fade = smoothstep(0.0, 160.0, _elapsed) * (1.0 - leaving)
	var center := (size * Vector2(0.5, 0.43 if _battle else 0.46)).round()
	# 首领和旅者上下对峙，中轴留给立绘与生命条。最小画布的三张牌用 1.5 倍。
	var compact := count == 3 and size.x < 1200
	if _arena == "dragon":
		# 从旅者剑尖右侧向外排牌。多牌时降低牌组，不盖住右上方的龙眼。
		var hero := _actors.get(_event.playerId) as Control
		var right := hero.get_global_rect().end.x - global_position.x if hero else size.x * 0.25
		var space := 136.0 if compact else SPACING
		center.x = roundf(maxf(size.x * 0.32, right + 7 + space * count * 0.5))
		center.y = roundf(size.y * (0.43 if count == 1 else 0.51))
	elif _arena == "frostFang":
		center.x = roundf(size.x * (0.28 if count == 1 else 0.22))
		if compact:
			center.y -= 16
	caster.size = Vector2(320 if _battle else 228, 38)
	caster.position = center + (Vector2(-160, -125 if compact else -148) if _battle else Vector2(-27, -47))
	caster.modulate.a = smoothstep(95.0, 230.0, _elapsed) * (1.0 - leaving)
	for i: int in _event.castCards.size():
		var ev: Dictionary = _event.castCards[i]
		var age := _elapsed - i * Queue.CAST_STAGGER_MS
		var flight := 1.0 - pow(1.0 - clampf(age / 235.0, 0, 1), 3)
		var local: bool = ev.playerId == _viewer
		var start := _actor_center(ev.playerId)
		if local and ev.type != "trapTriggered":
			start = _origins.get(ev.get("instanceId", ""), Vector2(0.5, 0.9)) * size
		var offset := i - (count - 1) * 0.5
		var spacing := 136.0 if compact else SPACING
		var target := center + Vector2(offset * spacing if _battle else -119, 0)
		var pos := start.lerp(target, flight) - Vector2(0, sin(PI * flight) * 40)
		var end := _dock(ev.playerId) + Vector2(offset * BADGE_STEP, 0) if _battle else target - Vector2(0, 35)
		var card := cards[i]
		card.position = pos.lerp(end, leaving).round() - HALF
		var zoom := lerpf(0.5 if local else 0.18, 0.75 if compact else 1.0, flight) + 0.04 * sin(PI * smoothstep(125, 260, age))
		card.scale = Vector2.ONE * lerpf(zoom, 0.32 if _battle else 0.12, leaving)
		card.modulate.a = 1.0 - (smoothstep(0.85, 1.0, leaving) if _battle else leaving)
		var label := effects[i]
		var line := target + Vector2(0, 101 if compact else 125) if _battle else center + Vector2(87, 18)
		label.position = (line - label.size * 0.5).round()
		label.modulate.a = smoothstep(130, 260, age) * (1.0 - leaving)


func _draw() -> void:
	if not _event.is_empty():
		draw_rect(Rect2(Vector2.ZERO, size), Color(Palette.INK, 0.52 * _fade))
		var heading := caster.get_rect().get_center()
		var extent := minf(caster.size.x * 0.5, Palette.FONT.get_string_size(caster.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x * 0.5)
		for direction in [-1, 1]:
			var dot := heading + Vector2(direction * (extent + 12), 0)
			var tint := Color(_accent, caster.modulate.a)
			draw_rect(Rect2(dot - Vector2(3, 3), Vector2(6, 6)), tint)
			draw_line(dot + Vector2(8 * direction, 0), dot + Vector2(32 * direction, 0), tint, 2)
		for i in _event.castCards.size():
			_frame(cards[i], _elapsed - i * Queue.CAST_STAGGER_MS)
	for id: String in badges:
		_draw_badges(id, badges[id])


func _frame(card: Card, age: float) -> void:
	var center := card.position + HALF
	var half := (HALF * card.scale + Vector2(6, 6)).round()
	var tint := Color(Palette.GOLD_BRIGHT, _fade)
	for x in [-1, 1]:
		for y in [-1, 1]:
			var corner := center + half * Vector2(x, y)
			draw_line(corner, corner - Vector2(x * 15, 0), tint, 3)
			draw_line(corner, corner - Vector2(0, y * 15), tint, 3)
	for j in 12:
		var phase := fposmod(age / 620.0 + j * 0.618, 1.0)
		var point := center + Vector2.from_angle(j * 2.4) * (half + Vector2(14, 14)) - Vector2(0, 20 * phase)
		var radius := roundf(sin(phase * PI) * 4)
		draw_rect(Rect2(point.round() - Vector2(radius, 1), Vector2(radius * 2, 2)), tint)
		draw_rect(Rect2(point.round() - Vector2(1, radius), Vector2(2, radius * 2)), tint)


func _draw_badges(id: String, kinds: Array) -> void:
	var count := mini(Queue.CAST_BATCH, kinds.size())
	var origin := _dock(id) - Vector2(BADGE_STEP * (count - 1) * 0.5, 0)
	for i in count:
		var kind: String = kinds[kinds.size() - count + i]
		var info := Catalog.scroll_info(kind)
		var edge: Color = Palette.RARITY_LINE.get(info.get("rarity"), Palette.GOLD)
		var point := origin + Vector2(i * BADGE_STEP, 0)
		draw_rect(Rect2(point - Vector2(23, 30), Vector2(46, 46)), edge)
		draw_texture_rect(Sprites.scroll_art(kind, info.get("category", "")), Rect2(point - Vector2(21, 28), Vector2(42, 42)), false)
		draw_rect(Rect2(point + Vector2(-33, 16), Vector2(66, 18)), Palette.INK)
		draw_string(Palette.FONT, point + Vector2(-33, 29), info.get("name", kind), HORIZONTAL_ALIGNMENT_CENTER, 66, 12, Palette.TEXT)
	if kinds.size() > count:
		draw_string(Palette.FONT, origin + Vector2(-58, 0), "+%d" % (kinds.size() - count), HORIZONTAL_ALIGNMENT_RIGHT, 32, 12, Palette.GOLD)
