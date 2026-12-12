extends Control

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const Visual = preload("res://scripts/anim/visual_state.gd")
const Face = preload("res://scripts/ui/roll_face.gd")

const FLASH_SHADER := preload("res://scripts/ui/impact_flash.gdshader")
const STANCE_STEP := 5

var flash := ShaderMaterial.new()
var cast := HBoxContainer.new()
var cast_icon := Sprites.icon()
var cast_name := Label.new()
var inspect_button := Button.new()
var portrait := Sprites.icon()
var dice_grid := GridContainer.new()
var heading := Label.new()
var health := Label.new()
var bar := ProgressBar.new()
var change := Label.new()
var actual_loss := Label.new()
var status := HBoxContainer.new()
var status_hint := Label.new()
var roll := Label.new()

var _hud := HBoxContainer.new()
var hp_trail := ColorRect.new()
var _change_origin := Vector2.ZERO
var is_attacking := false
var attack_ring_visible := false
var _stance_x := 0
var _shadow_radius := 32
var _portrait_top := 0
var _actor_slot := Control.new()
var _dice_stack := VBoxContainer.new()
var total := Label.new()
var _side := "a"
var _accent := Color.TRANSPARENT
var _faces: Array[int] = []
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
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_actor_slot.add_child(inspect_button)
	inspect_button.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	inspect_button.flat = true
	inspect_button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	inspect_button.focus_entered.connect(_status_focus.bind(inspect_button))
	inspect_button.focus_exited.connect(status_hint.hide)
	flash.shader = FLASH_SHADER
	add_child(cast)
	cast.alignment = BoxContainer.ALIGNMENT_CENTER
	cast.mouse_filter = MOUSE_FILTER_IGNORE
	cast.add_child(cast_icon)
	cast.add_child(cast_name)
	Palette.apply_text_outline(cast_name, 1)
	cast.hide()
	add_child(change)
	change.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	change.add_theme_font_size_override("font_size", 36)
	Palette.apply_text_outline(change, 3)
	change.add_child(actual_loss)
	actual_loss.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	actual_loss.offset_top = 1
	actual_loss.offset_bottom = 17
	actual_loss.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Palette.apply_text_outline(actual_loss, 1)
	add_child(_dice_stack)
	_dice_stack.add_theme_constant_override("separation", 4)
	dice_grid.size_flags_horizontal = SIZE_SHRINK_CENTER
	_dice_stack.add_child(dice_grid)
	roll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	roll.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dice_stack.add_child(roll)
	total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	total.add_theme_font_size_override("font_size", 24)
	Palette.apply_text_outline(total, 2)
	_dice_stack.add_child(total)

	add_child(heading)
	heading.hide()
	heading.mouse_filter = MOUSE_FILTER_IGNORE
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.clip_text = true
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	Palette.apply_text_outline(heading, 1)
	add_child(_hud)
	_hud.alignment = BoxContainer.ALIGNMENT_CENTER
	_hud.add_theme_constant_override("separation", 5)
	_hud.add_child(Sprites.icon(Sprites.scaled("heart", 12)))
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(112, 12)
	bar.size_flags_horizontal = SIZE_SHRINK_CENTER
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	var hp_fill := Palette.flat_box(Palette.HEALTH_FILL, Palette.HEALTH_FILL_BORDER, 0, 0)
	hp_fill.border_width_top = 2
	bar.add_theme_stylebox_override("fill", hp_fill)
	bar.step = 0
	_hud.add_child(bar)
	hp_trail.color = Palette.GOLD_BRIGHT
	hp_trail.mouse_filter = MOUSE_FILTER_IGNORE
	bar.add_child(hp_trail)
	hp_trail.hide()
	_hud.add_child(health)
	_hud.add_child(status)
	status.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(status_hint)
	status_hint.z_index = 1
	status_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_hint.mouse_filter = MOUSE_FILTER_IGNORE
	status_hint.hide()
	for label: Label in [roll, health, status_hint]:
		Palette.apply_text_outline(label, 1)
	status.hide()
	_dice_stack.hide()
	resized.connect(_layout)
	_hud.minimum_size_changed.connect(_place_hud)
	heading.visibility_changed.connect(_place_hint)


func setup_side(side: String) -> void:
	_side = side
	_layout()


