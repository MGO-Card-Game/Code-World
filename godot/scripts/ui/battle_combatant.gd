extends Control

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const Visual = preload("res://scripts/anim/visual_state.gd")
const Face = preload("res://scripts/ui/roll_face.gd")

var portrait := Sprites.icon()
var die := Face.new()
var heading := Label.new()
var health := Label.new()
var bar := ProgressBar.new()
var change := Label.new()
var status := Label.new()
var roll := Label.new()

var _hud := PanelContainer.new()
var _role_icon := Sprites.icon()
var _actor_slot := Control.new()
var _dice_stack := VBoxContainer.new()
var _sum := Label.new()
var _side := "a"
var _accent := Color.TRANSPARENT
var _face := 0
var _sides := 6
var _roll_text := ""
var _subtotal := ""


func _init() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_actor_slot)
	_actor_slot.mouse_filter = MOUSE_FILTER_IGNORE
	_actor_slot.add_child(portrait)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(change)
	change.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	change.add_theme_font_size_override("font_size", 36)
	Palette.apply_text_shadow(change, 3)
	add_child(_dice_stack)
	_dice_stack.add_theme_constant_override("separation", 4)
	die.art_size = 48
	die.custom_minimum_size = Vector2(52, 54)
	_dice_stack.add_child(die)
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.BOSS_BG, Palette.STATUS_FRAME, 6))
	_dice_stack.add_child(plate)
	var equation := VBoxContainer.new()
	equation.add_theme_constant_override("separation", 0)
	plate.add_child(equation)
	roll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	roll.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	equation.add_child(roll)
	_sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sum.add_theme_font_size_override("font_size", 24)
	Palette.apply_text_shadow(_sum, 2)
	equation.add_child(_sum)

	add_child(_hud)
	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 3)
	_hud.add_child(stats)
	var names := HBoxContainer.new()
	names.add_theme_constant_override("separation", 5)
	stats.add_child(names)
	names.add_child(_role_icon)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Palette.apply_text_shadow(heading, 1)
	names.add_child(heading)
	var hit_points := HBoxContainer.new()
	hit_points.add_theme_constant_override("separation", 5)
	stats.add_child(hit_points)
	hit_points.add_child(Sprites.icon(Sprites.scaled("heart", 12)))
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(30, 10)
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	var hp_fill := Palette.flat_box(Palette.HEALTH_FILL, Palette.HEALTH_FILL_BORDER, 0, 0)
	hp_fill.border_width_top = 2
	bar.add_theme_stylebox_override("fill", hp_fill)
	hit_points.add_child(bar)
	hit_points.add_child(health)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	stats.add_child(status)
	status.hide()
	_dice_stack.hide()
	resized.connect(_layout)
	_hud.minimum_size_changed.connect(_fit_hud_height)


func setup_side(side: String) -> void:
	_side = side
	portrait.flip_h = side == "b"
	_layout()


func _fit_hud_height() -> void:
	_hud.size.y = _hud.get_combined_minimum_size().y


func _layout() -> void:
	if size.x < 1 or size.y < 1:
		return
	var left := _side == "a"
	var margin := 10.0
	var hud_width := minf(size.x - margin * 2, maxf(250, floorf(size.x * 0.66)))
	_hud.position = Vector2(margin if left else size.x - margin - hud_width, 8)
	_hud.size = Vector2(hud_width, 0)
	var actor_size := clampf(floorf(size.y * 0.50 / 16) * 16, 64, 144)
	var actor_center := floorf(size.x * (0.35 if left else 0.65))
	var feet := floorf(size.y * 0.90)
	_actor_slot.position = Vector2(actor_center - actor_size / 2, feet - actor_size)
	_actor_slot.size = Vector2(actor_size, actor_size)
	portrait.size = _actor_slot.size
	change.position = Vector2(actor_center - 70, feet - actor_size - 20)
	change.size = Vector2(140, 0)
	var plate_width := minf(196, floorf(size.x * 0.44))
	_dice_stack.position = Vector2(size.x - plate_width - 5 if left else 5.0, floorf(size.y * 0.31))
	_dice_stack.size = Vector2(plate_width, 0)
	queue_redraw()


func _draw() -> void:
	var feet := _actor_slot.position + Vector2(_actor_slot.size.x / 2, _actor_slot.size.y - 3)
	var width := floorf(_actor_slot.size.x * 0.55)
	var shadow := Palette.LOBBY_PINE
	draw_rect(Rect2(feet.x - width / 2, feet.y, width, 4), shadow)
	draw_rect(Rect2(feet.x - width / 2 + 6, feet.y - 2, width - 12, 8), shadow)


