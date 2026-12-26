extends "res://tests/support/catalog_fixture.gd"

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const RollFace = preload("res://scripts/client/ui/common/roll_face.gd")
const ShopArt = preload("res://scripts/client/ui/art/shop_art.gd")
const ShopCard = preload("res://scripts/client/ui/shop/shop_card.gd")
const Inventory = preload("res://scripts/client/ui/inspect/inspect_inventory.gd")
const ScrollCardNode = preload("res://scripts/client/ui/common/scroll_card.gd")


func _asset(path: String) -> void:
	var file := "res://assets/" + path + ".png"
	check.call(FileAccess.file_exists(file) and ResourceLoader.exists(file), "缺少素材 " + file)


func _test_player_colors() -> void:
	for fallback: Color in [Palette.PIECE_FALLBACK, Palette.ROSTER_PLAYER_FALLBACK, Palette.GOLD,
			Palette.SEAT_COLORS[1], Palette.SEAT_COLORS[2]]:
		check.call(Palette.player_color({}, fallback) == fallback
			and Palette.player_color({"color": "invalid"}, fallback) == fallback
			and Palette.player_color({"color": "#ab4209"}, fallback) == Color("ab4209"),
			"玩家色优先，缺失或错误时保留各视图传入的颜色 " + fallback.to_html())


func _test_ui_kit() -> void:
	_asset("ui/ui_kit")
	var sheet := Palette.UI_KIT.get_image()
	check.call(sheet.get_size() == Vector2i(256, 208), "UI 像素图集尺寸为 256×208")
	for key: StringName in Palette.KIT_REGIONS:
		var tile := Palette.kit_texture(key)
		var region := Rect2i(Palette.KIT_REGIONS[key])
		check.call(tile is AtlasTexture and tile.atlas == Palette.UI_KIT
			and tile.get_size() == Vector2(region.size)
			and sheet.get_region(region).get_used_rect().has_area(), "UI 控件切片完整 " + String(key))


func _test_dice() -> void:
	_asset("sprites/summit_d6")
	_asset("sprites/d20")
	var d20 := RollFace.D20.get_image()
	var badges := {}
	for pip in range(1, 7):
		var badge := Sprites.scaled("d%d" % pip, 12)
		var key := hash(badge.get_image().get_data())
		check.call(badge.get_size() == Vector2(12, 12) and not badges.has(key), "小骰面保留六种点阵 %d" % pip)
		badges[key] = true
	for side in [24, 32, 36, 48, 60]:
		var plate := d20.get_region(Rect2i(RollFace.D20_X[side], 0, side, side))
		check.call(plate.get_used_rect().size == Vector2i(side, side)
			and plate.get_pixel(side / 2, side / 2).get_luminance() < 0.2, "多面骰原生切面与深色读数区 %d px" % side)
		var seen := {}
		for pip in range(1, 7):
			var die := Sprites.die_face(pip, side)
			var image := die.get_image()
			var signature := hash(image.get_data())
			check.call(die == Sprites.die_face(pip, side) and die.atlas == Sprites.SUMMIT_D6
				and die.get_size() == Vector2(side, side) and die.region.position.x == (pip - 1) * side
				and image.get_used_rect().has_area() and not seen.has(signature), "原生六面骰 %d px / %d" % [side, pip])
			seen[signature] = true
	check.call(Sprites.movement_dice(1) == Sprites.die_face(6, 60)
		and Sprites.battle_action(false) == Sprites.die_face(6, 48), "待掷和落定共用新骰面")