func set_portrait(texture: Texture2D) -> void:
	if portrait.texture != texture:
		portrait.texture = texture
		portrait.size = texture.get_size()
		_actor_slot.size = portrait.size
		var image := texture.get_image()
		var body := image.get_used_rect()
		_portrait_top = body.position.y
		# Measure the lowest tenth of the silhouette, independent of the wingspan.
		var depth := maxi(1, body.size.y / 10)
		var feet := image.get_region(Rect2i(body.position.x, body.end.y - depth, body.size.x, depth)).get_used_rect()
		_shadow_radius = clampi(ceili(feet.size.x * 0.5), 18, 54)
		_layout()


func _place_hud() -> void:
	var center := floorf(_actor_slot.position.x + _actor_slot.size.x * 0.5)
	_hud.size = _hud.get_combined_minimum_size().ceil()
	var hud_x := clampf(center - floorf(_hud.size.x / 2), 0, maxf(0, size.x - _hud.size.x))
	_hud.position = Vector2(hud_x, _actor_slot.position.y + _actor_slot.size.y + 7)
	heading.size = Vector2(220, 32)
	heading.position = Vector2(center - 110, maxf(0, _actor_slot.position.y + _portrait_top - 38))
	# Leave room for both rising damage and the actual-loss caption above the sprite.
	_change_origin = Vector2(center - 70, maxf(16, _actor_slot.position.y + _portrait_top - 64))
	change.position = _change_origin
	change.size = Vector2(140, 0)
	_place_hint()


func _place_hint() -> void:
	if inspect_button.has_focus():
		status_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		status_hint.size = Vector2(minf(300, size.x), 0)
		var center := _actor_slot.position.x + _actor_slot.size.x / 2
		var top := heading.position.y if heading.visible else _actor_slot.position.y + _portrait_top
		status_hint.position = Vector2(clampf(floorf(center - status_hint.size.x / 2), 0, maxf(0, size.x - status_hint.size.x)), maxf(0, top - status_hint.size.y - 4))
	else:
		status_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		status_hint.position = Vector2(4 if _side == "a" else size.x - 174, _actor_slot.position.y + 14)
		status_hint.size = Vector2(170, 0)


func _layout() -> void:
	if size.x < 1 or size.y < 1:
		return
	var left := _side == "a"
	var actor_center := floorf(size.x * (0.38 if left else 0.62)) + _stance_x
	# Both sides share one ground line, with HP and status below the ring.
	var feet := minf(size.y - 42, roundf(get_viewport_rect().size.y * 0.715) - global_position.y)
	_actor_slot.position = Vector2(actor_center - _actor_slot.size.x / 2, feet - _actor_slot.size.y)
	_place_hud()
	var plate_width := minf(196, floorf(size.x * 0.38))
	_dice_stack.position = Vector2(size.x - plate_width - 36 if left else 36.0, floorf(size.y * 0.48))
	_dice_stack.size = Vector2(plate_width, 0)
	queue_redraw()


func _draw() -> void:
	if portrait.texture == null:
		return
	# All grounded sprites have two clear texel rows below their feet.
	var feet := Vector2i(_actor_slot.position + Vector2(_actor_slot.size.x / 2, _actor_slot.size.y - 3 * Palette.UNIT - 1))
	var radius := _shadow_radius
	var shadow := Palette.INK.darkened(0.48)
	draw_rect(Rect2i(feet.x - radius, feet.y, radius * 2, 4), shadow)
	draw_rect(Rect2i(feet.x - radius + 6, feet.y - 2, radius * 2 - 12, 8), shadow)
	if attack_ring_visible:
		# Mirror four two-pixel steps around the shadow's horizontal and vertical axes.
		var center := feet + Vector2i(0, 2)
		var inner := 0
		var ring_radius := radius + 10
		var widths := [roundi(ring_radius * 0.50), roundi(ring_radius * 0.80), ring_radius - 6, ring_radius]
		for row in widths.size():
			var outer: int = widths[row]
			for y: int in [center.y - 8 + 2 * row, center.y + 6 - 2 * row]:
				draw_rect(Rect2i(center.x - outer, y, outer - inner, 2), Palette.GOLD_BRIGHT)
				draw_rect(Rect2i(center.x + inner, y, outer - inner, 2), Palette.GOLD_BRIGHT)
			inner = outer - 2


