extends RefCounted

const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const Spark = preload("res://scripts/client/ui/art/pixel_sparks.gd")
const TravelerStats = preload("res://scripts/client/ui/board/traveler_stats.gd")
const StageProgress = preload("res://scripts/client/ui/board/stage_progress.gd")


## 数值、头像和装饰分别绘制。切换回合只更新圆环内的图，不移动点击区域。
class PortraitRing extends Range:
	var texture: Texture2D
	var large := false
	var active := false
	var emphasis := 0.0
	var painted_ratio := 1.0
	var healing := 0.0
	var _receipt: StringName
	var _progress := 0.0
	var _tween: Tween
	var _initialized := false
	var presentation_rate := 1.0:
		set(rate):
			presentation_rate = rate
			if _tween != null and _tween.is_valid():
				_tween.set_speed_scale(rate)

	func present(color: Color, current: bool, hp: int, maximum: int, offline: bool) -> void:
		max_value = maxi(1, maximum)
		value = hp
		painted_ratio = ratio
		healing = 0.0
		_receipt = &""
		_progress = 0.0
		texture = Sprites.map_portrait(color, false, offline)
		if not _initialized:
			_initialized = true
			emphasis = 1.0 if current else 0.0
		elif active != current:
			if _tween != null:
				_tween.kill()
			_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_tween.set_speed_scale(presentation_rate)
			_tween.tween_method(_animate, emphasis, 1.0 if current else 0.0, 0.24)
		active = current
		queue_redraw()

	## 数字和读屏立即给出本次事件后的生命，仅插值绘制的弧长。
	func animate_hp(before: float, progress: float) -> void:
		painted_ratio = lerpf(clampf(before / max_value, 0, 1), ratio, smoothstep(0.0, 0.8, progress))
		healing = sin(PI * progress) if before < value else 0.0
		receipt(&"heal" if before < value else &"", progress)

	func receipt(kind: StringName, progress: float) -> void:
		_receipt = kind
		_progress = progress
		queue_redraw()

	func _animate(amount: float) -> void:
		emphasis = amount
		queue_redraw()

	func finish_handoff() -> void:
		if _tween != null:
			_tween.kill()
		_animate(1.0 if active else 0.0)

	func _draw() -> void:
		if texture == null:
			return
		var center := (size * 0.5).floor()
		var radius := 33.0 if large else 28.0
		var half := radius - 4.0
		draw_circle(center, half, Palette.INK)
		draw_texture_rect(texture, Rect2((center - Vector2.ONE * half).floor(), Vector2.ONE * half * 2), false)
		# 纯像素阶梯血环，避免抗锯齿矢量圆弧破坏完美像素风。
		var start := PI * 0.75 if large else -PI * 0.5
		var span := PI * 1.5 if large else TAU
		var ink := Palette.MAP_HP_LOW if ratio <= 0.25 else Palette.MAP_HP
		var hp_color := ink.lerp(Palette.HEALING, healing)
		var outer := int(radius) + (8 if emphasis > 0.0 else 4)
		for dy in range(-outer, outer + 1, Palette.UNIT):
			for dx in range(-outer, outer + 1, Palette.UNIT):
				var dist := sqrt(float(dx * dx + dy * dy))
				var pt := Rect2(center.x + dx, center.y + dy, Palette.UNIT, Palette.UNIT)
				if emphasis > 0.0:
					var aura_r := 39.0 if large else 32.0
					if dist >= aura_r - 1.5 and dist <= aura_r + 1.5:
						draw_rect(pt, Color(Palette.GOLD_BRIGHT, emphasis))
						continue
				if dist < radius - 3.5 or dist > radius + 2.5:
					continue
				if dist < radius - 2.0 or dist > radius + 1.0:
					draw_rect(pt, Palette.INK)
					continue
				var ang := atan2(float(dy), float(dx))
				if large and ang > PI * 0.25 and ang < PI * 0.75:
					draw_rect(pt, Palette.INK)
					continue
				var frac := fposmod(ang - start, TAU) / span
				draw_rect(pt, hp_color if painted_ratio > 0.0 and frac <= painted_ratio else Palette.MAP_HP_TRACK)
		if _receipt != &"":
			_draw_receipt(center, radius)

	func _draw_receipt(center: Vector2, radius: float) -> void:
		var alpha := sin(PI * _progress)
		for side in [-1, 1]:
			var p := center + Vector2(side * (radius - 4), (0.5 - _progress) * 26)
			match _receipt:
				&"heal":
					Spark.cross_mark(self, p, Color(Palette.HEALING, alpha))
				&"coin":
					Spark.coin(self, p, _progress, alpha)
				&"trade":
					var end := center + Vector2(side * (radius - 7 + 7 * _progress), -side * 14).round()
					var color := Color(Palette.GOLD_BRIGHT if side > 0 else Palette.WIND, alpha)
					draw_line(end - Vector2(14 * side, 0), end, color, 3)
					for dy in [-1, 1]:
						draw_line(end, end + Vector2(-5 * side, 5 * dy), color, 3)


