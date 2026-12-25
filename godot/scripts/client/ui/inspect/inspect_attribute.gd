extends Control

## 档案用小六边形表示面数，颗数单独显示。投掷用的骰面留给战斗演出。
const P = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Combat = preload("res://scripts/client/ui/inspect/inspect_combat.gd")
const BOOT := [
	".....oooooo.", ".....o++++o.", ".....oxxxxo.", ".....ox++xo.",
	".....oxxxxo.", "....ox+xxxo.", "...oxx+xxxo.", ".oo+xxxxxoo.",
	"o+xxxxxxxxo.", "ox+++ooo++o.", "ooooooooooo.",
]
const BOOT_INK := {"o": P.INK, "x": Color("ac7959"), "+": Color("edbf85")}
const DIE_X := 109
const VALUE_X := 75


class Dice extends Control:
	var spec := Vector2i.ZERO
	var text: String:
		get: return Combat.dice(spec)


var die: Dice
var text := ""
var _caption: String
var _glyph: String
var _value := 0


func _init(caption: String, glyph: String) -> void:
	_caption = caption
	_glyph = glyph
	custom_minimum_size = Vector2(0, 28)
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_PASS
	if glyph != "coin":
		die = Dice.new()
		die.mouse_filter = MOUSE_FILTER_PASS
		die.draw.connect(_draw_die)
		add_child(die)


func present(value: int, spec := Vector2i.ZERO, hint := "") -> void:
	if not text.is_empty() and _value == value and tooltip_text == hint and (die == null or die.spec == spec):
		return
	_value = value
	var movement := _glyph == "boot"
	text = _caption + " " + (Combat.dice(spec) if movement else str(value))
	accessibility_name = text
	tooltip_text = hint
	accessibility_description = hint
	if die != null:
		die.spec = spec
		die.accessibility_name = _caption + "骰 " + die.text
		die.tooltip_text = hint
		die.accessibility_description = hint
		# 热区只覆盖骰数和面数，保留左侧攻防说明。
		var left := DIE_X - 13
		if spec.x > 1:
			left -= 30 if movement else 20
		die.position = Vector2(left, 0)
		die.size = Vector2(DIE_X + 14 - left, custom_minimum_size.y)
		die.queue_redraw()
	queue_redraw()


func _draw() -> void:
	var y := floori(size.y / 2)
	if _glyph == "boot":
		for row in BOOT.size():
			for col in BOOT[row].length():
				var ink: String = BOOT[row][col]
				if ink != ".":
					draw_rect(Rect2(6 + col, y - 5 + row, 1, 1), BOOT_INK[ink])
	else:
		draw_texture(Sprites.scaled(_glyph, 12), Vector2(6, y - 6))
	draw_text(self, _caption, Vector2(36, y), Color("ddcbb5"))
	if _glyph == "coin":
		draw_text(self, str(_value), Vector2(VALUE_X, y), P.GOLD)
	elif _glyph != "boot":
		var x := 62 if die.spec.x > 1 else VALUE_X
		var width := P.FONT.get_string_size(str(_value), HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var pixels := 24 if width <= 2 * (die.position.x - x - 2) else 12
		draw_text(self, str(_value), Vector2(x, y), P.TEXT, pixels)


func _draw_die() -> void:
	var center := Vector2(DIE_X - die.position.x, floorf(die.size.y / 2))
	draw_pool(die, center, die.spec, false, _glyph == "boot")


static func draw_text(canvas: Control, label: String, center: Vector2, tint: Color, pixels := 12) -> void:
	var width := P.FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var offset := Vector2(-floorf(width / 2), P.FONT.get_ascent(pixels) - P.FONT.get_height(pixels) / 2)
	canvas.draw_string(P.FONT, (center + offset).round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, tint)


static func draw_pool(canvas: Control, center: Vector2, spec: Vector2i, enemy := false, movement := false) -> void:
	var tint := Color("dacdee") if enemy else P.GOLD_BRIGHT
	var inside := Color("1b1924") if enemy else Color("282025")
	var extra := 2 if spec.y >= 10 else 0
	if spec.x > 1:
		var shift := 34 if movement else 25 + extra
		draw_text(canvas, str(spec.x), center - Vector2(shift, 0), P.TEXT)
		draw_text(canvas, "×", center - Vector2(19 if movement else 17 + extra, 0), P.MUTED_COOL if enemy else P.MUTED)
	# 每两行收进一格，保留 2px 描边。两位数面数左右各扩 2px。
	for y in range(-10, 11):
		var outer := 11 + extra - ceili(absi(y) * 0.5)
		canvas.draw_rect(Rect2(center.x - outer, center.y + y, 2 * outer + 1, 1), Color(tint, 0.8))
		if absi(y) < 9:
			var inner := outer - 2
			canvas.draw_rect(Rect2(center.x - inner, center.y + y, 2 * inner + 1, 1), inside)
	draw_text(canvas, str(spec.y), center, tint)
