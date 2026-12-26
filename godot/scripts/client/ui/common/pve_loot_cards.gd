extends GridContainer

## 宝箱通知给出奖励名称，其他来源提供物品 ID。所有座位使用相同的奖励卡面。
const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const ShopArt = preload("res://scripts/client/ui/art/shop_art.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Card = preload("res://scripts/client/ui/common/scroll_card.gd")
const TREASURE_SOURCES := {"treasure": "宝箱收获", "blessing": "宝物猎人", "ambush": "宝箱怪", "warTycoon": "战争财阀"}
const WIDTHS := [0, 356, 256, 244, 192, 150]
const GAP := 16

var _shown: Array = []
var _arrival: Tween
var presentation_rate := 1.0:
	set(rate):
		presentation_rate = rate
		if _arrival != null and _arrival.is_valid():
			_arrival.set_speed_scale(rate)


## 物品本身悬浮在遮罩上，柔光只画在图标和高稀有度卡面背后。
class Light extends Control:
	var tint: Color
	var wide: bool

	func _draw() -> void:
		var center := (size * 0.5).round()
		for i in range(24, 0, -1):
			draw_circle(center, (58 if wide else 14) + i * 2, Color(tint, 0.009 if wide else 0.013))
		for point: Vector2 in [Vector2(-1, -0.48), Vector2(0.76, -1), Vector2(1, 0.36), Vector2(-0.67, 0.85)]:
			var p := (center + point * (94 if wide else 59)).round()
			var length := 4 if point.x < 0 else 6
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), tint)
			draw_rect(Rect2(p - Vector2(1, length), Vector2(2, length * 2)), Color(tint, 0.8))
			draw_rect(Rect2(p - Vector2(length, 1), Vector2(length * 2, 2)), Color(tint, 0.8))


func _init() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override("h_separation", GAP)
	add_theme_constant_override("v_separation", 32)
	hide()


static func item(resource: String, kind: String, source: String, fallback := "") -> Dictionary:
	var info: Dictionary = {}
	match resource:
		"scroll": info = Catalog.scroll_info(kind)
		"equipment": info = Catalog.equipment_info(kind)
		"blessing": info = Catalog.blessing_info(kind)
		"statGrowth": info = Catalog.stat_growth_info(kind)
	var entry := {"resource": resource, "kind": kind, "name": info.get("name", fallback), "source": source,
		"info": info, "balance": ""}
	# 按名称和按 ID 发放的装备共用商栈原图。缺图时由 _glyph 回退到分类图。
	if resource == "equipment":
		entry.icon = ShopArt.icon(kind)
	return entry


static func by_name(resource: String, label: String, source: String) -> Dictionary:
	var kind := ""
	if resource == "scroll":
		kind = Catalog.scroll_kind_by_name(label)
	elif resource == "equipment":
		var equipment: Dictionary = Catalog.load_catalog().equipment
		for key: String in equipment:
			if equipment[key].name == label:
				kind = key
				break
	return item(resource, kind, source, label)


static func coins(change: Dictionary, source: String) -> Dictionary:
	var entry := item("gold", "", source, "+%d 金币" % (int(change.to) - int(change.from)))
	entry.balance = "%d → %d" % [change.from, change.to]
	return entry


func show_treasure(notice: Dictionary, events: Array, playing_id: int) -> void:
	var rewards: Array = notice.get("rewards", [])
	var gold_count := rewards.filter(func(reward: Dictionary) -> bool: return reward.resourceType == "gold").size()
	var gold_events: Array = []
	if notice.has("revealAfterEventId"):
		for event: Dictionary in events:
			if int(event.id) > int(notice.revealAfterEventId) and event.type == "goldChanged" \
					and event.get("reason") == "treasure" and event.get("playerId") == notice.playerId:
				gold_events.append(event)
	var entries: Array = []
	var gold_index := 0
	for reward: Dictionary in rewards:
		var source: String = TREASURE_SOURCES.get(reward.source, reward.source)
		if reward.resourceType != "gold":
			var entry := by_name(reward.resourceType, reward.name, source)
			if reward.has("salvageGold"):
				entry.receipt = ("已回收 +%d 金币" if reward.declined else "换下旧装 +%d 金币") % reward.salvageGold
			entries.append(entry)
			continue
		var entry := item("gold", "", source, "+" + reward.name)
		if gold_events.size() == gold_count:
			var change: Dictionary = gold_events[gold_index]
			if (playing_id == 0 or int(change.id) <= playing_id) and reward.name == "%d 金币" % (int(change.to) - int(change.from)):
				entry = coins(change, source)
		gold_index += 1
		entries.append(entry)
	present(entries)


func present(entries: Array) -> void:
	if entries == _shown:
		return
	# 余额在各自的金币事件才揭晓。只更新文字，不重建已显示的物品或重播动画。
	if _shown.size() == entries.size():
		for i in entries.size():
			if entries[i].resource == "gold" and _shown[i].resource == "gold":
				_shown[i].balance = entries[i].balance
				_set_note(get_child(i), entries[i].balance)
		if _shown == entries:
			return
	clear()
	if entries.is_empty():
		return
	_shown = entries
	columns = clampi(entries.size(), 1, WIDTHS.size() - 1)
	show()
	_arrival = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_arrival.set_speed_scale(presentation_rate)
	for i in entries.size():
		var slot := _create_item(entries[i])
		add_child(slot)
		var art: Control = slot.get_node("Stage/Art")
		var delay := 0.065 * mini(i, 3)
		slot.modulate.a = 0.0
		art.position.y = 10
		_arrival.tween_property(slot, "modulate:a", 1.0, 0.2).set_delay(delay)
		_arrival.tween_property(art, "position:y", 0.0, 0.23).set_delay(delay)


