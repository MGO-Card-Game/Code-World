extends Control

## 目标可能在另一张地图上。所有席位按同一方向展示两人的公开头像，不依赖棋子位置。
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Ornament = preload("res://scripts/client/ui/effects/cast_ornament.gd")
const RarityMark = preload("res://scripts/client/ui/art/rarity_mark.gd")
const Queue = preload("res://scripts/client/playback/event_queue.gd")
const OFFSET := 216.0
const HIT := 0.46

var source_name := Label.new()
var target_name := Label.new()
var card_name := Label.new()
var _source_role := Label.new()
var _target_role := Label.new()
var _source: Texture2D
var _target: Texture2D
var _art: Texture2D
var _ornament: Ornament
var _progress := 0.0


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	texture_filter = TEXTURE_FILTER_NEAREST
	for label in [source_name, target_name, card_name, _source_role, _target_role]:
		add_child(label)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.clip_text = true
		label.add_theme_font_override("font", Palette.FONT)
		label.add_theme_font_size_override("font_size", 12 if label in [_source_role, _target_role] else 24)
		Palette.apply_text_outline(label, 2)
	card_name.modulate = Palette.GOLD_BRIGHT
	resized.connect(_layout)


func present(event: Dictionary, players: Dictionary) -> void:
	var source: Dictionary = players[event.playerId]
	var target: Dictionary = players[event.targetId]
	_source = _portrait(source, source_name, _source_role, false)
	_target = _portrait(target, target_name, _target_role, true)
	if event.playerId == event.targetId:
		_target_role.text = "目标 · 自己"
	var info := Catalog.scroll_info(event.kind)
	_art = Sprites.scroll_art(event.kind, info.get("category", ""))
	_ornament = Ornament.new(info, false)
	card_name.text = info.name
	accessibility_name = "%s 席%s对 %s 席%s使用了%s" % [
		source.id.trim_prefix("player"), source.name, target.id.trim_prefix("player"), target.name, info.name]
	show()
	_layout()


func _portrait(player: Dictionary, nickname: Label, role: Label, target: bool) -> Texture2D:
	var tint := Palette.player_color(player, Palette.ROSTER_PLAYER_FALLBACK)
	var text: String = player.name
	var wide := Palette.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x > 200
	nickname.add_theme_font_size_override("font_size", 12 if wide else 24)
	Palette.fit_player_name(nickname, "", text, "", 200)
	nickname.modulate = tint.lightened(0.28)
	role.text = "%s · %s 席" % ["目标" if target else "出牌者", player.id.trim_prefix("player")]
	return Sprites.map_portrait(tint, target)


func _center() -> Vector2:
	return (size * Vector2(0.5, 0.45)).round()


func _layout() -> void:
	var center := _center()
	for label in [source_name, card_name, target_name, _source_role, _target_role]:
		var x := -OFFSET if label in [source_name, _source_role] else OFFSET
		if label == card_name:
			x = 0
		var y := -70 if label in [_source_role, _target_role] else 74
		label.size = Vector2(204, 32)
		label.position = center + Vector2(x, y) - label.size * 0.5
	queue_redraw()


func animate(progress: float) -> void:
	_progress = progress
	modulate.a = smoothstep(0.0, 0.09, progress) * (1.0 - smoothstep(0.86, 1.0, progress))
	queue_redraw()


func _draw() -> void:
	if _art == null: return
	draw_rect(Rect2(Vector2.ZERO, size), Color(Palette.INK, 0.62))
	var center := _center()
	var left := center - Vector2(OFFSET, 0)
	var right := center + Vector2(OFFSET, 0)
	var travel := smoothstep(0.08, HIT, _progress)
	var impact := smoothstep(HIT, HIT + 0.19, _progress)
	var pulse := sin(PI * impact)
	# 先点亮施放者一侧，光点穿过卷轴后到达目标。
	var point := lerpf(left.x + 50, right.x - 50, travel)
	_arrow(left + Vector2(60, 0), point)
	_arrow(center + Vector2(60, 0), point)
	_ring(left, _source, source_name.modulate, sin(PI * smoothstep(0.0, 0.27, _progress)))
	_ring(right, _target, target_name.modulate, pulse)
	_corners(right, 46 + roundf((1.0 - travel) * 14 + pulse * 4), Palette.DANGER)
	if pulse > 0.0:
		for i in 12:
			if i in [3, 9]: continue # 上下留给席位和姓名。
			var direction := Vector2.from_angle(TAU * i / 12.0)
			var start := right + direction * (50 + 12 * impact)
			draw_line(start.round(), (start + direction * 8 * pulse).round(), Color(_ornament.tint, pulse), 3)
	var half := 48 + roundf(4 * sin(PI * smoothstep(0.18, 0.36, _progress)))
	var frame := Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2)
	_ornament.paint(self, center, Vector2.ONE * (half + 1), _progress * Queue.DEFAULT_DURATIONS.scrollTargeted, 1, 0, 1, false)
	draw_rect(frame.grow(5), Palette.INK)
	draw_rect(frame.grow(3), _ornament.edge)
	draw_texture_rect(_art, frame, false)
	RarityMark.draw_frame(self, frame.grow(5), _ornament.rarity)


func _ring(center: Vector2, art: Texture2D, tint: Color, pulse: float) -> void:
	draw_circle(center, 50, Palette.INK)
	draw_circle(center, 46, tint.darkened(0.72))
	draw_texture_rect(art, Rect2(center - Vector2(44, 44), Vector2(88, 88)), false)
	draw_arc(center, 46, 0, TAU, 64, tint, 3, true)
	if pulse > 0:
		draw_arc(center, 50 + 6 * pulse, 0, TAU, 64, Color(_ornament.tint, pulse), 3)


func _arrow(origin: Vector2, point: float) -> void:
	var length := OFFSET - 120
	draw_rect(Rect2(origin - Vector2(0, 1), Vector2(length, 2)), Palette.BORDER_WARM)
	var lit := clampf(point - origin.x, 0.0, length)
	draw_rect(Rect2(origin - Vector2(0, 1), Vector2(roundf(lit), 2)), _ornament.tint)
	for i in 3:
		var x := length - 38 + i * 16
		var tint := _ornament.tint.lerp(Palette.TEXT, 0.4) if x <= lit else Palette.BORDER_WARM
		for row in range(-3, 4):
			var at := origin + Vector2(x - 3 * absi(row), row * 3 - 1)
			draw_rect(Rect2(at, Vector2(6, 3)), tint)
	if lit > 0 and lit < length:
		var spark := origin + Vector2(roundf(lit), 0)
		for i in 5:
			var x := mini(roundi(lit), 6 * i)
			var y := (1 if i % 2 else -1) * (8 - i)
			draw_rect(Rect2(spark + Vector2(-x, y), Vector2(5, 2)), _ornament.tint)
		draw_rect(Rect2(spark - Vector2(9, 2), Vector2(18, 4)), Palette.TEXT)
		draw_rect(Rect2(spark - Vector2(2, 7), Vector2(4, 14)), Palette.TEXT)


func _corners(center: Vector2, half: float, tint: Color) -> void:
	for x in [-1, 1]:
		for y in [-1, 1]:
			var p := center + Vector2(x, y) * half
			draw_line(p, p - Vector2(12 * x, 0), tint, 3)
			draw_line(p, p - Vector2(0, 12 * y), tint, 3)
