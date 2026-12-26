extends "res://tests/support/pve_case.gd"

func run() -> void:
	_test_music()
	_test_double_rolls()
	_broadcast()
	check.call(not main.overlay_host.is_visible_in_tree(), "idle overlay leaves the board accessible")
	_test_hand()
	_test_dice_faces()
	_test_pose()
	_test_impacts()
	await _test_battle_art()
	_test_status_icons()
	_test_phase_change()


func _test_phase_change() -> void:
	var before := {"name":"飞龙骑兵", "maxHp":30, "attack":5, "defense":4}
	var after := {"name":"龙骑士", "maxHp":25, "attack":4, "defense":3}
	var damage := {"type":"battleDamage", "id":1, "targetSide":"b", "amount":4, "hpBefore":1, "hpAfter":0, "hpMax":30}
	var revive := {"type":"battleHealed", "id":2, "targetSide":"b", "amount":25, "hpBefore":0, "hpAfter":25, "hpMax":25,
		"enemyPhase":2, "enemyBefore":before, "enemyAfter":after, "note":"龙血觉醒"}
	for ended in [false, true]:
		var playback := Battle.Playback.new()
		var battle := _battle()
		battle.enemyId = "wyvernRider"
		battle.hpB = 1
		playback.sync_state({"phase":{"kind":"battle", "battle":battle}, "battleEnemy":before})
		var events := [damage, revive]
		battle.enemyPhase = 2
		battle.hpB = 25
		var snapshot := {"phase":{"kind":"battle", "battle":battle}, "battleEnemy":after, "lastEvents":events}
		if ended:
			events.append({"type":"battleDamage", "id":3, "targetSide":"b", "amount":30, "hpBefore":25, "hpAfter":0, "hpMax":25})
			events.append({"type":"battleEnded", "id":4, "outcome":"playerWon"})
			snapshot.phase = {"kind":"turnComplete"}
			snapshot.erase("battleEnemy")
		playback.sync_state(snapshot)
		check.call(playback.lingering_battle_enemy == before and not playback.lingering_battle.has("enemyPhase")
			and Battle.Visual.visual_battle_hp(playback.lingering_battle, "b", playback.queue.pending_events()) == 0,
			"复活播放前停留在骑兵零血画面")
		playback.advance(playback.queue.remaining_ms())
		check.call(playback.lingering_battle_enemy == after and playback.lingering_battle.enemyPhase == 2
			and Battle.Visual.visual_battle_hp(playback.lingering_battle, "b", playback.queue.pending_events()) == 25,
			"收到最终快照仍在复活事件切换形态与血条")
		if ended:
			playback.advance(playback.queue.remaining_ms())
			check.call(playback.lingering_battle_enemy == after and playback.lingering_battle.hpB == 0,
				"龙骑士倒下后保留二阶段至战斗结束")
		else:
			playback.resume_from_snapshot()
			snapshot.lastEvents = []
			playback.sync_state(snapshot)
			check.call(playback.lingering_battle_enemy == after and not playback.is_playing(), "回座直接呈现二阶段")
	var second := Battle.Catalog.enemy_info("wyvernRider", 2)
	check.call(second.name == "龙骑士" and second.portrait == "dragonKnight" and second.abilities.size() == 1
		and second.abilities[0].name == "巨龙打击" and Battle.Catalog.enemy_info("wyvernRider").abilities.size() == 2,
		"两阶段各自展示技能与名称，不改写原始目录")


