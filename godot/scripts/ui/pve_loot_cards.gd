extends GridContainer

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const Catalog = preload("res://scripts/data/content_catalog.gd")
const SOURCES := {"battle": "战斗奖励", "affix": "词条额外奖励", "elite": "精英额外奖励", "boss": "首领战利品", "blessing": "战争财阀"}

var _shown: Array = []


func _init() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override("h_separation", 14)
	add_theme_constant_override("v_separation", 8)


func show_loot(notice: Dictionary, mine: bool, events: Array, playing_id: int, sources := SOURCES) -> void:
	var rewards: Array = notice.get("rewards", [])
	var gold_count := rewards.filter(func(reward: Dictionary) -> bool: return reward.resourceType == "gold").size()
	var gold_events: Array = []
	if notice.has("revealAfterEventId"):
		for event: Dictionary in events:
			if int(event.id) > int(notice.revealAfterEventId) and event.type == "goldChanged" and event.get("reason") == "pveReward" and event.get("playerId") == notice.playerId:
				gold_events.append(event)
	var entries: Array = []
	var gold_index := 0
	for reward: Dictionary in rewards:
		var kind: String = reward.resourceType
		var label: String = reward.name
		if not mine:
			label = reward.get("publicName", "一张卷轴" if kind == "scroll" else label)
		var balance := ""
		if kind == "gold":
			if gold_events.size() == gold_count:
				var change: Dictionary = gold_events[gold_index]
				var revealed := playing_id == 0 or int(change.id) <= playing_id
				if revealed and label == "%d 金币" % (int(change.to) - int(change.from)):
					balance = "%d → %d" % [change.from, change.to]
			gold_index += 1
		entries.append({"kind": kind, "label": label, "source": sources.get(reward.source, reward.source),
			"balance": balance, "known": mine or kind != "scroll"})
	if _shown == entries:
		return
	clear()
	_shown = entries
	columns = clampi(entries.size(), 1, 2)
	for entry: Dictionary in entries:
		add_child(_card(entry))


func clear() -> void:
	for card in get_children():
		remove_child(card)
		card.queue_free()
	_shown = []


func _card(entry: Dictionary) -> PanelContainer:
	var kind: String = entry.kind
	var label: String = entry.label
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(170, 124)
	var info: Dictionary = {}
	var scroll_kind := ""
	if entry.known and kind == "scroll":
		scroll_kind = Catalog.scroll_kind_by_name(label)
		info = Catalog.scroll_info(scroll_kind)
	elif kind == "equipment":
		for item: Dictionary in Catalog.load_catalog().equipment.values():
			if item.name == label:
				info = item
				break
	var art: Texture2D
	var fill := Palette.PANEL_RAISED
	var edge: Color = Palette.RARITY_LINE.get(info.get("rarity", "N"), Palette.BORDER)
	var category: String = info.get("categoryName", "卷轴" if kind == "scroll" else "装备")
	if kind == "gold":
		fill = Palette.WOOD
		edge = Palette.GOLD
		art = Sprites.scaled("coin", 48)
		category = ""
	elif not entry.known:
		fill = Palette.CARD_BACK_GROUND
		edge = Palette.CARD_BACK_LINE
		category = ""
	elif kind == "equipment":
		art = Sprites.equipment_icon(info.get("category", ""))
	elif not scroll_kind.is_empty():
		art = Sprites.scroll_art(scroll_kind, info.category)
	frame.add_theme_stylebox_override("panel", Palette.pixel_box(fill, edge, 9))
	var face := VBoxContainer.new()
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.add_theme_constant_override("separation", 3)
	frame.add_child(face)
	if art != null:
		var illustration := Sprites.icon(art)
		illustration.name = "Illustration"
		face.add_child(illustration)
	else:
		face.add_child(Sprites.icon(Sprites.scaled("quest", 48)))
	var card_name := _label("+" + label if kind == "gold" else label, Palette.GOLD_BRIGHT if kind == "gold" else Palette.TEXT)
	card_name.name = "CardName"
	card_name.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	face.add_child(card_name)
	face.add_child(_label(entry.source if category.is_empty() else "%s · %s" % [entry.source, category], Palette.MUTED))
	var description: String = info.get("description", entry.balance)
	if not description.is_empty():
		var note := _label(description, Palette.TEXT)
		note.max_lines_visible = 3
		note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		face.add_child(note)
		frame.tooltip_text = description
	return frame


func _label(caption: String, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	return label
