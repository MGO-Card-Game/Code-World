extends SceneTree

## godot --headless --path godot --script ../scripts/art/import-forge.gd -- 房间原稿 工具原稿
const SHOP := "res://assets/shop/"
const CELL := 64


func _initialize() -> void:
	var paths := OS.get_cmdline_user_args()
	if paths.size() != 2:
		printerr("Expected an opaque forge and a transparent hammer/chisel pair")
		quit(1)
		return
	var room := Image.load_from_file(paths[0])
	var tools := Image.load_from_file(paths[1])
	if room == null or tools == null or room.detect_alpha() != Image.ALPHA_NONE or tools.detect_alpha() == Image.ALPHA_NONE:
		quit(1)
		return
	room.convert(Image.FORMAT_RGB8)
	room.resize(480, 270, Image.INTERPOLATE_NEAREST)
	tools.convert(Image.FORMAT_RGBA8)
	var sheet := Image.create(CELL * 2, CELL, false, Image.FORMAT_RGBA8)
	var w := tools.get_width() / 2
	for i in 2:
		var tool := tools.get_region(Rect2i(i * w, 0, w, tools.get_height()))
		var data := tool.get_data()
		for offset in range(3, data.size(), 4):
			data[offset] = 255 if data[offset] >= 128 else 0
		tool.set_data(w, tool.get_height(), false, Image.FORMAT_RGBA8, data)
		if not tool.get_used_rect().has_area():
			quit(1)
			return
		tool = tool.get_region(tool.get_used_rect())
		tool.resize(roundi(float(tool.get_width()) * (CELL - 2) / tool.get_height()), CELL - 2, Image.INTERPOLATE_NEAREST)
		var pos := Vector2i(i * CELL + (CELL - tool.get_width()) / 2, 1)
		sheet.blit_rect(tool, Rect2i(Vector2i.ZERO, tool.get_size()), pos)
	if room.save_png(SHOP + "forge_workshop.png") != OK or sheet.save_png(SHOP + "forge_tools.png") != OK:
		quit(1)
		return
	quit()
