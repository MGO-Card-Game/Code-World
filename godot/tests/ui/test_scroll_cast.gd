extends "res://tests/support/client_scene_case.gd"

const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Queue = preload("res://scripts/client/playback/event_queue.gd")
const Ornament = preload("res://scripts/client/ui/effects/cast_ornament.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Sim = preload("res://tests/support/room_simulation.gd")
const A := "player1"
const B := "player2"


func _shot(label: String) -> void:
	if capture.is_valid():
		Pointer.hover_at(main.get_window(), Vector2(5, 5))
		await capture.call(label)


func _advance(ms: float) -> void:
	main._process(ms / 1000.0 / main._presentation_rate)


func run() -> void:
	var old_size := window.size
	var old_mode := window.content_scale_mode
	var running := main.is_processing()
	main.set_process(false)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.size = Vector2i(960, 540)
	await _map()
	await _traps()
	await _weapon_throw()
	await _steady_advance()
	await _inventory()
	await _targeted()
	await _duel()
	await _lethal(10, 5)
	await _lethal(3, 2)
	await _lethal(1, 0, true)
	await _boss()
	_check_cast_text()
	_check_ornaments()
	window.size = old_size
	window.content_scale_mode = old_mode
	main.set_process(running)
	await _settle()


func _check_ornaments() -> void:
	var scrolls: Dictionary = Catalog.load_catalog().scrolls
	var kinds := {}
	for id: String in scrolls:
		var card: Dictionary = scrolls[id]
		var style := Ornament.new(card, false)
		if id == "weakness":
			check.call(style.particle_count(1) == 0, "持有鬼牌不产生主动出牌光效")
			continue
		kinds[style.kind] = true
		check.call(style.particle_count(1) == {"N":2, "R":4, "SR":8, "PR":12}.get(card.rarity)
			and style.particle_count(Queue.CAST_BATCH) * Queue.CAST_BATCH <= 12, "单牌品质与整组粒子预算 " + id)
	for kind in ["attack", "defense", "recovery", "movement", "interference", "trap", "dice"]:
		check.call(kinds.has(kind), "卷轴纹章有实际卡面 " + kind)
	check.call(Ornament.new({}, false).particle_count(1) == 0, "暗牌没有品质光效")
	check.call(Ornament.new(scrolls.dragonStrike, false).kind == "attack"
		and Ornament.new(scrolls.lureHornTaunt, false).kind == "interference", "通用战斗牌区分直接伤害和干扰")


func _check_cast_text() -> void:
	# 三张同时亮牌是战斗里最窄的展示位置。用实际字体检查代价和例外能否完整显示。
	var cast = main.battle_panel.cast
	var label: Label = cast.effects[0]
	var scrolls: Dictionary = Catalog.load_catalog().scrolls
	var playback := PlaybackController.new()
	playback.queue.enqueue([{"type":"scrollConsumed","id":1,"kind":"bomb","playerId":A},
		{"type":"equipmentGranted","id":2,"kind":"shield","playerId":A,"instanceId":"reward"}])
	var equipment := [{"kind":"sword","instanceId":"w"}, {"kind":"shield","instanceId":"reward"}]
	var previous: bool = cast._battle
	cast._battle = true
	check.call(cast._effect_text("bomb", scrolls.bomb, {"players":{A:{"equipment":equipment}}}, playback, {"playerId":A})
		== "4 个空装备槽\n攻击总值 +8", "战后刚掉落的装备不影响致胜炸弹的亮牌加值")
	cast._battle = previous
	for id: String in scrolls:
		var info: Dictionary = scrolls[id]
		if "beforeAttackRoll" not in info.timings and "beforeDefenseRoll" not in info.timings: continue
		label.size = Vector2(126, 58)
		label.add_theme_font_size_override("font_size", 12)
		label.text = cast._effect_text(id, info, {}, main.playback)
		check.call(label.get_line_count() == label.get_visible_line_count(), "战斗亮牌效果不截断 " + id)
		if id in ["decapitationOrder", "headhuntOrder", "reverseScale"]:
			check.call(label.text.contains("本次伤害 +"), "亮牌摘要保留本次伤害加成 " + id)
		if id == "battlefieldMedicine":
			check.call(label.text.contains("跳过下次移动骰"), "战斗亮牌保留跨阶段代价")
		elif id in ["steelHeartPotion", "strengthPotion"]:
			check.call(label.text.contains("恢复 5 点生命") and label.text.contains("骰上限 +2"), "药剂亮牌显示两项效果 " + id)
		elif id == "bruteThrow":
			var wielder := {"equipment":[{"kind":"oniBlade", "enhanceLevel":2}]}
			label.text = cast._effect_text(id, info, {"players":{A:wielder}}, main.playback, {"playerId":A})
			check.call(label.text.contains("鬼切") and label.text.contains("7 点伤害") and label.text.contains("保留武器") and label.text.contains("战斗继续才攻击")
				and label.get_line_count() == label.get_visible_line_count(), "投掷亮牌按当前品质显示武器与独立结算的伤害")
		elif id in ["lightStrike", "dragonStrike", "heavyStrike"]:
			var expected := {"lightStrike":"造成 3 点伤害", "dragonStrike":"造成 8 点伤害", "heavyStrike":"造成 5 点伤害"}
			check.call(label.text == expected[id], "亮牌显示独立结算的伤害点数 " + id)
		elif id == "limitBreak":
			check.call(label.text.contains("轮末若战斗继续") and label.text.contains("失去 2 点生命"), "亮牌保留极限突破的条件和代价")
		elif id == "rewriteFate":
			check.call(label.text.contains("攻击总值或\n防御总值 +5") and label.text.contains("首颗骰取上限值"), "突破亮牌显示固定加值和首颗骰取上限值")
		elif id == "reverseScale":
			check.call(label.text.contains("攻击骰 +2 颗") and label.text.contains("任一攻击骰达到上限")
				and label.text.contains("本次伤害 +6（一次）"), "逆鳞亮牌显示触发条件和次数限制")
	for id: String in Catalog.load_catalog().equipment:
		if Catalog.equipment_info(id).category != "weapon":
			continue
		label.text = Catalog.cast_summary("bruteThrow", scrolls.bruteThrow, {"battle":true}, [{"kind":id}])
		check.call(label.get_line_count() == label.get_visible_line_count() and label.text.ends_with("战斗继续才攻击"),
			"三张同出时投掷说明完整 " + id)
	label.size = Vector2(246, 58)
	for id: String in scrolls:
		var card: Dictionary = scrolls[id]
		if "map" not in card.timings:
			continue
		var context := {"trapEffect":Catalog.trap_effect(card)} if card.mapConfig == "placeTrap" else {}
		label.text = Catalog.cast_summary(id, card, context)
		check.call(label.get_line_count() == label.get_visible_line_count()
			and not label.text.ends_with("\n") and "\n\n" not in label.text, "地图亮牌无空行和截断 " + id)
	label.text = ""


func _map() -> void:
	client.start_local_game(52)
	main._skip_playback()
	var state := client._local_host._game._state
	state.lastEvents = []
	state.players[B].position = 2
	state.players[B].scrolls.clear()
	for kind in ["might", "guard", "anywhereDoor", "remoteDice", "heavyStrike"]:
		state.players[B].scrolls.append({"kind":kind, "instanceId":kind})
	client._publish_local_room()
	await _settle()
	var cast = main.roster.cast
	var button: Button = main.roster._buttons.anywhereDoor
	for cancel in [InputEventKey.new(), InputEventMouseButton.new()]:
		Pointer.click_button(button)
		if cancel is InputEventKey:
			cancel.keycode = KEY_ESCAPE
		else:
			cancel.button_index = MOUSE_BUTTON_RIGHT
		cancel.pressed = true
		window.push_input(cancel, true)
		cancel.pressed = false
		window.push_input(cancel, true)
		check.call(not main.board.movement_picker.visible and not main.local_menu.visible
			and state.players[B].position == 2 and state.lastEvents.is_empty(), "取消选点不打开本机菜单也不提交动作")
	check.call(not cast.visible and not main.playback.is_playing(), "取消任意门选点不亮牌")
	Pointer.click_button(button)
	main.board.movement_picker.choose_tile(14)
	check.call(cast.is_visible_in_tree() and cast.cards[0].card_name == "任意门" and cast.caster.text == state.players[B].name
		and cast.effects[0].text.contains(state.map.tiles[14].label) and _cue_matches(main.playback.queue.current_event().id, &"cast", main.audio.event_audio.CAST)
		and not main.router.info.visible and not main.board.summary.visible, "地图亮牌显示出牌人和落点，隐藏中央旁白")
	check.call(not client.room.state.lastEvents[0].has("castCards") and cast._origins.has("anywhereDoor"),
		"保留手牌起点，房主事件没有演出字段")
	_advance(120)
	var pos: Vector2 = cast.cards[0].position
	main._set_local_menu(true)
	main._process(1.0)
	main._set_local_menu(false)
	client._publish_local_room()
	check.call(pos == cast.cards[0].position and cast.visible, "暂停和重复快照不重播亮牌")
	Pointer.click_button(main.playback_speed)
	_advance(310)
	Pointer.click_button(main.playback_speed)
	main.playback_speed.release_focus()
	await _settle()
	check.call(cast.cards[0].scale == Vector2.ONE and is_equal_approx(cast._elapsed, 430.0),
		"倍速切换延续同一张双倍卡面")
	await _shot("map")
	_advance(Queue.CAST_MS - 429)
	check.call(not cast.visible and main.playback.queue.current_event().type == "playerMoved",
		"亮牌结束才播放传送")
	main._skip_playback()
	main._on_leave_room()


func _traps() -> void:
	client.start_local_game(52)
	main._skip_playback()
	var game := client._local_host._game
	var state := game._state
	var board = main.board
	var picker = board.movement_picker
	var cast = main.roster.cast
	var spots := {"pitfallTrap":3, "plague":9, "explosiveTrap":14, "paralysisTrap":23}
	state.lastEvents.clear()
	state.players[B].scrolls.clear()
	state.players[A].position = 9
	state.map.tiles[3].type = "spring"
	for kind in ["steelHeartPotion","strengthPotion","bruteThrow","weakness","pitfallTrap","plague","explosiveTrap","paralysisTrap"]:
		state.players[B].scrolls.append({"kind":kind,"instanceId":kind})
	client._publish_local_room()
	await _settle()
	check.call(main.roster._buttons.weakness.accessibility_description.contains("无法打出")
		and main.roster._buttons.weakness.accessibility_description.contains("鬼牌")
		and main.roster._buttons.weakness.category_icon.texture == Sprites.scaled("skull", 12)
		and main.roster._cards[B].attack_value.text == "4" and main.roster._cards[B].attack_value.tooltip_text.contains("虚弱"),
		"虚弱手牌正确提示无法打出，面板显示攻击减值")
	await _shot("utility-cards")
	Pointer.click_button(main.roster._buttons.pitfallTrap)
	_key(KEY_ESCAPE)
	check.call(not picker.visible and game._state.players[B].scrolls.size() == 8 and not game._state.has("traps"),
		"取消放置不耗牌、不留陷阱")
	var sound = main.audio.event_audio
	var muted := "--muted" in OS.get_cmdline_user_args()
	var played := []
	var listen := func(_id: int, cue: StringName, step: int, voice: AudioStreamPlayer) -> void:
		played.append([cue, step, voice.stream])
	sound.started.connect(listen)
	for kind: String in spots:
		played.clear()
		var id: int = spots[kind]
		Pointer.click_button(main.roster._buttons[kind])
		await _settle()
		check.call(picker.visible and picker._prompt.text.contains("放置陷阱")
			and not picker.targets.has(0) and not picker.targets.has(1) and picker.targets.has(id)
			and (id == 3 or not picker.targets.has(3)), "只高亮本区可放陷阱的格子 " + kind)
		if id == 23:
			await _shot("trap-placement")
		var tile: Button = board._tile_buttons[id]
		Pointer.click_button(tile)
		check.call(cast._ornaments.size() == 1 and cast._ornaments[0].kind == "trap", "放置显示琥珀色齿纹 " + kind)
		check.call(not picker.visible and cast.is_visible_in_tree() and cast.effects[0].text.contains("第 %d 格" % id)
			and not tile.has_node("Trap"), "放置亮牌显示格号，演出前不抢先出现标记 " + kind)
		if id == 3:
			var placed: Dictionary = main.playback.queue.pending_events().front()
			check.call(played == ([] if muted else [[&"cast", 0, sound.CAST]]), "亮牌时没有提前响起布置声")
			_advance(main.playback.queue.remaining_ms() + 0.01)
			client._publish_local_room()
			check.call(board.trail._trap and board._motion.type == "trapPlaced", "标记生效后播放放置回执")
			if capture.is_valid():
				_advance(180)
				await _shot("trap-set")
			check.call(placed.type == "trapPlaced" and _cue_matches(placed.id, &"trapSet", sound.TRAP_SET)
				and played == ([] if muted else [[&"cast", 0, sound.CAST], [&"trapSet", 0, sound.TRAP_SET]]),
				"公开放置并重发后只响一次布置声")
		main._skip_playback()
		await _settle()
		var marker: Control = tile.get_node_or_null("Trap")
		check.call(marker != null and marker.is_visible_in_tree() and tile.tooltip_text.contains(Catalog.scroll_name(kind))
			and tile.accessibility_name.contains(state.players[B].name) and marker.tooltip_text.contains("踩中后")
			and game._state.players[B].position == 1 and game._state.phase.kind == "awaitingRoll", "地图明示种类、放置者和效果 " + kind)
	board.cycle_region(1)
	check.call(not board._tile_buttons[3].has_node("Trap"), "预览其他区域不串标记")
	board.locate_actor()
	board.camera.overview()
	await _settle()
	check.call(board._tile_buttons[3].has_node("Trap") and board._tile_buttons[9].has_node(A), "切回地图保留陷阱和驻留小人")
	await _shot("traps")
	played.clear()
	var beats := []
	var observe := func(_id: int, key: StringName, step: int) -> void: beats.append([key, step])
	sound.beats.reached.connect(observe)
	game._state.players[B].forcedMovementRoll = 2
	client.dispatch({"type":"rollMovement"})
	await _settle()
	check.call(board._tile_buttons[3].has_node("Trap") and not game._state.traps.has("3"), "移动演出抵达前继续显示陷阱")
	for i in 8:
		if not main.playback.is_playing() or main.playback.queue.current_event().type == "trapTriggered":
			break
		_advance(main.playback.queue.remaining_ms() + 0.01)
	check.call(cast.is_visible_in_tree() and cast.caster.text.contains("踩中") and cast.cards[0].card_name == "落穴陷阱"
		and cast.effects[0].text.contains("失去 2 点生命") and not board._tile_buttons[3].has_node("Trap"),
		"踩中时移除标记并展示陷阱种类和效果")
	_advance(405)
	await _settle()
	check.call(cast._ornaments.size() == 1 and cast._ornaments[0].kind == "snap", "触发与放置使用不同纹章")
	check.call(board.trail._trap and board._motion.type == "trapTriggered", "触发亮牌时地格同步播放齿纹")
	sound.beats.reached.disconnect(observe)
	sound.started.disconnect(listen)
	var expected := [[&"roll", 0, sound.ROLL], [&"land", 0, sound.LAND], [&"step", 2, sound.STEP],
		[&"trapSnap", 0, sound.TRAP_SNAP]]
	check.call(beats == [[&"roll",0], [&"land",0], [&"step",2], [&"trapSnap",0]]
		and played == ([] if muted else expected) and (not muted or sound.latest == null), "长帧保留终点脚步，踩中只响一次触发声")
	await _shot("trap-triggered")
	main._skip_playback()
	check.call(not cast.visible and client.room.state.phase.kind == "springRoll" and game._state.players[B].hp == 18
		and game._state.players[B].scrolls.size() == 4, "踩中不额外扣手牌，继续结算原格")
	main._on_leave_room()
	await _settle()


func _weapon_throw() -> void:
	client.start_local_game(52)
	main._skip_playback()
	var game := client._local_host._game
	var state := game._state
	var hero: Dictionary = state.players[B]
	var panel = main.battle_panel
	state.lastEvents.clear()
	hero.scrolls = [{"instanceId":"throw","kind":"bruteThrow"},{"instanceId":"heal","kind":"strengthPotion"}]
	hero.hp = 14
	Pve.Resources.apply_equipment_stats(state, hero, {"kind":"oniBlade","enhanceLevel":2,"instanceId":"oni"}, game._data)
	Pve.start_battle(state, hero, "pve", "golem", game._data)
	state.phase.battle.attacker = "a"
	client._publish_local_room()
	main._skip_playback()
	await _settle()
	var card: Button = panel._buttons["throw"]
	Pointer.hover_at(window, card.get_global_rect().get_center())
	await main.get_tree().create_timer(0.2).timeout
	var preview: String = panel.tooltip.body.get_parsed_text()
	check.call(panel.tooltip.visible and preview.contains("鬼切 (SR)") and preview.contains("造成 7 点伤害"), "出牌前预览武器品级与伤害")
	Pointer.click_button(card)
	Pointer.click_button(panel._buttons["heal"])
	Pointer.click_button(panel.confirm)
	_advance(440)
	await _settle()
	check.call(panel.cast.visible and panel.cast.effects[0].text.contains("鬼切") and panel.cast.effects[1].text.contains("恢复 5"),
		"投掷与药剂共同亮牌")
	await _shot("weapon-throw")
	main._skip_playback()
	await _settle()
	check.call(panel.log_text.text.contains("收回鬼切") and game._state.players[B].hp == 19
		and game._state.players[B].equipment[0].instanceId == "oni", "战报记录武器收回，药剂只治疗一次")
	main._on_leave_room()
	await _settle()


func _steady_advance() -> void:
	client.start_local_game(52)
	main._skip_playback()
	var state := client._local_host._game._state
	state.lastEvents = []
	state.players[B].position = 2
	state.players[B].equipment = [{"kind":"inkBambooBracelet", "instanceId":"bracelet"},
		{"kind":"postRoadBoots", "instanceId":"boots", "enhanced":true}]
	state.players[B].blessings = [{"kind":"steadyAdvance", "instanceId":"steady"}]
	state.map.tiles[6].type = "spring"
	client._publish_local_room()
	await _settle()
	main.overlay_host.open_resources(B)
	await _settle()
	var icons: Array = main.inspect_overlay.get_node("%Blessings").find_children("*", "TextureRect", true, false)
	check.call(main.inspect_overlay._movement.text == "移动 D4" and icons.size() == 1 and icons[0].is_visible_in_tree()
		and icons[0].texture == main.inspect_overlay.Sprites.reward_icon("steadyAdvance"),
		"档案显示步步为营图标和 D4，墨竹手环与强化鞋子均无法改变骰子")
	main.overlay_host.close_inspect()
	await _settle()
	var die: Button = main.router.movement_die
	var hint: Label = main.router.spring_hint
	check.call(hint.is_visible_in_tree() and hint.text.contains("1～4") and hint.get_global_rect().end.y <= die.get_global_rect().position.y,
		"步步为营在移动骰上方显示单骰范围")
	Pointer.click_button(die)
	await _settle()
	Pointer.click_button(main.board._tile_buttons[6])
	check.call(client.room.state.phase.kind == "springRoll" and client.room.state.players[B].position == 6
		and client.room.state.players[B].scrolls == state.players[B].scrolls and not main.roster.cast.visible
		and main.playback.queue.current_event().type == "playerMoved", "步步为营选点直接播放步行，不亮牌、不扣牌、不播随机骰")
	main._skip_playback()
	await _settle()
	check.call(hint.text.contains("泉水") and hint.get_global_rect().position.y >= die.get_global_rect().end.y,
		"到达泉水时恢复独立泉水骰及下方提示")
	main._on_leave_room()


func _inventory() -> void:
	client.start_local_game(52)
	main._skip_playback()
	var state := client._local_host._game._state
	state.lastEvents = []
	state.players[B].hp = 10
	state.players[B].scrolls = [{"instanceId":"herb", "kind":"regenerativeTonic"}]
	client._publish_local_room()
	main.overlay_host.open_resources(B, "herb")
	await _settle()
	var bag = main.inspect_overlay
	var origin: Vector2 = bag.inventory.scroll_buttons.herb.face.get_global_rect().get_center()
	Pointer.click_button(bag.use_card)
	var cast = main.roster.cast
	check.call(cast.visible and cast.cards[0].get_global_rect().get_center().distance_to(origin) < 2,
		"背包内立即使用的药剂从选中卡面飞出")
	_advance(400)
	await _settle()
	check.call(cast.caster.visible and cast.effects[0].text.contains("7") and bag.get_node("%HP").text == "10/20",
		"药剂亮牌时保留治疗前的血量")
	await _shot("inventory")
	main._skip_playback()
	check.call(not cast.visible and bag.visible and bag.get_node("%HP").text == "17/20",
		"用药后保留档案并显示实际血量")
	main._on_leave_room()


func _targeted() -> void:
	var sim := Sim.new([4])
	sim.open(4, {A:"赤焰旅者", B:"苍潮旅者", "player3":"青竹旅者", "player4":"紫霄旅者"})
	var state := sim.host._game._state
	state.activePlayerId = B
	state.players[B].scrolls = [{"kind":"caltrop", "instanceId":"rope"}]
	state.players[A].position = state.map.regions[1].entryIndex
	var cast = main.roster.target_cast
	sim.act("b", {"type":"useMapScroll", "instanceId":"rope"})
	client._handle_message({"type":"roomState", "room":sim.rooms.c})
	main._skip_playback()
	check.call(not cast.visible, "出牌等待选人时不提前展示目标")
	sim.act("b", {"type":"chooseScrollTarget", "targetId":A})
	var message := {"type":"roomState", "room":sim.rooms.c}
	client._handle_message(message)
	_advance(735)
	await _settle()
	check.call(cast.is_visible_in_tree() and not main.roster.cast.visible and not main.router.info.visible
		and cast.source_name.text == "苍潮旅者" and cast.card_name.text == "绊马索" and cast.target_name.text == "赤焰旅者"
		and cast.source_name.position.x < cast.card_name.position.x and cast.card_name.position.x < cast.target_name.position.x,
		"跨地区使用绊马索，旁观席看清施放者、牌名和目标")
	await _shot("target")
	var remaining = main.playback.queue.remaining_ms()
	client._handle_message(message)
	check.call(cast.visible and main.playback.queue.remaining_ms() == remaining, "重复广播不重播指向")
	_advance(remaining + 1)
	check.call(not cast.visible and main.playback.queue.current_event().type == "narration", "指向收束后显示实际结果")
	main._skip_playback()
	# 决斗会在选人回执中直接进入战斗。即使玩家同名，仍能用席号区分双方。
	var next := sim.host._game._state
	next.players[B].scrolls = [{"kind":"duelContract", "instanceId":"duel"}]
	next.players[A].name = "山".repeat(16)
	next.players[B].name = next.players[A].name
	sim.act("b", {"type":"useMapScroll", "instanceId":"duel"})
	client._handle_message({"type":"roomState", "room":sim.rooms.c})
	main._skip_playback()
	sim.act("b", {"type":"chooseScrollTarget", "targetId":A})
	client._handle_message({"type":"roomState", "room":sim.rooms.c})
	_advance(630)
	await _settle()
	check.call(cast.visible and not main.battle_panel.visible and cast.card_name.text == "决斗契约"
		and cast._source_role.text.contains("2 席") and cast._target_role.text.contains("1 席")
		and cast.source_name.text == next.players[B].name and not cast.source_name.get_rect().intersects(cast.card_name.get_rect()),
		"同名长昵称按席位区分，决斗开场不遮住指向")
	main._skip_playback()
	check.call(not cast.visible and main.battle_panel.visible, "跳过指向后正常进入战斗")
	main._on_leave_room()


func _duel() -> void:
	client.start_local_game(1)
	main._skip_playback()
	var game := client._local_host._game
	var state := game._state
	state.lastEvents = []
	state.players[A].scrolls = [{"kind":"might", "instanceId":"power"}, {"kind":"frenzy", "instanceId":"double"}]
	state.players[B].scrolls = [{"kind":"guard", "instanceId":"shield"}]
	Pve.start_battle(state, state.players[A], "pvp", B, game._data)
	state.phase.battle.attacker = "a"
	client._publish_local_room()
	main._skip_playback()
	await _settle()
	var panel = main.battle_panel
	var cast = panel.cast
	client.dispatch({"type":"submitScrollChoice", "side":"a", "instanceIds":["power", "double"]})
	main._skip_playback()
	await _settle()
	check.call(client.room.seat == B and not cast.visible and cast.badges.is_empty(), "防守方接手时不能看到对手的选择")
	check.call(cast._ornaments.is_empty(), "交接清空纹章")
	Pointer.click_button(panel._buttons.shield)
	Pointer.click_button(panel.confirm)
	check.call(cast._ornaments.size() == 1, "未入场的牌没有预告光效")
	check.call(cast.visible and cast.cards[0].visible and not cast.cards[1].visible and not main.roster.cast.visible,
		"同屏对战只亮首张，地图层不重复播放")
	_advance(Queue.CAST_STAGGER_MS + 360)
	await _settle()
	check.call(cast.cards[1].visible and cast.cards[1].card_name == "狂暴卷轴"
		and not cast.cards[0].get_global_rect().intersects(cast.cards[1].get_global_rect())
		and not panel.side_b.cast.visible, "攻方连打依次入场并排亮牌，尚未展示防守牌")
	await _shot("attack")
	_advance(Queue.CAST_MS)
	await _settle()
	check.call(cast.badges.get(A, []) == ["might", "frenzy"] and cast.cards[0].card_name == "护盾卷轴"
		and not cast.cards[1].visible, "防守亮牌保留攻方卡面")
	await _shot("defense")
	_advance(Queue.CAST_MS)
	await _settle()
	check.call(cast.badges.size() == 2 and not cast.caster.visible and not cast.cards[0].visible,
		"掷骰阶段只留双方本轮已公开的卡牌")
	await _shot("roll")
	main._skip_playback()
	check.call(not cast.visible and cast.badges.is_empty(), "跳过清空所有出牌反馈")
	main._on_leave_room()


func _lethal(origin: int, steps: int, mutual := false) -> void:
	client.start_local_game(1)
	main._skip_playback()
	var game := client._local_host._game
	var state := game._state
	state.lastEvents = []
	var kind := "mutualDestruction" if mutual else "heavyStrike"
	var title := Catalog.scroll_name(kind)
	state.players[A].position = origin
	state.players[B].position = origin
	state.players[A].scrolls = [{"kind":kind, "instanceId":"hit"}]
	state.players[B].scrolls = [{"kind":"guard", "instanceId":"defend"}]
	Pve.start_battle(state, state.players[A], "pvp", B, game._data)
	state.phase.battle.attacker = "a"
	if not mutual:
		state.phase.battle.hpB = 1
	client._publish_local_room()
	main._skip_playback()
	client.dispatch({"type":"submitScrollChoice", "side":"a", "instanceIds":["hit"]})
	client.dispatch({"type":"submitScrollChoice", "side":"b", "instanceIds":["defend"]})
	var cast = main.battle_panel.cast
	check.call(cast.is_visible_in_tree() and cast.cards[0].card_name == title and client.room.state.phase.kind != "battle",
		"规则已结束战斗时仍能看到致胜牌 " + title)
	if mutual:
		check.call(cast.effects[0].text == "双方各失去 20 点生命" and client.room.state.phase.kind == "pvpPenalty"
			and client.room.state.phase.penalty.winnerId == A, "同归于尽亮牌只显示扣血，出牌方照常获胜")
	var exposed := []
	var verdict := ""
	var moved := false
	var retreat := "后退 %d 格" % steps if steps > 0 else "留在营地"
	for i in 20:
		if not main.playback.is_playing():
			break
		if main.playback.queue.current_event().type == "battleEnded":
			verdict = main.battle_panel.duel.text
		if main.playback.queue.current_event().type == "playerMoved":
			moved = true
			check.call(not verdict.is_empty() and not main.battle_panel.visible and not main.outcome_overlay.visible
				and main.board.travel.title.text.contains(retreat), "战斗结束后按实际步数播放败退")
		if cast.visible and cast.cards[0].visible:
			exposed.append(cast.cards[0].card_name)
		_advance(main.playback.queue.remaining_ms() + 0.01)
	check.call(verdict == "战斗结束", "相遇战使用常规结算提示 " + title)
	check.call(moved == (steps > 0) and main.board._positions[B] == origin - steps and main.outcome_overlay.visible
		and main.outcome_overlay.details.text.contains(retreat), "败退动画与战利品提示一致 " + retreat)
	check.call(exposed == [title] and not cast.visible, "提前击败时不亮出未结算的防守牌 " + title)
	main._on_leave_room()


func _boss() -> void:
	client.start_local_game(108)
	main._skip_playback()
	var game := client._local_host._game
	var state := game._state
	state.lastEvents = []
	var player: Dictionary = state.players[B]
	player.scrolls.clear()
	for i in 12:
		player.scrolls.append({"kind":"might", "instanceId":"power%d" % i})
	Pve.start_battle(state, player, "boss", "dragon", game._data, {"stageId":"summit"})
	state.phase.battle.attacker = "a"
	client._publish_local_room()
	main._skip_playback()
	await _settle()
	var panel = main.battle_panel
	var cast = panel.cast
	client.dispatch({"type":"submitScrollChoice", "side":"a", "instanceIds":["power0", "power1", "power2", "power11"]})
	_advance(550)
	await _settle()
	check.call(cast.cards.all(func(card): return card.visible and panel.get_global_rect().encloses(card.get_global_rect()))
		and cast.cards.all(func(card): return not card.get_global_rect().intersects(panel.side_a.portrait.get_global_rect()))
		and cast.effects.all(func(label): return not label.get_global_rect().intersects(panel.side_a.bar.get_global_rect()))
		and cast.badges.is_empty(), "同名多牌先并排展示三张")
	await _shot("triple")
	_advance(Queue.CAST_MS + 2 * Queue.CAST_STAGGER_MS)
	await _settle()
	check.call(cast.cards[0].visible and not cast.cards[1].visible and cast.badges.get(B, []).size() == 3
		and cast.cards[0].get_global_rect().position.x > panel.side_a.portrait.get_global_rect().end.x
		and cast.cards[0].get_global_rect().end.x < panel.side_b.portrait.global_position.x,
		"下一批跨页手牌避开旅者和龙头")
	await _shot("boss")
	main.get_window().size = Vector2i(1280, 720)
	await _settle()
	check.call(cast.visible and cast.cards[0].get_global_rect().position.x > panel.side_a.portrait.get_global_rect().end.x
		and cast.cards[0].get_global_rect().end.x < panel.side_b.portrait.global_position.x,
		"放大窗口后单张卡仍在旅者和巨龙之间")
	await _shot("boss-wide")
	main.get_window().size = Vector2i(960, 720)
	await _settle()
	check.call(cast.visible and cast.cards[0].get_global_rect().position.x > panel.side_a.portrait.get_global_rect().end.x
		and cast.cards[0].get_global_rect().end.x < panel.side_b.portrait.global_position.x,
		"窗口缩窄后卷轴仍避开剑尖和龙头")
	await _shot("boss-tall")
	var resumed := client.room.duplicate(true)
	resumed.resumed = true
	main._on_room_changed(resumed)
	check.call(not cast.visible and cast.badges.is_empty() and not main.playback.is_playing(), "同局回座不重播出牌")
	main._on_leave_room()
