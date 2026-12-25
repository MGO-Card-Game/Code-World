extends Control

const Visual = preload("res://scripts/client/playback/visual_state.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Art = preload("res://scripts/client/ui/art/journey_art.gd")
const ShopArt = preload("res://scripts/client/ui/art/shop_art.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const NAMES := {"gold":"金币", "scroll":"随机卷轴", "equipment":"随机装备", "statGrowth":"永久成长", "bust":"空格"}
const TINTS := {"gold":Palette.GOLD, "scroll":Palette.RARITY_LINE.R, "equipment":Palette.RARITY_LINE.SR,
	"statGrowth":Palette.HEALING, "bust":Palette.DANGER}
const POINTER := -PI / 2
const RADIUS := 148
const CENTER := Vector2(201, 213)

const WHEEL_TEX_R := 84 # 低分辨率像素轮盘半径，2× 整数放大至 168px。

var slices := []
var angle := 0.0
var prize := ""
var settled := false
var _start := 0.0
var _end := 0.0
var _event := -1
var _wheel_tex: ImageTexture
var _wheel_lit_key := ""


func _init() -> void:
	hide()
	custom_minimum_size.y = 164
	mouse_filter = MOUSE_FILTER_IGNORE
	var outcomes: Array = Rules.load_rules().casino.outcomes
	var total := 0.0
	for entry: Array in outcomes:
		total += float(entry[1])
	var offset := 0.0
	var odds := PackedStringArray()
	for entry: Array in outcomes:
		var kind: String = entry[0]
		var share := float(entry[1]) / total
		var pct := String.num(share * 100, 2).trim_suffix(".0") + "%"
		var label: String = NAMES[kind]
		slices.append({"kind":kind, "start":offset, "arc":share * TAU, "tint":TINTS[kind],
			"icon":_symbol(kind), "label":label, "percent":pct})
		odds.append(label + " " + pct)
		offset += share * TAU
	accessibility_name = "奖池概率  " + "，".join(odds)
	_rebuild_wheel_texture("")


func _symbol(kind: String) -> Texture2D:
	match kind:
		"gold": return ShopArt.icon("purse")
		"scroll": return ShopArt.icon("mystery")
		"equipment": return ShopArt.icon("sword")
		"statGrowth": return Sprites.scaled("star", 32)
		_: return Sprites.scaled("skull", 32)


func reset() -> void:
	_event = -1
	prize = ""
	angle = 0
	settled = false
	_rebuild_wheel_texture("")
	hide()


func animate(event: Dictionary, progress: float) -> void:
	if _event != event.id:
		_event = event.id
		prize = event.wheelPrize
		_start = angle
		_rebuild_wheel_texture("")
		for segment: Dictionary in slices:
			if segment.kind == prize:
				var target: float = POINTER - segment.start - segment.arc * 0.5
				_end = _start + TAU * 3 + fposmod(target - _start, TAU)
				break
	var t := clampf(progress / Visual.WHEEL_STOP_AT, 0.0, 1.0)
	angle = lerpf(_start, _end, 1.0 - pow(1.0 - t, 3))
	if settled != (t == 1.0):
		settled = t == 1.0
		_rebuild_wheel_texture(prize if settled else "")
		queue_redraw()


func _rebuild_wheel_texture(lit_kind: String) -> void:
	if _wheel_tex != null and _wheel_lit_key == lit_kind:
		return
	_wheel_lit_key = lit_kind
	var side := WHEEL_TEX_R * 2
	var img := Image.create(side, side, false, Image.FORMAT_RGBA8)
	var c := float(WHEEL_TEX_R) - 0.5
	for py in side:
		var dy := float(py) - c
		for px in side:
			var dx := float(px) - c
			var r := sqrt(dx * dx + dy * dy)
			if r > 84.0:
				continue
			if r > 82.0:
				img.set_pixel(px, py, Palette.INK)
			elif r > 80.0:
				img.set_pixel(px, py, Palette.BORDER_WARM)
			elif r > 76.0:
				img.set_pixel(px, py, Palette.WOOD)
			elif r > 74.0:
				img.set_pixel(px, py, Palette.GOLD)
			elif r > 72.5:
				img.set_pixel(px, py, Palette.INK)
			elif r <= 12.5:
				img.set_pixel(px, py, Palette.WOOD)
			elif r <= 14.0:
				img.set_pixel(px, py, Palette.GOLD)
			elif r <= 15.5:
				img.set_pixel(px, py, Palette.INK)
			else:
				var theta := fposmod(atan2(dy, dx), TAU)
				var col := Palette.WOOD_INSET
				for seg: Dictionary in slices:
					var s0: float = seg.start
					var s1: float = s0 + seg.arc
					if theta >= s0 and theta < s1:
						var tint: Color = seg.tint
						var is_lit: bool = not lit_kind.is_empty() and seg.kind == lit_kind
						var edge_dist := minf(theta - s0, s1 - theta) * r
						if edge_dist < 1.2:
							col = Palette.INK
						elif r > 69.0:
							col = Palette.GOLD_BRIGHT if is_lit else tint
						else:
							col = Palette.INK.lerp(tint, 0.72 if is_lit else 0.38)
						break
				img.set_pixel(px, py, col)
	for i in 36:
		var a := TAU * float(i) / 36.0
		var sx := roundi(c + cos(a) * 78.2)
		var sy := roundi(c + sin(a) * 78.2)
		var stud := Palette.GOLD_BRIGHT if i % 3 == 0 else Palette.BORDER_WARM
		for oy in range(-1, 1):
			for ox in range(-1, 1):
				var tx := sx + ox
				var ty := sy + oy
				if tx >= 0 and tx < side and ty >= 0 and ty < side:
					img.set_pixel(tx, ty, stud)
	_wheel_tex = ImageTexture.create_from_image(img)


func _draw() -> void:
	var y := 16
	for segment: Dictionary in slices:
		var lit: bool = settled and segment.kind == prize
		var tint: Color = segment.tint
		var row_rect := Rect2(0, y - 15, size.x, 30)
		draw_rect(row_rect, Palette.WOOD_GROUND.lerp(tint, 0.30 if lit else 0.05))
		draw_rect(row_rect, Palette.GOLD_BRIGHT if lit else Palette.WOOD_LINE, false, 1)
		draw_rect(Rect2(1, y - 14, 4, 28), tint)
		Art.icon(self, segment.icon, Vector2(27, y))
		Art.text(self, segment.label, Vector2(92, y), Palette.GOLD_BRIGHT if lit else Palette.TEXT)
		var track := size.x - 212
		var track_rect := Rect2(148, y - 4, track, 8)
		draw_rect(track_rect, Palette.INK)
		draw_rect(track_rect.grow(-1), Palette.WOOD_INSET)
		var fill_w := maxi(2, roundi((track - 2) * segment.arc / TAU))
		draw_rect(Rect2(149, y - 3, fill_w, 6), tint)
		draw_rect(Rect2(149, y - 3, fill_w, 2), tint.lightened(0.28))
		Art.text(self, segment.percent, Vector2(size.x - 31, y), tint)
		y += 33


func draw_wheel(canvas: Control) -> void:
	if not visible:
		return
	var clip := Rect2(16, 16, 370, 394)
	canvas.draw_style_box(Palette.wood_panel(0), clip.grow(6))
	var casino := preload("res://assets/events/casinoRoulette.png")
	canvas.draw_texture_rect_region(casino, clip, Rect2(10, 6, clip.size.x / 3, clip.size.y / 3))
	canvas.draw_rect(clip, Color(Palette.INK, 0.46))
	if _wheel_tex != null:
		canvas.draw_set_transform(CENTER, angle)
		canvas.draw_texture_rect(_wheel_tex, Rect2(-WHEEL_TEX_R * 2, -WHEEL_TEX_R * 2, WHEEL_TEX_R * 4, WHEEL_TEX_R * 4), false)
		canvas.draw_set_transform(Vector2.ZERO)
	for segment: Dictionary in slices:
		var a: float = angle + segment.start
		var at := (CENTER + Vector2.from_angle(a + segment.arc / 2) * 102).round()
		Art.icon(canvas, segment.icon, at, 1 if segment.arc < 0.5 else 2)
	Art.icon(canvas, Sprites.scaled("d6", 32), CENTER)
	for i in 10:
		var width := 40 - i * 4
		canvas.draw_rect(Rect2(CENTER.x - width / 2 - 2, 24 + i * 4, width + 4, 4), Palette.INK)
		canvas.draw_rect(Rect2(CENTER.x - width / 2, 26 + i * 4, width, 4), Palette.GOLD_BRIGHT if i < 8 else Palette.TEXT)