func _test_impacts() -> void:
	var hit := {"id":3, "type":"battleDamage", "targetSide":"a", "amount":5, "hpBefore":18, "hpAfter":13}
	var style := Battle.Impact.new()
	var journal := Battle.Journal.new()
	var events := [{"id":1, "type":"attackRolled", "side":"b", "total":8},
		{"id":2, "type":"defenseRolled", "side":"a", "total":3}, hit]
	var names := {"a":"旅者", "b":"山匪头目"}
	journal.sync(1, "seat", names, events, hit, [], [], 0, 1)
	style.bind("a", hit, journal.hit, "banditChief")
	style.sample(0.18)
	check.call(style.signature == &"axe" and style._direction == 1 and style.strength == 2
		and style.visible, "首斧按公开 5 点伤害重击")
	var travel := style.rise(0.18)
	journal.sync(1, "seat", names, events, hit, [], [], 0.18, 1)
	style.bind("a", hit, journal.hit, "banditChief")
	style.sample(0.18)
	check.call(style._direction == 1 and style.rise(0.18) == travel, "同一帧重复快照不计第二斧")
	for e: Dictionary in events:
		e.id += 3
	hit.hpBefore = 13
	hit.hpAfter = 8
	journal.sync(1, "seat", names, events, hit, [], [], 0, 1)
	style.bind("a", hit, journal.hit, "banditChief")
	check.call(style.signature == &"axe" and style._direction == -1, "实际追加攻防才反向挥斧")
	style.bind("a", hit, journal.hit, "dragon", 1)
	check.call(style.signature == &"inferno" and style.strength == 2, "最终阶段正常攻防与龙爪技能分开")
	style.bind("a", hit, journal.hit, "dragon", 90)
	check.call(style.signature == &"", "未暴怒时不出火环")
	for sample in [[1, 1], [5, 2], [0, 0]]:
		hit.amount = sample[0]
		check.call(absf(Battle.Impact.shake(hit, 0).x) == sample[1] and Battle.Impact.shake(hit, 0.25) == Vector2.ZERO,
			"震幅与收束 " + str(sample))
	style.bind("a", hit, Battle.Journal.damage_result(hit, {}, {}), "frostFang")
	style.sample(0.15)
	check.call(not style.visible and style.kind == &"zero" and style.signature == &"", "未配对零伤不编造盾、冰或受击")
	hit.amount = 1
	hit.hpAfter = 0
	check.call(Battle.Impact.power(hit) == 2, "致命一击独立于伤害阈值")
	style.free()


func _test_music() -> void:
	var music = main.audio.battle_music
	var initial: int = music._random.state
	var fixture := room.duplicate(true)
	fixture.code = "MUSIC"
	fixture.state.phase = {"kind":"battle", "battle":_battle()}
	fixture.state.lastEvents = [{"id":1, "type":"battleStarted"}]
	main._on_room_changed(fixture)
	var playing: AudioStreamPlayback = music.get_stream_playback()
	var draw: int = music._random.state
	check.call(draw != initial and playing != null and music.stream in music.TRACKS
		and music.stream not in music.BOSS_TRACKS and music.stream.loop and music.bus == &"Music",
		"普通战只从常规战斗曲库选曲")
	main._on_room_changed(fixture.duplicate(true))
	main._skip_playback()
	var next := fixture.duplicate(true)
	next.state.phase.battle.round = 2
	next.state.lastEvents = []
	main._on_room_changed(next)
	main._on_room_changed(next.merged({"resumed": true}))
	check.call(music.get_stream_playback() == playing and music._random.state == draw,
		"重复广播、跳过开场、换回合与同场重连不重新抽曲")
	next.state.lastEvents = [{"id":2, "type":"battleStarted"}]
	main._on_room_changed(next.duplicate(true))
	check.call(music._random.state != draw and music.get_stream_playback() != playing,
		"同一对手再次开战也重新抽曲，从头起播")
	draw = music._random.state
	var settled := next.duplicate(true)
	settled.state.phase = {"kind": "turnComplete"}
	settled.state.lastEvents = []
	main._on_room_changed(settled)
	next.state.lastEvents = []
	main._on_room_changed(next.merged({"resumed": true}))
	check.call(music._random.state != draw, "上一战已结束，回座遇到相同对手也重新选曲")
	main._on_room_changed(room.duplicate(true))
	check.call(not music.playing and not music.stream_paused, "换房清空战斗曲")


