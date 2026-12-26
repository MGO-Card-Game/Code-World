extends SceneTree

## 按 WO43 原稿导入空柜台和 3×2 底座，每格 96×64，底边中心对齐。
const FOLDER := "res://assets/shop/"
const REGIONS := {"foothill": "forest", "mountainside": "cloud", "summit": "star"}
const CELL := Vector2i(96, 64)
const SIZES := [
	Vector2i(62, 54), Vector2i(61, 52), Vector2i(80, 28),
	Vector2i(90, 32), Vector2i(84, 30), Vector2i(78, 30),
]


func _initialize() -> void:
	var paths := OS.get_cmdline_user_args()
	var region := paths[3] if paths.size() == 4 else "foothill"
	if paths.size() not in [3, 4] or not REGIONS.has(region):
		printerr("Expected a room, 3 x 2 displays and 1 x 2 navigation sprites, followed by foothill, mountainside or summit.")
		quit(1)
		return
	var prefix: String = REGIONS[region]
	var room := Image.load_from_file(paths[0])
	var sheet := _binary_alpha(paths[1])
	var nav := _binary_alpha(paths[2])
	if room == null or room.detect_alpha() != Image.ALPHA_NONE or sheet == null or nav == null:
		quit(1)
		return
	room.convert(Image.FORMAT_RGB8)
	room.resize(480, 270, Image.INTERPOLATE_NEAREST)
	var atlas := Image.create(CELL.x * 3, CELL.y * 2, false, Image.FORMAT_RGBA8)
	var source := sheet.get_size() / Vector2i(3, 2)
	for i in SIZES.size():
		var index := Vector2i(i % 3, i / 3)
		var sprite := sheet.get_region(Rect2i(index * source, source))
		if not sprite.get_used_rect().has_area():
			quit(1)
			return
		sprite = sprite.get_region(sprite.get_used_rect())
		var size: Vector2i = SIZES[i]
		sprite.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
		var origin := index * CELL + Vector2i((CELL.x - size.x) / 2, CELL.y - size.y)
		atlas.blit_rect(sprite, Rect2i(Vector2i.ZERO, size), origin)
	# 导航图集的上下两个按钮之间保留透明间隔。
	var buttons := Image.create(78, 72, false, Image.FORMAT_RGBA8)
	var split := roundi(nav.get_height() * 0.58)
	for i in 2:
		var part := nav.get_region(Rect2i(0, 0 if i == 0 else split, nav.get_width(), split if i == 0 else nav.get_height() - split))
		if not part.get_used_rect().has_area():
			printerr("Missing navigation sprite ", i)
			quit(1)
			return
		part = part.get_region(part.get_used_rect())
		part.resize(78 if i == 0 else 68, 36 if i == 0 else 30, Image.INTERPOLATE_NEAREST)
		buttons.blit_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i.ZERO if i == 0 else Vector2i(5, 39))
	var displays := "displays.png" if region == "foothill" else prefix + "_displays.png"
	if room.save_png(FOLDER + prefix + "_counter.png") != OK or atlas.save_png(FOLDER + displays) != OK \
			or buttons.save_png(FOLDER + prefix + "_nav.png") != OK:
		quit(1)
		return
	quit()


func _binary_alpha(path: String) -> Image:
	var sheet := Image.load_from_file(path)
	if sheet == null or sheet.detect_alpha() == Image.ALPHA_NONE:
		return null
	sheet.convert(Image.FORMAT_RGBA8)
	var pixels := sheet.get_data()
	for offset in range(3, pixels.size(), 4):
		pixels[offset] = 255 if pixels[offset] >= 128 else 0
	sheet.set_data(sheet.get_width(), sheet.get_height(), false, Image.FORMAT_RGBA8, pixels)
	return sheet
