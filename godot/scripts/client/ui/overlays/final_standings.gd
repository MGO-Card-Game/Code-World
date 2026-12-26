extends VBoxContainer

const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const ShopArt = preload("res://scripts/client/ui/art/shop_art.gd")
const Journey = preload("res://scripts/client/ui/art/journey_art.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")


func _init() -> void:
	hide()
	add_theme_constant_override("separation", 6)


func clear() -> void:
	hide()
	for child in get_children():
		remove_child(child)
		child.queue_free()


func present(state: Dictionary, kills: Dictionary) -> void:
	if visible:
		return
	show()
	var winner: String = state.phase.winnerId
	var seats: Array = state.get("finishOrder", []).duplicate()
	if seats.is_empty():
		seats.append(winner)
		for id in state.turnOrder:
			if id != winner: seats.append(id)
	for seat: String in seats:
		var player: Dictionary = state.players[seat]
		var tint := Journey.cloak(player).lightened(0.28)
		var frame := PanelContainer.new()
		var is_winner := seat == winner
		frame.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.WOOD if is_winner else Palette.WOOD_INSET,
			Palette.GOLD if is_winner else tint.darkened(0.44), 8))
		add_child(frame)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		frame.add_child(row)
		if is_winner:
			row.add_child(Sprites.icon(Sprites.scaled("crown", 24)))
		row.add_child(Sprites.icon(Sprites.map_portrait(Journey.cloak(player), false)))
		var info := VBoxContainer.new()
		info.size_flags_horizontal = SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(info)
		var who := Label.new()
		var rank := "冠军" if seat == winner else "第 %d 名" % (seats.find(seat) + 1)
		who.text = rank + "  ·  " + player.name
		if player.has("finishTurn"):
			who.text += "  ·  第 %d 回合登顶" % player.finishTurn
		who.tooltip_text = who.text
		for reward: Dictionary in player.get("finishRewards", []):
			who.tooltip_text += "\n战争财阀  ·  " + reward.name
		who.mouse_filter = MOUSE_FILTER_PASS
		who.accessibility_name = who.tooltip_text
		who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		who.add_theme_color_override("font_color", Palette.GOLD_BRIGHT if seat == winner else tint)
		info.add_child(who)
		var bosses := 0
		var elite := 0
		for progress: Dictionary in player.stageProgress.values():
			bosses += int(progress.get("bossDefeated", false))
			elite += int(progress.get("eliteVictories", 0))
		# 旧房间服仅有精英及首领进度，不能用有限的手记推测全局击杀。
		var record := Label.new()
		var tally := "击败怪物 %d（含首领 %d）" % [kills[seat], bosses] if kills.has(seat) else "精英 %d    首领 %d" % [elite, bosses]
		record.text = "%s    金币 %d" % [tally, player.gold]
		record.add_theme_color_override("font_color", Palette.TEXT)
		info.add_child(record)
		for item: Dictionary in player.equipment:
			var definition := Catalog.equipped_info(item)
			var icon := Sprites.icon(ShopArt.icon(item.kind))
			icon.mouse_filter = MOUSE_FILTER_PASS
			icon.tooltip_text = "%s  ·  %s\n%s" % [definition.name, definition.rarity, definition.description]
			icon.accessibility_name = icon.tooltip_text
			icon.draw.connect(RarityMark.draw_top.bind(icon, definition.rarity, true))
			row.add_child(icon)
		if player.equipment.is_empty():
			var empty := Label.new()
			empty.text = "未装备"
			empty.add_theme_color_override("font_color", Palette.MUTED)
			row.add_child(empty)