func _test_dice_faces() -> void:
	var actor := panel.side_a
	for sides in range(2, 7):
		var low := {"type":"attackRolled", "side":"a", "sides":sides, "dice":[sides], "total":sides}
		actor.show_stats({}, 1, "a", "a", low, low)
		for progress in [0.0, 0.15, 0.31, Battle.Visual.ROLL_LAND_AT]:
			actor.animate("a", low, progress)
			var die = actor.dice_grid.get_child(0)
			check.call(not die.uses_d20 and die._sides == sides and die._face >= 1 and die._face <= sides
				and (not actor.total.visible if progress < Battle.Visual.ROLL_LAND_AT else
					(die._face == sides and actor.total.text == str(sides) and actor.roll.text == "攻击骰 D%d" % sides)),
				"D%d 共用六面外形且保留真实上限、落点与揭晓时机" % sides)
	var high = actor.dice_grid.get_child(0)
	for sides in [7, 8, 10, 12, 20, 24]:
		for value in [1, sides]:
			high.present(value, sides, 0.1)
			check.call(high.uses_d20 and high._glint >= 0 and high._face <= sides, "高面骰全程同底 D%d" % sides)
			high.present(value, sides, Battle.Visual.ROLL_LAND_AT)
			check.call(high.uses_d20 and high._glint == -1 and high._face == value, "落定收光，点数不取模 D%d" % sides)
	high.present(10, 6, 0.1)
	check.call(high.uses_d20, "旧先攻只有高点数时滚动也用多面骰底")
	for faces: Array in [[3, 4], [6], [2, 5, 6]]:
		var sum := 5
		for face: int in faces:
			sum += face
		var event := {"type": "attackRolled", "side": "a", "dice": faces, "base": 5, "total": sum}
		actor.show_stats({}, 1, "a", "a", event, event)
		actor.animate("a", event, 0.32)
		var visible_faces := actor.dice_grid.get_children().map(func(die: Node): return die._face)
		check.call(visible_faces == faces and actor.total.text == str(sum), "all rolled faces land with the authoritative total")
		check.call(not actor.dice_grid.get_child(0).uses_d20, "六面骰保留原点阵")
	var roll := {"type":"attackRolled", "side":"a", "sides":24, "dice":[23, 3], "total":31}
	actor.show_stats({}, 1, "a", "a", roll, roll)
	actor.animate("a", roll, 0.1)
	check.call(actor.dice_grid.get_children().all(func(die): return die.uses_d20) and not actor.total.visible,
		"高面骰滚动时保持统一骰底，不提前显示总值")
	actor.animate("a", roll, Battle.Visual.ROLL_LAND_AT)
	check.call(actor.dice_grid.get_child(0)._face == 23 and actor.dice_grid.get_child(1)._face == 3
		and actor.dice_grid.get_children().all(func(die): return die.uses_d20)
		and actor.roll.text == "攻击骰 2D24" and actor.total.text == "31", "D24 高低点共用骰底，保留真实结果与合计")
	var pair := {"type":"attackRolled", "side":"a", "sides":4, "dice":[3, 3], "die":12, "pairMultiplier":2, "total":17}
	actor.show_stats({}, 1, "a", "a", pair, pair)
	actor.animate("a", pair, Battle.Visual.ROLL_LAND_AT)
	check.call(actor.roll.text == "对子 × 2" and actor.total.text == "17", "对子倍率与合计分开显示")
	var initiative := {"type":"initiativeRolled", "rollA":2, "rollB":1}
	var traveler := {"equipment":[{"kind":"oldLeatherBoots"}], "blessings":[]}
	actor.show_stats(traveler, 1, "a", "a", initiative, {})
	actor.animate("a", initiative, Battle.Visual.ROLL_LAND_AT)
	check.call(actor.dice_grid.get_child(0).uses_d20 and actor.roll.text == "先攻 · D7"
		and actor.total.text == "2", "装备提升先攻上限后，低点数仍使用多面骰")


