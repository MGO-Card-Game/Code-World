class_name PixelSprites
extends RefCounted

## 战斗立绘统一使用 UNIT，棋盘首领牌使用原生尺寸，小图标按需整倍放大。

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const PATH := "res://assets/sprites/%s.png"
const SUMMIT_D6 = preload("res://assets/sprites/summit_d6.png")
const D6_ROWS := {60: 0, 48: 60, 36: 108, 32: 144, 24: 176}

const TILE_ICONS := {
	"start": "tent", "gate": "gate", "event": "quest", "battle": "sword", "elite": "skull",
	"treasure": "chest", "blessing": "star", "spring": "drop", "shop": "bag", "forge": "hammer", "tunnel": "cave", "boss": "crown",
}
const LANDMARKS := ["gate", "start", "treasure", "treasure_open", "blessing", "spring", "shop", "forge", "tunnel"]
const FORGED = preload("res://assets/icons/forged.png")
const BOSS_SPRITES := {"banditChief": "bandit"}
const REWARD_ATLAS = preload("res://assets/rewards/items.png")
## 图集每行 4 格，按行读取 19 个图标，末格留空。
const REWARD_GLYPHS := [
	"weapon", "armor", "shoes", "accessory",
	"ancientTreeHeart", "dragonScale", "favoredByFate", "giantStrength",
	"midasTouch", "treasureHunter", "unyieldingWill", "warTycoon",
	"windrunner", "gold", "empty", "bust",
	"unlimitedBlades", "scrollArsenal", "steadyAdvance",
]
const SCROLL_ICONS := {"attack": "sword", "defense": "shield", "healing": "heart"}
## 暗牌统一用同一图案。商栈与交易用单独采样的小图，避免缩放时丢失骰点和细边。
const SCROLL_BACK := preload("res://assets/sprites/scroll_back.png")
const SCROLL_BACK_SMALL := preload("res://assets/sprites/scroll_back_small.png")
const EQUIPMENT_FALLBACKS := {"weapon": "sword", "armor": "shield", "shoes": "bag", "accessory": "star"}
const STATUS_FALLBACKS := {"frost": "drop", "disintegrate": "skull"}
const SCROLL_LANDSCAPES := {
	"attack": "scroll_sunset", "defense": "scroll_frost", "healing": "scroll_forest", "universal": "scroll_twilight",
}
## 每张图集上下两排，按行从左到右。顺序独立于内容目录，新增卷轴不会改变旧牌图案。
const SCROLL_SHEETS := {
	"essentials": ["might", "frostNail", "guard", "anywhereDoor", "loadedDicePool", "firstAidBandage"],
	"assault": ["breachDrum", "decapitationOrder", "frenzy", "headhuntOrder", "heavyStrike", "lightStrike", "mutualDestruction", "precision"],
	"bulwark": ["composure", "defenseDrum", "dodge", "ironWallOrder", "lastBastion", "scavengersSatchelGuard", "steadfast", "thickArmor"],
	"dice": ["crackedDieFaceLock", "fate", "fateCrownDecree", "limitBreak", "mithrilDieSeal", "octahedralDieSeal", "recklessGamble", "rewriteFate"],
	"journey": ["leapForward", "moonwalk", "remoteDice", "retrace", "shortRangeTeleportCharm", "somersault", "townPortal", "withinReach"],
	"trickery": ["bodySwap", "caltrop", "disarm", "duelContract", "extortion", "lureHornTaunt", "plunder", "tripwire"],
	"legends": ["battlefieldMedicine", "dragonStrike", "gameMeat", "regenerativeTonic", "reverseScale", "throneBreakerStrike"],
	"utility": ["steelHeartPotion", "strengthPotion", "bruteThrow", "explosiveTrap", "pitfallTrap", "plague", "weakness", "paralysisTrap"],
	"duel": ["sunderArmor", "sacrificialSlash", "bomb", "catGrace", "prophecy", "punchWind"],
}
# 占位旅者图里代表斗篷的两种颜色，换玩家识别色时替换它们
const CLOAK := Color("55bde8")
const CLOAK_SHADE := Color("2c6e9c")

static var _cache: Dictionary = {}


## 不超过 size 像素的最大整数倍；图片本身更大时按原尺寸返回。
static func scaled(sprite: String, size: int) -> Texture2D:
	var key := "%s@%d" % [sprite, size]
	if not _cache.has(key):
		_cache[key] = _enlarge(_source(sprite), size)
	return _cache[key]


## 投掷与按钮共用原生尺寸骰面，小角标仍用 12 px 点阵。
static func die_face(value: int, size: int) -> AtlasTexture:
	var side := size if D6_ROWS.has(size) else 24
	var key := "die:%d@%d" % [value, side]
	if not _cache.has(key):
		var tile := AtlasTexture.new()
		tile.atlas = SUMMIT_D6
		tile.region = Rect2((value - 1) * side, D6_ROWS[side], side, side)
		tile.filter_clip = true
		_cache[key] = tile
	return _cache[key]


