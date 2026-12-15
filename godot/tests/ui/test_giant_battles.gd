extends "res://tests/ui/test_battle_controls.gd"

## 近景的满手牌构图使用固定攻防值。实际挑战另行从地图按钮进入，每次出牌均由本机房主结算。
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
const State = preload("res://scripts/shared/rules/state.gd")
const CANVASES := [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080),
	Vector2i(960, 720), Vector2i(1280, 540)]
const EYES := {
	"frostFang": Rect2(121, 54, 36, 10),
	"dragon": Rect2(88, 69, 108, 15),
}
var double_speed := false


func run() -> void:
	var old_size := window.size
	var old_mode := window.content_scale_mode
	var was_playing := main.is_processing()
	main.set_process(false)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	_test_art()
	for canvas: Vector2i in CANVASES:
		window.size = canvas
		await _settle()
		for enemy: String in ["frostFang", "dragon"]:
			await _composition(enemy)
	window.size = Vector2i(960, 540)
	await _settle()
	for enemy: String in ["frostFang", "dragon"]:
		await _challenge(enemy, false)
		await _challenge(enemy, true)
	await _strike_edges()
	await _reference()
	window.size = old_size
	window.content_scale_mode = old_mode
	main.set_process(was_playing)
	await _settle()


func _test_art() -> void:
	var seen := {}
	var original := Giants.BACK.get_image().get_data()
	for color: Color in Giants.Palette.SEAT_COLORS:
		var back := Giants.traveler(color)
		var image := back.get_image()
		var signature := hash(image.get_data())
		check.call(image.get_used_rect() == Giants.BACK.get_image().get_used_rect() and not seen.has(signature)
			and back == Giants.traveler(color) and back != PanelUI.Sprites.traveler_portrait(color),
			"背身立绘共用轮廓，按席位配色与缓存 " + color.to_html())
		seen[signature] = true
	check.call(Giants.BACK.get_image().get_data() == original, "席位换色不修改蓝色母图")
	for enemy: String in Giants.PORTRAITS:
		var portrait: Texture2D = Giants.PORTRAITS[enemy]
		var backdrop: Texture2D = Giants.FLOORS[enemy]
		check.call(portrait.get_width() > 6 * Giants.BACK.get_width() and portrait != PanelUI.Sprites.boss(enemy)
			and backdrop.get_size() == Vector2(480, 270), "近景保留独立原图和 480×270 场地 " + enemy)


