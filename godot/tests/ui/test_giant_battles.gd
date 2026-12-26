extends "res://tests/ui/test_battle_controls.gd"

## 近景的满手牌构图使用固定攻防值。实际挑战另行从地图按钮进入，每次出牌均由本机房主结算。
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
const State = preload("res://scripts/shared/rules/state.gd")
const CANVASES := [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080),
	Vector2i(960, 720), Vector2i(1280, 540), Vector2i(960, 900), Vector2i(1920, 540)]
const EYES := {
	"frostFang": Rect2(121, 54, 36, 10),
	"dragon": Rect2(80, 189, 35, 24),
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
	check.call(Giants.PORTRAITS.dragon.get_size() == Vector2(672, 388)
		and Giants.DRAGON_UPPER_ARM.get_size() == Vector2(220, 174)
		and Giants.DRAGON_CLAW.get_size() == Vector2(288, 184), "巨龙与爪使用同一精细度的双倍贴图")
	for sprite: Texture2D in [Giants.SUMMIT_HERO, Giants.THRUST]:
		var palette := {}
		var image := sprite.get_image()
		for y in image.get_height():
			for x in image.get_width():
				var c := image.get_pixel(x, y)
				if c.a > 0.0:
					palette[c.to_rgba32()] = true
		check.call(palette.size() <= 32 and palette.has(Color("0d0914").to_rgba32()),
			"峰顶旅者使用有限色板和统一墨线 " + sprite.resource_path)
	for pose: Texture2D in [Giants.BACK, Giants.SUMMIT_HERO, Giants.THRUST]:
		var seen := {}
		var original := pose.get_image().get_data()
		for color: Color in Giants.Palette.SEAT_COLORS:
			var hero := Giants.traveler(color, pose)
			var image := hero.get_image()
			var signature := hash(image.get_data())
			check.call(image.get_used_rect() == pose.get_image().get_used_rect() and not seen.has(signature)
				and hero == Giants.traveler(color, pose) and hero != PanelUI.Sprites.traveler_portrait(color),
				"同一姿势共用轮廓，按席位配色与缓存 " + pose.resource_path + color.to_html())
			seen[signature] = true
		check.call(pose.get_image().get_data() == original, "席位换色不修改蓝色母图 " + pose.resource_path)
	for enemy: String in Giants.PORTRAITS:
		var portrait: Texture2D = Giants.PORTRAITS[enemy]
		var backdrop: Texture2D = Giants.FLOORS[enemy]
		check.call(portrait.get_width() > 6 * Giants.BACK.get_width() and portrait != PanelUI.Sprites.boss(enemy)
			and backdrop.get_size() == Vector2(480, 270), "近景保留独立原图和 480×270 场地 " + enemy)


func _check_health_bar(enemy: String) -> void:
	var bar := panel.side_b.bar
	var expected := [30] if enemy == "frostFang" else [40, 70]
	check.call(panel.side_b._boss_thresholds == expected, "首领战血槽显示对应的技能阈值 " + enemy)
	for mark: int in expected:
		check.call(not Giants.threshold_passed(enemy, mark + 1, mark)
			and Giants.threshold_passed(enemy, mark, mark) == (enemy == "frostFang")
			and Giants.threshold_passed(enemy, mark - 1, mark), "半血失效与低于阈值触发分别判定 " + enemy + str(mark))
	var inner := Giants.Palette.hp_inner(bar.get_global_rect())
	var width := inner.size.x
	check.call(width == bar.size.x - 12 and Giants.Palette.hp_width(width, 0, bar.max_value) == 0
		and Giants.Palette.hp_width(width, bar.max_value, bar.max_value) == width, "生命填充限制在两侧端盖之间 " + enemy)
	if enemy == "dragon":
		var widths := []
		for hp in [1, 2, 3]:
			widths.append(Giants.Palette.hp_width(width, hp, bar.max_value))
		check.call(widths == [2.0, 4.0, 6.0], "巨龙 1 至 3 点生命的填充像素严格递增")
	if DisplayServer.get_name() == "headless":
		return
	# 桌面冒烟采样真实帧，防止贴图边距吃掉末尾几个像素，或刻度被填充遮住。
	var original := bar.value
	var y := roundi(inner.get_center().y)
	if enemy == "frostFang":
		for hp in [31, 30, 29]:
			bar.value = hp
			await RenderingServer.frame_post_draw
			var pixel := window.get_texture().get_image().get_pixel(roundi(inner.get_center().x), y)
			var tint := Giants.Palette.GOLD_BRIGHT if hp > 30 else Giants.Palette.DANGER
			check.call(pixel.to_rgba32() == tint.to_rgba32(), "霜牙半血刻度与阶段状态一致 " + str(hp))
	else:
		var sheet := Giants.Palette.UI_KIT.get_image()
		var start := Vector2i(Giants.Palette.KIT_REGIONS[&"hp_fill_std"].position)
		var red := sheet.get_pixelv(start + Vector2i(0, 6))
		var cap := sheet.get_pixelv(start + Vector2i(31, 6))
		for hp in [3, 2, 1, 0]:
			bar.value = hp
			await RenderingServer.frame_post_draw
			var frame := window.get_texture().get_image()
			var filled := 0
			for x in range(int(inner.position.x), int(inner.position.x) + 10):
				if frame.get_pixel(x, y) in [red, cap]:
					filled += 1
			check.call(filled == hp * 2, "巨龙残血实际像素与血量一致 " + str(hp))
	bar.value = original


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
	var scale := art.size / boss.portrait.texture.get_size()
	eyes = Rect2(art.position + eyes.position * scale, eyes.size * scale)
	check.call(art.position.y < 0 and arena.encloses(eyes) and not panel.has_node("Stage/Round")
		and boss.inspect_button.get_global_rect().position.y == arena.position.y
		and not eyes.intersects(boss._hud.get_global_rect()) and not boss._hud.get_global_rect().intersects(art),
		"首领立绘从画布顶端即可点击，双眼无遮挡，血条避开立绘 " + enemy + str(window.size))
	check.call(boss.boss_name.visible and boss.boss_name.text == PanelUI.Catalog.enemy_name(enemy)
		and boss.boss_name.get_global_rect().end.y <= boss._hud.global_position.y and boss._hud.position.y < 60
		and hero._hud.get_global_rect().end.y < panel.hand.global_position.y and arena.encloses(hero.portrait.get_global_rect()),
		"上方首领名称血条、下方旅者和手牌各自留位 " + enemy)
	var background: ShaderMaterial = panel.get_node("Stage/Scenery")._backdrop.material
	var rim: float = background.get_shader_parameter("ledge_y")
	if enemy == "frostFang":
		check.call(art.size == boss.portrait.texture.get_size() * unit and hero.portrait.size == Giants.BACK.get_size() * unit
			and absf(art.get_center().x - hero.portrait.get_global_rect().get_center().x) < 1.0, "霜牙与背身旅者同轴并保持整数像素")
		var lip := Giants.edge(arena.size)
		check.call(rim < 0 and absf(art.end.y - lip - 6 * unit) < 1 and hero.portrait.global_position.y > lip, "霜牙巨兽爪尖压过崖沿")
	else:
		var traveler := hero.portrait.get_global_rect()
		check.call(traveler.end.x < art.position.x and traveler.position.y > eyes.end.y
			and hero.portrait.texture == Giants.traveler(Color(player.color), Giants.SUMMIT_HERO)
			and traveler.size == Giants.SUMMIT_HERO.get_size() * unit
			and art.size.is_equal_approx(Vector2(336, 194) * boss.summit.step)
			and art.end.x >= arena.end.x and art.end.y > boss.summit.rim
			and not boss.flash.get_shader_parameter("flashing")
			and arena.encloses(boss.inspect_button.get_global_rect()), "旅者立于左下，巨龙从右上探身，肩背延伸出画，胸口沉到石沿后方")
		var elbow := panel.strike.to_global(panel.strike.ELBOW)
		var shoulder := panel.strike.to_global(panel.strike.REST_SHOULDER)
		check.call(art.has_point(shoulder) and arena.has_point(elbow)
			and eyes.end.x < shoulder.x and shoulder.x < elbow.x and shoulder.y < elbow.y and elbow.y < rim,
			"近肩承接前肢，肘部向后弯折且不出画 " + str(window.size))
		check.call(rim > 0 and panel.strike.visible and not panel.strike.active
			and boss.flash.get_shader_parameter("ledge").x == boss.summit.rim
			and panel.strike.global_position.x > eyes.end.x and panel.strike.global_position.y < rim
			and panel.strike.TIPS.all(func(tip: Vector2) -> bool:
				var point := panel.strike.to_global(tip)
				return point.y > rim and point.x < elbow.x and arena.has_point(point))
			and absf(rim - boss.summit.rim - 2) < 1, "常态前爪扣住祭坛边缘 " + str(window.size))
	var double_roll := {"type":"attackRolled", "side":"a", "dice":[5,6], "sides":6,
		"perDie":{"mode":"highest","attempts":[[5,1],[2,6]],"selected":[0,1]}}
	panel.comparison.present(double_roll, 0.59, hero)
	for die in panel.comparison._faces:
		if die.visible:
			var rect := die.get_global_rect()
			check.call(arena.encloses(rect) and not rect.intersects(eyes) and not rect.intersects(hero.portrait.get_global_rect())
				and (enemy != "frostFang" or rect.position.y >= art.end.y), "双掷不挡首领眼睛与旅者 " + enemy + str(window.size))
	panel.comparison.hide()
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
		check.call(not panel.opening.visible and panel.log_text.text.count("第 1 轮") == 1
			and not main.playback.is_playing(), "返回近景不重播入场或重复记录回合")
	if window.size == Vector2i(960, 540):
		await _check_health_bar(enemy)
		var original: String = player.color
		for index in Giants.Palette.SEAT_COLORS.size():
			var color: Color = Giants.Palette.SEAT_COLORS[index]
			player.color = "#" + color.to_html(false)
			client._publish_local_room()
			await _settle()
			check.call(hero.portrait.texture == Giants.traveler(color, Giants.SUMMIT_HERO if enemy == "dragon" else Giants.BACK), "近景读取本场旅者颜色 " + str(index + 1))
			await _shot(("dragon-seat-" if enemy == "dragon" else "seat-") + str(index + 1))
		player.color = original
		client._publish_local_room()
		await _settle()
	state.lastEvents = []
	State.emit(state, {"type":"attackRolled", "side":"a", "dice":[5,4], "die":9, "sides":6, "base":5, "flatBonus":0, "total":14})
	State.emit(state, {"type":"defenseRolled", "side":"b", "dice":[3], "die":3, "sides":6, "base":5, "flatBonus":0, "total":8})
	client._publish_local_room()
	main._process(1.0)
	await _settle()
	var defending := boss.dice_grid.get_global_rect()
	var attacking := hero.dice_grid.get_global_rect()
	var vertical := enemy == "frostFang"
	check.call(panel.duel.visible and panel.duel.vertical == vertical and panel.duel.inline_dice != vertical
		and panel.duel.text == ("14 ↑ 8" if vertical else "14 » 8")
		and panel.duel.accessibility_name == ("下方攻击总值 14，上方防御总值 8" if vertical else "左方攻击总值 14，右方防御总值 8")
		and panel.confirm.disabled and panel.hand.next.is_visible_in_tree() and hero.dice_grid.get_child_count() == 2
		and hero.total.text == "14" and boss.total.text == "8", "满手牌双骰、攻防总数与方向 " + enemy)
	if vertical:
		check.call(defending.position.y >= art.end.y and defending.end.y < attacking.position.y
			and attacking.end.y <= hero._actor_slot.global_position.y + 2 * unit
			and defending.get_center().x == attacking.get_center().x, "攻防骰不挡霜牙鼻吻与旅者兜帽 " + str(window.size))
		var mid := arena.position.y + Giants.midpoint(arena.size)
		check.call(defending.get_center().y == mid - Giants.dice_offset(arena.size)
			and attacking.get_center().y == mid + Giants.dice_offset(arena.size), "霜牙战攻防骰关于中线对称 " + str(window.size))
	else:
		var arrow := panel.duel.get_global_rect().get_center()
		check.call(hero.portrait.get_global_rect().end.x <= hero.roll.global_position.x
			and hero.total.get_global_rect().end.x < arrow.x and arrow.x < boss.roll.global_position.x
			and boss.total.get_global_rect().end.x <= panel.strike.global_position.x, "攻防点数留在剑尖和前爪之间 " + str(window.size))
		check.call(absf(defending.get_center().y - arrow.y) <= 1 and absf(attacking.get_center().y - arrow.y) <= 1
			and defending.position.y > eyes.end.y, "两组骰子与横箭头同高，避开龙眼 " + str(window.size))
	await _shot(enemy + "-exchange")
	main._process(1.0)
	Pointer.click_button(panel.log_button)
	await _settle()
	var log_rect := panel.log_text.get_parent_control().get_global_rect()
	check.call(panel.log_text.is_visible_in_tree() and not log_rect.intersects(eyes)
		and not log_rect.intersects(hero.portrait.get_global_rect()), "近景展开记录时避开眼睛和旅者 " + str(window.size))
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
			and dice.columns == dice.get_child_count() and dice.get_child_count() >= 1
			and hero.roll.global_position.x >= hero.portrait.get_global_rect().end.x
			and hero.total.get_global_rect().end.x < panel.duel.get_global_rect().get_center().x
			and hero._extra_dice.visible == (hidden > 0) and (hidden == 0 or hero._extra_dice.text == "+%d" % hidden)
			and panel.log_text.text.contains("6 + ".repeat(count - 1) + "6"), "多骰不换行且记录逐颗保留 " + str(count))
		await _shot("dice-" + str(count))
		main._process(1.0)
	state.lastEvents = []
	State.emit(state, {"type":"attackRolled", "side":"a", "dice":[23], "die":23, "sides":24, "total":23})
	client._publish_local_room()
	main._process(0.34)
	await _settle()
	var face = hero.dice_grid.get_child(0)
	check.call(face.art_size == 24 and face.uses_d20 and face._face == 23
		and hero.total.text == "23", "峰顶最小骰面仍能显示超过 20 的点数")
	await _shot("dice-high")
	main._process(1.0)