func _test_double_rolls() -> void:
	var fixture := room.duplicate(true)
	fixture.code = "ROLLS"
	fixture.state.phase = {"kind":"battle", "battle":_battle()}
	fixture.state.battleEnemy = {"name":"诡异肉块","maxHp":100,"attack":8,"defense":0}
	var pair := {"mode":"lowest","attempts":[[1,6],[6,4]],"selected":[0,1]}
	var groups := [{"dice":[1,6],"sum":7},{"dice":[6,4],"sum":10}]
	var attack := {"id":4,"type":"attackRolled","side":"a","sides":6,"dice":[1,4],"die":5,"total":10,"perDie":pair}
	var guard := {"id":5,"type":"defenseRolled","side":"b","sides":6,"dice":[6,4],"die":10,"total":12,
		"prophecy":{"attempts":groups,"selected":1}}
	fixture.state.lastEvents = [attack, guard]
	_send_room(fixture)
	var tray := panel.comparison
	main._process(0.3 / main._presentation_rate)
	check.call(tray.visible and tray._faces[0]._face == 1 and tray._faces[1]._face == 6
		and not tray._faces[2].visible and not panel.side_a.total.visible, "先展示第一排真实落点")
	main._process(0.17 / main._presentation_rate)
	check.call(tray._faces[0]._glint == -1 and tray._faces[2]._glint >= 0 and tray._faces[3]._glint >= 0,
		"保留初掷，第二排同时滚动")
	main._process(0.45 / main._presentation_rate)
	_send_room(fixture)
	check.call(tray._faces[0].modulate.a == 1 and tray._faces[1].modulate.a < 0.5
		and tray._faces[2].modulate.a < 0.5 and tray._faces[3].modulate.a == 1
		and panel.journal.attack.is_empty() and not panel.side_a.total.visible, "逐颗取低，重发不提前揭晓总值")
	main._process(0.3 / main._presentation_rate)
	check.call(not tray.visible and panel.side_a.total.text == "10" and panel.log_text.text.contains("逐颗取低 1/6→1、6/4→4"),
		"取值结束才在原位置显示合计并记录两次骰面")
	_step()
	main._process(0.92 / main._presentation_rate)
	check.call(tray.visible and tray._whole and tray._faces[0].modulate.a < 0.5 and tray._faces[1].modulate.a < 0.5
		and tray._faces[2].modulate.a == 1 and tray._faces[3].modulate.a == 1
		and not panel.duel.visible and panel.journal.defense.is_empty(), "预言高亮整组，防御结果和攻防比较保持隐藏")
	main._process(0.3 / main._presentation_rate)
	check.call(not tray.visible and panel.duel.visible and panel.side_b.total.text == "12"
		and panel.log_text.text.contains("预言 [1, 6] 共 7 点 / [6, 4] 共 10 点，选第 2 组"), "整组落定后揭晓攻防")
	main._skip_playback()
	var nested := guard.duplicate(true)
	nested.id = 6
	nested.prophecy.attempts[0] = {"dice":[1,4],"sum":5,"perDie":pair}
	nested.prophecy.attempts[1].perDie = {"mode":"lowest","attempts":[[6,5],[6,4]],"selected":[0,1]}
	fixture.state.lastEvents = [nested]
	_send_room(fixture)
	main._process(1.45 / main._presentation_rate)
	check.call(tray.visible and not tray._whole and tray._faces[1]._face == 5, "预言第二组独立挑选骰面")
	main._process(0.6 / main._presentation_rate)
	check.call(tray._whole and tray._faces[1]._face == 4 and tray._faces[2]._glint == -1, "比较修正后的两组，不再投骰")
	main._skip_playback()
	check.call(not tray.visible and panel.log_text.text.contains("第 2 组 逐颗取低 6/6→6、5/4→4"), "跳过后只留战报")


func _test_pose() -> void:
	var actor := panel.side_a
	var portrait := actor.portrait
	var hit := {"type":"battleDamage", "targetSide":"a", "amount":2}
	actor.animate("a", hit, 0.0)
	check.call(portrait.material == actor.flash, "命中首帧启用闪白")
	actor.animate("a", hit, (2.0 / 60.0) / 0.56)
	check.call(portrait.material == null, "普通受击在两帧边界停止闪白")
	actor.animate("a", hit, 0.25)
	check.call(portrait.position == Vector2(-12, 0) and portrait.modulate != Color.WHITE, "普通受击后退并染色")
	hit.amount = 0
	actor.animate("a", hit, 0.01)
	check.call(actor.portrait == portrait and portrait.position == Vector2.ZERO and portrait.modulate == Color.WHITE
		and portrait.material == null, "零伤害复用同一立绘，清除上一击的偏移、染色和材质")