func _composition(enemy: String) -> void:
	client.start_local_game(108)
	main._skip_playback()
	var game := client._local_host._game
	var state := game._state
	var player: Dictionary = state.players[B]
	state.lastEvents = []
	player.scrolls.clear()
	for index in HAND.size():
		player.scrolls.append({"kind": HAND[index], "instanceId": "test-%d" % index})
	var stage := "mountainside" if enemy == "frostFang" else "summit"
	Pve.start_battle(state, player, "boss", enemy, game._data, {"stageId": stage})
	var battle: Dictionary = state.phase.battle
	battle.attacker = "a"
	client._publish_local_room()
	main._skip_playback()
	await _settle()
	var hero := panel.side_a
	var boss := panel.side_b
	var arena := boss.get_global_rect()
	var art := boss.portrait.get_global_rect()
	var unit := Giants.unit(arena.size)
	var eyes: Rect2 = EYES[enemy]
	eyes = Rect2(art.position + eyes.position * unit, eyes.size * unit)
	check.call(art.position.y < 0 and arena.encloses(eyes) and not eyes.intersects(panel.round_label.get_global_rect())
		and not eyes.intersects(boss._hud.get_global_rect()) and not boss._hud.get_global_rect().intersects(art),
		"标题避开双眼，首领血条避开立绘 " + enemy + str(window.size))
	check.call(boss.boss_name.visible and boss.boss_name.text == PanelUI.Catalog.enemy_name(enemy)
		and boss.boss_name.get_global_rect().end.y <= boss._hud.global_position.y and boss._hud.position.y < 60
		and hero._hud.get_global_rect().end.y < panel.hand.global_position.y and arena.encloses(hero.portrait.get_global_rect()),
		"上方首领名称血条、下方旅者和手牌各自留位 " + enemy)
	check.call(art.size == boss.portrait.texture.get_size() * unit and hero.portrait.size == Giants.BACK.get_size() * unit
		and absf(art.get_center().x - hero.portrait.get_global_rect().get_center().x) < 1.0, "双方同轴并保持整数像素 " + enemy)
	var background: ShaderMaterial = panel.get_node("Stage/Scenery")._backdrop.material
	var torso: Texture2D = background.get_shader_parameter("dragon_body")
	if enemy == "frostFang":
		var lip := Giants.edge(arena.size)
		check.call(torso == null and absf(art.end.y - lip - 6 * unit) < 1 and hero.portrait.global_position.y > lip, "霜牙巨兽爪尖压过崖沿")
	else:
		check.call(torso == Giants.DRAGON_BODY and not panel.strike.visible
			and absf(art.end.y - Giants.edge(arena.size) - 3 * unit) < 1, "巨龙常态露出肩颈，收起前爪 " + str(window.size))
	for actor in [boss, hero]:
		Pointer.click_button(actor.inspect_button)
		await _settle()
		var expected := PanelUI.Sprites.boss(enemy) if actor == boss else PanelUI.Sprites.traveler_portrait(Color(player.color))
		check.call(main.inspect_overlay.is_visible_in_tree() and main.inspect_overlay.portrait.texture == expected,
			"战场近景点击后仍显示原有档案立绘 " + actor.actor_name)
		if actor == boss and window.size == Vector2i(960, 540):
			await _shot(enemy + "-intel")
		_key(KEY_ESCAPE)
		await _settle()
		check.call(not panel.opening.visible and panel.round_label.visible and not main.playback.is_playing(), "返回近景不重播入场")
	if window.size == Vector2i(960, 540) and enemy == "frostFang":
		var original: String = player.color
		for index in Giants.Palette.SEAT_COLORS.size():
			var color: Color = Giants.Palette.SEAT_COLORS[index]
			player.color = "#" + color.to_html(false)
			client._publish_local_room()
			await _settle()
			check.call(hero.portrait.texture == Giants.traveler(color), "近景读取本场旅者颜色 " + str(index + 1))
			await _shot("seat-" + str(index + 1))
		player.color = original
		client._publish_local_room()
		await _settle()
	state.lastEvents = []
	State.emit(state, {"type":"attackRolled", "side":"a", "dice":[5,4], "die":9, "sides":6, "base":5, "flatBonus":0, "total":14})
	State.emit(state, {"type":"defenseRolled", "side":"b", "dice":[3], "die":3, "sides":6, "base":5, "flatBonus":0, "total":8})
	client._publish_local_room()
	main._process(1.0)
	await _settle()
	var upper := boss.dice_grid.get_global_rect()
	var lower := hero.dice_grid.get_global_rect()
	check.call(panel.duel.visible and panel.duel.vertical and panel.duel.text == "14 ↑ 8" and panel.duel.accessibility_name == "下方攻击 14，上方防守 8"
		and panel.confirm.disabled and panel.hand.next.is_visible_in_tree() and hero.dice_grid.get_child_count() == 2
		and hero.total.text == "14" and boss.total.text == "8", "满手牌双骰上攻、防御总数与方向 " + enemy)
	check.call(upper.position.y >= art.end.y and upper.end.y < lower.position.y and lower.end.y <= hero._actor_slot.global_position.y + 2 * unit
		and upper.get_center().x == lower.get_center().x, "攻防骰不挡首领鼻吻与旅者兜帽 " + enemy + str(window.size))
	var mid := arena.position.y + Giants.midpoint(arena.size)
	check.call(upper.get_center().y == mid - Giants.dice_offset(arena.size)
		and lower.get_center().y == mid + Giants.dice_offset(arena.size), "窗口或对手变更后攻防骰仍关于中线对称 " + enemy + str(window.size))
	await _shot(enemy + "-exchange")
	main._process(1.0)
	Pointer.click_button(panel.log_button)
	await _settle()
	var log_rect := panel.log_text.get_parent_control().get_global_rect()
	check.call(panel.log_text.is_visible_in_tree() and not log_rect.intersects(eyes)
		and not log_rect.intersects(hero.portrait.get_global_rect()), "近景展开记录时避开眼睛和旅者")
	await _shot(enemy + "-log")
	_key(KEY_ESCAPE)
	if enemy == "dragon" and window.size == Vector2i(960, 540):
		await _many_dice(state)
	main._on_leave_room()
	await _settle()