func run() -> void:
	_test_ui_kit()
	_test_dice()
	_test_player_colors()
	_test_rarity_marks()
	_test_scroll_art()
	_test_reward_art()
	_test_kings_ring()
	check.call(Sprites.FORGED.get_size() == Vector2(12, 12)
		and Sprites.scaled("hammer", 12).get_image().get_data() == Sprites.FORGED.get_image().get_data()
		and Sprites.scaled("hammer", 24).get_size() == Vector2(24, 24), "金锤使用原生图标及整数倍放大")
	var cards := []
	for sheet in Sprites.SCROLL_SHEETS:
		_asset("scrolls/" + sheet)
		cards.append_array(Sprites.SCROLL_SHEETS[sheet])
	_same_ids(cards, c.scrolls.keys(), "卷轴图集")
	var equipment := []
	for sheet in ShopArt.SHEETS:
		if sheet != "provisions": equipment.append_array(ShopArt.SHEETS[sheet])
	equipment.append_array(ShopArt.UNIQUE_ICONS.keys())
	_same_ids(equipment, c.equipment.keys(), "装备图集和独立图标")
	_asset("shop/oni_mask")
	_asset("shop/oni_dusk")
	_asset("shop/forge_workshop")
	_asset("shop/forge_tools")
	for file in ["forest_counter", "displays", "forest_nav", "cloud_counter", "cloud_displays", "cloud_nav",
			"star_counter", "star_displays", "star_nav"]:
		_asset("shop/" + file)
	for key in ["luckySpear","softArmor","longinusSpear","kingsRing"]:
		var icon := ShopArt.icon(key)
		check.call(icon != null and icon.get_size() == Vector2(32, 32) and icon == ShopArt.equipment_icon(key)
			and icon != ShopArt.icon("towerShield") and icon != ShopArt.icon("stoneRing")
			and ShopArt.icon("luckySpear") != ShopArt.icon("softArmor"),
			"商栈与战利品共用独立装备图标 " + key)
	var awakened := ShopArt.icon("oniBladeAwakened")
	check.call(awakened != null and awakened.get_size() == Vector2(32, 32) and awakened != ShopArt.icon("oniBlade"),
		"里·鬼切有独立的 32 像素图标")
	for file in ["shop/items", "rewards/items", "sprites/scroll_back", "sprites/scroll_back_small"]: _asset(file)
	for category in r.slots: _asset("icons/eq_" + category)
	for id in r.affixes: _asset("icons/affix_" + id)
	for id in Sprites.STATUS_FALLBACKS: _asset("icons/status_" + id)
	for id in r.enemies: _asset("battle/enemies/" + id)
	for id in r.events: _asset("events/" + id)
	for i in r.initial.seats.size(): _asset("battle/travelers/seat_%d" % i)
	for id in r.pools.regions:
		_asset("map/backgrounds/" + id)
		_asset("battle/backgrounds/" + id)
		_asset("shop/" + id)
		_asset("shop/" + ShopArt.SCENES[id])


func _test_kings_ring() -> void:
	var slot := Inventory.Slot.new("accessory")
	slot.bind_item({"kind":"kingsRing", "instanceId":"ring"}, true)
	var button := Button.new()
	var card := ShopCard.new(button)
	card.show_offer({"stock":{"kind":"kingsRing","type":"equipment"},"price":220}, 300, true)
	check.call(slot.art == ShopArt.icon("kingsRing") and slot.art == card.art
		and slot.accessibility_name == "饰品 · 王者之戒 · SR" and button.accessibility_name.contains("王者之戒")
		and button.accessibility_description == slot.accessibility_description
		and slot.accessibility_description.contains("D6 需掷出 4～6，D7 需掷出 5～7")
		and slot.accessibility_description.contains("不造成伤害") and slot.accessibility_description.contains("向上取整"),
		"王者之戒货架和装备槽共用专属图标、名称与完整判定说明")
	button.free()
	slot.free()