func _test_hand() -> void:
	var battle := _battle()
	state.phase = {"kind": "battle", "battle": battle}
	state.battleEnemy = {"name": "诡异肉块", "maxHp": 100, "attack": 8, "defense": 0}
	state.players.player1.scrolls = [
		{"kind": "might", "instanceId": "blade"}, {"kind": "battlefieldMedicine", "instanceId": "med"},
		{"kind": "decapitationOrder", "instanceId": "elite"}, {"kind": "guard", "instanceId": "shield"},
	]
	state.viewerPlayableScrollIds = {"beforeAttackRoll": ["blade", "med"], "beforeDefenseRoll": ["med", "shield"]}
	state.lastEvents = [{"id": 1, "type": "battleStarted"}]
	_broadcast()
	var panel_id := panel.get_instance_id()
	check.call(panel.is_visible_in_tree() and not outcome.visible and main.playback_speed.is_visible_in_tree()
		and not panel.has_node("Stage/Margin/Layout/Header/Tools"), "battle uses the shared speed control without a skip toolbar")
	check.call(panel.side_b.health.text.contains("5 / 100"), "monster maximum from authoritative view")
	check.call(panel.hand.get_child_count() == 2, "intersect authority with visible hand, excluding elite-only scroll")
	var blade: ScrollCardNode = panel.hand.get_child(0)
	var med: ScrollCardNode = panel.hand.get_child(1)
	check.call(blade.art.texture == main.roster._buttons.blade.art.texture and med.art.texture == main.roster._buttons.med.art.texture
		and blade.art.texture != med.art.texture, "战斗和地图按卷轴实例显示同一张独立插图")
	check.call(blade.card_name == "力量卷轴" and blade.category_icon.texture == Battle.Sprites.scaled("sword", 12)
		and blade.accessibility_name.contains("攻击牌") and blade.accessibility_description.contains("本次攻击总值 +3")
		and med.category_icon.texture == Battle.Sprites.scaled("heart", 12), "battle cards use category art with a readable description")
	check.call(not panel.journal_note.visible and panel.confirm.disabled and blade.disabled, "no generic choice hint and inputs locked during PvE opening")
	main._skip_playback()
	check.call(not panel.opening.visible and not panel.initiative.visible, "skipping the opening removes both names immediately")
	_press(panel.confirm, {"type": "submitScrollChoice", "side": "a", "instanceIds": []})
	med.pressed.emit()
	blade.pressed.emit()
	check.call(panel.count_badge.visible and panel.count_badge.text == "2" and panel.confirm.accessibility_name == "出牌并提交", "multiselect count")
	_broadcast()
	check.call(panel.hand.get_child(0) == blade and panel.hand.get_child(1) == med and med.button_pressed and blade.button_pressed, "rebroadcast preserves button identities and draft")
	state.lastEvents = [{"id": 2, "type": "narration", "text": "战斗中"}]
	_broadcast()
	actions.clear()
	panel.confirm.pressed.emit()
	check.call(actions.is_empty() and panel.confirm.disabled, "locked confirmation cannot dispatch")
	_step()
	_press(panel.confirm, {"type": "submitScrollChoice", "side": "a", "instanceIds": ["med", "blade"]})
	med.pressed.emit()
	check.call(not med.button_pressed and panel.count_badge.visible and panel.count_badge.text == "1" and panel.confirm.accessibility_name == "出牌并提交", "second click deselects")
	med.pressed.emit()
	state.viewerPlayableScrollIds.beforeAttackRoll = ["med"]
	_broadcast()
	check.call(panel.hand.get_child_count() == 1 and panel.hand.get_child(0) == med, "withdraw only ineligible card")
	_press(panel.confirm, {"type": "submitScrollChoice", "side": "a", "instanceIds": ["med"]})

	battle.round = 2
	battle.attacker = "b"
	_broadcast()
	check.call(panel.hand.get_child_count() == 2 and not med.button_pressed and panel.confirm.accessibility_name == "直接掷骰" and not panel.count_badge.visible, "defense timing and round change reset draft")
	med.pressed.emit()
	state.lastEvents = [{"id": 3, "type": "battleStarted"}]
	_broadcast()
	check.call(panel.confirm.accessibility_name == "直接掷骰" and not panel.count_badge.visible and not med.button_pressed, "distinct battle with identical participants and round resets draft")
	main._skip_playback()
	battle.attacker = "a"
	state.players.player1.equipment = [{"kind": "warcasterPauldron", "instanceId": "armor"}]
	state.viewerPlayableScrollIds.beforeAttackRoll = []
	_broadcast()
	check.call(panel.hand.get_child_count() == 0 and panel.confirm.accessibility_name == "直接掷骰" and not panel.count_badge.visible, "blocked attack timing permits empty submission only")
	check.call(panel.beat_text.is_visible_in_tree() and panel.beat_text.text == "受魔战肩影响，攻击时无法使用卷轴", "攻击时说明魔战肩的卷轴限制")
	_broadcast()
	check.call(panel.hand.get_child_count() == 0, "empty authority list survives rebroadcast")
	battle.attacker = "b"
	state.viewerPlayableScrollIds.beforeDefenseRoll = []
	_broadcast()
	check.call(panel.beat_text.text == "本轮没有可用卷轴", "穿着魔战肩防守时保留普通空手提示")
	battle.attacker = "a"
	state.players.player1.equipment = []
	_broadcast()
	check.call(panel.beat_text.text == "本轮没有可用卷轴", "未穿魔战肩攻击时保留普通空手提示")
	battle.enemyAffix = "vigorous"
	state.battleEnemy = {"name": "生命旺盛的诡异肉块", "maxHp": 107, "attack": 8, "defense": 0}
	state.viewerPlayableScrollIds.beforeAttackRoll = ["blade", "med", "elite"]
	_broadcast()
	check.call(panel.hand.get_child_count() == 3 and panel.hand.get_child(2).accessibility_description.contains("仅可对【强敌】使用。"), "authorized elite scroll shows localized keywords")

	battle.kind = "pvp"
	state.erase("battleEnemy")
	battle.erase("enemyId")
	battle.erase("enemyAffix")
	battle.bPlayerId = "player2"
	battle.choiceB = {"status": "pending"}
	state.viewerPlayableScrollIds = {"beforeAttackRoll": ["med"], "beforeDefenseRoll": []}
	_broadcast()
	panel.hand.get_child(0).pressed.emit()
	battle.choiceA = {"status": "chosen", "instanceIds": ["med"]}
	_broadcast()
	check.call(panel.beat_text.text == "已提交 · 等待白石选牌" and not panel.confirm.visible and panel.hand.get_child_count() == 0, "choice handoff removes own hand and submit")
	battle.choiceA = {"status": "pending"}
	_broadcast()
	check.call(panel.confirm.accessibility_name == "直接掷骰" and not panel.count_badge.visible and not panel.hand.get_child(0).button_pressed, "same-round handoff clears previous draft")
	room.seat = "player3"
	state.erase("viewerPlayableScrollIds")
	_broadcast()
	check.call(panel.log_text.text.get_slice("\n", 0) == "第 2 轮" and panel.beat_text.text == "等待青岚选牌", "spectator waits for named participant")
	check.call(panel.hand.get_child_count() == 0 and not panel.confirm.is_visible_in_tree(), "spectator has no cards or submit even with legacy fixture")
	check.call(panel.get_instance_id() == panel_id, "one mounted panel through choices, events and battles")
	room.seat = "player1"