func _many_dice(state: Dictionary) -> void:
	var hero := panel.side_a
	for count: int in [16, 30, 1]:
		var faces := []
		faces.resize(count)
		faces.fill(6)
		state.lastEvents = []
		State.emit(state, {"type":"attackRolled", "side":"a", "dice":faces, "die":count * 6,
			"sides":6, "base":5, "flatBonus":0, "total":count * 6 + 5})
		client._publish_local_room()
		main._process(0.34)
		await _settle()
		var dice := hero.dice_grid
		var hidden := count - dice.get_child_count()
		check.call(hero.get_global_rect().encloses(hero.total.get_global_rect()) and hero.total.text == str(count * 6 + 5)
			and dice.columns == dice.get_child_count() and dice.get_global_rect().end.y <= hero.portrait.global_position.y + 4
			and hero._extra_dice.visible == (count == 30) and (hidden == 0 or hero._extra_dice.text == "另 %d 颗" % hidden)
			and panel.log_text.text.contains("6 + ".repeat(count - 1) + "6"), "多骰不换行且记录逐颗保留 " + str(count))
		await _shot("dice-" + str(count))
		main._process(1.0)


func _challenge(enemy: String, lose: bool) -> void:
	client.start_local_game(108)
	main._skip_playback()
	var state := client._local_host._game._state
	var region: Dictionary = state.map.regions[1 if enemy == "frostFang" else 2]
	var player: Dictionary = state.players[state.activePlayerId]
	state.lastEvents = []
	player.position = region.gateIndex
	var progress: Dictionary = player.stageProgress[region.id]
	for goal: Dictionary in region.requirements:
		progress[goal.type] = goal.target
	progress.bossKeyPurchased = true
	# 胜局让双方都能出手多轮，败局以 1 点生命入场，均由正常的伤害规则结束战斗。
	player.hp = 1 if lose else 100
	player.maxHp = 100
	player.baseAttack = 19
	player.baseDefense = 0 if lose else 3
	if not lose:
		player.scrolls.append({"kind":"breachDrum", "instanceId":"giant-drum"})
	client._publish_local_room()
	await _settle()
	var rate := 2.0 if double_speed else 1.0
	if main.playback_speed.button_pressed != double_speed:
		Pointer.click_button(main.playback_speed)
	check.call(panel.presentation_rate == rate, "首领挑战使用当前演出倍率 " + enemy)
	var sample := enemy + ("-loss" if lose else "")
	Pointer.click_button(main.board_controls.locate)
	await _settle()
	check.call(main.router.boss_gate.is_visible_in_tree() and main.board._region_id == region.id, "定位后出现本区入口 " + region.id)
	if not lose:
		await _shot(enemy + "-gate")
	Pointer.click_button(main.router.boss_gate)
	main._skip_playback()
	await _settle()
	if not lose:
		await _shot(enemy + "-challenge")
	if not main.outcome_overlay.options.buttons.has("challenge"):
		check.call(false, "缺少挑战按钮 " + enemy)
		main._on_leave_room()
		return
	Pointer.click_button(main.outcome_overlay.options.buttons.challenge)
	await _settle()
	check.call(panel.is_visible_in_tree() and panel.opening.visible and client.room.state.phase.battle.enemyId == enemy,
		"从守关门进入对应首领战 " + enemy)
	main._process(2.5 / rate)
	await _settle()
	var attacked := {}
	var impacts := {}
	var played := false
	var struck := false
	for turn in 30:
		if client.room.state.phase.kind != "battle":
			break
		if not panel.confirm.is_visible_in_tree() or panel.confirm.disabled:
			check.call(false, "首领战无法继续掷骰 " + enemy)
			break
		if panel._buttons.has("giant-drum"):
			Pointer.click_button(panel._buttons["giant-drum"])
			check.call(panel.count_badge.visible and panel.count_badge.text == "1", "确认使用一张卷轴 " + enemy)
		Pointer.click_button(panel.confirm)
		for step in 40:
			if not main.playback.is_playing():
				break
			var event: Dictionary = main.playback.queue.current_event()
			if event.type == "scrollConsumed":
				await _settle()
				var cast := panel.side_a.cast
				check.call(cast.is_visible_in_tree() and panel.get_global_rect().encloses(cast.get_global_rect())
					and not cast.get_global_rect().intersects(panel.side_a.portrait.get_global_rect()), "卷轴提示避开背身旅者 " + enemy)
				played = true
				await _shot(enemy + "-cast")
			if event.type == "defenseRolled":
				main._process(0.34 / rate)
				await _settle()
				var up: bool = event.side == "b"
				var source := "a" if up else "b"
				check.call(panel.duel.text.contains("↑" if up else "↓") and panel.side_a.attack_ring_visible == up
					and panel.side_b.attack_ring_visible != up and not panel.confirm.is_visible_in_tree(),
					"实际攻守方向与高亮一致 " + enemy + source)
				if not attacked.has(source):
					await _shot(sample + ("-up" if up else "-down"))
				attacked[source] = true
			if event.get("abilitySource") == "dragon":
				check.call(enemy == "dragon" and panel.side_b.bar.value < 40 and event.targetSide == "a",
					"只有巨龙最终阶段的技能触发落爪")
				if not struck:
					await _strike(event, rate)
				struck = true
			elif event.type == "battleDamage" and panel.journal.hit.paired:
				var up: bool = event.targetSide == "b"
				var actor := panel.side_a if up else panel.side_b
				var target := panel.side_b if up else panel.side_a
				main._process(0.14 / rate)
				await _settle()
				check.call(not panel.strike.visible
					and actor.portrait.position == Vector2(0, -14 if up else 14) and target.portrait.position.x == 0
					and (event.amount == 0 or target.portrait.position.y == (-8 if up else 8))
					and target.change.visible and panel.duel.visible and panel.duel.text == panel.journal.hit.verdict,
					"攻击和受击沿上下轴，飘字与结算吻合 " + enemy)
				var background = panel.get_node("Stage/Scenery")._backdrop.material
				check.call(background.get_shader_parameter("shadow_shift") == panel.side_b.advance_y(), "地面投影跟随首领 " + enemy)
				if not impacts.has(event.targetSide) or event.hpAfter == 0:
					await _shot(sample + ("-defeat" if event.hpAfter == 0 else "-hit-" + event.targetSide))
				impacts[event.targetSide] = true
			if not main.playback.is_playing():
				break
			main._process((float(main.playback.queue.remaining_ms()) + 0.01) / (1000.0 * rate))
		await _settle()
	var phase: String = client.room.state.phase.kind
	check.call(struck == (enemy == "dragon" and not lose), "正常出手与提前战败不会误出爪 " + sample)
	if lose:
		var recovered: Dictionary = client.room.state.players[player.id]
		check.call(attacked.has("b") and impacts.has("a") and not panel.visible and phase == "turnComplete"
			and recovered.position == region.entryIndex and recovered.hp == 50, "战败后回营恢复半血 " + enemy + " " + phase)
	else:
		check.call(played and attacked.size() == 2 and impacts.size() == 2 and not panel.visible and main.outcome_overlay.visible
			and phase == ("gameOver" if enemy == "dragon" else "pveReward"), "双方实际出手、受击并进入结算 " + enemy + " " + phase)
	if phase == "pveReward" and capture.is_valid():
		main.outcome_overlay.loot.finish_reveal()
		await _settle()
	await _shot(sample + "-result")
	main._on_leave_room()
	await _settle()


