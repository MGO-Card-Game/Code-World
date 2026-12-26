extends TextureRect

## 物品框上沿和列表行共用同一排菱钻。鬼牌不参与常规分级，暗牌不显示标记。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const GRADES := ["N", "R", "SR", "PR"]
static var _cache := {}


func _init(grade := "", compact := false) -> void:
	name = "Rarity"
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	expand_mode = EXPAND_IGNORE_SIZE
	stretch_mode = STRETCH_KEEP_CENTERED
	size_flags_vertical = SIZE_SHRINK_CENTER
	present(grade, compact)


func _enter_tree() -> void:
	# 行内图标由容器预留宽度，贴边图标可能在入树前换牌，直接按贴图尺寸定位。
	expand_mode = EXPAND_KEEP_SIZE if get_parent() is Container else EXPAND_IGNORE_SIZE


func present(grade: String, compact := false) -> void:
	texture = _symbol(grade, compact)
	visible = texture != null
	accessibility_name = grade if visible else ""
	size = texture.get_size() if visible else Vector2.ZERO


static func _symbol(grade: String, compact: bool) -> Texture2D:
	return Sprites.scaled("skull", 12) if grade == "鬼牌" else gems(grade, compact)


## 常规款每颗 9×9，窄卡用 7×7。深色轮廓跨过边框，切换金色选中框时仍能识别原品质。
static func gems(grade: String, compact := false) -> Texture2D:
	var count := GRADES.find(grade) + 1
	if count == 0:
		return null
	var side := 7 if compact else 9
	var key := Vector2i(count, side)
	if not _cache.has(key):
		var image := Image.create(count * side, side, false, Image.FORMAT_RGBA8)
		var ink: Color = Palette.RARITY_LINE[grade]
		var shadow := ink.darkened(0.28)
		var light := ink.lightened(0.66)
		var radius := side / 2
		for index in count:
			var mid := index * side + radius
			for y in range(-radius, radius + 1):
				var span := radius - absi(y)
				var fill := shadow if y > 0 else ink
				for x in range(-span, span + 1):
					image.set_pixel(mid + x, radius + y, Palette.INK if absi(x) == span else fill)
			image.fill_rect(Rect2i(mid - 1, radius - 1, 2, 2), light)
		_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]


static func draw_top(host: Control, grade: String, compact := false, pixels := 1) -> void:
	draw_frame(host, Rect2(Vector2.ZERO, host.size), grade, compact, pixels)


static func draw_frame(host: CanvasItem, frame: Rect2, grade: String, compact := false, pixels := 1) -> void:
	var strip := _symbol(grade, compact)
	if strip == null:
		return
	var extent := strip.get_size() * pixels
	var offset := Vector2(6, 6) if grade == "鬼牌" else Vector2(roundf((frame.size.x - extent.x) * 0.5), 0)
	host.draw_texture_rect(strip, Rect2(frame.position + offset, extent), false)