class ProgressIcons extends Control:
	var progress: StageProgress

	func present(value: StageProgress) -> void:
		progress = value
		custom_minimum_size = Vector2(16 if progress.has_key else progress.target * 12, 16)
		visible = custom_minimum_size.x > 0
		queue_redraw()

	func _draw() -> void:
		if progress.has_key:
			draw_texture(Sprites.scaled("key", 12), Vector2(2, 2))
			return
		for i in progress.target:
			var filled := i < progress.laps
			for y in 5:
				var inset := absi(2 - y)
				var row := Rect2(i * 12 + inset * 2, 3 + y * 2, 10 - inset * 4, 2)
				draw_rect(row, Palette.GOLD_BRIGHT if filled else Palette.GOLD)
				if not filled and y in [1, 2, 3]:
					draw_rect(Rect2(row.position + Vector2(2, 0), row.size - Vector2(4, 0)), Palette.INK)


## 数字和图标的提示由外层按钮提供，点击这些区域仍能展开或打开档案。
class StatButton extends Button:
	func _stat_hint(point: Vector2, attack: Label, defense: Label) -> String:
		for number: Label in [attack, defense]:
			if number.is_visible_in_tree() and number.get_global_rect().grow_side(SIDE_LEFT, 16).has_point(global_position + point):
				return number.tooltip_text
		return tooltip_text