func _strike(event: Dictionary, rate: float) -> void:
	var claw := panel.strike
	var hero := panel.side_a
	var before := panel.log_preview.text
	main._process(0.09 / rate)
	await _settle()
	check.call(claw.is_visible_in_tree() and hero.bar.value == event.hpBefore and not hero.change.visible
		and not panel.duel.visible and panel.log_preview.text == before and main.audio.event_audio._played_id != event.id,
		"探爪时保持命中前的生命、战报和音效")
	await _shot("dragon-windup")
	main._process(0.055 / rate)
	await _settle()
	check.call(hero.bar.value == event.hpAfter and hero.change.visible and panel.duel.visible
		and panel.journal.hit.id == event.id and not panel.journal.hit.paired and main.audio.event_audio._played_id == event.id,
		"落爪时同步命中、飘字、音效和记录")
	await _shot("dragon-contact")
	main._process(0.072 / rate)
	await _settle()
	check.call(claw.visible and hero.portrait.position.y > 0 and panel.side_b.portrait.position.y > 0,
		"巨龙探身时旅者受击后退")
	var stamp := claw.progress
	for canvas: Vector2i in CANVASES:
		window.size = canvas
		await _settle()
		var unit := Giants.unit(hero.size)
		check.call(claw.visible and claw.progress == stamp and claw.scale == Vector2.ONE * unit
			and absf(claw.global_position.x - hero.portrait.get_global_rect().get_center().x) < 1.0
			and hero._hud.global_position.y > claw.global_position.y + (claw._target_y + 20) * unit,
			"重击中缩放不重播，爪痕随旅者位置变化并避开血条 " + str(window.size))
		await _shot("dragon-strike")
	window.size = Vector2i(960, 540)
	await _settle()
	main._process(0.10 / rate)
	await _settle()
	await _shot("dragon-retract")
	main._process(0.22 / rate)
	await _settle()
	check.call(not claw.visible and main.playback.queue.current_event().id == event.id, "伤害时段结束前已收爪")


