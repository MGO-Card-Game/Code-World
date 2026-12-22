extends RefCounted

## 和像素边框用同一套 2×2 像素。按钮只在切换用途时更换图标。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const COLORS := {
	"w": Palette.TEXT, "g": Palette.GOLD_BRIGHT, "s": Color("c68d52"),
	"r": Color("ff8061"), "a": Color("78d7cc"), "b": Color("499c9d"),
}
const LENS := [
	"..www.....",
	".w...w....",
	"w.....w...",
	"w.ggg.w...",
	"w.....w...",
	".w...w....",
	"..wwwsg...",
	"......sgg.",
	".......sgg",
	"........s.",
]
const MAP := [
	".....gg...",
	".ww.ggsg..",
	"wwwwggsgww",
	"wwswggsrww",
	"waswgaargw",
	"aaswaaagww",
	"wwsaggsgww",
	"wwawggsgww",
	".wssggs..w",
	"....gs....",
]
const PIN := [
	"...rrrr...",
	"..rwwwrr..",
	"..rw..wr..",
	"..rw..wr..",
	"..rrwwrr..",
	"...rrrr...",
	"....rr....",
	"..s....s..",
	".g......g.",
	"..gggggg..",
]
const FOCUS := [
	"wwww..wwww",
	"w........w",
	"w........w",
	"w...gg...w",
	"...g..g...",
	"...g..g...",
	"w...gg...w",
	"w........w",
	"w........w",
	"wwww..wwww",
]
const RESTORE := [
	"w........w",
	".w.w..w.w.",
	"..ww..ww..",
	".www..www.",
	"..........",
	"..........",
	".www..www.",
	"..ww..ww..",
	".w.w..w.w.",
	"w........w",
]
const VIEW := [
	"..........",
	"...wwww...",
	"..w....w..",
	".w..gg..w.",
	"w..gwwg..w",
	"w..gssg..w",
	".w..gg..w.",
	"..w....w..",
	"...wwww...",
	"..........",
]
const SPEED := [
	"..........",
	"..........",
	".w...g....",
	".ww..gg...",
	".www.ggg..",
	".www.ggg..",
	".ww..gg...",
	".w...g....",
	"..........",
	"..........",
]
const MENU := [
	"..........",
	".wwwwwwww.",
	".ssssssss.",
	"..........",
	".wwwwwwww.",
	".ssssssss.",
	"..........",
	".wwwwwwww.",
	".ssssssss.",
	"..........",
]
const SETTINGS := [
	"....gg....",
	".gg.gg.gg.",
	".ggwwwwgg.",
	"..ww..ww..",
	"ggw....wgg",
	"ssw....wss",
	"..ww..ww..",
	".gswwwwsg.",
	".ss.gg.ss.",
	"....ss....",
]
const LEAVE := [
	"wwwwww....",
	"w....w....",
	"w.....r...",
	"w......r..",
	"w..rrrrrr.",
	"w..rrrrrr.",
	"w......r..",
	"w.....r...",
	"w....w....",
	"wwwwww....",
]
const ARROW := [
	"..........",
	".....gg...",
	"....gg....",
	"...gg.....",
	"..gg......",
	"..gg......",
	"...gg.....",
	"....gg....",
	".....gg...",
	"..........",
]
const GLYPHS := {
	"zoom_in": LENS, "zoom_out": LENS, "overview": MAP, "locate": PIN,
	"focus": FOCUS, "restore": RESTORE, "menu": MENU, "leave": LEAVE,
	"previous": ARROW, "next": ARROW, "view": VIEW, "speed": SPEED, "settings": SETTINGS,
}

static var _icons: Dictionary[String, Texture2D] = {}


static func get_icon(kind: String) -> Texture2D:
	if not _icons.has(kind):
		var pixels: Array = GLYPHS[kind]
		var image := Image.create(10, 10, false, Image.FORMAT_RGBA8)
		for y in pixels.size():
			for x in pixels[y].length():
				var ink: String = pixels[y][x]
				if ink != ".":
					image.set_pixel(x, y, COLORS[ink])
		if kind == "next":
			image.flip_x()
		if kind == "zoom_in":
			image.fill_rect(Rect2i(3, 2, 1, 3), Palette.GOLD_BRIGHT)
		image.resize(10 * Palette.UNIT, 10 * Palette.UNIT, Image.INTERPOLATE_NEAREST)
		_icons[kind] = ImageTexture.create_from_image(image)
	return _icons[kind]
