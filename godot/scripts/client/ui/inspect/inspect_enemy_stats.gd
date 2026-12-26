extends Control

## 普通敌人和首领共用读数。首领版在血条上标出技能的生命阈值。
const P = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Combat = preload("res://scripts/client/ui/inspect/inspect_combat.gd")
const Attribute = preload("res://scripts/client/ui/inspect/inspect_attribute.gd")
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
var info: Dictionary
var boss := false
var thresholds: Array[int] = []
var _enemy_id := ""


func present(enemy: Dictionary, is_boss: bool, marks: Array[int], enemy_id: String) -> void:
	info = enemy
	_enemy_id = enemy_id
	boss = is_boss
	thresholds = marks
	custom_minimum_size.y = 182 if boss else 112
	var summary := "生命 %d/%d" % [info.get("hp", info.maxHp), info.maxHp]
	for role: String in ["attack", "defense"]:
		var label := "攻击" if role == "attack" else "防御"
		summary += " · %s %d · %s骰 %s" % [label, info[role], label, Combat.dice(_pool(role))]
		var bonus := int(info.get(role + "Bonus", 0))
		if role == "attack" and info.has("nextAttackTotal"):
			summary += " · 下次攻击总值 %d" % int(info.nextAttackTotal)
		elif bonus != 0:
			summary += " · %s总值 %s" % [label, Combat.Values.signed(bonus)]
	accessibility_name = summary
	queue_redraw()


func _pool(role: String) -> Vector2i:
	return Vector2i(int(info[role + "Dice"]), int(info[role + "Sides"]))


func _text(label: String, x: float, y: float, color: Color, pixels := 12, align := 0) -> void:
	var p := Vector2(x, y + P.FONT.get_ascent(pixels))
	p.x -= P.FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x * align * 0.5
	draw_string(P.FONT, p.round() + Vector2.ONE, label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, P.INK)
	draw_string(P.FONT, p.round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


func _draw() -> void:
	if info.is_empty():
		return
	var margin := 12 if boss else 2
	if boss:
		draw_style_box(P.flat_box(P.STONE_INSET, P.STONE_LINE, 2, 0), Rect2(Vector2.ZERO, size))
		draw_rect(Rect2(4, 3, size.x - 8, 2), Color(P.STONE_LINE, 0.35))
	var full := maxi(1, int(info.maxHp))
	var hp := int(info.get("hp", full))
	var bar_h := 18.0 if boss else 16.0
	var bar_y := 10.0 if boss else 8.0
	var bar := Rect2(margin + 20, bar_y, size.x - 2 * margin - 84, bar_h)
	draw_texture(Sprites.scaled("heart", 12), Vector2(margin + 2, bar_y + floorf((bar_h - 12) * 0.5)))
	draw_style_box(P.hp_track_style(boss), bar)
	var inner := P.hp_inner(bar)
	P.draw_hp_fill(self, inner, hp, full)
	_text("%d/%d" % [hp, full], size.x - margin, bar_y + floorf((bar_h - 12) * 0.5), P.TEXT, 12, 2)
	for mark: int in thresholds:
		var x := inner.position.x + P.hp_width(inner.size.x, mark, full)
		var passed := Giants.threshold_passed(_enemy_id, hp, mark)
		var rim := P.DANGER if passed else P.GOLD_BRIGHT
		var mid := Color("9c262a") if passed else P.GOLD_DARK
		draw_rect(Rect2(x - 2, bar_y - 2, 5, bar_h + 4), P.INK)
		draw_rect(Rect2(x - 1, bar_y - 1, 3, bar_h + 2), mid)
		draw_rect(Rect2(x, bar_y, 1, bar_h), rim)
		_text(str(mark), x, bar_y + bar_h + 4, rim, 12, 1)
	# 攻防各占一行，属性、骰池、总值修正按列对齐。紧凑图鉴复用同一排版。
	var left := 16 if boss else 4
	var right := size.x - (27 if boss else 10)
	var pool_x := floorf(size.x / 2)
	for i in 2:
		var role := "attack" if i == 0 else "defense"
		var label := "攻击" if i == 0 else "防御"
		var tint := P.DANGER if i == 0 else P.INSPECT_ACCENT
		var y := 88 + i * 49 if boss else 49 + i * 38
		var spec := _pool(role)
		draw_texture(Sprites.scaled("sword" if i == 0 else "shield", 24), Vector2(left, y - 12))
		Attribute.draw_text(self, label, Vector2(left + 45, y), P.TEXT)
		Attribute.draw_text(self, str(int(info[role])), Vector2(left + 84, y), tint, 24)
		if spec.x == 0:
			Attribute.draw_text(self, "不掷骰", Vector2(pool_x, y), P.MUTED_COOL)
		else:
			Attribute.draw_pool(self, Vector2(pool_x + (15 if spec.x > 1 else 0), y), spec, true)
		var bonus := int(info.get(role + "Bonus", 0))
		if role == "attack" and info.has("nextAttackTotal"):
			_text("下次攻击总值 %d" % int(info.nextAttackTotal), right, y - 8, tint, 12, 2)
		elif bonus != 0:
			Attribute.draw_text(self, "总值修正", Vector2(right - 54, y), P.MUTED_COOL)
			draw_string(P.FONT, Vector2(right - 28, y + P.FONT.get_ascent(12) - 8),
				Combat.Values.signed(bonus), HORIZONTAL_ALIGNMENT_RIGHT, 28, 12, tint)
