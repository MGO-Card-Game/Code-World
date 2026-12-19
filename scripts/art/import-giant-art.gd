extends SceneTree

## 在仓库根目录运行。只处理指定的原稿，输出到调用者指定的目录，不改原图。
const CELLS := {
	"frostFang": Vector2i(278, 108),
	"dragon": Vector2i(299, 187),
	"dragon_claw": Vector2i(185, 113),
	"traveler_summit": Vector2i(68, 52),
	"traveler_thrust": Vector2i(90, 56),
	"traveler_back": Vector2i(42, 48),
	"ice_shelf": Vector2i(480, 270),
	"cloud_altar": Vector2i(480, 270),
}

# 举剑和突刺共用普通战旅者的布料色。龙头与前爪共用另一套紫金色板。
const TRAVELER := [
	Color("0d0914"), Color("211632"), Color("15294a"), Color("184770"), Color("3391c3"),
	Color("55bde8"), Color("93d5dc"), Color("3f2839"), Color("593f4f"), Color("75443f"),
	Color("86524d"), Color("9a5f50"), Color("b47356"), Color("d49163"), Color("f2b577"),
	Color("fed19c"), Color("915526"), Color("ce9038"), Color("f9c65d"), Color("ffef99"),
	Color("505168"), Color("87849b"), Color("b8ac93"), Color("c4c1c2"), Color("eae0c9"),
]
const DRAGON := [
	Color("0d0914"), Color("170922"), Color("2b123f"), Color("402051"), Color("512160"),
	Color("662d7f"), Color("843f9f"), Color("9d51b0"), Color("b46ec4"), Color("d484d2"),
	Color("efb2ea"), Color("54203e"), Color("793d54"), Color("99565e"), Color("c27a8b"),
	Color("351628"), Color("613b30"), Color("804227"), Color("9d5426"), Color("b96b31"),
	Color("d38c50"), Color("f3b555"), Color("ffda74"), Color("ffefb3"), Color("fff8d1"),
	Color("801e1e"), Color("c33819"), Color("f35416"), Color("fd801c"), Color("ffb02f"),
	Color("ffef58"), Color("fff9be"),
]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or not CELLS.has(args[0]):
		printerr("Usage: godot --headless --script scripts/art/import-giant-art.gd -- <id> <source.png> <output-directory>")
		quit(1)
		return
	var path := args[2].path_join(args[0] + ".png")
	var root := DirAccess.open(".").get_current_dir()
	var source := args[1] if args[1].is_absolute_path() else root.path_join(args[1])
	var target := path if path.is_absolute_path() else root.path_join(path)
	if source.simplify_path().nocasecmp_to(target.simplify_path()) == 0:
		printerr("Choose an output directory outside the source file's location.")
		quit(1)
		return
	var image := Image.load_from_file(source)
	if image == null or DirAccess.make_dir_recursive_absolute(args[2]) != OK:
		quit(1)
		return
	var cell: Vector2i = CELLS[args[0]]
	if args[0] in ["ice_shelf", "cloud_altar"]:
		image.convert(Image.FORMAT_RGB8)
		image.resize(cell.x, cell.y, Image.INTERPOLATE_BILINEAR if args[0] == "cloud_altar" else Image.INTERPOLATE_NEAREST)
	else:
		image = _sprite(image, cell)
		if image == null:
			quit(1)
			return
	print(path, " ", image.get_size())
	quit(image.save_png(path))


func _sprite(image: Image, cell: Vector2i) -> Image:
	image.convert(Image.FORMAT_RGBA8)
	var pixels := image.get_data()
	for index in range(3, pixels.size(), 4):
		pixels[index] = 255 if pixels[index] >= 160 else 0
	image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, pixels)
	var body := image.get_used_rect()
	if not body.has_area() or image.detect_alpha() == Image.ALPHA_NONE:
		printerr("Expected a transparent sprite.")
		return null
	image = image.get_region(body)
	var height := cell.y - 4
	var width := cell.x - 4
	var summit := cell not in [CELLS.frostFang, CELLS.traveler_back]
	var expected := roundi(float(image.get_width()) * height / image.get_height())
	if absi(expected - width) > (ceili(width * 0.10) if summit else 2):
		printerr("Unexpected silhouette proportions: ", image.get_size(), " for ", cell)
		return null
	image.resize(width, height, Image.INTERPOLATE_NEAREST)
	if summit:
		_index_colors(image, TRAVELER if cell in [CELLS.traveler_summit, CELLS.traveler_thrust] else DRAGON)
	var output := Image.create(cell.x, cell.y, false, Image.FORMAT_RGBA8)
	output.fill(Color.TRANSPARENT)
	output.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(2, 2))
	# 与原有战斗立绘统一为一像素墨线和无半透明边缘。
	for y in range(1, cell.y - 1):
		for x in range(1, cell.x - 1):
			if output.get_pixel(x, y).a == 0:
				continue
			for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN,
					Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
				if output.get_pixelv(Vector2i(x, y) + offset).a == 0:
					output.set_pixel(x, y, Color("0d0914"))
					break
	return output


# 按 RGB 距离映射到色板，不引入抖动或半透明过渡。
func _index_colors(image: Image, palette: Array) -> void:
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.a == 0:
				continue
			var best := Color.BLACK
			var distance := INF
			for ink: Color in palette:
				var diff := c - ink
				var d := diff.r * diff.r + diff.g * diff.g + diff.b * diff.b
				if d < distance:
					best = ink
					distance = d
			image.set_pixel(x, y, best)
