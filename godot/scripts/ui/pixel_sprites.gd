class_name PixelSprites
extends RefCounted

## 像素图的取用口。调用方只说想要多大，放大倍数由图片的原生尺寸推出，且只取整数，
## 所以把占位图换成更高精度的同名文件时不用改布局。

const Palette = preload("res://scripts/ui/ui_theme.gd")
const PATH := "res://assets/sprites/%s.png"

const TILE_ICONS := {
	"start": "tent", "gate": "gate", "event": "quest", "battle": "sword", "elite": "skull",
	"treasure": "chest", "blessing": "star", "spring": "drop", "shop": "bag", "tunnel": "cave", "boss": "crown",
}
const BOSS_SPRITES := {"banditChief": "bandit"}
const SCROLL_ICONS := {"攻": "sword", "防": "shield", "通": "scroll", "疗": "heart"}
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


static func boss(enemy_id: String, size: int) -> Texture2D:
	return battle_enemy(enemy_id, size, true)


static func battle_traveler(color: Color, size: int, flip := false) -> Texture2D:
	var seat := maxi(0, Palette.SEAT_COLORS.find(color))
	return _battle_texture("res://assets/battle/travelers/seat_%d.png" % seat, size, flip)


static func battle_enemy(enemy_id: String, size: int, is_boss := false) -> Texture2D:
	var path := "res://assets/battle/enemies/%s.png" % enemy_id
	if ResourceLoader.exists(path):
		return _battle_texture(path, size)
	if is_boss or ContentCatalog.enemy_info(enemy_id).get("tier") == "boss":
		return scaled(BOSS_SPRITES.get(enemy_id, "crown"), size)
	return scaled("slime" if enemy_id == "slime" else "skull", size)


static func _battle_texture(path: String, size: int, flip := false) -> Texture2D:
	var key := "%s@%d:%s" % [path, size, flip]
	if not _cache.has(key):
		var image := (load(path) as Texture2D).get_image()
		if flip:
			image.flip_x()
		_cache[key] = _enlarge(image, size)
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
	var factor := maxi(1, size / image.get_width())
	if factor > 1:
		image.resize(image.get_width() * factor, image.get_height() * factor, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)