func _test_rarity_marks() -> void:
	var grades := ["N", "R", "SR", "PR"]
	check.call(RarityMark.GRADES == grades, "装备、卷轴和词条共用四档稀有度")
	for i in grades.size():
		var grade: String = grades[i]
		for compact in [false, true]:
			var strip := RarityMark.gems(grade, compact)
			var side := 7 if compact else 9
			var image := strip.get_image()
			var correct := image.get_size() == Vector2i((i + 1) * side, side)
			for j in i + 1:
				var mid := Vector2i(j * side + side / 2, side / 2)
				correct = correct and image.get_pixelv(mid + Vector2i.RIGHT) == Palette.RARITY_LINE[grade] \
					and image.get_pixelv(mid).get_luminance() > image.get_pixelv(mid + Vector2i.DOWN).get_luminance()
			check.call(correct and strip == RarityMark.gems(grade, compact), "菱钻数量、色阶和缓存 " + grade + str(side))
	var mark := RarityMark.new("PR")
	mark.present("N", true)
	check.call(mark.size == Vector2(7, 7) and mark.accessibility_name == "N", "切换稀有度时回收多余宽度")
	mark.present("鬼牌")
	check.call(mark.texture == Sprites.scaled("skull", 12) and RarityMark.gems("鬼牌") == null, "鬼牌用骷髅，不计为第五档")
	mark.present("")
	check.call(not mark.visible and mark.texture == null and mark.accessibility_name.is_empty(), "空槽不保留上件物品的稀有度")
	mark.free()


func _test_scroll_art() -> void:
	var kinds := {}
	var pictures := {}
	var icons := {}
	var rarities := {}
	var card := ScrollCardNode.new()
	var reward := ScrollCardNode.new(2)
	card.toggle_mode = true
	for sheet: String in Sprites.SCROLL_SHEETS:
		for kind: String in Sprites.SCROLL_SHEETS[sheet]:
			var info := Catalog.scroll_info(kind)
			if info.is_empty() or kinds.has(kind):
				check.call(false, "重复或未收录的卷轴 " + kind)
				continue
			kinds[kind] = true
			card.show_card(info, true, kind)
			var art := card.art.texture
			var image := art.get_image()
			var signature := hash(image.get_data())
			var icon := Sprites.scroll_icon(info)
			icons[icon] = true
			rarities[info.rarity] = true
			var clear := true
			# 角标距卡边 6px，卡图距卡边 4px，因此在卡图中的起点是 (2, 2)。
			for y in range(2, 14):
				for x in range(2, 14):
					clear = clear and image.get_pixel(x, y).get_luminance() < 0.5
			check.call(art is AtlasTexture and art.get_size() == Vector2(64, 64) and not pictures.has(signature) and clear
				and card.category_icon.texture == Sprites.scaled(icon, 12) and card.card_name == info.name
				and card.face.get_theme_stylebox("panel").border_color == card.Palette.RARITY_LINE[info.rarity]
				and Sprites.scroll_thumbnail(kind).get_size() == Vector2(32, 32), "独立插图、角标留白和稀有度 " + kind)
			var small := card.category_icon.texture
			var doubled := small.get_image()
			doubled.resize(24, 24, Image.INTERPOLATE_NEAREST)
			card.mouse_entered.emit()
			var large := card.category_icon.texture
			check.call(card.category_icon.get_rect() == Rect2(6, 6, 24, 24)
				and large.get_image().get_data() == doubled.get_data(), "悬停只放大原角标 " + kind)
			card.mouse_exited.emit()
			check.call(card.category_icon.texture == small and card.category_icon.size == Vector2(12, 12), "移开后恢复角标 " + kind)
			reward.show_card(info, true, kind)
			var gems := RarityMark.gems(info.rarity, true)
			check.call(card.rarity_mark.visible == (gems != null) and card.rarity_mark.texture == gems
				and card.rarity_mark.get_rect().end.x <= 55 and reward.rarity_mark.texture == gems
				and reward.rarity_mark.scale == Vector2(2, 2), "窄手牌与双倍领奖卡按同档显示，叠牌不遮菱钻 " + kind)
			check.call((icon == "skull") == (info.rarity == "鬼牌"), "只有鬼牌的左上角显示骷髅头 " + kind)
			check.call(reward.art.texture == art and reward.category_icon.texture == Sprites.scroll_badge(info)
				and reward.category_icon.texture == large
				and reward.category_icon.texture.get_size() == Vector2(24, 24)
				and reward.art.get_rect() == Rect2(8, 8, 128, 128) and reward.category_icon.get_rect() == Rect2(12, 12, 24, 24)
				and reward.name_label.text == info.name and reward.face.get_theme_stylebox("panel").border_color == card.Palette.RARITY_LINE[info.rarity],
				"双倍领奖卡面复用手牌插图、稀有度和悬停角标 " + kind)
			pictures[signature] = true
	check.call(kinds.size() == 66 and kinds.size() == Catalog.load_catalog().scrolls.size()
		and icons.size() == 6 and rarities.size() == 5 and rarities.has("鬼牌"), "卷轴图集覆盖六种角标、常规四档和鬼牌")
	check.call(Sprites.scroll_icon({"category":"attack", "rarity":"鬼牌"}) == "skull", "新鬼牌优先使用骷髅角标")
	card.show_card(Catalog.scroll_info("anywhereDoor"), false, "anywhereDoor")
	card.set_chosen(true)
	card.tooltip_text = card.card_name
	card.accessibility_description = card.card_name
	card.show_card({}, false)
	check.call(card.back_mark.visible and not card.button_pressed and not card._selection_outline.visible
		and not card.rarity_mark.visible and card.rarity_mark.texture == null and card.rarity_mark.accessibility_name.is_empty()
		and card.art.texture == null and card.category_icon.texture == null and card.tooltip_text.is_empty()
		and card.accessibility_name == "未知卷轴" and card.accessibility_description.is_empty(), "复用为暗牌时删除全部可识别信息")
	reward.show_card({}, true, "", "一张卷轴")
	check.call(Sprites.SCROLL_BACK.get_size() == ScrollCardNode.CARD_SIZE and Sprites.SCROLL_BACK_SMALL.get_size() == Vector2(44, 56),
		"手牌与商栈使用各自原生尺寸的牌背")
	for back: ScrollCardNode in [card, reward]:
		check.call(back.back_mark.visible and back.back_mark.texture == Sprites.SCROLL_BACK
			and back.back_mark.get_rect() == Rect2(Vector2.ZERO, back.size)
			and not back.name_label.visible and not back._plate.visible, "叠放手牌和双倍领奖卡只显示整张牌背")
	card.show_card(Catalog.scroll_info("might"), true, "might")
	check.call(not card.back_mark.visible and card.name_label.visible and card._plate.visible
		and card.art.texture == Sprites.scroll_art("might", "attack") and card.name_label.text == "力量卷轴",
		"暗牌重新亮出时恢复插图和牌名")
	check.call(Sprites.scroll_art("missing", "defense") == Sprites.scaled("scroll_frost", 64), "缺图时仍能显示山景")
	card.free()
	reward.free()