func _test_battle_art() -> void:
	var battle := _battle()
	battle.enemyId = "slime"
	state.phase = {"kind": "battle", "battle": battle}
	state.lastEvents = []
	var original_map: Dictionary = state.map
	state.map = original_map.duplicate(true)
	var tiles: Array = state.map.tiles
	# Keep the rest of the board fixture intact while moving the battle between real tiles.
	var scenery = panel.get_node("Stage/Scenery")
	for region: String in ["foothill", "mountainside", "summit"]:
		tiles[1].region = region
		battle.tileIndex = tiles[1].id
		_broadcast()
		var background := load("res://assets/battle/backgrounds/%s.png" % region) as Texture2D
		check.call(scenery._backdrop.texture == background and background.get_size() == Vector2(480, 270), "battle tile selects the native panorama for " + region)
	var slime := load("res://assets/battle/enemies/slime.png").get_image() as Image
	slime.resize(128, 112, Image.INTERPOLATE_NEAREST)
	check.call(not panel.side_b.portrait.flip_h and panel.side_b.portrait.texture.get_image().get_data() == slime.get_data(), "slime uses the left-facing battle portrait at exactly 2x")
	for seat in 4:
		var original := load("res://assets/battle/travelers/seat_%d.png" % seat).get_image() as Image
		original.resize(160, 160, Image.INTERPOLATE_NEAREST)
		var texture := Battle.Sprites.battle_traveler(Battle.Palette.SEAT_COLORS[seat])
		check.call(texture.get_image().get_data() == original.get_data(), "seat %d uses its authored right-facing portrait at 2x" % seat)
	check.call(Battle.Sprites.battle_traveler(Color.WHITE) == Battle.Sprites.battle_traveler(Battle.Palette.SEAT_COLORS[0]), "unknown seat color uses the first traveler")
	check.call(Battle.Sprites.battle_enemy("unknown").get_image().get_data() == Battle.Sprites.scaled("skull", 24).get_image().get_data()
		and Battle.Sprites.battle_enemy("unknown", true).get_image().get_data() == Battle.Sprites.scaled("crown", 24).get_image().get_data(), "missing battle art retains ordinary and boss fallbacks")
	_check_enemy_catalog(battle)
	for elite: String in ["razorbackAlpha", "mireHexer", "cliffOgre", "frostWraith", "watcherWyvern", "thunderRoc", "obsidianSentinel"]:
		battle.enemyId = elite
		_broadcast()
		_check_enemy_portrait(elite)
		if elite == "watcherWyvern":
			var silhouette := panel.side_b.portrait.texture.get_image().get_used_rect()
			check.call(silhouette.size.x >= 200 and silhouette.size.y >= 148 and silhouette.end.y == 154
				and absf(silhouette.get_center().x - 112) <= 1, "gliding wyvern fills its battle width and retains the 11px native hover gap")
	battle.kind = "boss"
	battle.erase("tileIndex")
	var boss_regions := {"banditChief": "foothill", "frostFang": "mountainside", "dragon": "summit"}
	for boss: String in boss_regions:
		battle.enemyId = boss
		_broadcast()
		check.call(scenery.region == boss_regions[boss], "boss without tile context retains the scenery for " + boss)
		if boss == "banditChief":
			_check_enemy_portrait(boss)
			check.call(not panel.side_b.giant and not panel.duel.vertical and panel.side_a.anchor_right == 0.5,
				"山匪头目仍与旅者左右对峙")
		else:
			check.call(panel.side_b.portrait.texture == Battle.Giants.PORTRAITS[boss] and panel.side_a.giant
				and panel.duel.vertical == (boss == "frostFang") and panel.duel.inline_dice == (boss == "dragon")
				and scenery._backdrop.texture == Battle.Giants.FLOORS[boss],
				"仅高大首领切换近景、背身和专属地面 " + boss)
		var native := load("res://assets/battle/enemies/%s.png" % boss) as Texture2D
		var card := Battle.Sprites.boss(boss)
		check.call(card.get_size() == native.get_size() and card.get_image().get_data() == native.get_image().get_data(), "boss card uses the complete native image at 1x for " + boss)
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	var front := panel.side_a._actor_slot.get_global_rect()
	var head := panel.side_b._actor_slot.get_global_rect()
	check.call(head.position.x > front.end.x and head.get_center().y < front.get_center().y and head.size.x > 3.0 * front.size.x,
		"龙头从右上方俯探，旅者在左下方迎战")
	check.call(scenery._backdrop.material.get_shader_parameter("ledge_y") > 0.0
		and panel.strike.visible and not panel.strike.active, "巨龙前爪常态压在祭坛石沿上")
	var window := panel.get_window()
	var restore_size := window.size
	var restore_mode := window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for canvas: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = canvas
		await main.get_tree().process_frame
		await main.get_tree().process_frame
		var fighter := panel.side_b
		var field := fighter.get_global_rect()
		var art := fighter.portrait.get_global_rect()
		var hud := fighter._hud.get_global_rect()
		check.call(art.size == fighter.portrait.texture.get_size() * fighter.summit.dragon_scale and art.position.y < 0
			and field.encloses(fighter.inspect_button.get_global_rect()) and field.encloses(hud) and not hud.intersects(art)
			and not hud.intersects(panel.get_node("%Cards").get_global_rect()), "龙角出画，点击范围与血条保持在场内 %s" % canvas)
	window.size = restore_size
	window.content_scale_mode = restore_mode
	state.map = original_map