class PlayerCard extends StatButton:
	const CARD_SIZE := Vector2(210, 88)
	const SLOT := 68
	var hp_bar := PortraitRing.new()
	var rank_label := Label.new()
	var hp_text := Label.new()
	var name_label := Label.new()
	var progress_icons := ProgressIcons.new()
	var focus_hint := Label.new()
	var attack_value := Label.new()
	var defense_value := Label.new()
	var gold_value := Label.new()
	var effect_line := Label.new()
	var _info := VBoxContainer.new()
	var _header := HBoxContainer.new()

	func _get_tooltip(at_position: Vector2) -> String:
		return _stat_hint(at_position, attack_value, defense_value)

	func _init() -> void:
		Palette.style_map_button(self)
		hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp_bar.focus_mode = Control.FOCUS_NONE
		add_child(hp_bar)
		hp_text.position = Vector2(0, 62)
		hp_text.size = Vector2(88, 16)
		hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hp_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Palette.apply_text_outline(hp_text, 1)
		hp_bar.add_child(hp_text)
		rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rank_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rank_label.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
		rank_label.add_theme_stylebox_override("normal", Palette.nameplate_box(2))
		add_child(rank_label)
		_info.size = Vector2(118, 48)
		_info.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		_info.add_theme_constant_override("separation", 7)
		add_child(_info)
		_header.add_theme_constant_override("separation", 2)
		_info.add_child(_header)
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		Palette.apply_text_shadow(name_label, 1)
		_header.add_child(name_label)
		_header.add_child(progress_icons)
		_info.position = Vector2(91, 22)
		var stats := HBoxContainer.new()
		# 两个三位属性与六位金币同时出现时，图标和数字仍能装进 118px。
		stats.add_theme_constant_override("separation", 2)
		_info.add_child(stats)
		for entry: Array in [["sword", attack_value], ["shield", defense_value], ["coin", gold_value]]:
			stats.add_child(Sprites.icon(Sprites.scaled(entry[0], 12)))
			var number: Label = entry[1]
			number.custom_minimum_size.x = 18
			number.add_theme_color_override("font_color", Palette.TEXT)
			Palette.apply_text_shadow(number, 1)
			stats.add_child(number)
		gold_value.add_theme_color_override("font_color", Palette.GOLD)
		effect_line.clip_text = true
		effect_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		effect_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Palette.apply_text_outline(effect_line, 1)
		add_child(effect_line)
		focus_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_hint.add_theme_stylebox_override("normal", Palette.tooltip_panel(6))
		focus_hint.hide()
		add_child(focus_hint)
		focus_entered.connect(sync_focus_hint)
		focus_exited.connect(focus_hint.hide)
		pressed.connect(focus_hint.hide)

	func sync_focus_hint() -> void:
		focus_hint.visible = has_focus(true) and not is_hovered() and not focus_hint.text.is_empty()

	func place_at(local: bool, slot: int) -> void:
		hp_bar.large = local
		hp_text.visible = local
		_info.visible = local
		size = CARD_SIZE if local else Vector2.ONE * SLOT
		hp_bar.size = Vector2.ONE * size.y
		effect_line.size = Vector2(_info.size.x, 18)
		set_anchors_preset(PRESET_BOTTOM_LEFT if local else PRESET_TOP_LEFT)
		position = Vector2(10, get_parent_control().size.y - size.y - 8) if local else Vector2(12 + slot * SLOT, 4)
		focus_hint.position = Vector2(0, -28 if local else SLOT)

	func bind_seat(state: Dictionary, id: String, pending: Array, playing: bool) -> void:
		var player: Dictionary = state.players[id]
		var position_on_map := Visual.visual_position(player, pending)
		var region := {}
		for area: Dictionary in state.get("map", {}).get("regions", []):
			if position_on_map >= int(area.startIndex) and position_on_map <= int(area.endIndex):
				region = area
				break
		var derived: Dictionary = state.get("playerDerived", {}).get(id, {})
		var rank: int = state.get("finishOrder", []).find(id) + 1
		var offline: bool = id in state.get("unavailablePlayerIds", [])
		var active: bool = id == state.get("activePlayerId", "")
		var progress := StageProgress.new(region, player)
		var color := Palette.player_color(player, Palette.ROSTER_PLAYER_FALLBACK)
		var player_name: String = player.get("name", player.id)
		name_label.text = player_name
		name_label.add_theme_color_override("font_color", color.lightened(0.25))
		progress_icons.present(progress)
		var width := Palette.player_name_width(name_label)
		name_label.custom_minimum_size.x = minf(width, _info.size.x - progress_icons.custom_minimum_size.x - 2)
		focus_hint.text = progress.hint
		focus_hint.reset_size()
		var hp := Visual.visual_hp(player, pending)
		var maximum := Visual.visual_max_hp(player, pending)
		hp_bar.present(color, active and rank == 0, hp, maximum, offline)
		rank_label.visible = rank > 0
		if rank > 0:
			rank_label.text = "冠军" if rank == 1 else "第 %d 名" % rank
			rank_label.position = Vector2(18, 0) if hp_bar.large else Vector2(8, 47)
			rank_label.size = Vector2(52, 18)
		hp_text.text = "%d/%d" % [hp, maximum]
		hp_text.add_theme_color_override("font_color", Palette.DANGER if hp_bar.ratio <= 0.25 else Palette.TEXT)
		var stats := TravelerStats.new(player, pending)
		var attack := stats.describe("attack", derived.get("attack", -1))
		var defense := stats.describe("defense", derived.get("defense", -1))
		attack_value.text = str(attack.value)
		defense_value.text = str(defense.value)
		attack_value.tooltip_text = attack.hint
		defense_value.tooltip_text = defense.hint
		gold_value.text = str(int(Visual.visual_gold(player, pending)))
		var status := "掉线" if offline else ("行动中" if active else "待机")
		if rank > 0:
			status = rank_label.text + (" · 已离开" if offline else " · 已登顶")
		tooltip_text = "%s · %s\n%s\nHP %s · 攻 %s · 防 %s · 金币 %s" % [
			player_name, status, progress.hint, hp_text.text, attack_value.text, defense_value.text, gold_value.text]
		tooltip_text += "\n" + attack.summary + "\n" + defense.summary
		for number: Label in [attack_value, defense_value, gold_value, hp_text, effect_line]:
			number.modulate = Color.WHITE
		# 这些状态没有单独的生效事件，等本次结算播完再展示，避免透露落点。
		var effects := PackedStringArray() if playing else _conditions(player, stats.held_attack_penalty)
		effect_line.visible = hp_bar.large and not effects.is_empty()
		effect_line.text = ""
		if not effects.is_empty():
			effect_line.text = effects[0] + (" +%d" % (effects.size() - 1) if effects.size() > 1 else "")
			effect_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			effect_line.position = Vector2(_info.position.x, 66)
			effect_line.add_theme_color_override("font_color", Palette.DANGER)
			tooltip_text += "\n" + "\n".join(effects)
		accessibility_name = ("本席 · " if hp_bar.large else "") + tooltip_text
		accessibility_description = "展开旅者信息"

	func _conditions(player: Dictionary, weakness: int) -> PackedStringArray:
		var hints := PackedStringArray()
		if player.has("skipNextMovement"):
			hints.append("跳过下次移动骰")
		if weakness:
			hints.append("虚弱 · 攻击 −%d" % weakness)
		if player.has("forcedMovementRoll"):
			hints.append("下次移动骰固定")
		if player.get("nextMovementRollPenalty", 0) > 0:
			hints.append("下次移动骰 −%d" % int(player.nextMovementRollPenalty))
		for penalty: Dictionary in player.get("timedStatPenalties", []):
			if penalty.remainingTurns > 0:
				hints.append("攻−%d 防−%d · %d回合" % [penalty.attack, penalty.defense, penalty.remainingTurns])
		return hints

	func animate_event(event: Dictionary, progress: float) -> void:
		var flash := sin(progress * PI)
		var number: Label
		match event.type:
			"playerHpChanged":
				hp_bar.animate_hp(event.get("from", hp_bar.value), progress)
				return
			"maxHpChanged":
				number = hp_text
			"baseStatChanged":
				number = attack_value if event.stat == "attack" else defense_value
			"goldChanged":
				number = gold_value
				if event.get("publicReceipt") == &"coin":
					hp_bar.receipt(&"coin", progress)
				var gain := int(event.get("to", number.text)) - int(event.get("from", number.text))
				if gain > 0 and hp_bar.large:
					effect_line.text = "+%d 金币" % gain
					effect_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
					effect_line.position = Vector2(_info.position.x, 70 - roundi(progress * 6))
					effect_line.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
					effect_line.modulate.a = 1.0 - smoothstep(0.72, 1.0, progress)
					effect_line.show()
			_:
				return
		var tint := Color(1.0, 1.25, 2.6) if number == gold_value else Palette.GOLD_BRIGHT
		number.modulate = Color.WHITE.lerp(tint, flash)


