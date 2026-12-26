extends Control

## 地图和战斗共用的亮牌层。所有位置由事件进度计算，不另开定时器或提交操作。
const Card = preload("res://scripts/client/ui/common/scroll_card.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Queue = preload("res://scripts/client/playback/event_queue.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Ornament = preload("res://scripts/client/ui/effects/cast_ornament.gd")
const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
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
var _ornaments: Array[Ornament] = []
var _trails: Array[PackedVector2Array] = []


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
		_trails.append(PackedVector2Array())
		var effect := Label.new()
		_label(effect)
		effect.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		effects.append(effect)
	_label(caster)
	caster.add_theme_font_size_override("font_size", 24)
	caster.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	resized.connect(layout_cards)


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
	_ornaments.clear()
	badges.clear()
	_viewer = ""
	caster.text = ""
	for i in cards.size():
		_trails[i].clear()
		cards[i].hide()
		effects[i].text = ""


## 防御性检查只影响显示。隐藏事件即使意外带着牌名，也不能通过侧栏或历史缩略图暴露。
static func public_batch(event: Dictionary) -> bool:
	if event.get("hidden", false) or not event.has("castCards") or event.castCards.is_empty():
		return false
	for card: Dictionary in event.castCards:
		if card.get("hidden", false) or card.get("kind", "").is_empty():
			return false
	return true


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
	var batch: Array = current.castCards if public_batch(current) else []
	_ornaments.clear()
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
			_ornaments.append(Ornament.new(info, batch[i].get("type") == "trapTriggered"))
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
		_accent = Palette.player_color(player, Palette.GOLD).lightened(0.22)
		caster.add_theme_color_override("font_color", _accent)


func remember_origins(state: Dictionary, hand: Control, buttons: Dictionary) -> void:
	if not hand.is_visible_in_tree() or buttons.is_empty():
		return
	for ev: Dictionary in state.get("lastEvents", []):
		if ev.type != "scrollConsumed" or ev.get("hidden", false) or ev.get("playerId") != _viewer:
			continue
		var id: String = ev.get("instanceId", "")
		var button := buttons.get(id) as Card
		if button != null and button.visible and hand.get_global_rect().has_point(button.get_global_rect().get_center()):
			_origins[id] = (button.face.get_global_rect().get_center() - global_position) / size.max(Vector2.ONE)


func _effect_text(kind: String, info: Dictionary, state: Dictionary, playback: Playback, cast: Dictionary = {}) -> String:
	var context := {"battle":_battle}
	if info.get("mapConfig") == "placeTrap":
		if cast.get("type") == "trapTriggered":
			context.trapEffect = Catalog.trap_effect(info)
		else:
			for ev: Dictionary in playback.queue.pending_events():
				if ev.type == "trapPlaced" and not ev.get("hidden", false) and ev.kind == kind:
					context.trapIndex = ev.tileIndex
					context.landing = state.map.tiles[ev.tileIndex].label
					break
	elif not _battle and info.get("group") == "movement":
		for ev: Dictionary in playback.queue.pending_events():
			if ev.type == "playerMoved" and ev.playerId == _event.playerId:
				context.landing = state.map.tiles[int(ev.to)].label
				break
	var owner: Dictionary = state.get("players", {}).get(cast.get("playerId", ""), {})
	var equipment: Array = owner.get("equipment", [])
	if _battle and not equipment.is_empty():
		# 致胜一击的快照可能已穿上战利品。亮牌时只计算当时已经入手的装备。
		var pending := playback.queue.pending_events()
		equipment = equipment.filter(func(item): return Playback.Visual.is_revealed(item.get("instanceId", ""), pending))
	return Catalog.cast_summary(kind, info, context, equipment)


## 从当前回合已经播完的事件还原，长帧跨牌、重复广播都不会增减张数。
func _collect_badges(seen: Array, before: int) -> void:
	badges.clear()
	for i in range(seen.size() - 1, -1, -1):
		var ev: Dictionary = seen[i]
		if int(ev.id) >= before:
			continue
		if ev.type in ["battleStarted", "battleRoundAdvanced", "battleEnded", "initiativeRolled", "initiativeGranted"]:
			break
		if public_batch(ev) and _actors.has(ev.playerId):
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
	layout_cards()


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


func layout_cards() -> void:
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
	var compact := (count == 3 and size.x < 1200) or (_arena == "dragon" and count == 1)
	var spacing := 136.0 if compact else SPACING
	if _arena == "dragon":
		# 单张牌放在剑尖和龙头之间，多张牌排在下颌下方。
		var hero := _actors.get(_event.playerId) as Control
		var right := hero.get_global_rect().end.x - global_position.x if hero else size.x * 0.25
		center.x = roundf(right + (64.0 if count == 1 else 7 + spacing * count * 0.5))
		center.y = roundf(size.y * (0.51 if count == 1 else 0.64))
	elif _arena == "frostFang":
		center.x = roundf(size.x * (0.28 if count == 1 else 0.22))
		if compact:
			center.y -= 16
	caster.size = Vector2(320 if _battle else 228, 38)
	caster.position = center + (Vector2(-160, -125 if compact else -148) if _battle else Vector2(-7, -47))
	if _arena == "dragon":
		caster.position.x -= spacing * (count - 1) * 0.5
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
		var target := center + Vector2(offset * spacing if _battle else -150, 0)
		var pos := _arc(start, target, flight)
		var trail := PackedVector2Array()
		if age > 0 and age < 295:
			for sample in range(4, -1, -1):
				var t := clampf((age - sample * 24) / 235.0, 0, 1)
				var point := _arc(start, target, 1.0 - pow(1.0 - t, 3)).round()
				if trail.is_empty() or trail[-1] != point:
					trail.append(point)
		_trails[i] = trail
		var end := _dock(ev.playerId) + Vector2(offset * BADGE_STEP, 0) if _battle else target - Vector2(0, 35)
		var card := cards[i]
		card.position = pos.lerp(end, leaving).round() - HALF
		var zoom := lerpf(0.5 if local else 0.18, 0.75 if compact else 1.0, flight) + 0.04 * sin(PI * smoothstep(125, 260, age))
		card.scale = Vector2.ONE * lerpf(zoom, 0.32 if _battle else 0.12, leaving)
		card.modulate.a = 1.0 - (smoothstep(0.85, 1.0, leaving) if _battle else leaving)
		var label := effects[i]
		var line := target + Vector2(0, 101 if compact else 125) if _battle else center + Vector2(107, 18)
		label.position = (line - label.size * 0.5).round()
		label.modulate.a = smoothstep(130, 260, age) * (1.0 - leaving)


static func _arc(start: Vector2, target: Vector2, t: float) -> Vector2:
	return start.lerp(target, t) - Vector2(0, sin(PI * t) * 40)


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
		for i in _ornaments.size():
			var style := _ornaments[i]
			var trail := _trails[i]
			for j in range(1, trail.size()):
				draw_line(trail[j - 1], trail[j], Color(style.tint, _fade * 0.13 * j), 2 * j)
			style.paint(self, cards[i].position + HALF, (HALF * cards[i].scale).round(),
				_elapsed - i * Queue.CAST_STAGGER_MS, _fade, i, _event.castCount)
	for id: String in badges:
		_draw_badges(id, badges[id])


func _draw_badges(id: String, kinds: Array) -> void:
	var count := mini(Queue.CAST_BATCH, kinds.size())
	var origin := _dock(id) - Vector2(BADGE_STEP * (count - 1) * 0.5, 0)
	for i in count:
		var kind: String = kinds[kinds.size() - count + i]
		var info := Catalog.scroll_info(kind)
		var edge: Color = Palette.RARITY_LINE.get(info.get("rarity"), Palette.GOLD)
		var point := origin + Vector2(i * BADGE_STEP, 0)
		var frame := Rect2(point - Vector2(23, 30), Vector2(46, 46))
		draw_rect(frame, edge)
		draw_texture_rect(Sprites.scroll_art(kind, info.get("category", "")), Rect2(point - Vector2(21, 28), Vector2(42, 42)), false)
		RarityMark.draw_frame(self, frame, info.get("rarity", ""), true)
		draw_rect(Rect2(point + Vector2(-33, 16), Vector2(66, 18)), Palette.INK)
		draw_string(Palette.FONT, point + Vector2(-33, 29), info.get("name", kind), HORIZONTAL_ALIGNMENT_CENTER, 66, 12, Palette.TEXT)
	if kinds.size() > count:
		draw_string(Palette.FONT, origin + Vector2(-58, 0), "+%d" % (kinds.size() - count), HORIZONTAL_ALIGNMENT_RIGHT, 32, 12, Palette.GOLD)