func _test_reward_art() -> void:
	check.call(Sprites.REWARD_GLYPHS.size() == 19 and Sprites.REWARD_ATLAS.get_size() == Vector2(192, 240)
		and not Sprites.REWARD_ATLAS.get_image().get_region(Rect2i(144, 192, 48, 48)).get_used_rect().has_area(),
		"领奖图集包含 19 个图标，最后一格透明")
	var icons_seen := {}
	for id: String in Sprites.REWARD_GLYPHS:
		var glyph := Sprites.reward_icon(id)
		var signature := hash(glyph.get_image().get_data())
		check.call(glyph is AtlasTexture and glyph.atlas == Sprites.REWARD_ATLAS
			and glyph.get_size() == Vector2(48, 48) and glyph.get_image().get_used_rect().has_area()
			and glyph == Sprites.reward_icon(id)
			and not icons_seen.has(signature), "独立领奖图标与贴图缓存 " + id)
		icons_seen[signature] = true
	check.call(Sprites.reward_icon("steadyAdvance").region == Rect2(96, 192, 48, 48), "步步为营位于第五行第三格")
	check.call(Catalog.load_catalog().blessings.keys().all(func(kind: String) -> bool: return kind in Sprites.REWARD_GLYPHS)
		and Catalog.load_catalog().equipment.values().all(func(info: Dictionary) -> bool: return info.category in Sprites.REWARD_GLYPHS),
		"全部赐福与所有装备类别均有领奖图标")