func _strike_edges() -> void:
	for scenario: String in ["threshold", "blocked", "lethal", "cost"]:
		client.start_local_game(108)
		main._skip_playback()
		var game := client._local_host._game
		var state := game._state
		var hero: Dictionary = state.players[state.activePlayerId]
		state.lastEvents = []
		hero.hp = 8 if scenario == "lethal" else 20
		hero.baseDefense = 12 if scenario == "blocked" else 2
		if scenario == "cost":
			hero.equipment = [{"kind":"blackSunShard", "instanceId":"shard"}]
			hero.scrolls = [{"kind":"guard", "instanceId":"guard"}]
		Pve.start_battle(state, hero, "boss", "dragon", game._data, {"stageId":"summit"})
		state.phase.battle.attacker = "b"
		state.phase.battle.hpB = 40 if scenario == "threshold" else 39
		client._publish_local_room()
		main._skip_playback()
		await _settle()
		if scenario == "cost":
			Pointer.click_button(panel._buttons.guard)
		Pointer.click_button(panel.confirm)
		var queue: PanelUI.Playback.Queue = main.playback.queue
		var rate := panel.presentation_rate
		if scenario == "threshold":
			check.call(queue.current_event().type == "attackRolled" and not panel.strike.visible,
				"巨龙生命恰好 40 时直接投攻击骰")
		elif scenario == "cost":
			check.call(queue.current_event().type == "scrollConsumed" and panel.cast.visible and not panel.strike.visible,
				"护盾卷轴先亮牌，再结算黑日碎片和龙爪")
			main._process((queue.remaining_ms() + 10.0) / 1000.0 / rate)
			check.call(queue.current_event().type == "battleDamage" and not panel.strike.visible and panel.side_a.bar.value == 19,
				"使用卷轴时黑日碎片的自损不触发龙爪")
			main._process(0.56 / rate)
			check.call(panel.strike.visible and panel.side_a.bar.value == 19, "自损之后才是龙爪的起手")
		else:
			var initial_hp: int = queue.current_event().hpBefore
			main._process(0.07 / rate)
			var stamp := panel.strike.progress
			client._publish_local_room()
			check.call(stamp > 0.0 and stamp == panel.strike.progress and panel.side_a.bar.value == initial_hp,
				"重复广播保持起手进度与受击前血量 " + scenario)
			main._set_local_menu(true)
			main._process(0.70)
			check.call(panel.strike.progress == stamp, "暂停时前爪停在原位")
			main._set_local_menu(false)
			Pointer.click_button(main.playback_speed)
			main.playback_speed.release_focus()
			check.call(panel.presentation_rate != rate and panel.strike.progress == stamp, "换速不重播起手")
			main._process(0.15 / panel.presentation_rate)
			await _settle()
			if scenario == "blocked":
				check.call(panel.duel.text == "未受伤害" and panel.side_a.bar.value == 20
					and not panel.side_a.hp_trail.visible and main.audio.event_audio.stream == main.audio.event_audio.BLOCK,
					"完全减免技能伤害时仍伸爪，生命不变并播放格挡音")
			else:
				check.call(panel.duel.text == "击倒" and panel.side_a.bar.value == 0 and panel.strike.visible
					and queue.pending_events().all(func(e: Dictionary) -> bool: return e.type != "attackRolled"),
					"致命技能先落爪，再退出战斗，不补掷攻击骰")
			await _shot("dragon-" + scenario)
			Pointer.click_button(main.playback_speed)
		if scenario == "cost":
			main._on_room_changed(client.room.merged({"resumed":true}, true))
			check.call(not panel.strike.visible and not main.playback.is_playing(), "断线回座时丢弃播到一半的重击")
		main._skip_playback()
		check.call(not panel.strike.visible, "跳过演出清除前爪 " + scenario)
		main._on_leave_room()
		await _settle()


func _reference() -> void:
	await _start("banditChief", true)
	main._process(2.0)
	await _settle()
	var backdrop = panel.get_node("Stage/Scenery")._backdrop
	check.call(not panel.side_a.giant and not panel.side_b.giant and not panel.duel.vertical and not panel.side_b.boss_name.visible
		and panel.side_a.global_position.x < panel.side_b.global_position.x and panel.side_b.inspect_button.offset_top == 0.0
		and panel.side_b._dice_stack.vertical and panel.side_b._dice_stack.alignment == BoxContainer.ALIGNMENT_BEGIN
		and panel.side_b.portrait.texture == PanelUI.Sprites.battle_enemy("banditChief", true)
		and backdrop.material.get_shader_parameter("cliff_y") == -1.0, "巨型首领战后山匪头目恢复左右站位和原有地面")
	await _shot("banditChief")
	main._on_leave_room()
	await _settle()