func _challenge(enemy: String, lose: bool) -> void:
	client.start_local_game(108)
	main._skip_playback()
	var state := client._local_host._game._state
	var region: Dictionary = state.map.regions[1 if enemy == "frostFang" else 2]
	var player: Dictionary = state.players[state.activePlayerId]
	state.lastEvents = []
	player.position = region.gateIndex
	if enemy == "dragon" and not lose:
		var first: String = state.turnOrder.back()
		state.finishOrder.append(first)
		state.players[first].stageProgress.summit.bossDefeated = true
		state.players[first].finishTurn = 1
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
	if enemy == "dragon":
		var skills: Label = main.outcome_overlay.boss_skills
		check.call(skills.text.ends_with("　每次攻击掷骰前，造成 10 点伤害。\n　先扣除目标当前防御，最低为 0，再结算受击装备。")
			and skills.get_line_count() == skills.text.split("\n").size()
			and skills.get_visible_line_count() == skills.get_line_count(), "巨龙挑战按语义分行，装备不拆字且完整可见")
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
			if event.type == "gameOver":
				main._process(0.24 / rate)
				await _settle()
				var outcome = main.outcome_overlay
				check.call(outcome.visible and outcome._receipt == &"crown" and outcome._reveal < 1.0, "登顶后王冠随终局事件落定")
				await _shot("dragon-crown")
			if main.outcome_overlay.visible and main.outcome_overlay._receipt == &"victory":
				main._process(0.18 / rate)
				await _settle()
				var view = main.outcome_overlay.victory
				check.call(view.coins.reveal > 0 and view.coins.reveal < 1, "战利品色光与首次入账同步")
				await _shot(sample + "-loot")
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
				check.call(panel.duel.text.contains(("»" if up else "«") if enemy == "dragon" else ("↑" if up else "↓")) and panel.side_a.attack_ring_visible == up
					and panel.side_b.attack_ring_visible != up and not panel.confirm.is_visible_in_tree(),
					"实际攻守方向与高亮一致 " + enemy + source)
				if not attacked.has(source):
					await _shot(sample + ("-up" if up else "-down"))
					if enemy == "dragon" and up:
						var hp := panel.side_b.bar.value
						main._process(0.24 / rate)
						await _settle()
						check.call(panel.side_a.portrait.texture == Giants.traveler(Color(player.color), Giants.THRUST)
							and not panel.side_a.dice_grid.is_visible_in_tree() and not panel.side_b.dice_grid.is_visible_in_tree()
							and not panel.duel.visible and panel.side_b.bar.value == hp and not panel.side_b.change.visible,
							"突刺途中收起攻防点数，剑尖到达前保留首领生命")
						await _shot("dragon-takeoff")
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
				if enemy == "dragon" and up and not impacts.has("b"):
					await _sword_contact(event)
				main._process(0.14 / rate)
				await _settle()
				if not up and enemy == "frostFang" and event.amount > 0:
					check.call(target.impact.signature == &"ice" and target.impact.visible, "霜牙命中只在目标侧出现冰屑")
				check.call(not panel.strike.active and target.change.visible and panel.duel.visible
					and panel.duel.text == panel.journal.hit.verdict, "普通攻防只显示对应飘字和结算 " + enemy)
				if enemy == "dragon":
					var pose := Giants.THRUST if up else Giants.SUMMIT_HERO
					check.call(panel.side_a.portrait.texture == Giants.traveler(Color(player.color), pose)
						and (actor.portrait.position.x > 0 if up else actor.portrait.position.x < 0)
						and (event.amount == 0 or (target.portrait.position.x > 0 if up else target.portrait.position.x < 0)),
						"旅者攻击时突刺，防守与受击保持举剑站姿")
				else:
					check.call(actor.portrait.position == Vector2(0, -14 if up else 14) and target.portrait.position.x == 0
						and (event.amount == 0 or target.portrait.position.y == (-8 if up else 8)), "霜牙战攻击和受击沿上下轴")
					var background = panel.get_node("Stage/Scenery")._backdrop.material
					check.call(background.get_shader_parameter("shadow_shift") == panel.side_b.advance_y(), "地面投影跟随霜牙")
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