## 整张信息卡都是进入档案的按钮。只复用头像上已公开、已播到的数据。
class TravelerInfo extends StatButton:
	var title := Label.new()
	var life := Label.new()
	var gold := Label.new()
	var attack := Label.new()
	var defense := Label.new()
	var task := Label.new()

	func _get_tooltip(at_position: Vector2) -> String:
		return _stat_hint(at_position, attack, defense)

	func _init() -> void:
		size = Vector2(156, 74)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_theme_stylebox_override("normal", Palette.kit_box(&"wood_panel", 12, 12, 12, 12, 4))
		add_theme_stylebox_override("hover", Palette.kit_box(&"btn_wood_hover", 10, 8, 10, 10, 4))
		add_theme_stylebox_override("pressed", Palette.kit_box(&"btn_wood_pressed", 10, 8, 10, 10, 4))
		var link := Label.new()
		link.text = "档案 ▶"
		link.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
		_label(title, 8, 6, 94)
		_label(link, 108, 6, 42)
		_label(task, 8, 52, 142)
		task.add_theme_color_override("font_color", Palette.GOLD)
		for item: Array in [["heart", life, 8, 22], ["coin", gold, 82, 22],
				["sword", attack, 8, 37], ["shield", defense, 82, 37]]:
			var icon := Sprites.icon(Sprites.scaled(item[0], 12))
			icon.position = Vector2(item[2], item[3] + 2)
			add_child(icon)
			_label(item[1], item[2] + 16, item[3], 54)
		hide()

	func _label(label: Label, x: int, y: int, width: int) -> void:
		label.position = Vector2(x, y)
		label.size = Vector2(width, 16)
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)

	func present(card: PlayerCard, count: int) -> void:
		var local := card.hp_bar.large
		set_anchors_preset(PRESET_BOTTOM_LEFT if local else PRESET_TOP_LEFT)
		position = card.position + Vector2(88, 7) if local else Vector2(20 + (count - 1) * PlayerCard.SLOT, 4)
		title.text = card.name_label.text
		title.add_theme_color_override("font_color", card.name_label.get_theme_color("font_color"))
		life.text = card.hp_text.text
		life.add_theme_color_override("font_color", card.hp_text.get_theme_color("font_color"))
		attack.text = card.attack_value.text
		defense.text = card.defense_value.text
		attack.tooltip_text = card.attack_value.tooltip_text
		defense.tooltip_text = card.defense_value.tooltip_text
		gold.text = card.gold_value.text
		task.text = card.progress_icons.progress.short_hint
		tooltip_text = "查看旅者档案 · " + card.tooltip_text
		accessibility_name = "查看旅者档案 · " + card.accessibility_name
		show()