## 待掷的骰子共用一个按钮。中心间距与棋盘投掷动画相同，点击时各颗原地起跳。
static func movement_dice(count: int) -> Texture2D:
	var die := die_face(6, Palette.MAP_DIE_SIZE)
	if count <= 1:
		return die
	var key := "movement_dice_%d" % count
	if not _cache.has(key):
		var face := die.get_image()
		var step := Palette.MAP_DIE_SLOT.x + Palette.MAP_DIE_GAP
		var row := Image.create(face.get_width() + (count - 1) * step, face.get_height(), false, Image.FORMAT_RGBA8)
		for i in count:
			row.blend_rect(face, Rect2i(Vector2i.ZERO, face.get_size()), Vector2i(i * step, 0))
		_cache[key] = ImageTexture.create_from_image(row)
	return _cache[key]


## 两种状态沿用同一组像素素材。卷轴垫在骰子下，右上角留给选牌数量。
static func battle_action(with_scrolls: bool) -> Texture2D:
	if not with_scrolls:
		return die_face(6, 48)
	const KEY := "battle_roll_with_scrolls"
	if not _cache.has(KEY):
		var image := Image.create(56, 56, false, Image.FORMAT_RGBA8)
		var scroll := scaled("scroll", 48).get_image()
		var die := die_face(6, 36).get_image()
		image.blend_rect(scroll, Rect2i(Vector2i.ZERO, scroll.get_size()), Vector2i.ZERO)
		image.blend_rect(die, Rect2i(Vector2i.ZERO, die.get_size()), image.get_size() - die.get_size())
		_cache[KEY] = ImageTexture.create_from_image(image)
	return _cache[KEY]


## 去除画布的透明留白，地标绘制范围与路点的点击范围分别计算。
static func landmark(kind: String) -> Texture2D:
	var key := "landmark:" + kind
	if not _cache.has(key):
		var source: Texture2D = load("res://assets/map/landmarks/%s.png" % kind)
		var image := source.get_image()
		_cache[key] = _multiply(image.get_region(image.get_used_rect()), Palette.UNIT)
	return _cache[key]


## 鬼牌统一用骷髅头，其余卷轴按类别和使用时机选角标。
static func scroll_icon(info: Dictionary) -> String:
	if info.get("rarity") == "鬼牌":
		return "skull"
	var category: String = info.get("category", "")
	if category == "universal" and "beforeAttackRoll" in info.get("timings", []):
		return "d6"
	return SCROLL_ICONS.get(category, "scroll")


## 手牌、悬停、战斗亮牌与领奖共用角标，大图按原像素放大两倍。
static func scroll_badge(info: Dictionary, compact := false) -> Texture2D:
	return scaled(scroll_icon(info), 12 if compact else 24)


static func affix_icon(kind: String) -> Texture2D:
	if ContentCatalog.affix_info(kind).is_empty():
		return scaled("star", 16)
	return _category_icon("affix_" + kind, "star", 16)


static func status_icon(kind: String) -> Texture2D:
	if not STATUS_FALLBACKS.has(kind):
		return scaled("star", 16)
	return _category_icon("status_" + kind, STATUS_FALLBACKS[kind], 16)


## 地图、战斗、背包共用同一张贴图。新内容或缺失的图集回退到原山景。
static func scroll_art(kind: String, category: String) -> Texture2D:
	var key := "scroll:" + kind
	if _cache.has(key):
		return _cache[key]
	for sheet: String in SCROLL_SHEETS:
		var names: Array = SCROLL_SHEETS[sheet]
		var index := names.find(kind)
		if index == -1:
			continue
		var path := "res://assets/scrolls/%s.png" % sheet
		if not ResourceLoader.exists(path):
			break
		var columns := names.size() / 2
		var tile := AtlasTexture.new()
		tile.atlas = load(path)
		tile.region = Rect2((index % columns) * 64, (index / columns) * 64, 64, 64)
		tile.filter_clip = true
		_cache[key] = tile
		return tile
	var sprite: String = SCROLL_LANDSCAPES.get(category, "scroll_twilight")
	match kind:
		"frostNail", "leapForward": sprite = "scroll_frost"
		"thickArmor": sprite = "scroll_forest"
		"firstAidBandage": sprite = "scroll_sunset"
		"throneBreakerStrike": sprite = "scroll_twilight"
	return scaled(sprite, 64)


static func scroll_thumbnail(kind: String) -> Texture2D:
	if kind.is_empty():
		return null
	var key := "thumb:" + kind
	if not _cache.has(key):
		var info := ContentCatalog.scroll_info(kind)
		if info.is_empty():
			return null
		var image := scroll_art(kind, info.category).get_image()
		image.resize(32, 32, Image.INTERPOLATE_NEAREST)
		_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]


## 旅者棋子与头像，斗篷换成该玩家的识别色。
static func traveler(color: Color, size: int) -> Texture2D:
	var key := "traveler%s@%d" % [color.to_html(), size]
	if not _cache.has(key):
		var image := _source("hero")
		var shade := color.darkened(0.4)
		for y in image.get_height():
			for x in image.get_width():
				var pixel := image.get_pixel(x, y)
				if pixel.is_equal_approx(CLOAK):
					image.set_pixel(x, y, color)
				elif pixel.is_equal_approx(CLOAK_SHADE):
					image.set_pixel(x, y, shade)
		_cache[key] = _enlarge(image, size)
	return _cache[key]