func is_revealing() -> bool:
	return _arrival != null and _arrival.is_running()


func finish_reveal() -> void:
	if _arrival != null and _arrival.is_valid():
		_arrival.set_speed_scale(1.0).custom_step(1.0)


func clear() -> void:
	if _arrival != null:
		_arrival.kill()
		_arrival = null
	for slot in get_children():
		remove_child(slot)
		slot.queue_free()
	_shown = []
	hide()


func _create_item(entry: Dictionary) -> VBoxContainer:
	var info: Dictionary = entry.info
	var rarity: String = info.get("rarity", "")
	var color: Color = Palette.RARITY_LINE.get(rarity, Palette.GOLD_BRIGHT)
	var slot := VBoxContainer.new()
	slot.custom_minimum_size.x = WIDTHS[columns]
	slot.add_theme_constant_override("separation", 5)
	slot.mouse_filter = Control.MOUSE_FILTER_PASS
	var stage := Control.new()
	stage.name = "Stage"
	stage.custom_minimum_size = Vector2(WIDTHS[columns], 184)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(stage)
	var art := Control.new()
	art.name = "Art"
	art.size = stage.custom_minimum_size
	art.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	stage.add_child(art)
	var scroll: bool = entry.resource == "scroll" and (not info.is_empty() or entry.name == "一张卷轴")
	if (scroll and rarity in ["SR", "PR"]) or (not scroll and entry.resource not in ["empty", "bust"]):
		var light := Light.new()
		light.tint = color
		light.wide = scroll
		light.size = art.size if scroll else Vector2(art.size.x, 144)
		art.add_child(light)
	if scroll:
		var face := Card.new(2)
		face.name = "Scroll"
		face.name_label.name = "CardName"
		face.disabled = true
		face.focus_mode = Control.FOCUS_NONE
		face.lift_face = false
		face.show_card(info, true, entry.kind, "一张卷轴")
		face.position = ((art.size - face.size) * 0.5).round()
		art.add_child(face)
	else:
		var icon := Sprites.icon(_glyph(entry))
		icon.name = "Icon"
		icon.texture_filter = TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_SCALE
		var native := icon.texture.get_size()
		icon.size = native * maxi(1, floori(96.0 / maxf(native.x, native.y)))
		icon.position = (Vector2(art.size.x * 0.5, 72) - icon.size * 0.5).round()
		art.add_child(icon)
		if not rarity.is_empty():
			var mark := RarityMark.new(rarity)
			mark.position = Vector2(floorf((art.size.x - mark.size.x) * 0.5), 128)
			art.add_child(mark)
		var caption := _label(entry.name, color)
		caption.name = "CardName"
		caption.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		# 未收录的新物品也要保留完整名称，换行时让下方来源和说明一起下移。
		if Palette.FONT.get_string_size(entry.name, HORIZONTAL_ALIGNMENT_LEFT, -1, Palette.FONT_SIZE_TITLE).x > art.size.x:
			stage.custom_minimum_size.y = 144
			slot.add_child(caption)
		else:
			caption.size = Vector2(art.size.x, 40)
			caption.position.y = 144
			art.add_child(caption)
	var tags := PackedStringArray()
	for part: String in [entry.source, rarity, info.get("categoryName", "")]:
		if not part.is_empty():
			tags.append(part)
	if not tags.is_empty():
		var caption := " · ".join(tags)
		if entry.get("separateSource", false) and tags.size() > 1:
			caption = tags[0] + "\n" + " · ".join(tags.slice(1))
		if entry.has("receipt"):
			caption += "\n" + entry.receipt
		var source := _label(caption, color if not rarity.is_empty() else Palette.MUTED)
		source.name = "Source"
		slot.add_child(source)
	var note := _label("", Palette.TEXT)
	note.name = "Note"
	slot.add_child(note)
	_set_note(slot, info.get("description", entry.balance))
	if info.has("descriptionBlocks"):
		slot.tooltip_text = Catalog.detail_text(info)
	if entry.has("receipt"):
		tags.append(entry.receipt)
	slot.accessibility_name = " · ".join(PackedStringArray([entry.name]) + tags)
	return slot


func _glyph(entry: Dictionary) -> Texture2D:
	if entry.get("icon") is Texture2D:
		return entry.icon
	if entry.resource == "equipment":
		return Sprites.equipment_icon(entry.info.get("category", ""), true)
	if entry.resource == "blessing":
		return Sprites.reward_icon(entry.kind)
	return Sprites.reward_icon(entry.resource)


func _set_note(slot: Control, text: String) -> void:
	var note: Label = slot.get_node("Note")
	note.text = text
	note.visible = not text.is_empty()
	slot.tooltip_text = text
	slot.accessibility_description = text


func _label(caption: String, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("line_spacing", 3)
	Palette.apply_text_shadow(label, 1)
	return label
