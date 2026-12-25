extends Control

## 两行按骰子序号对齐。逐颗取值高亮选中的骰子，预言高亮整行并展示两组总点。
const Sequence = preload("res://scripts/client/playback/roll_sequence.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Face = preload("res://scripts/client/ui/common/roll_face.gd")
const Combatant = preload("res://scripts/client/ui/battle/battle_combatant.gd")
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")

const HEADER := 24
const MAX_COLUMNS := 12
var _faces: Array[Face] = []
var _whole := false
var _title := ""
var _choice := {}
var _columns := 0
var _cell := 0
var _time := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	hide()


func present(event: Dictionary, progress: float, hero: Combatant) -> void:
	visible = Sequence.comparing(event, progress)
	if not visible:
		return
	var sequence := Sequence.new(event, progress)
	_time = sequence.pair_time
	var count: int = event.dice.size()
	var sides := int(event.sides)
	_title = "攻击" if event.type == "attackRolled" else "防御"
	_whole = event.has("prophecy")
	_choice = event.prophecy if _whole else event.perDie
	if sequence.group in [0, 1]:
		_whole = false
		_choice = event.prophecy.attempts[sequence.group].perDie
		_title = "预言第 %d 组" % (sequence.group + 1)
	if _whole:
		_title = "预言 · 整组取高"
	else:
		_title += " · 逐颗取低" if _choice.mode == "lowest" else " · 逐颗取高"
	_columns = mini(count, MAX_COLUMNS)
	if count > _columns:
		_title += " · 另 %d 颗" % (count - _columns)
	var art := 48 if count <= 4 else (36 if count <= 7 else 24)
	var center: Vector2 = get_parent().size * Vector2(0.5, 0.44)
	if hero.giant:
		# 霜牙留在冰沿与兜帽之间。峰顶让出龙头，在剑尖与下颌之间比较。
		var field := hero.size
		var unit := Giants.unit(field)
		# 给下排落选时的下沉留出四像素。
		center = Vector2(field.x * 0.5, Giants.midpoint(field) - 4)
		if hero.summit:
			var sword := hero.summit.hero.x + Giants.SUMMIT_HERO.get_width() * unit * 0.5
			center = Vector2((sword + hero.summit.head.x) * 0.5, hero.summit.rim * 0.76)
		center += hero.global_position - get_parent().global_position
		art = mini(art, Giants.DIE_SIZE * (maxi(3, unit) if hero.summit else unit))
	_cell = art + (8 if hero.giant else 12)
	size = Vector2(96 + _columns * _cell, HEADER + _cell * 2)
	var enter := smoothstep(0.0, 80.0, sequence.elapsed)
	var leave := 1.0 - smoothstep(0.0, 110.0, sequence.remaining)
	modulate.a = enter * (1.0 - leave)
	var drift := 0.0 if hero.giant else 8 * (1.0 - enter - leave)
	position = (center - size * 0.5 + Vector2(0, drift)).round()
	while _faces.size() < 2 * _columns:
		var die := Face.new()
		add_child(die)
		_faces.append(die)
	for i in _faces.size():
		var die := _faces[i]
		var row := floori(float(i) / _columns)
		var col := i % _columns
		var local := _time - row * Sequence.SECOND_MS
		die.visible = row < 2 and local >= 0
		if not die.visible:
			continue
		var values: Array = _choice.attempts[row].dice if _whole else _choice.attempts[row]
		var spin := minf(1.0, local / Sequence.SPIN_MS)
		var chosen := _selected(row, col)
		var fade := 0.0 if chosen else smoothstep(Sequence.CHOOSE_MS, Sequence.CHOOSE_MS + 190.0, _time)
		var pop := sin(PI * clampf((_time - Sequence.CHOOSE_MS) / 180.0, 0, 1)) if chosen else 0.0
		die.art_size = art
		die.custom_minimum_size = Vector2(art + 4, art + 6)
		die.size = die.custom_minimum_size
		die.position = (_center(row, col) - die.size * 0.5 - Vector2(0, 2 + pop * 4 - fade * 3)).round()
		die.modulate.a = 1.0 - fade * 0.65
		die.present(int(values[col]), sides, spin * Visual.ROLL_LAND_AT, i)
	queue_redraw()


func _selected(row: int, col: int) -> bool:
	return row == int(_choice.selected if _whole else _choice.selected[col])


func _center(row: int, col: int) -> Vector2:
	return Vector2(size.x * 0.5 + (col + 0.5 - _columns * 0.5) * _cell, HEADER + (row + 0.5) * _cell)


func _draw() -> void:
	if _choice.is_empty():
		return
	_text(_title, size.x * 0.5, 14, Palette.GOLD_BRIGHT)
	for row in 2:
		var local := _time - row * Sequence.SECOND_MS
		if local < 0:
			continue
		var y := _center(row, 0).y
		var tint := Palette.TEXT
		if _whole and _time >= Sequence.CHOOSE_MS:
			tint = Palette.GOLD_BRIGHT if _selected(row, 0) else Palette.MUTED
		_text((["一组", "二组"] if _whole else ["初掷", "再掷"])[row], 28, y + 4, tint)
		if _whole and local >= Sequence.SPIN_MS:
			_text(str(int(_choice.attempts[row].sum)), size.x - 28, y + 8, tint, 24)


func _text(label: String, x: float, y: float, tint: Color, font_size := 12) -> void:
	var at := Vector2(x - 128, y)
	draw_string_outline(Palette.FONT, at, label, HORIZONTAL_ALIGNMENT_CENTER, 256, font_size, 2, Palette.INK)
	draw_string(Palette.FONT, at, label, HORIZONTAL_ALIGNMENT_CENTER, 256, font_size, tint)
