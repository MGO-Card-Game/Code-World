class_name PixelSprites
extends RefCounted

## 战斗立绘统一使用 UNIT，棋盘首领牌使用原生尺寸，小图标按需整倍放大。

const Palette = preload("res://scripts/ui/ui_theme.gd")
const PATH := "res://assets/sprites/%s.png"

const TILE_ICONS := {
	"start": "tent", "gate": "gate", "event": "quest", "battle": "sword", "elite": "skull",
	"treasure": "chest", "blessing": "star", "spring": "drop", "shop": "bag", "tunnel": "cave", "boss": "crown",
}
const BOSS_SPRITES := {"banditChief": "bandit"}
const SCROLL_ICONS := {"attack": "sword", "defense": "shield", "healing": "heart"}
const SCROLL_LANDSCAPES := {
	"attack": "scroll_sunset", "defense": "scroll_frost", "healing": "scroll_forest", "universal": "scroll_twilight",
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


## 通用牌中，地图专用画卷轴，攻防都能打的画骰子。疗牌始终画爱心。
static func scroll_icon(info: Dictionary) -> String:
	var category: String = info.get("category", "")
	if category == "universal" and "beforeAttackRoll" in info.get("timings", []):
		return "d6"
	return SCROLL_ICONS.get(category, "scroll")


## 正式卡图到位前共用四幅山景。同一张卷轴在手牌和背包里使用同一张图。
static func scroll_art(kind: String, category: String) -> Texture2D:
	var sprite: String = SCROLL_LANDSCAPES.get(category, "scroll_twilight")
	match kind:
		"frostNail", "leapForward": sprite = "scroll_frost"
		"thickArmor": sprite = "scroll_forest"
		"firstAidBandage": sprite = "scroll_sunset"
		"throneBreakerStrike": sprite = "scroll_twilight"
	return scaled(sprite, 64)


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


static func _traveler_texture(color: Color, factor: int, flip: bool) -> Texture2D:
	var seat := maxi(0, Palette.SEAT_COLORS.find(color))
	return _battle_texture("res://assets/battle/travelers/seat_%d.png" % seat, factor, flip)


static func battle_enemy(enemy_id: String, is_boss := false) -> Texture2D:
	return _enemy_texture(enemy_id, Palette.UNIT, is_boss)


static func enemy_portrait(enemy_id: String) -> Texture2D:
	return _enemy_texture(enemy_id, 1, false)


static func equipment_icon(category: String) -> Texture2D:
	var path := "res://assets/icons/eq_%s.png" % category
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return scaled({"weapon": "sword", "armor": "shield", "shoes": "bag", "accessory": "star"}.get(category, "bag"), 24)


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
	var image: Image = (load(PATH % sprite) as Texture2D).get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image


static func _enlarge(image: Image, size: int) -> ImageTexture:
	return _multiply(image, maxi(1, size / image.get_width()))


static func _multiply(image: Image, factor: int) -> ImageTexture:
	if factor > 1:
		image.resize(image.get_width() * factor, image.get_height() * factor, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)
