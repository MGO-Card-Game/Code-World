extends SceneTree

## 输入原画按 ShopArt 中的地区和分组命名。每个图标先去透明边，再以相同的像素尺度放回图集。
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const SIDE := Art.ICON_SIZE
const COLS := Art.ATLAS_COLUMNS


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		printerr("Usage: godot --headless --path godot --script ../scripts/art/import-shop-art.gd -- <originals>")
		quit(1)
		return
	var source := DirAccess.open(args[0]).get_current_dir()
	var target := ProjectSettings.globalize_path(Art.FOLDER).simplify_path()
	if source.simplify_path().nocasecmp_to(target) == 0 or DirAccess.make_dir_recursive_absolute(target) != OK:
		printerr("Use a separate source directory")
		quit(1)
		return
	for key: String in Art.PORTRAITS + Art.SCENES.values():
		var file := key + ".png"
		var scene := Image.load_from_file(source.path_join(file))
		var size := Vector2i(160, 160 if key == "camp" else 212) if key in Art.PORTRAITS else Vector2i(480, 270)
		if scene == null or scene.get_width() < size.x or scene.get_height() < size.y or scene.detect_alpha() != Image.ALPHA_NONE:
			printerr("Expected an opaque scene: ", file)
			quit(1)
			return
		scene.convert(Image.FORMAT_RGB8)
		if key not in Art.PORTRAITS:
			var crop := Vector2i(16, 9) * mini(scene.get_width() / 16, scene.get_height() / 9)
			scene = scene.get_region(Rect2i((scene.get_size() - crop) / 2, crop))
		scene.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
		if scene.save_png(target.path_join(file)) != OK:
			quit(1)
			return
	var items := _load_items(source)
	if items.is_empty():
		quit(1)
		return
	var atlas := Image.create(COLS * SIDE, ceili(float(items.size()) / COLS) * SIDE, false, Image.FORMAT_RGBA8)
	for i in items.size():
		var icon := items[i]
		var offset := Vector2i(i % COLS, i / COLS) * SIDE + (Vector2i.ONE * SIDE - icon.get_size()) / 2
		atlas.blit_rect(icon, Rect2i(Vector2i.ZERO, icon.get_size()), offset)
	print("Imported %d portraits, %d rooms, %d icons." % [Art.PORTRAITS.size(), Art.SCENES.size(), items.size()])
	quit(0 if atlas.save_png(target.path_join("items.png")) == OK else 1)


func _load_items(source: String) -> Array[Image]:
	var items: Array[Image] = []
	for key: String in Art.SHEETS:
		var sheet := Image.load_from_file(source.path_join(key + ".png"))
		if sheet == null or sheet.detect_alpha() == Image.ALPHA_NONE:
			printerr("Expected a transparent atlas: ", key)
			return []
		sheet.convert(Image.FORMAT_RGBA8)
		# 压掉原稿透明区的微量残影，保持图标轮廓为实像素。
		var pixels := sheet.get_data()
		for offset in range(3, pixels.size(), 4):
			pixels[offset] = 255 if pixels[offset] >= 128 else 0
		sheet.set_data(sheet.get_width(), sheet.get_height(), false, Image.FORMAT_RGBA8, pixels)
		var count: int = Art.SHEETS[key].size()
		var columns := 4 if count == 12 else 3
		# summitGear 原稿的最后两格是赐福，商栈仅取前四格。
		var rows := ceili(float(count) / columns)
		var horizontal := _cuts(sheet, columns, false)
		var vertical := _cuts(sheet, rows, true)
		for i in count:
			var cell := Vector2i(i % columns, i / columns)
			var start := Vector2i(horizontal[cell.x], vertical[cell.y])
			var end := Vector2i(horizontal[cell.x + 1], vertical[cell.y + 1])
			var item := sheet.get_region(Rect2i(start, end - start))
			var used := item.get_used_rect()
			if not used.has_area() or used.position.x == 0 or used.position.y == 0 or used.end.x == item.get_width() or used.end.y == item.get_height():
				printerr("Check gutters in ", key, " #", i, " ", used, " / ", item.get_size())
				return []
			var icon := item.get_region(used)
			var scale := float(SIDE - 2) / maxi(used.size.x, used.size.y)
			icon.resize(roundi(used.size.x * scale), roundi(used.size.y * scale), Image.INTERPOLATE_NEAREST)
			items.append(icon)
	return items


## 每条分隔线在标称网格左右寻找最近的全透明像素行或列，兼容原稿外侧留白不等。
func _cuts(sheet: Image, count: int, rows: bool) -> Array[int]:
	var length := sheet.get_height() if rows else sheet.get_width()
	var cuts: Array[int] = [0]
	for i in range(1, count):
		var center := i * length / count
		var cut := center
		for delta in range(length / count / 2):
			var coordinate := center + (1 if delta % 2 else -1) * ((delta + 1) / 2)
			var line := Rect2i(0, coordinate - 1, sheet.get_width(), 2) if rows else Rect2i(coordinate - 1, 0, 2, sheet.get_height())
			if not sheet.get_region(line).get_used_rect().has_area():
				cut = coordinate
				break
		cuts.append(cut)
	cuts.append(length)
	return cuts