func _check_enemy_catalog(battle: Dictionary) -> void:
	const FLYING := ["caveBats", "frostWraith", "thunderEagle", "thunderRoc", "watcherWyvern", "wyvernRider", "dragonKnight"]
	const SIZES := {"kamaitachi": Vector2i(88, 72), "frostOgre": Vector2i(96, 96), "zombieSamurai": Vector2i(96, 96),
		"banditLackey": Vector2i(80, 80), "cockatrice": Vector2i(96, 88), "hibernatingBear": Vector2i(88, 84),
		"rollingBoulder": Vector2i(88, 80), "wyvernRider": Vector2i(112, 96), "dragonKnight": Vector2i(112, 104)}
	var entries: Dictionary = Battle.Catalog.load_catalog().enemies
	var images := {}
	for id: String in entries.keys() + ["dragonKnight"]:
		var path := "res://assets/battle/enemies/%s.png" % id
		if not ResourceLoader.exists(path):
			check.call(false, "缺少正式战斗立绘 " + id)
			continue
		var original := (load(path) as Texture2D).get_image()
		if SIZES.has(id):
			check.call(original.get_size() == SIZES[id] and original.detect_alpha() == Image.ALPHA_BIT,
				"敌人原画尺寸和二值透明通道 " + id)
		var signature := hash(original.get_data())
		var margin := original.get_height() - original.get_used_rect().end.y
		check.call(not images.has(signature) and margin == (11 if id in FLYING else 2)
			and Battle.Sprites.enemy_portrait(id).get_image().get_data() == original.get_data(),
			"敌情页使用独立原图，落地和悬空余量正确 " + id)
		images[signature] = true
		battle.enemyId = "wyvernRider" if id == "dragonKnight" else id
		if id == "dragonKnight":
			battle.enemyPhase = 2
		_broadcast()
		var texture := Battle.Sprites.battle_enemy(id)
		original.resize(original.get_width() * 2, original.get_height() * 2, Image.INTERPOLATE_NEAREST)
		check.call(texture.get_image().get_data() == original.get_data() and panel.side_b.portrait.texture == texture
			and not panel.side_b.portrait.flip_h and panel.side_b._actor_slot.size == texture.get_size(),
			"战斗按两倍原生像素显示同一立绘 " + id)
	battle.erase("enemyPhase")
	check.call(images.has(hash(Battle.Sprites.enemy_portrait("mimic").get_image().get_data()))
		and not entries.has("dragonKnight") and entries.size() == 30 and images.size() == 31,
		"包括宝箱怪在内的 30 种敌人及龙骑士二阶段共 31 张独立贴图")