func set_stance(attacker: String, both_standing: bool, from_attacker := "", progress := 1.0) -> void:
	is_attacking = _side == attacker
	var description := heading.text
	if not attacker.is_empty():
		description += " · 攻击方" if is_attacking else " · 防守方"
	if inspect_button.tooltip_text != description:
		inspect_button.tooltip_text = description
		inspect_button.accessibility_description = description
		if inspect_button.has_focus():
			_status_focus(inspect_button)
	var ring := is_attacking and both_standing
	if attack_ring_visible != ring:
		attack_ring_visible = ring
		queue_redraw()
	var step := STANCE_STEP if is_attacking else 0
	if not from_attacker.is_empty():
		step = roundi(lerpf(STANCE_STEP if from_attacker == _side else 0, step, progress))
	var offset := step if _side == "a" else -step
	if offset != _stance_x:
		_actor_slot.position.x += offset - _stance_x
		_stance_x = offset
		_place_hud()
		queue_redraw()


func show_stats(actor: Dictionary, hp: int, side: String, attacker: String, event: Dictionary, dice: Dictionary, enemy := false) -> void:
	if _side != side:
		setup_side(side)
	var attacking := side == attacker
	var fallback: Color = Palette.SEAT_COLORS[1 if side == "a" else 2]
	var accent := Palette.ENEMY_NAME if enemy else Color.from_string(actor.get("color", ""), fallback)
	if _accent != accent:
		_accent = accent
		roll.add_theme_color_override("font_color", accent.lightened(0.6))
	heading.text = actor.get("name", "—")
	inspect_button.accessibility_name = "查看%s详情" % heading.text
	var name_width := Palette.FONT.get_string_size(heading.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var font_size := 24 if name_width <= 192 else 12
	heading.custom_minimum_size.x = minf(192, ceilf(name_width * font_size / 24.0))
	if heading.get_theme_font_size("font_size") != font_size:
		heading.add_theme_font_size_override("font_size", font_size)
	bar.max_value = maxi(1, int(actor.get("maxHp", 1)))
	bar.value = hp
	health.text = "%d / %d" % [hp, bar.max_value]
	var hit := Visual.active_damage(event)
	var heal := Visual.active_healing(event)
	change.text = ""
	actual_loss.hide()
	if hit.get("targetSide") == side:
		var amount := int(hit.get("amount", 0))
		var lost := int(hit.hpBefore) - int(hit.hpAfter)
		if lost < amount:
			actual_loss.text = "实扣 %d" % lost
			actual_loss.show()
		change.text = "-%d" % amount if amount > 0 else "防住"
		change.add_theme_color_override("font_color", Palette.DANGER if amount > 0 else Palette.GOLD_BRIGHT)
	elif heal.get("targetSide") == side and heal.get("amount", 0) > 0:
		change.text = "+%d" % heal.amount
		change.add_theme_color_override("font_color", Palette.HEALING)
	change.visible = not change.text.is_empty()

	if dice.get("side") != side:
		dice = {}
	var faces: Array = dice.get("dice", [])
	_faces.assign(faces)
	_sides = int(dice.get("sides", 6))
	_subtotal = "—" if faces.is_empty() else str(int(dice.total))
	_roll_text = "%s · D%d" % ["攻击" if attacking else "防御", _sides]


func animate(side: String, event: Dictionary, progress: float, paired_hit := false) -> void:
	var kind: String = event.get("type", "")
	var initiative := kind == "initiativeRolled"
	var rolling: bool = initiative or (kind in ["attackRolled", "defenseRolled"] and event.get("side") == side)
	var faces: Array = [int(event.get("rollA" if side == "a" else "rollB", 0))] if initiative else _faces
	_present_dice(faces, 6 if initiative else _sides, progress if rolling else 1.0)
	_dice_stack.visible = not faces.is_empty()
	var landed := not rolling or progress >= Face.LAND_AT
	if not landed and not faces.is_empty():
		roll.text = "掷骰中…"
	elif initiative:
		roll.text = "先攻骰"
	else:
		roll.text = _roll_text
	total.visible = landed
	total.text = str(faces[0]) if initiative else _subtotal
	if heading.get_theme_color("font_color") != _accent:
		heading.add_theme_color_override("font_color", _accent)
	_animate_health(event, progress)
	if cast.visible:
		cast.size = Vector2(220, 26)
		cast.position = _change_origin + Vector2(-40, -roundi(14 * progress))
		cast.modulate.a = clampf((1.0 - progress) * 3, 0, 1)
	var offset_x := 0
	var offset_y := 0
	var tint := Color.WHITE
	if kind == "battleRoundAdvanced":
		offset_y = -roundi(STANCE_STEP * sin(PI * progress))
	elif kind == "battleDamage":
		var direction := 1 if side == "a" else -1
		var pulse := sin(PI * minf(progress * 2, 1.0))
		if paired_hit and event.get("targetSide") != side:
			offset_x = direction * roundi(20 * pulse)
			offset_y = -roundi(4 * pulse)
		elif event.get("targetSide") == side and int(event.get("amount", 0)) > 0:
			offset_x = -direction * roundi(12 * pulse)
			tint = Color.WHITE.lerp(Palette.DANGER, pulse * 0.6)
	var flashing: bool = kind == "battleDamage" and event.get("targetSide") == side and int(event.get("amount", 0)) > 0 and progress < (2.0 / 60.0) / 0.56
	portrait.material = flash if flashing else null
	if kind == "battleEnded" and bar.value == 0:
		offset_y = roundi(8 * progress)
		if progress < 0.75 and floori(progress * 8) % 2 == 1:
			tint.a = 0.25
	portrait.position = Vector2(offset_x, offset_y)
	portrait.modulate = tint.darkened(0.4) if bar.value == 0 and kind != "battleDamage" else tint


func _present_dice(faces: Array, sides: int, progress: float) -> void:
	var art := 48 if faces.size() <= 2 else 32
	var gap := dice_grid.get_theme_constant("h_separation")
	dice_grid.columns = maxi(1, mini(faces.size(), floori((_dice_stack.size.x + gap) / (art + 4 + gap))))
	while dice_grid.get_child_count() > faces.size():
		var old := dice_grid.get_child(-1)
		dice_grid.remove_child(old)
		old.queue_free()
	for i in faces.size():
		var die: Face
		if i == dice_grid.get_child_count():
			die = Face.new()
			dice_grid.add_child(die)
		else:
			die = dice_grid.get_child(i)
		die.art_size = art
		die.custom_minimum_size = Vector2(art + 4, art + 6)
		die.present(int(faces[i]), sides, progress, i)


func _animate_health(event: Dictionary, progress: float) -> void:
	hp_trail.hide()
	if not change.visible:
		return
	change.position = _change_origin - Vector2(0, roundi(14 * progress))
	change.modulate.a = clampf((1.0 - progress) * 4.0, 0.0, 1.0)
	var start := float(event.hpBefore)
	var end := float(event.hpAfter)
	var travel := clampf(2.0 * progress - 1.0, 0.0, 1.0)
	var moving := lerpf(start, end, travel)
	if event.type == "battleHealed":
		bar.value = moving
	else:
		bar.value = end
	var left := roundi(minf(moving, end) / bar.max_value * bar.size.x)
	var right := roundi(maxf(moving, end) / bar.max_value * bar.size.x)
	hp_trail.position = Vector2(left, 1)
	hp_trail.size = Vector2(right - left, maxf(0, bar.size.y - 2))
	hp_trail.visible = right > left


func set_status(slot: String, texture: Texture2D, description: String, badge := "", rarity := "N") -> void:
	var button := status.get_node_or_null(NodePath(slot)) as Button
	if button == null:
		if description.is_empty():
			return
		button = Button.new()
		button.name = slot
		status.add_child(button)
		button.focus_entered.connect(_status_focus.bind(button))
		button.focus_exited.connect(status_hint.hide)
	# 同一词条位置会在多场战斗间复用，稀有度相同时也要同步图标。
	button.visible = not description.is_empty()
	button.icon = texture if button.visible else null
	button.text = badge
	button.tooltip_text = description
	button.accessibility_name = description
	if button.visible:
		var ground: Color = Palette.RARITY_GROUND.get(rarity, Palette.INK)
		if button.get_meta("rarity", "") != rarity:
			button.set_meta("rarity", rarity)
			for style: String in ["normal", "hover", "pressed"]:
				button.add_theme_stylebox_override(style, Palette.flat_box(ground, ground, 0, 2))
	if button.has_focus():
		_status_focus(button)
	status.visible = status.get_children().any(func(child: Button) -> bool: return child.visible)


func _status_focus(button: Button) -> void:
	status_hint.text = button.tooltip_text
	_place_hint()
	status_hint.visible = button.visible and not status_hint.text.is_empty()
