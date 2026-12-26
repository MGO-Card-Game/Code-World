extends Control

const Values = preload("res://scripts/shared/data/description_values.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const RollSequence = preload("res://scripts/client/playback/roll_sequence.gd")
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
const Summit = preload("res://scripts/client/ui/battle/summit_layout.gd")
const Face = preload("res://scripts/client/ui/common/roll_face.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")

const FLASH_SHADER := preload("res://shaders/impact_flash.gdshader")
const Pose = preload("res://scripts/client/ui/battle/combatant_pose.gd")
const Impact = preload("res://scripts/client/ui/battle/battle_impact.gd")
const DICE_GAP := 10

var flash := ShaderMaterial.new()
var impact := Impact.new()
var cast := HBoxContainer.new()
var cast_icon := Sprites.icon()
var cast_name := Label.new()
var inspect_button := Button.new()
var portrait := Sprites.icon()
var dice_grid := GridContainer.new()
var actor_name := ""
var giant := false
var summit: Summit
var _pose := Pose.new()
var _thrust := 0.0
var _hit_offset := Vector2.ZERO
var boss_name := Label.new()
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
var _stance := 0
var _shadow_radius := 32
var _ground_x := 0
var _portrait_top := 0
var _actor_slot := Control.new()
var _dice_stack := BoxContainer.new()
var _extra_dice := Label.new()
var _score_space := Control.new()
var total := Label.new()
var _boss_id := ""
var _boss_thresholds: Array[int] = []
var _side := "a"
var accent := Color.TRANSPARENT
var _faces: Array[int] = []
var _sides := 6
var _roll_text := ""
var _subtotal := ""


func _init() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_IGNORE
	_build_actor()
	_build_labels()
	_build_dice()
	_build_hud()
	resized.connect(_layout)
	_hud.minimum_size_changed.connect(_place_hud)
	_dice_stack.minimum_size_changed.connect(_place_giant_dice)


func _build_actor() -> void:
	add_child(_actor_slot)
	_actor_slot.mouse_filter = MOUSE_FILTER_IGNORE
	_actor_slot.add_child(portrait)
	_actor_slot.add_child(impact)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_actor_slot.add_child(inspect_button)
	inspect_button.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	inspect_button.flat = true
	inspect_button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	inspect_button.focus_entered.connect(_status_focus.bind(inspect_button))
	inspect_button.focus_exited.connect(status_hint.hide)
	flash.shader = FLASH_SHADER


func _build_labels() -> void:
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
	add_child(boss_name)
	boss_name.add_theme_font_size_override("font_size", 24)
	boss_name.add_theme_color_override("font_color", Palette.TEXT)
	Palette.apply_text_outline(boss_name, 2)
	boss_name.hide()
	boss_name.mouse_filter = MOUSE_FILTER_IGNORE


func _build_dice() -> void:
	add_child(_dice_stack)
	_dice_stack.vertical = true
	_dice_stack.add_theme_constant_override("separation", 4)
	dice_grid.size_flags_horizontal = SIZE_SHRINK_CENTER
	_dice_stack.add_child(dice_grid)
	roll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	roll.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dice_stack.add_child(roll)
	_extra_dice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_extra_dice.custom_minimum_size.x = 52
	_extra_dice.hide()
	Palette.apply_text_outline(_extra_dice, 1)
	_dice_stack.add_child(_extra_dice)
	total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	total.add_theme_font_size_override("font_size", 24)
	Palette.apply_text_outline(total, 2)
	_dice_stack.add_child(total)
	_score_space.mouse_filter = MOUSE_FILTER_IGNORE
	_score_space.hide()
	_dice_stack.add_child(_score_space)
	_dice_stack.hide()


func _build_hud() -> void:
	add_child(_hud)
	_hud.alignment = BoxContainer.ALIGNMENT_CENTER
	_hud.add_theme_constant_override("separation", 5)
	_hud.add_child(Sprites.icon(Sprites.scaled("heart", 12)))
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(116, 16)
	bar.size_flags_horizontal = SIZE_SHRINK_CENTER
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	Palette.style_hp_bar(bar)
	bar.draw.connect(_draw_bar_thresholds)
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


func setup_side(side: String) -> void:
	_side = side
	_layout()


func set_portrait(texture: Texture2D, arena := "") -> void:
	var on_summit := arena == "dragon"
	if giant != (not arena.is_empty()) or on_summit != (summit != null):
		giant = not arena.is_empty()
		summit = Summit.new(size) if on_summit else null
		_thrust = 0.0
		_hit_offset = Vector2.ZERO
		var impact := Summit.JAW / Giants.PORTRAITS.dragon.get_size() if on_summit and _side == "b" else Vector2(-1, -1)
		flash.set_shader_parameter("impact_uv", impact)
		_stance = 0
		anchor_left = 0.0 if giant or _side == "a" else 0.5
		anchor_right = 1.0 if giant or _side == "b" else 0.5
		portrait.stretch_mode = TextureRect.STRETCH_SCALE if giant else TextureRect.STRETCH_KEEP_CENTERED
		inspect_button.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		var is_boss_bar := giant and _side == "b"
		bar.custom_minimum_size = Vector2(116, 20 if is_boss_bar else 16)
		bar.add_theme_stylebox_override("background", Palette.hp_track_style(is_boss_bar))
		_boss_id = arena if is_boss_bar else ""
		_boss_thresholds.clear()
		bar.queue_redraw()
		_dice_stack.vertical = not giant
		_dice_stack.alignment = BoxContainer.ALIGNMENT_CENTER if giant else BoxContainer.ALIGNMENT_BEGIN
		if on_summit:
			_dice_stack.alignment = BoxContainer.ALIGNMENT_END if _side == "a" else BoxContainer.ALIGNMENT_BEGIN
		Palette.apply_text_outline(roll, 2 if on_summit else 1)
		roll.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if giant else VERTICAL_ALIGNMENT_TOP
		total.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if giant else VERTICAL_ALIGNMENT_TOP
		roll.autowrap_mode = TextServer.AUTOWRAP_OFF if giant else TextServer.AUTOWRAP_WORD_SMART
		_dice_stack.move_child(roll, 0 if giant else 1)
		_dice_stack.add_theme_constant_override("separation", DICE_GAP if giant and not on_summit else 4)
		if not giant:
			roll.custom_minimum_size.x = 0
			total.custom_minimum_size.x = 0
			roll.remove_theme_font_size_override("font_size")
			total.add_theme_font_size_override("font_size", 24)
		roll.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if giant else HORIZONTAL_ALIGNMENT_CENTER
		total.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if giant else HORIZONTAL_ALIGNMENT_CENTER
		dice_grid.size_flags_vertical = SIZE_SHRINK_CENTER if giant else SIZE_FILL
		boss_name.hide()
	if portrait.texture != texture:
		portrait.texture = texture
		portrait.size = texture.get_size()
		_actor_slot.size = portrait.size
		if giant:
			_layout()
			return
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
	if giant:
		if _side == "b":
			_hud.position = Vector2(12, 47)
			boss_name.position = Vector2(12, 12)
			if summit:
				_change_origin = Vector2(summit.head.x - 100, summit.rim - roundf(84 * summit.step))
			else:
				_change_origin = Vector2(center + floorf(_actor_slot.size.x * 0.5) + 4, Giants.edge(size) - 72)
		else:
			_hud.position = Vector2(center - floorf(_hud.size.x / 2), size.y - maxf(24, _hud.size.y + 1))
			_change_origin = Vector2(_actor_slot.position.x + _actor_slot.size.x - 16, _actor_slot.position.y + 8)
			if summit:
				_change_origin = Vector2(center - 70, _actor_slot.position.y - 62)
		change.position = _change_origin
		change.size = Vector2(140, 0)
		_place_hint()
		return
	var hud_x := clampf(center - floorf(_hud.size.x / 2), 0, maxf(0, size.x - _hud.size.x))
	_hud.position = Vector2(hud_x, _actor_slot.position.y + _actor_slot.size.y + 7)
	# Leave room for both rising damage and the actual-loss caption above the sprite.
	_change_origin = Vector2(center - 70, maxf(16, _actor_slot.position.y + _portrait_top - 64))
	change.position = _change_origin
	change.size = Vector2(140, 0)
	_place_hint()


func _place_hint() -> void:
	if giant:
		status_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		status_hint.size = Vector2(minf(216, size.x * 0.24), 0)
		status_hint.position = Vector2(12, 73 if _side == "b" else size.y - 76)
		if summit and _side == "a":
			status_hint.position = Vector2(_actor_slot.position.x, _actor_slot.position.y - 46)
		return
	if inspect_button.has_focus():
		status_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		status_hint.size = Vector2(minf(300, size.x), 0)
		var center := _actor_slot.position.x + _actor_slot.size.x / 2
		var top := _actor_slot.position.y + _portrait_top
		status_hint.position = Vector2(clampf(floorf(center - status_hint.size.x / 2), 0, maxf(0, size.x - status_hint.size.x)), maxf(0, top - status_hint.size.y - 4))
	else:
		status_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		status_hint.position = Vector2(4 if _side == "a" else size.x - 174, _actor_slot.position.y + 14)
		status_hint.size = Vector2(170, 0)


func _place_giant_dice() -> void:
	if not giant:
		return
	# 切换战场或改变字号后，容器的最小高度在下一次排版更新。每次都按新高度对齐中轴。
	var unit := Giants.unit(size)
	var origin := Vector2(0, Giants.midpoint(size) + (1 if _side == "a" else -1) * Giants.dice_offset(size))
	if summit:
		origin = summit.exchange + Vector2(-summit.dice_width - 9 * unit if _side == "a" else 9 * unit, 0)
	_dice_stack.size = Vector2(summit.dice_width if summit else size.x, Giants.DIE_SIZE * unit + 8)
	_dice_stack.position = origin - Vector2(0, floorf(_dice_stack.size.y * 0.5))


func _layout() -> void:
	if size.x < 1 or size.y < 1:
		return
	if giant:
		_layout_giant(_side == "a")
	else:
		_layout_duel(_side == "a")
	_place_impact()
	queue_redraw()


func _layout_giant(left: bool) -> void:
	var unit := Giants.unit(size)
	if summit:
		summit = Summit.new(size)
	if portrait.texture != null:
		if summit:
			portrait.size = portrait.texture.get_size() * (summit.hero_scale if left else summit.dragon_scale)
			_actor_slot.size = Giants.SUMMIT_HERO.get_size() * summit.hero_scale if left else portrait.size
		else:
			portrait.size = portrait.texture.get_size() * unit
			_actor_slot.size = portrait.size
	if summit:
		_actor_slot.position = (summit.hero - Vector2(_actor_slot.size.x / 2, _actor_slot.size.y) if left else summit.head) + Vector2(_stance, 0)
		if not left:
			flash.set_shader_parameter("ledge", Vector2(summit.rim, unit))
		if left and accent != Color.TRANSPARENT:
			_pose_traveler()
	else:
		var bottom := Giants.feet(size) if left else Giants.edge(size) + 6 * unit
		_actor_slot.position = Vector2(floorf((size.x - _actor_slot.size.x) / 2), bottom - _actor_slot.size.y + _stance)
	if not left:
		# 角尖和翼根可伸出屏幕。只让可见范围接收点击与键盘焦点。
		inspect_button.offset_top = maxf(0, -_actor_slot.position.y)
		inspect_button.offset_right = minf(0, size.x - _actor_slot.position.x - _actor_slot.size.x)
		inspect_button.offset_bottom = minf(0, size.y - _actor_slot.position.y - _actor_slot.size.y)
		bar.custom_minimum_size.x = clampf(_actor_slot.position.x - 84, 78, 200)
	var large := unit == 4 and (not summit or summit.dice_width >= 290)
	var label_width := 144 if large else 78
	roll.custom_minimum_size.x = 0 if summit else label_width
	total.custom_minimum_size.x = 0 if summit else label_width
	_score_space.custom_minimum_size.x = 30 if summit else label_width
	roll.add_theme_font_size_override("font_size", 24 if large else 12)
	total.add_theme_font_size_override("font_size", 36 if large else 24)
	_place_giant_dice()
	_shadow_radius = (17 if summit else 12) * unit
	_place_hud()


func _layout_duel(left: bool) -> void:
	# 大画布只扩展山景，避免两人和中央的骰子越隔越远。
	var distance := minf(400, floorf(size.x * 0.62))
	var actor_center := (size.x - distance if left else distance) + _stance
	# Both sides share one ground line, with HP and status below the ring.
	var feet := minf(size.y - 42, roundf(get_viewport_rect().size.y * 0.715) - global_position.y)
	_actor_slot.position = Vector2(actor_center - _actor_slot.size.x / 2, feet - _actor_slot.size.y)
	_place_hud()
	var plate_width := minf(196, floorf(size.x * 0.38))
	var dice_top := minf(feet - 126, floorf(size.y / 2) + 82)
	_dice_stack.position = Vector2(size.x - plate_width - 36 if left else 36.0, dice_top)
	_dice_stack.size = Vector2(plate_width, 0)


func _draw() -> void:
	if portrait.texture == null:
		return
	if giant and _side == "b":
		if attack_ring_visible:
			# 光圈贴着崖沿或祭坛，交换攻守时跟随站位。
			var unit := Giants.unit(size)
			var center := Vector2i(floori(size.x / 2), int(Giants.edge(size)) + 6 * unit + _stance - 7)
			if summit:
				_draw_ring(Vector2i(summit.claw.x + 30 * summit.step, summit.rim + 11 * summit.step), roundi(43 * summit.step))
			else:
				for sign_x: int in [-1, 1]:
					_draw_ring(center + Vector2i(sign_x * 99 * unit, 0), 36 * unit)
		return
	# All grounded sprites have two clear texel rows below their feet.
	var pixel := Giants.unit(size) if summit else Palette.UNIT
	var feet := Vector2i(_actor_slot.position + Vector2(_actor_slot.size.x / 2, _actor_slot.size.y - 3 * pixel - 1))
	if summit:
		feet.x += _ground_x
	var radius := _shadow_radius
	var shadow := Palette.INK.darkened(0.48)
	draw_rect(Rect2i(feet.x - radius, feet.y, radius * 2, 4), shadow)
	draw_rect(Rect2i(feet.x - radius + 6, feet.y - 2, radius * 2 - 12, 8), shadow)
	if attack_ring_visible:
		_draw_ring(feet + Vector2i(0, 2), radius + 10)


func _draw_ring(center: Vector2i, radius: int) -> void:
	# 沿两轴镜像四层阶梯，保持两像素线宽。
	var inner := 0
	var widths := [roundi(radius * 0.50), roundi(radius * 0.80), radius - 6, radius]
	for row in widths.size():
		var outer: int = widths[row]
		for y: int in [center.y - 8 + 2 * row, center.y + 6 - 2 * row]:
			draw_rect(Rect2i(center.x - outer, y, outer - inner, 2), Palette.GOLD_BRIGHT)
			draw_rect(Rect2i(center.x + inner, y, outer - inner, 2), Palette.GOLD_BRIGHT)
		inner = outer - 2


func set_stance(attacker: String, both_standing: bool, from_attacker := "", progress := 1.0) -> void:
	is_attacking = _side == attacker
	var description := actor_name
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
		if _side == "b":
			boss_name.add_theme_color_override("font_color", Palette.GOLD_BRIGHT if ring else Palette.TEXT)
		queue_redraw()
	var step := Pose.STANCE_STEP if is_attacking else 0
	if not from_attacker.is_empty():
		step = roundi(lerpf(Pose.STANCE_STEP if from_attacker == _side else 0, step, progress))
	var offset := step if _side == "a" else -step
	if giant:
		var shift := offset if summit else -offset
		if shift != _stance:
			_stance = shift
			_layout()
		return
	if offset != _stance:
		_actor_slot.position.x += offset - _stance
		_stance = offset
		_place_hud()
		queue_redraw()


func show_stats(actor: Dictionary, hp: int, side: String, attacker: String, event: Dictionary, dice: Dictionary, enemy := false, result: Dictionary = {}) -> void:
	if _side != side:
		setup_side(side)
	var attacking := side == attacker
	var fallback: Color = Palette.SEAT_COLORS[1 if side == "a" else 2]
	var color := Palette.ENEMY_NAME if enemy else Palette.player_color(actor, fallback)
	if accent != color:
		accent = color
		roll.add_theme_color_override("font_color", accent.lightened(0.6))
	actor_name = actor.get("name", "—")
	boss_name.text = actor_name if giant and _side == "b" else ""
	inspect_button.accessibility_name = "查看%s详情" % actor_name
	var maximum := maxi(1, int(actor.get("maxHp", 1)))
	if not _boss_id.is_empty() and (bar.max_value != maximum or _boss_thresholds.is_empty()):
		_boss_thresholds = Giants.health_marks(_boss_id, maximum)
	bar.max_value = maximum
	bar.value = hp
	bar.queue_redraw()
	health.text = "%d / %d" % [hp, bar.max_value]
	_bind_health_change(event, side, result)
	_bind_roll(actor, event, dice if dice.get("side") == side else {}, attacking, enemy)


func _draw_bar_thresholds() -> void:
	if _boss_thresholds.is_empty() or bar.max_value <= 0:
		return
	var inner := Palette.hp_inner(Rect2(Vector2.ZERO, bar.size))
	for mark: int in _boss_thresholds:
		var x := inner.position.x + Palette.hp_width(inner.size.x, mark, bar.max_value)
		var passed := Giants.threshold_passed(_boss_id, bar.value, mark)
		var rim := Palette.DANGER if passed else Palette.GOLD_BRIGHT
		var mid := Color("9c262a") if passed else Palette.GOLD_DARK
		bar.draw_rect(Rect2(x - 2, -1, 5, bar.size.y + 2), Palette.INK)
		bar.draw_rect(Rect2(x - 1, 0, 3, bar.size.y), mid)
		bar.draw_rect(Rect2(x, 1, 1, bar.size.y - 2), rim)


func _bind_health_change(event: Dictionary, side: String, result: Dictionary) -> void:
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
		change.text = result.floating
		change.add_theme_color_override("font_color", Palette.DANGER if amount > 0 else Palette.GOLD_BRIGHT)
	elif heal.get("targetSide") == side and heal.get("amount", 0) > 0:
		change.text = "+%d" % heal.amount
		change.add_theme_color_override("font_color", Palette.HEALING)
	change.visible = not change.text.is_empty()


func _bind_roll(actor: Dictionary, event: Dictionary, dice: Dictionary, attacking: bool, enemy: bool) -> void:
	var faces: Array = dice.get("dice", [])
	_faces.assign(faces)
	_sides = int(dice.get("sides", 6))
	# 先攻事件只有结果。按旅者已公开的装备和赐福还原上限，低点数也沿用相同骰底。
	if event.get("type") == "initiativeRolled" and not enemy and actor.has("equipment"):
		var rules := Rules.load_rules()
		_sides = maxi(int(rules.limits.minimumDie), int(rules.limits.baseDie) + Selectors.bonus(actor, "dieSides", "initiative", rules))
	_subtotal = str(int(dice.total)) if dice.has("total") else "—"
	_roll_text = "%s %s" % ["攻击骰" if attacking else "防御骰", Values.dice(faces.size(), _sides)]
	if dice.has("pairMultiplier") and faces.size() == 2:
		_roll_text = "对子 × %d" % int(dice.pairMultiplier) if faces[0] == faces[1] else "取高 · %d" % int(dice.die)
	elif dice.has("prophecy"):
		var trials: Array = dice.prophecy.attempts
		_roll_text = "%d/%d 取%d" % [int(trials[0].sum), int(trials[1].sum), int(dice.die)]
	elif dice.has("beforeSunder"):
		_roll_text = "卸甲 %d→%d" % [int(dice.beforeSunder), int(dice.total)]


func animate(side: String, event: Dictionary, progress: float, paired_hit := false, thrust := 0.0, shake := Vector2.ZERO) -> void:
	_animate_dice(side, event, progress, thrust)
	_animate_health(event, progress)
	if cast.visible:
		_animate_cast(progress)
	_pose.sample(side, event, progress, paired_hit, bar.value == 0, giant, summit)
	if summit and _side == "b":
		flash.set_shader_parameter("flashing", _pose.flashing)
		portrait.material = flash
	else:
		portrait.material = flash if _pose.flashing else null
	if summit and _side == "a":
		_thrust = thrust
		_hit_offset = _pose.offset + shake
		_pose_traveler()
	else:
		portrait.position = _pose.offset + shake
	portrait.modulate = _pose.tint
	impact.sample(progress)
	_place_impact()


func _place_impact() -> void:
	if not impact.visible:
		return
	var center := portrait.size * Vector2(0.5, 0.52)
	if summit and _side == "b":
		center = Summit.JAW * summit.dragon_scale
	elif giant and _side == "b":
		center.y = portrait.size.y - 28 * Giants.unit(size)
	impact.position = (portrait.position + center).round()
	impact.scale = Vector2.ONE * (2 if giant and Giants.unit(size) == 4 else 1)


func _animate_dice(side: String, event: Dictionary, progress: float, thrust: float) -> void:
	if RollSequence.comparing(event, progress):
		_dice_stack.hide()
		total.hide()
		total.text = ""
		total.accessibility_name = ""
		roll.text = ""
		return
	var kind: String = event.get("type", "")
	var initiative := kind == "initiativeRolled"
	var rolling: bool = initiative or (kind in ["attackRolled", "defenseRolled"] and event.get("side") == side)
	var faces: Array = [int(event.get("rollA" if side == "a" else "rollB", 0))] if initiative else _faces
	_present_dice(faces, _sides, progress if rolling else 1.0)
	var no_dice := not initiative and faces.is_empty() and _subtotal != "—"
	_dice_stack.visible = thrust == 0 and (no_dice or not faces.is_empty()) and (not giant or kind in ["initiativeRolled", "attackRolled", "defenseRolled"])
	_dice_stack.modulate.a = 1.0 - smoothstep(0.76, 1.0, progress) if initiative else 1.0
	var landed := not rolling or progress >= Visual.ROLL_LAND_AT
	if not landed and not faces.is_empty():
		roll.text = "掷骰中…"
	elif initiative:
		roll.text = "先攻 · D%d" % _sides if _sides != 6 else "先攻骰"
	else:
		roll.text = _roll_text
	total.visible = landed
	_score_space.visible = giant and not landed
	total.text = (str(faces[0]) if initiative else _subtotal) if landed or faces.is_empty() else ""
	var label := "先攻骰点" if initiative else ("攻击总值" if is_attacking else "防御总值")
	total.accessibility_name = label + " " + total.text if landed and (no_dice or not faces.is_empty()) else ""


func _animate_cast(progress: float) -> void:
	cast.size = Vector2(220, 26)
	var origin := Vector2(_actor_slot.position.x - 226, _actor_slot.position.y + 16) if giant and _side == "a" else _change_origin - Vector2(40, 0)
	if summit:
		origin = Vector2(_actor_slot.position.x, _actor_slot.position.y - 40)
	cast.position = origin - Vector2(0, roundi(14 * progress))
	# 抬手时在角色身边短暂标明出牌，放大卡面落位后让出空间。
	cast.modulate.a = 1.0 - smoothstep(0.06, 0.22, progress)


func _pose_traveler() -> void:
	var pose := Giants.THRUST if _thrust > 0 else Giants.SUMMIT_HERO
	var k := summit.hero_scale
	portrait.texture = Giants.traveler(accent, pose)
	portrait.size = pose.get_size() * k
	var offset := (_actor_slot.size - portrait.size) * Vector2(0.5, 1)
	if pose == Giants.THRUST:
		# 剑尖落在下颌前，脚底投影只沿地面移动。
		var target := summit.jaw - Summit.SWORD_TIP * k - _actor_slot.position
		offset = offset.lerp(target, _thrust) - Vector2(0, 9 * k * sin(PI * _thrust))
	portrait.position = (offset + _hit_offset).round()
	var ground_x := roundi(offset.x + (portrait.size.x - _actor_slot.size.x) * 0.5) if pose == Giants.THRUST else roundi(_hit_offset.x)
	if _ground_x != ground_x:
		_ground_x = ground_x
		queue_redraw()


func advance_y() -> float:
	return _stance + portrait.position.y


func _present_dice(faces: Array, sides: int, progress: float) -> void:
	var art := Giants.DIE_SIZE * Giants.unit(size) if giant else (48 if faces.size() <= 2 else 32)
	var gap := dice_grid.get_theme_constant("h_separation")
	var width := _dice_stack.size.x
	var count := faces.size()
	if giant:
		# 上下对峙时只排一行，叠加大量卷轴时仍显示总值。完整骰面可查战斗记录。
		width = size.x - 2 * (roll.custom_minimum_size.x + DICE_GAP)
		if summit:
			width = summit.dice_width - (96 if roll.get_theme_font_size("font_size") == 12 else 188)
		if count > 1 and count * (art + 4 + gap) - gap > width:
			width -= 38 if summit else _extra_dice.custom_minimum_size.x + DICE_GAP
			count = maxi(1, floori((width + gap) / (art + 4 + gap)))
			_extra_dice.custom_minimum_size.x = 0 if summit else 52
			_extra_dice.text = ("+%d" if summit else "另 %d 颗") % (faces.size() - count)
	_extra_dice.visible = count < faces.size()
	dice_grid.columns = maxi(1, mini(count, floori((width + gap) / (art + 4 + gap))))
	while dice_grid.get_child_count() > count:
		var old := dice_grid.get_child(-1)
		dice_grid.remove_child(old)
		old.queue_free()
	for i in count:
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
	change.position = _change_origin - Vector2(0, impact.rise(progress))
	change.modulate.a = clampf((1.0 - progress) * 4.0, 0.0, 1.0)
	var start := float(event.hpBefore)
	var end := float(event.hpAfter)
	var travel := clampf(2.0 * progress - 1.0, 0.0, 1.0)
	var moving := lerpf(start, end, travel)
	if event.type == "battleHealed":
		bar.value = moving
	else:
		bar.value = end
	var inner := Palette.hp_inner(Rect2(Vector2.ZERO, bar.size))
	var left := Palette.hp_width(inner.size.x, minf(moving, end), bar.max_value)
	var right := Palette.hp_width(inner.size.x, maxf(moving, end), bar.max_value)
	hp_trail.position = inner.position + Vector2(left, 0)
	hp_trail.size = Vector2(right - left, inner.size.y)
	hp_trail.visible = right > left


func set_status(slot: String, texture: Texture2D, description: String, badge := "") -> void:
	var button := status.get_node_or_null(NodePath(slot)) as Button
	if button == null:
		if description.is_empty():
			return
		button = Button.new()
		button.name = slot
		# 保留图标周围的感应范围，计数直接描边，键盘焦点沿用主题的金色提示。
		var clear := StyleBoxEmpty.new()
		clear.set_content_margin_all(2)
		for style in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			button.add_theme_stylebox_override(style, clear)
		button.add_theme_constant_override("outline_size", 1)
		button.add_theme_color_override("font_outline_color", Palette.INK)
		button.add_theme_color_override("font_pressed_color", Palette.GOLD_BRIGHT)
		status.add_child(button)
		button.focus_entered.connect(_status_focus.bind(button))
		button.focus_exited.connect(status_hint.hide)
	button.visible = not description.is_empty()
	button.icon = texture if button.visible else null
	button.text = badge
	button.tooltip_text = description
	button.accessibility_name = description
	if button.has_focus():
		_status_focus(button)
	status.visible = status.get_children().any(func(child: Button) -> bool: return child.visible)


func _status_focus(button: Button) -> void:
	status_hint.text = button.tooltip_text
	_place_hint()
	status_hint.visible = button.visible and not status_hint.text.is_empty()
