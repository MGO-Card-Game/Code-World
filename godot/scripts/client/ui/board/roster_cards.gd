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
		var center := size * 0.5
		var radius := 33.0 if large else 28.0
		var half := radius - 4.0
		draw_circle(center, half, Palette.INK)
		draw_texture_rect(texture, Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2), false)
		# 本席下沿给生命数字留空，其他旅者仅显示完整血环。
		var start := PI * 0.75 if large else -PI * 0.5
		var span := PI * 1.5 if large else TAU
		draw_arc(center, radius, start, start + span, 80, Palette.MAP_HP_TRACK, 4, true)
		if painted_ratio > 0:
			var ink := Palette.MAP_HP_LOW if ratio <= 0.25 else Palette.MAP_HP
			draw_arc(center, radius, start, start + span * painted_ratio, 80, ink.lerp(Palette.HEALING, healing), 4, true)
		if emphasis > 0.0:
			var r := 40.0 if large else 32.0
			draw_arc(center, r, 0, TAU, 80, Color(Palette.GOLD, 0.18 * emphasis), 4, true)
			draw_arc(center, r, 0, TAU, 80, Color(Palette.GOLD_BRIGHT, emphasis), 2, true)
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
	var seat_color := Palette.ROSTER_PLAYER_FALLBACK
	var _home_x := 0
	var _info := VBoxContainer.new()
	var _header := HBoxContainer.new()

	func _get_tooltip(at_position: Vector2) -> String:
		return _stat_hint(at_position, attack_value, defense_value)

	func _init() -> void:
		Palette.style_map_button(self)
		# 键盘导航由头像旁的进度提示标明位置，避免矩形焦点框圈住整行属性。
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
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
		_home_x = 10 if local else 12 + slot * SLOT
		position = Vector2(_home_x, get_parent_control().size.y - size.y - 8 if local else 4)
		focus_hint.position = Vector2(0, -28 if local else SLOT)

	## 始终从座号排布，切换旅者或重复收到房间快照时不会累加偏移。
	func arrange_around(open: PlayerCard, gap: int) -> void:
		if hp_bar.large:
			return
		var shifted := open != null and _home_x > open._home_x
		position.x = _home_x + (gap if shifted else 0)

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
		seat_color = Palette.player_color(player, Palette.ROSTER_PLAYER_FALLBACK)
		var player_name: String = player.get("name", player.id)
		name_label.text = player_name
		name_label.add_theme_color_override("font_color", seat_color.lightened(0.25))
		progress_icons.present(progress)
		var width := Palette.player_name_width(name_label)
		name_label.custom_minimum_size.x = minf(width, _info.size.x - progress_icons.custom_minimum_size.x - 2)
		focus_hint.text = progress.hint
		focus_hint.reset_size()
		var hp := Visual.visual_hp(player, pending)
		var maximum := Visual.visual_max_hp(player, pending)
		hp_bar.present(seat_color, active and rank == 0, hp, maximum, offline)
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
		accessibility_description = "查看自己的旅者档案" if hp_bar.large else "展开旅者信息"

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
	const WIDTH := 112
	const GAP_WITH_TRADE := 164
	const GAP_WITHOUT_TRADE := 122
	static var _backgrounds := {}
	var _background: Texture2D
	var title := Label.new()
	var link := Label.new()
	var life := Label.new()
	var gold := Label.new()
	var attack := Label.new()
	var defense := Label.new()

	func _get_tooltip(at_position: Vector2) -> String:
		return _stat_hint(at_position, attack, defense)

	func _init() -> void:
		size = Vector2(WIDTH, PlayerCard.SLOT)
		Palette.style_map_button(self)
		_label(title, 3, 10, 64)
		_label(link, 70, 10, 26)
		link.text = "档案"
		link.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
		Palette.apply_text_shadow(title, 1)
		Palette.apply_text_shadow(link, 1)
		gold.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
		for item: Array in [["heart", life, 3, 30], ["coin", gold, 60, 30],
				["sword", attack, 3, 48], ["shield", defense, 60, 48]]:
			var icon := Sprites.icon(Sprites.scaled(item[0], 12))
			icon.position = Vector2(item[2], item[3])
			add_child(icon)
			_label(item[1], item[2] + 16, item[3], 36)
			item[1].add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		hide()

	func _label(label: Label, x: int, y: int, width: int) -> void:
		label.position = Vector2(x, y)
		label.size = Vector2(width, 16)
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)

	func present(card: PlayerCard, gap: int) -> void:
		position = card.position + Vector2(PlayerCard.SLOT, 0)
		_background = _backdrop(card.seat_color, gap - 6)
		title.text = card.name_label.text
		title.add_theme_color_override("font_color", card.seat_color.lightened(0.32))
		life.text = card.hp_text.text
		life.add_theme_color_override("font_color", card.hp_text.get_theme_color("font_color"))
		attack.text = card.attack_value.text
		defense.text = card.defense_value.text
		attack.tooltip_text = card.attack_value.tooltip_text
		defense.tooltip_text = card.defense_value.tooltip_text
		gold.text = card.gold_value.text
		tooltip_text = "查看旅者档案 · " + card.tooltip_text
		accessibility_name = "查看旅者档案 · " + card.accessibility_name
		queue_redraw()
		show()

	## 只在首次展示该席位和宽度时生成柔边底色，右侧木钮与档案共用一块底。
	static func _backdrop(color: Color, width: int) -> Texture2D:
		var key := "%s/%d" % [color.to_html(), width]
		if not _backgrounds.has(key):
			var image := Image.create(width + 3, 64, false, Image.FORMAT_RGBA8)
			for x in range(-3, width):
				var fade := clampf((x + 3.0) / 9, 0, 1) * minf((width - x) / 16.0, 1)
				var ink := Palette.ROSTER_INFO_BG.lerp(color, 0.12 * (width - x) / (width + 20))
				for y in 64:
					var edge := minf(mini(y, 64 - y) / 10.0, 1)
					image.set_pixel(x + 3, y, Color(ink, 0.95 * fade * edge))
			for x in 100:
				var base := image.get_pixel(x + 10, 23)
				image.set_pixel(x + 10, 23, base.blend(Color(color, 0.95 - x * 0.007)))
			_backgrounds[key] = ImageTexture.create_from_image(image)
		return _backgrounds[key]

	func _draw() -> void:
		if _background == null:
			return
		draw_texture(_background, Vector2(-7, 2))
		var x := 99 if is_hovered() or has_focus(true) else 97
		for i in 4:
			draw_rect(Rect2(x + i, 12 + i, 1, 8 - 2 * i), Palette.GOLD_BRIGHT)


