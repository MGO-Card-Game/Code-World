extends SceneTree

## 每份原稿按内容目录的事件 ID 命名。只处理提供的文件，允许分批导入。
const SIZE := 144


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		printerr("Usage: godot --headless --path godot --script ../scripts/art/import-event-art.gd -- <source-directory>")
		quit(1)
		return
	var src := DirAccess.open(args[0]).get_current_dir()
	var dest := ProjectSettings.globalize_path("res://assets/events").simplify_path()
	if src.simplify_path().nocasecmp_to(dest) == 0 or DirAccess.make_dir_recursive_absolute(dest) != OK:
		printerr("Use separate source and target directories.")
		quit(1)
		return
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content_catalog.json"))
	var count := 0
	for file in DirAccess.get_files_at(src):
		if file.get_extension() != "png":
			continue
		var image := Image.load_from_file(src.path_join(file))
		if file.get_basename() not in catalog.mapEvents or image == null or image.get_width() != image.get_height() \
				or image.get_width() < SIZE or image.detect_alpha() != Image.ALPHA_NONE:
			printerr("Expected an opaque, square event illustration: ", file)
			quit(1)
			return
		image.convert(Image.FORMAT_RGB8)
		image.resize(SIZE, SIZE, Image.INTERPOLATE_NEAREST)
		if image.save_png(dest.path_join(file)) != OK:
			quit(1)
			return
		count += 1
	print("Imported %d event illustrations at %d x %d" % [count, SIZE, SIZE])
	quit(0 if count > 0 else 1)