func _check_enemy_portrait(enemy: String) -> void:
	var image := (load("res://assets/battle/enemies/%s.png" % enemy) as Texture2D).get_image()
	check.call(panel.side_b._actor_slot.size == Vector2(image.get_size() * 2) and panel.side_b.portrait.size == panel.side_b._actor_slot.size, "native portrait and its battle slot agree at 2x for " + enemy)
	image.resize(image.get_width() * 2, image.get_height() * 2, Image.INTERPOLATE_NEAREST)
	check.call(not panel.side_b.portrait.flip_h and panel.side_b.portrait.texture.get_image().get_data() == image.get_data(), "battle presents the authored left-facing portrait at 2x for " + enemy)


func _test_status_icons() -> void:
	var art := {}
	var affixes: Dictionary = Battle.Catalog.load_catalog().eliteAffixes
	var button: Button
	for kind: String in affixes:
		panel._show_status({"enemyId": "slime", "enemyAffix": kind})
		var current := panel.side_b.status.get_node("affix") as Button
		var path := "res://assets/icons/affix_%s.png" % kind
		var signature := hash(current.icon.get_image().get_data())
		check.call((button == null or current == button) and current.icon.resource_path == path
			and current.icon.get_size() == Vector2(16, 16) and not art.has(signature)
			and current.tooltip_text.contains(affixes[kind].name) and current.accessibility_name == current.tooltip_text,
			"词条在同一个按钮上同步更新图标、提示及读屏 " + kind)
		button = current
		art[signature] = true
	panel._show_status({"enemyId": "uncannyFlesh", "nextPlayerAttackPenalty": 3, "enemyAttacksPerformed": 2})
	var frost := panel.side_a.status.get_node("frost") as Button
	var countdown := panel.side_b.status.get_node("disintegrate") as Button
	for icon: Button in [button, frost, countdown]:
		for mode in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			check.call(icon.get_theme_stylebox(mode) is StyleBoxEmpty, "战斗状态图标无底框 %s / %s" % [icon.name, mode])
	for status: Button in [frost, countdown]:
		var signature := hash(status.icon.get_image().get_data())
		check.call(status.icon.resource_path == "res://assets/icons/status_%s.png" % status.name
			and status.icon.get_size() == Vector2(16, 16) and not art.has(signature)
			and status.text == ("3" if status == frost else "2"), "状态图标与原计数同时显示 " + status.name)
		art[signature] = true
	check.call(art.size() == 10 and not button.visible and button.icon == null and button.tooltip_text.is_empty(),
		"八个词条、两个状态互不重复，无词条时清除上场图标")
	var chilled := {"enemyId": "frostOgre", "nextDefenseDieSidesPenaltyA": 1}
	panel._show_status(chilled, [{"type":"battleDamage", "targetSide":"a"}])
	check.call(not frost.visible, "受击演出前不提前显示冻伤")
	panel._show_status(chilled)
	check.call(frost.visible and frost.text == "1" and frost.tooltip_text == "冻伤 · 下次防御骰上限 −1"
		and frost.accessibility_name == frost.tooltip_text, "冻伤提示只影响下次防御骰")
	panel._show_status({})
	check.call(not panel.side_a.status.visible and not panel.side_b.status.visible and frost.icon == null and countdown.icon == null,
		"新战斗无状态时不保留霜冻与崩解")
	check.call(Battle.Sprites.affix_icon("missing") == Battle.Sprites.scaled("star", 16)
		and Battle.Sprites.equipment_icon("missing") == Battle.Sprites.scaled("bag", 24),
		"未收录的词条和类别仍可显示通用图标")
