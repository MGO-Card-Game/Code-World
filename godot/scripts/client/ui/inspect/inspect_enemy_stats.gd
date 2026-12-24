extends Control

## 普通敌人和首领共用读数。首领版在血条上标出技能的生命阈值。
const P = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Combat = preload("res://scripts/client/ui/inspect/inspect_combat.gd")
var info: Dictionary
var boss := false
var thresholds: Array[int] = []


func present(enemy: Dictionary, is_boss: bool, marks: Array[int]) -> void:
	info = enemy
	boss = is_boss
	thresholds = marks
	custom_minimum_size.y = 182 if boss else 112
	var summary := "生命 %d/%d" % [info.get("hp", info.maxHp), info.maxHp]
	for role: String in ["attack", "defense"]:
		var label := "攻击" if role == "attack" else "防御"
		summary += " · %s %d · %s骰 %s" % [label, info[role], label, _die(role)]
		var bonus := int(info.get(role + "Bonus", 0))
		if bonus != 0:
			summary += " · %s总值 %s" % [label, Combat.Values.signed(bonus)]
	accessibility_name = summary
	queue_redraw()


func _die(role: String) -> String:
	return Combat.dice(Vector2i(int(info[role + "Dice"]), int(info[role + "Sides"])))


func _text(label: String, x: float, y: float, color: Color, pixels := 12, align := 0) -> void:
	var p := Vector2(x, y + P.FONT.get_ascent(pixels))
	p.x -= P.FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x * align * 0.5
	draw_string(P.FONT, p.round() + Vector2.ONE, label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, P.INK)
	draw_string(P.FONT, p.round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


func _draw() -> void:
	if info.is_empty():
		return
	var margin := 14 if boss else 2
	if boss:
		draw_style_box(P.flat_box(P.FIELD_BG, P.PANEL_RAISED, 2, 0), Rect2(Vector2.ZERO, size))
	var full := int(info.maxHp)
	var hp := int(info.get("hp", full))
	var bar := Rect2(margin + 20, 12, size.x - 2 * margin - 82, 13)
	draw_texture(Sprites.scaled("heart", 12), Vector2(margin, 12))
	draw_rect(bar, P.INK)
	bar = bar.grow(-2)
	draw_rect(bar, P.BAR_BG)
	var width := bar.size.x
	bar.size.x = roundf(width * hp / maxi(1, full))
	draw_rect(bar, P.HEALTH_FILL)
	bar.size.y = 2
	draw_rect(bar, P.HEALTH_FILL.lightened(0.25))
	_text("%d/%d" % [hp, full], size.x - margin, 12, P.TEXT, 12, 2)
	for mark in thresholds:
		var x := bar.position.x + roundf(width * mark / full)
		draw_rect(Rect2(x - 1, 10, 2, 17), P.GOLD_BRIGHT)
		_text(str(mark), x, 31, P.MUTED, 12, 1)
	var split := 55 if boss else 38
	draw_rect(Rect2(margin, split, size.x - margin * 2, 1), P.PANEL_RAISED.lightened(0.12))
	if boss:
		_text("当前攻防" if info.has("hp") else "基础攻防", margin, 68, P.GOLD_BRIGHT)
		_text("含阶段效果" if info.has("hp") else "挑战前", size.x - margin, 68, P.MUTED, 12, 2)
	var y := 104 if boss else 49
	draw_rect(Rect2(size.x * 0.5, y - 4, 1, 65), P.PANEL_RAISED.lightened(0.12))
	for i in 2:
		var role := "attack" if i == 0 else "defense"
		var label := "攻击" if i == 0 else "防御"
		var tint := P.DANGER if i == 0 else P.INSPECT_ACCENT
		var x := floorf(size.x * (0.25 + i * 0.5)) - 52
		draw_texture(Sprites.scaled("sword" if i == 0 else "shield", 24), Vector2(x, y))
		_text(label, x + 28, y + 6, P.MUTED)
		_text(str(int(info[role])), x + 84, y, tint, 24, 1)
		var bonus := int(info.get(role + "Bonus", 0))
		if bonus != 0:
			_text("%s总值 %s" % [label, Combat.Values.signed(bonus)], x + 52, y + 23, tint, 12, 1)
		_text(label + "骰", x + 6, y + 42, P.TEXT)
		draw_rect(Rect2(x + 62, y + 37, 44, 22), P.PANEL_RAISED)
		_text(_die(role), x + 84, y + 42, tint, 12, 1)
