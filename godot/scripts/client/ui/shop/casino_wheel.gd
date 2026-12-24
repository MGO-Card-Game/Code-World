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

var slices := []
var angle := 0.0
var prize := ""
var settled := false
var _start := 0.0
var _end := 0.0
var _event := -1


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
	hide()


func animate(event: Dictionary, progress: float) -> void:
	if _event != event.id:
		_event = event.id
		prize = event.wheelPrize
		_start = angle
		for segment: Dictionary in slices:
			if segment.kind == prize:
				var target: float = POINTER - segment.start - segment.arc * 0.5
				_end = _start + TAU * 3 + fposmod(target - _start, TAU)
				break
	var t := clampf(progress / Visual.WHEEL_STOP_AT, 0.0, 1.0)
	angle = lerpf(_start, _end, 1.0 - pow(1.0 - t, 3))
	if settled != (t == 1.0):
		settled = t == 1.0
		queue_redraw()


func _draw() -> void:
	var y := 16
	for segment: Dictionary in slices:
		var lit: bool = settled and segment.kind == prize
		var tint: Color = segment.tint
		draw_rect(Rect2(0, y - 15, size.x, 30), Palette.FIELD_BG.lerp(tint, 0.28 if lit else 0.04))
		draw_rect(Rect2(0, y - 15, 3, 30), tint)
		Art.icon(self, segment.icon, Vector2(27, y))
		Art.text(self, segment.label, Vector2(92, y), Palette.TEXT)
		var track := size.x - 212
		draw_rect(Rect2(148, y - 3, track, 6), Palette.INK)
		draw_rect(Rect2(148, y - 3, roundf(track * segment.arc / TAU), 6), tint)
		Art.text(self, segment.percent, Vector2(size.x - 31, y), tint)
		y += 33


func draw_wheel(canvas: Control) -> void:
	if not visible:
		return
	var clip := Rect2(16, 16, 370, 394)
	canvas.draw_style_box(Palette.pixel_box(Palette.INK, Palette.BORDER_WARM, 0), clip.grow(6))
	var casino := preload("res://assets/events/casinoRoulette.png")
	canvas.draw_texture_rect_region(casino, clip, Rect2(10, 6, clip.size.x / 3, clip.size.y / 3))
	canvas.draw_rect(clip, Color(Palette.INK, 0.46))
	for ring: Array in [[168, Palette.INK], [165, Palette.BORDER_WARM], [161, Palette.WOOD], [152, Palette.GOLD], [150, Palette.INK]]:
		canvas.draw_circle(CENTER, ring[0], ring[1])
	for i in 36:
		var p := CENTER + Vector2.from_angle(angle + TAU * i / 36) * 157
		canvas.draw_rect(Rect2(p.round() - Vector2(2, 2), Vector2(4, 4)), Palette.GOLD_BRIGHT if i % 3 == 0 else Palette.BORDER_WARM)
	for segment: Dictionary in slices:
		var a: float = angle + segment.start
		var lit: bool = settled and segment.kind == prize
		var points := PackedVector2Array([CENTER])
		var steps := ceili(segment.arc * 36)
		for i in steps + 1:
			points.append(CENTER + Vector2.from_angle(a + segment.arc * i / steps) * RADIUS)
		var tint: Color = segment.tint
		canvas.draw_colored_polygon(points, Palette.INK.lerp(tint, 0.73 if lit else 0.38))
		canvas.draw_arc(CENTER, RADIUS - 6, a, a + segment.arc, steps, tint, 4)
		canvas.draw_line(CENTER, points[1], Palette.INK, 3)
		var at := (CENTER + Vector2.from_angle(a + segment.arc / 2) * 102).round()
		Art.icon(canvas, segment.icon, at, 1 if segment.arc < 0.5 else 2)
	canvas.draw_circle(CENTER, 31, Palette.INK)
	canvas.draw_circle(CENTER, 28, Palette.GOLD)
	canvas.draw_circle(CENTER, 25, Palette.WOOD)
	Art.icon(canvas, Sprites.scaled("d6", 32), CENTER)
	for i in 10:
		var width := 40 - i * 4
		canvas.draw_rect(Rect2(CENTER.x - width / 2, 26 + i * 4, width, 4), Palette.GOLD_BRIGHT if i < 8 else Palette.TEXT)
