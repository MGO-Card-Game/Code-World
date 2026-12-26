extends Button

## 棋盘持有地格节点和选点权限。地格只接收当前可揭晓的信息，按原顺序附加陷阱和驻留说明。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const MapScenery = preload("res://scripts/client/ui/board/map_scenery.gd")
const RulesData = preload("res://scripts/shared/data/rules_data.gd")
const Forge = preload("res://scripts/shared/rules/forge.gd")

const TILE_EFFECTS := {
	"start": "安全营地 · 经过时回满生命，停留可访问旅商。",
	"gate": "安全区 · 经过时计圈，停留可补给，达标后可挑战首领。",
	"battle": "普通战斗 · 停留时遭遇本区怪物。",
	"elite": "精英战斗 · 战胜强敌可获得额外奖励。",
	"event": "随机事件 · 停留后揭晓。",
	"blessing": "赐福 · 随机获得赐福，槽位已满时可选择替换。",
	"shop": "安全商店 · 进店后可选购商品，离店后货架重置。",
	"tunnel": "安全地道 · 停留时通往另一端，不触发沿途格子。",
	"boss": "首领战 · 挑战本区首领。",
}

const TILE_SIZE := Vector2(42, 42)
const TILE_ICON_SIZE := 24

var art := Sprites.icon()
var _kind := ""
var _landmark := false
var _style_key := []


func _init() -> void:
	size = TILE_SIZE
	focus_mode = Control.FOCUS_NONE
	clip_text = true
	art.name = "Art"
	art.size = TILE_SIZE
	add_child(art)


func present(tile: Dictionary, region_id: String, opened: bool, progress: Dictionary) -> void:
	var tile_id := int(tile.id)
	_kind = tile.get("type", "event")
	var label: String = tile.get("label", _kind)
	_landmark = _kind in Sprites.LANDMARKS
	if _kind == "gate" and MapScenery.TERRAIN.has(region_id):
		art.texture = Sprites.landmark("gate_" + region_id)
	elif _kind == "treasure" and opened:
		art.texture = Sprites.landmark("treasure_open")
	elif _landmark:
		art.texture = Sprites.landmark(_kind)
	else:
		art.texture = Sprites.scaled(Sprites.TILE_ICONS.get(_kind, "quest"), TILE_ICON_SIZE)
	art.size = art.texture.get_size()
	art.position = (TILE_SIZE - art.size) * 0.5
	if _landmark:
		art.position.y = 37 - art.size.y
	tooltip_text = "%d · %s" % [tile_id, label]
	var effect := _tile_effect(tile, progress)
	if not effect.is_empty():
		tooltip_text += "\n" + effect


func present_occupants(names: Array, current: bool, first_color: Color) -> void:
	if not names.is_empty():
		var line := "、".join(names)
		tooltip_text += "\n驻留：%s" % (line if line.length() <= 22 else "\n　　　".join(names))
	var edge: Color = Palette.TILE_COLORS.get(_kind, Palette.TILE_FALLBACK)
	if current:
		edge = Palette.GOLD_BRIGHT
	elif not names.is_empty():
		edge = first_color
	var style_key := [_kind, current, edge]
	if _style_key == style_key:
		return
	_style_key = style_key
	var base: Color = Palette.INK.lerp(Palette.TILE_COLORS.get(_kind, Palette.TILE_FALLBACK), 0.48)
	if current:
		base = Palette.WOOD
	var normal := _tile_style(base, edge, _landmark)
	add_theme_stylebox_override("normal", normal)
	add_theme_stylebox_override("disabled", normal)
	add_theme_stylebox_override("hover", _tile_style(base.lightened(0.1), Palette.GOLD, _landmark))
	add_theme_stylebox_override("pressed", _tile_style(base.lightened(0.16), Palette.GOLD_BRIGHT, _landmark))


func _tile_effect(tile: Dictionary, progress: Dictionary) -> String:
	var kind: String = tile.get("type", "")
	if kind == "forge":
		var rules := RulesData.load_rules()
		var lines := PackedStringArray(["安全区 · 每次停留可锻造一次。", "工费按金币计，铭刻另消耗一张对应卷轴。"])
		for rarity: String in rules.rarity.order:
			var fees := PackedStringArray()
			for grade: String in rules.forge.inscriptionBasePrices:
				fees.append("%s 卷轴 %d" % [grade, Forge.inscription_fee(rarity, grade, rules)])
			lines.append("%s 装备 · 强化 %d · 铭刻 %s" % [rarity, rules.forge.enhancePrices[rarity], " / ".join(fees)])
		return "\n".join(lines)
	if kind == "spring":
		var spring: Dictionary = RulesData.load_rules().limits.springHealing
		return "泉水 · 掷一颗 D%d，恢复 %d～%d 点生命（点数 + %d），最多回满。" % [
			spring.sides, 1 + spring.bonus, spring.sides + spring.bonus, spring.bonus]
	var effect: String = TILE_EFFECTS.get(kind, "")
	if kind == "treasure":
		var chance: float = RulesData.load_rules().treasure.ambush.chance
		effect = "宝箱 · 可重复开启，每次有 %s%% 概率遭遇宝箱怪。\n遇袭时击败它才能获得奖励。" % String.num(chance * 100, 2).trim_suffix(".0")
		var opened = progress.get("openedTreasureTileIds")
		if opened is Array and opened.all(func(id: Variant) -> bool: return id is int or id is float):
			# JSON 数字为浮点型，本机地图使用整数。Array.has 会区分这两种类型。
			var collected: bool = int(tile.id) in opened or float(tile.id) in opened
			effect += "\n本席已从此箱获得过奖励。" if collected else "\n本席尚未从此箱获得奖励。"
	return effect


func _tile_style(base: Color, edge: Color, landmark: bool) -> StyleBoxFlat:
	var style := Palette.flat_box(base, edge, 2, 0)
	if landmark:
		style.expand_margin_top = -20
		style.expand_margin_bottom = -1
	else:
		style.set_expand_margin_all(-4)
	style.set_corner_radius_all(int(TILE_SIZE.x * 0.5))
	style.shadow_color = Palette.TILE_SHADOW
	style.shadow_size = 2
	style.shadow_offset = Vector2(0, 2)
	return style