func show_stats(actor: Dictionary, hp: int, side: String, attacker: String, event: Dictionary, dice: Dictionary) -> void:
	if _side != side:
		setup_side(side)
	var attacking := side == attacker
	var fallback: Color = Palette.SEAT_COLORS[1 if side == "a" else 2]
	var accent := Color.from_string(actor.get("color", ""), fallback)
	if _accent != accent:
		_accent = accent
		_hud.add_theme_stylebox_override("panel", Palette.pixel_box(Palette.BOSS_BG, accent, 8))
		roll.add_theme_color_override("font_color", accent.lightened(0.6))
	_role_icon.texture = Sprites.scaled("sword" if attacking else "shield", 16)
	heading.text = "%s · %s方" % [actor.get("name", "—"), "攻击" if attacking else "防守"]
	var name_width := Palette.FONT.get_string_size(heading.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var font_size := 24 if name_width <= _hud.size.x - 40 else 12
	if heading.get_theme_font_size("font_size") != font_size:
		heading.add_theme_font_size_override("font_size", font_size)
	bar.max_value = maxi(1, int(actor.get("maxHp", 1)))
	bar.value = hp
	health.text = "生命  %d / %d" % [hp, bar.max_value]
	var hit := Visual.active_damage(event)
	var heal := Visual.active_healing(event)
	change.text = ""
	if hit.get("targetSide") == side:
		var amount := int(hit.get("amount", 0))
		change.text = "-%d" % amount if amount > 0 else "防住"
		change.add_theme_color_override("font_color", Palette.DANGER if amount > 0 else Palette.GOLD_BRIGHT)
		health.text = "生命  %d → %d / %d" % [hit.hpBefore, hit.hpAfter, bar.max_value]
	elif heal.get("targetSide") == side and heal.get("amount", 0) > 0:
		change.text = "+%d" % heal.amount
		change.add_theme_color_override("font_color", Palette.HEALING)
	change.visible = not change.text.is_empty()

	if dice.get("side") != side:
		dice = {}
	var faces := PackedStringArray()
	for face in dice.get("dice", []):
		faces.append(str(int(face)))
	_face = 0 if faces.is_empty() else int(faces[0])
	_sides = int(dice.get("sides", 6))
	_subtotal = "—" if faces.is_empty() else str(int(dice.total))
	var terms := "—" if faces.is_empty() else " + ".join(faces)
	if dice.has("base"):
		terms = "基础 %d + 骰 %s" % [int(dice.base), terms]
		if int(dice.get("flatBonus", 0)) != 0:
			terms += "  修正 %+d" % int(dice.flatBonus)
	_roll_text = "%s · D%d   %s   合计 %s" % ["攻击" if attacking else "防御", _sides, terms, _subtotal]


func animate(side: String, event: Dictionary, progress: float) -> void:
	var kind: String = event.get("type", "")
	var initiative := kind == "initiativeRolled"
	var rolling: bool = initiative or (kind in ["attackRolled", "defenseRolled"] and event.get("side") == side)
	var face := int(event.get("rollA" if side == "a" else "rollB", 0)) if initiative else _face
	die.present(face, 6 if initiative else _sides, progress if rolling else 1.0)
	_dice_stack.visible = face > 0
	var landed := not rolling or progress >= Face.LAND_AT
	if not landed and face > 0:
		roll.text = "掷骰中…"
		roll.visible_characters = -1
	elif initiative:
		roll.text = "先攻骰  %d" % face
		roll.visible_characters = 3
	else:
		roll.text = _roll_text
		# The subtotal is set in large type under the expression.
		roll.visible_characters = _roll_text.find("   合计")
	_sum.visible = landed
	_sum.text = str(face) if initiative else _subtotal
	var first: bool = initiative and landed and event.get("firstAttacker") == side
	var name_color := Palette.GOLD_BRIGHT if first else _accent.lightened(0.36)
	if heading.get_theme_color("font_color") != name_color:
		heading.add_theme_color_override("font_color", name_color)
	var offset_x := 0
	var offset_y := 0
	var tint := Color.WHITE
	if kind == "battleDamage":
		var direction := 1 if side == "a" else -1
		var pulse := sin(PI * minf(progress * 2, 1.0))
		if event.get("targetSide") != side:
			offset_x = direction * roundi(20 * pulse)
			offset_y = -roundi(4 * pulse)
		elif int(event.get("amount", 0)) > 0:
			offset_x = -direction * roundi(12 * pulse)
			tint = Color.WHITE.lerp(Palette.DANGER, pulse * 0.6)
	portrait.position = Vector2(offset_x, offset_y)
	portrait.modulate = tint.darkened(0.4) if bar.value == 0 and kind != "battleDamage" else tint