static func boss(enemy_id: String) -> Texture2D:
	return _enemy_texture(enemy_id, 1, true)


static func battle_traveler(color: Color, flip := false) -> Texture2D:
	return _traveler_texture(color, Palette.UNIT, flip)


static func traveler_portrait(color: Color) -> Texture2D:
	return _traveler_texture(color, 1, false)


## 地图的血环内只显示头肩，左右两侧的人物都朝向棋盘。
static func map_portrait(color: Color, flip: bool, offline := false) -> Texture2D:
	var key := "map-portrait-%s-%s-%s" % [color.to_html(), flip, offline]
	if not _cache.has(key):
		var image: Image
		if color in Palette.SEAT_COLORS:
			image = traveler_portrait(color).get_image().get_region(Rect2i(18, 11, 44, 44))
		else:
			image = traveler(color, 48).get_image()
		if flip:
			image.flip_x()
		image.convert(Image.FORMAT_RGBA8)
		var radius := image.get_width() * 0.5
		var center := Vector2.ONE * (radius - 0.5)
		for y in image.get_height():
			for x in image.get_width():
				if Vector2(x, y).distance_to(center) > radius:
					image.set_pixel(x, y, Color.TRANSPARENT)
					continue
				var pixel := image.get_pixel(x, y)
				if offline:
					var gray := pixel.get_luminance() * 0.75
					pixel = Color(gray, gray, gray, pixel.a)
				if y > radius * 1.4:
					pixel.a *= 1.0 - smoothstep(radius * 1.4, radius * 1.85, y)
				image.set_pixel(x, y, pixel)
		_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]


static func _traveler_texture(color: Color, factor: int, flip: bool) -> Texture2D:
	var seat := maxi(0, Palette.SEAT_COLORS.find(color))
	return _battle_texture("res://assets/battle/travelers/seat_%d.png" % seat, factor, flip)


static func battle_enemy(enemy_id: String, is_boss := false) -> Texture2D:
	return _enemy_texture(enemy_id, Palette.UNIT, is_boss)


static func enemy_portrait(enemy_id: String) -> Texture2D:
	return _enemy_texture(enemy_id, 1, false)


static func equipment_icon(category: String, detailed := false) -> Texture2D:
	if not EQUIPMENT_FALLBACKS.has(category):
		return scaled("bag", 24)
	# 同一类别有 24px 小图和 48px 领奖立绘，按留白选择原图，避免放大小图损失细节。
	if detailed and category in REWARD_GLYPHS:
		return reward_icon(category)
	return _category_icon("eq_" + category, EQUIPMENT_FALLBACKS[category], 24)


static func _category_icon(asset: String, fallback: String, size: int) -> Texture2D:
	var path := "res://assets/icons/%s.png" % asset
	if not _cache.has(path):
		if not ResourceLoader.exists(path):
			return scaled(fallback, size)
		_cache[path] = load(path)
	return _cache[path]


static func reward_icon(kind: String) -> Texture2D:
	var key := "reward:" + kind
	if _cache.has(key):
		return _cache[key]
	var index := REWARD_GLYPHS.find(kind)
	if index == -1:
		return scaled("star" if kind == "statGrowth" else "quest", 48)
	var tile := AtlasTexture.new()
	tile.atlas = REWARD_ATLAS
	tile.region = Rect2((index % 4) * 48, (index / 4) * 48, 48, 48)
	tile.filter_clip = true
	_cache[key] = tile
	return tile


static func _enemy_texture(enemy_id: String, factor: int, is_boss: bool) -> Texture2D:
	var path := "res://assets/battle/enemies/%s.png" % enemy_id
	if ResourceLoader.exists(path):
		return _battle_texture(path, factor)
	if is_boss or ContentCatalog.enemy_info(enemy_id).get("tier") == "boss":
		return _battle_texture(PATH % BOSS_SPRITES.get(enemy_id, "crown"), factor)
	return _battle_texture(PATH % ("slime" if enemy_id == "slime" else "skull"), factor)


static func _battle_texture(path: String, factor: int, flip := false) -> Texture2D:
	var key := "%s@%d:%s" % [path, factor, flip]
	if not _cache.has(key):
		var image := (load(path) as Texture2D).get_image()
		if flip:
			image.flip_x()
		_cache[key] = _multiply(image, factor)
	return _cache[key]


## 固定尺寸、不拦截鼠标的图标节点。
static func icon(texture: Texture2D = null) -> TextureRect:
	var node := TextureRect.new()
	node.texture = texture
	node.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func _source(sprite: String) -> Image:
	if sprite == "hammer":
		return FORGED.get_image()
	var image: Image = (load(PATH % sprite) as Texture2D).get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image


static func _enlarge(image: Image, size: int) -> ImageTexture:
	return _multiply(image, maxi(1, size / image.get_width()))


static func _multiply(image: Image, factor: int) -> ImageTexture:
	if factor > 1:
		image.resize(image.get_width() * factor, image.get_height() * factor, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)
