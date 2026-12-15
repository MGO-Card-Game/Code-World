extends SceneTree

## 在仓库根目录运行。只处理指定的原稿，输出到调用者指定的目录，不改原图。
const CELLS := {
	"frostFang": Vector2i(278, 108),
	"dragon": Vector2i(284, 120),
	"dragon_body": Vector2i(574, 191),
	"dragon_claw": Vector2i(104, 82),
	"traveler_back": Vector2i(42, 48),
	"ice_shelf": Vector2i(480, 270),
	"cloud_altar": Vector2i(480, 270),
}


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
	if cell.y == 270:
		image.convert(Image.FORMAT_RGB8)
		image.resize(cell.x, cell.y, Image.INTERPOLATE_NEAREST)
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
	if absi(roundi(float(image.get_width()) * height / image.get_height()) - width) > 1:
		printerr("Unexpected silhouette proportions: ", image.get_size(), " for ", cell)
		return null
	image.resize(width, height, Image.INTERPOLATE_NEAREST)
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
