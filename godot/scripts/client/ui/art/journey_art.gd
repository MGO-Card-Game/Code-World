extends RefCounted

## 共享左侧场景。保持山景、角色及徽记的原生像素比例。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Spark = preload("res://scripts/client/ui/art/pixel_sparks.gd")
const SKY := preload("res://assets/lobby/summit-camp.png")
const ARENAS := {
	"foothill": preload("res://assets/battle/backgrounds/foothill.png"),
	"mountainside": preload("res://assets/battle/backgrounds/mountainside.png"),
	"summit": preload("res://assets/battle/backgrounds/summit.png"),
}

var kind := ""
var player := {}
var opponent := {}
var region := ""
var enemy := ""
var turns := 0


func present(state: Dictionary, owner: Dictionary, decision: Dictionary) -> void:
	kind = state.phase.kind
	player = owner
	var other: String = decision.get("loserId", decision.get("sourcePlayerId", ""))
	opponent = state.players.get(other, {})
	region = decision.get("stageId", Art.region(state.map, int(player.position)))
	enemy = decision.get("bossEnemyId", "")
	turns = player.get("finishTurn", state.turn) if kind == "gameOver" else state.turn


static func cloak(hero: Dictionary) -> Color:
	return Palette.player_color(hero, Palette.ROSTER_PLAYER_FALLBACK)


static func text(canvas: Control, value: String, mid: Vector2, tint: Color, pixels := 12, limit := 250) -> void:
	var font := Palette.FONT
	var shown := value
	while shown.length() > 1 and font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > limit:
		shown = shown.left(-2) + "…"
	var pos := (mid + Vector2(-limit / 2, font.get_ascent(pixels) - font.get_height(pixels) / 2)).floor()
	canvas.draw_string(font, pos + Vector2(1, 2), shown, HORIZONTAL_ALIGNMENT_CENTER, limit, pixels, Palette.INK)
	canvas.draw_string(font, pos, shown, HORIZONTAL_ALIGNMENT_CENTER, limit, pixels, tint)


static func icon(canvas: Control, art: Texture2D, center: Vector2, factor := 1) -> void:
	var size := art.get_size() * factor
	canvas.draw_texture_rect(art, Rect2((center - size / 2).floor(), size), false)


func draw(canvas: Control, progress := 1.0) -> void:
	if kind.is_empty():
		return
	var rect := Rect2(18, 18, 268, canvas.size.y - 36)
	var center := rect.get_center()
	var champion := kind == "gameOver"
	var boss := kind == "bossGateChoice"
	var tone := Palette.GOLD if champion else (Palette.ENEMY_NAME if boss else Palette.RARITY_LINE.R)
	canvas.draw_style_box(Palette.pixel_box(Palette.INK, tone.darkened(0.18), 0), rect.grow(6))
	var image: Texture2D = SKY if champion else ARENAS.get(region, ARENAS.foothill)
	var start := Vector2(140, 0) if champion else Vector2(110, 34)
	canvas.draw_texture_rect_region(image, rect, Rect2(start, rect.size / 2))
	canvas.draw_rect(rect, Color(Palette.INK, 0.13))
	var top := Vector2(center.x, 60)
	if champion:
		var crown := top + Vector2(0, 13 - roundi(9 * (1.0 - smoothstep(0, 0.52, progress))))
		icon(canvas, Sprites.scaled("crown", 72), crown)
		for i in 10:
			var t := smoothstep(0.04 * (i % 5), 1.0, progress)
			var side := 1 if i % 2 else -1
			var arc := Vector2(side * (39 + t * (27 + i * 5)), i * 4 - 36 * sin(PI * t))
			Spark.star(canvas, crown + arc, roundi(6 * sin(PI * t)), Palette.GOLD_BRIGHT if i % 3 else Palette.TEXT)
		icon(canvas, Sprites.traveler_portrait(cloak(player)), center + Vector2(0, 4), 3)
	elif boss:
		text(canvas, "守关首领", top, tone, 24)
		icon(canvas, Sprites.battle_enemy(enemy), center + Vector2(0, 9))
	else:
		text(canvas, "缴械" if kind == "scrollDiscardChoice" else "相遇战", top, Palette.GOLD_BRIGHT, 24)
		if not opponent.is_empty():
			icon(canvas, Sprites.battle_traveler(cloak(opponent), true), center + Vector2(62, 7))
		icon(canvas, Sprites.battle_traveler(cloak(player)), center + Vector2(-61, 7))
	var bottom := Vector2(center.x, rect.end.y - 43)
	canvas.draw_rect(Rect2(rect.position.x, rect.end.y - 84, rect.size.x, 84), Color(Palette.INK, 0.84))
	canvas.draw_rect(Rect2(rect.position.x, rect.end.y - 84, rect.size.x, 2), tone.darkened(0.35))
	if champion:
		text(canvas, player.name, bottom + Vector2(0, -11), Palette.GOLD_BRIGHT, 24)
		text(canvas, "第 %d 回合  ·  登顶" % turns, bottom + Vector2(0, 18), Palette.TEXT)
	elif boss:
		var info := ContentCatalog.enemy_info(enemy)
		text(canvas, info.name, bottom + Vector2(0, -13), Palette.TEXT, 24)
		text(canvas, "生命 %d    攻击 %d    防御 %d" % [info.maxHp, info.attack, info.defense], bottom + Vector2(0, 17), tone)
	else:
		var discard := kind == "scrollDiscardChoice"
		text(canvas, "被缴械" if discard else "胜者", bottom + Vector2(-65, -12), Palette.DANGER if discard else Palette.HEALING)
		text(canvas, "施术者" if discard else "战败", bottom + Vector2(65, -12), Palette.HEALING if discard else Palette.DANGER)
		text(canvas, player.name, bottom + Vector2(-65, 11), Palette.TEXT, 12, 115)
		text(canvas, opponent.get("name", ""), bottom + Vector2(65, 11), Palette.TEXT, 12, 115)