func _sword_contact(event: Dictionary) -> void:
	var hero := panel.side_a
	var dragon := panel.side_b
	var stamp: float = main.playback.queue.progress()
	for canvas: Vector2i in CANVASES:
		window.size = canvas
		await _settle()
		var tip := hero.portrait.global_position + Vector2(87, 3) * hero.summit.hero_scale
		var jaw := dragon.portrait.global_position + Vector2(50, 275) * dragon.summit.dragon_scale
		check.call(tip.distance_to(jaw) <= 1 and dragon.portrait.material == dragon.flash and dragon.flash.get_shader_parameter("flashing")
			and dragon.bar.value == event.hpAfter and main.playback.queue.progress() == stamp
			and dragon.change.visible and panel.journal.hit.id == event.id,
			"突刺触及下颌时同步闪光、扣血和战报，调整窗口保留命中帧 " + str(window.size))
		await _shot("dragon-sword")
	window.size = Vector2i(960, 540)
	await _settle()


func _strike(event: Dictionary, rate: float) -> void:
	var claw := panel.strike
	var hero := panel.side_a
	var before := panel.log_preview.text
	main._process(0.09 / rate)
	await _settle()
	check.call(claw.is_visible_in_tree() and claw.active and hero.bar.value == event.hpBefore and not hero.change.visible
		and not panel.duel.visible and panel.log_preview.text == before
		and _cue_matches(event.id, &"claw", main.audio.event_audio.CLAW_WINDUP),
		"探爪时只响破风声，保持命中前的生命和战报")
	await _shot("dragon-windup")
	check.call(not hero.impact.visible and hero.impact.kind == &"", "探爪不预告伤害类型")
	var stable := hero._hud.global_position
	main._process(0.055 / rate)
	await _settle()
	check.call(hero.bar.value == event.hpAfter and hero.change.visible and panel.duel.visible
		and panel.journal.hit.id == event.id and not panel.journal.hit.paired
		and _cue_matches(event.id, &"clawHit", main.audio.event_audio.CLAW_LAND),
		"落爪时同步命中、飘字、音效和记录")
	await _shot("dragon-contact")
	check.call(hero.impact.visible and hero.impact.signature == &"claw" and hero.impact.strength == 3
		and hero._hud.global_position == stable, "落爪时石屑与命中同拍，生命条不随之振动")
	main._process(0.072 / rate)
	await _settle()
	check.call(claw.active and hero.portrait.position.x < 0 and panel.side_b.portrait.position.x < 0
		and hero.portrait.texture == Giants.traveler(hero.accent, Giants.SUMMIT_HERO),
		"巨龙探身时旅者保持握剑姿势后退")
	var stamp := claw.progress
	for canvas: Vector2i in CANVASES:
		window.size = canvas
		await _settle()
		var unit := hero.summit.hero_scale
		var landing := claw.to_global(claw._target)
		check.call(claw.active and claw.progress == stamp and claw.scale.is_equal_approx(Vector2.ONE * hero.summit.step)
			and landing.distance_to(hero._actor_slot.get_global_rect().get_center()) <= 2 * unit
			and hero._actor_slot.get_global_rect().has_point(landing)
			and hero._hud.global_position.y > landing.y + 20 * unit,
			"重击中缩放不重播，爪痕随旅者位置变化并避开血条 " + str(window.size))
		await _shot("dragon-strike")
	window.size = Vector2i(960, 540)
	await _settle()
	main._process(0.10 / rate)
	await _settle()
	await _shot("dragon-retract")
	main._process(0.22 / rate)
	await _settle()
	check.call(not claw.active and claw.visible and main.playback.queue.current_event().id == event.id, "伤害时段结束前已收爪")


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
			check.call(queue.current_event().type == "attackRolled" and not panel.strike.active,
				"巨龙生命恰好 40 时直接投攻击骰")
		elif scenario == "cost":
			check.call(queue.current_event().type == "scrollConsumed" and panel.cast.visible and not panel.strike.active,
				"护盾卷轴先亮牌，再结算黑日碎片和龙爪")
			main._process((queue.remaining_ms() + 10.0) / 1000.0 / rate)
			check.call(queue.current_event().type == "battleDamage" and not panel.strike.active and panel.side_a.bar.value == 19,
				"使用卷轴时黑日碎片的自损不触发龙爪")
			main._process(0.56 / rate)
			check.call(panel.strike.visible and panel.side_a.bar.value == 19, "自损之后才是龙爪的起手")
		else:
			var initial_hp: int = queue.current_event().hpBefore
			main._process(0.07 / rate)
			var stamp := panel.strike.progress
			client._publish_local_room()
			check.call(stamp > 0.0 and stamp == panel.strike.progress and panel.side_a.bar.value == initial_hp
				and _cue_matches(queue.current_event().id, &"claw", main.audio.event_audio.CLAW_WINDUP),
				"完全减免与致命打击使用相同探爪声，重发时保持起手进度与受击前血量 " + scenario)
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
				var blade := panel.side_a.portrait.global_position + Vector2(60, 11) * panel.side_a.summit.hero_scale
				check.call(panel.duel.text == "未受伤害" and panel.side_a.bar.value == 20
					and panel.side_a.portrait.texture == Giants.traveler(panel.side_a.accent, Giants.SUMMIT_HERO)
					and panel.strike.to_global(panel.strike._blade).distance_to(blade) < 2
					and not panel.side_a.hp_trail.visible
					and _cue_matches(panel.journal.hit.id, &"zero", main.audio.event_audio.BLOCK),
					"完全减免技能伤害时仍伸爪，生命不变，沿用零伤样本而不触发重击")
			else:
				check.call(panel.duel.text == "击倒" and panel.side_a.bar.value == 0 and panel.strike.active
					and queue.pending_events().all(func(e: Dictionary) -> bool: return e.type != "attackRolled"),
					"致命技能先落爪，再退出战斗，不补掷攻击骰")
			await _shot("dragon-" + scenario)
			Pointer.click_button(main.playback_speed)
		if scenario == "cost":
			main._on_room_changed(client.room.merged({"resumed":true}, true))
			check.call(not panel.strike.active and not main.playback.is_playing(), "断线回座时丢弃播到一半的重击")
		main._skip_playback()
		check.call(not panel.strike.active, "跳过演出清除重击 " + scenario)
		main._on_leave_room()
		await _settle()


func _reference() -> void:
	await _start("banditChief", true)
	main._process(2.0)
	await _settle()
	var backdrop = panel.get_node("Stage/Scenery")._backdrop
	check.call(not panel.side_a.giant and not panel.side_b.giant and not panel.duel.vertical and not panel.duel.inline_dice and not panel.strike.visible and not panel.side_b.boss_name.visible
		and panel.side_a.global_position.x < panel.side_b.global_position.x and panel.side_b.inspect_button.offset_top == 0.0
		and panel.side_b._dice_stack.vertical and panel.side_b._dice_stack.alignment == BoxContainer.ALIGNMENT_BEGIN
		and panel.side_b.portrait.texture == PanelUI.Sprites.battle_enemy("banditChief", true)
		and backdrop.material.get_shader_parameter("cliff_y") == -1.0, "巨型首领战后山匪头目恢复左右站位和原有地面")
	await _shot("banditChief")
	main._on_leave_room()
	await _settle()