class TradeButton extends Button:
	const SHORT_REASONS := {"本回合已报价":"已报价", "对方已离线":"离线", "已登顶的旅者不能交易":"登顶"}

	func _init() -> void:
		Palette.style_ghost_button(self)
		for mode: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			get_theme_stylebox(mode).content_margin_top = 25
		Palette.add_shadowed_caption(self, 1, {})
		hide()

	func present(card: PlayerCard, reason: String) -> void:
		disabled = not reason.is_empty()
		text = SHORT_REASONS.get(reason, "交易")
		size = Vector2(48 if disabled else 38, 45)
		mouse_default_cursor_shape = Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND
		tooltip_text = reason if disabled else "向%s报价或赠送物品" % card.name_label.text
		accessibility_name = "发起交易"
		accessibility_description = tooltip_text
		show()

	func _draw() -> void:
		var ink := Palette.BUTTON_DISABLED_TEXT if disabled else Palette.GOLD_BRIGHT
		var start := Vector2(floorf(size.x / 2) - 6, 8)
		for rect: Rect2 in [Rect2(0, 2, 11, 2), Rect2(7, 0, 2, 2), Rect2(7, 4, 2, 1),
				Rect2(1, 8, 11, 2), Rect2(3, 10, 2, 2), Rect2(3, 7, 2, 1)]:
			draw_rect(Rect2(start + rect.position, rect.size), ink)
