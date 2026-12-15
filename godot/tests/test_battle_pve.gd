extends RefCounted

const Battle = preload("res://scripts/client/ui/battle/battle_panel.gd")
const ScrollCardNode = preload("res://scripts/client/ui/common/scroll_card.gd")
const Outcome = preload("res://scripts/client/ui/overlays/outcome_overlay.gd")

var _check: Callable
var main: Node
var panel: Battle
var outcome: Outcome
var room: Dictionary
var state: Dictionary
var actions: Array[Dictionary] = []


func _init(check: Callable, scene: Node, fixture: Dictionary) -> void:
	_check = check
	main = scene
	panel = main.battle_panel
	outcome = main.outcome_overlay
	state = fixture
	room = {"code": "TEST3", "status": "playing", "seat": "player1", "hostSeat": "player1", "capacity": 3, "members": [], "state": state}


func run() -> void:
	main.router.dispatch_callable = _capture
	state.players.player3 = state.players.player2.merged({"id": "player3", "name": "白云"}, true)
	state.turnOrder.append("player3")
	state.playerDerived.player3 = state.playerDerived.player2.duplicate()
	for id: String in state.turnOrder:
		room.members.append({"seat": id, "name": state.players[id].name, "connected": true})
	_test_music()
	_broadcast()
	_check.call(not main.overlay_host.is_visible_in_tree(), "idle overlay leaves the board accessible")
	_test_hand()
	_test_dice_faces()
	await _test_battle_art()
	_test_status_icons()
	_test_attack_stance()
	await _test_visuals()
	_test_ending(false)
	_test_ending(true)
	_test_skip_damage()
	await _test_many_rewards()
	_test_reward_categories()
	_test_restart()
	await _test_pointer_input()
	await _test_paged_hand()
	await _test_opening_names()


func _capture(action: Dictionary) -> void:
	actions.append(action)


func _press(button: Button, expected: Dictionary) -> void:
	_check.call(button.is_visible_in_tree() and not button.disabled, "available action %s" % expected)
	actions.clear()
	button.pressed.emit()
	_check.call(actions == [expected], "single exact action %s" % expected)


func _broadcast() -> void:
	# Match the fresh objects and JSON numbers delivered by a real roomState.
	var view: Dictionary = JSON.parse_string(JSON.stringify(room))
	for id: String in state.turnOrder:
		if id != room.seat:
			view.state.players[id].scrolls = state.players[id].scrolls.map(func(card: Dictionary) -> Dictionary:
				return {"instanceId": card.instanceId, "hidden": true})
	main.get_node("/root/GameClient").room_changed.emit(view)


func _step() -> void:
	main._process(main.playback.queue.remaining_ms() / 1000.0)


func _battle() -> Dictionary:
	return {
		"kind": "pve", "aPlayerId": "player1", "enemyId": "uncannyFlesh",
		"attacker": "a", "round": 1, "hpA": 16, "hpB": 5, "initiativeA": 6, "initiativeB": 3,
		"scrollsUsedA": 0, "scrollsUsedB": 0, "enemyAttacksPerformed": 0, "nextPlayerAttackPenalty": 0,
		"choiceA": {"status": "pending"}, "choiceB": {"status": "declined"},
		"log": ["遭遇诡异肉块", "青岚取得先攻"],
	}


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
	_check.call(draw != initial and playing != null and music.stream in music.TRACKS
		and music.stream not in music.BOSS_TRACKS and music.stream.loop and music.bus == &"Music",
		"普通战只从常规战斗曲库选曲")
	main._on_room_changed(fixture.duplicate(true))
	main._skip_playback()
	var next := fixture.duplicate(true)
	next.state.phase.battle.round = 2
	next.state.lastEvents = []
	main._on_room_changed(next)
	main._on_room_changed(next.merged({"resumed": true}))
	_check.call(music.get_stream_playback() == playing and music._random.state == draw,
		"重复广播、跳过开场、换回合与同场重连不重新抽曲")
	next.state.lastEvents = [{"id":2, "type":"battleStarted"}]
	main._on_room_changed(next.duplicate(true))
	_check.call(music._random.state != draw and music.get_stream_playback() != playing,
		"同一对手再次开战也重新抽曲，从头起播")
	draw = music._random.state
	var settled := next.duplicate(true)
	settled.state.phase = {"kind": "turnComplete"}
	settled.state.lastEvents = []
	main._on_room_changed(settled)
	next.state.lastEvents = []
	main._on_room_changed(next.merged({"resumed": true}))
	_check.call(music._random.state != draw, "上一战已结束，回座遇到相同对手也重新选曲")
	main._on_room_changed(room.duplicate(true))
	_check.call(not music.playing and not music.stream_paused, "换房清空战斗曲")


func _test_dice_faces() -> void:
	var actor := panel.side_a
	for faces: Array in [[3, 4], [6], [2, 5, 6]]:
		var sum := 5
		for face: int in faces:
			sum += face
		var event := {"type": "attackRolled", "side": "a", "dice": faces, "base": 5, "total": sum}
		actor.show_stats({}, 1, "a", "a", event, event)
		actor.animate("a", event, 0.32)
		var visible_faces := actor.dice_grid.get_children().map(func(die: Node): return die._face)
		_check.call(visible_faces == faces and actor.total.text == str(sum), "all rolled faces land with the authoritative total")
		_check.call(not actor.dice_grid.get_child(0).uses_d20, "六面骰保留原点阵")
	var roll := {"type":"attackRolled", "side":"a", "sides":24, "dice":[23, 3], "total":31}
	actor.show_stats({}, 1, "a", "a", roll, roll)
	actor.animate("a", roll, 0.1)
	_check.call(actor.dice_grid.get_children().all(func(die): return die.uses_d20) and not actor.total.visible,
		"高面骰滚动时保持统一骰底，不提前显示总值")
	actor.animate("a", roll, Battle.Visual.ROLL_LAND_AT)
	_check.call(actor.dice_grid.get_child(0)._face == 23 and actor.dice_grid.get_child(1)._face == 3
		and actor.dice_grid.get_children().all(func(die): return die.uses_d20)
		and actor.roll.text == "攻击 · D24" and actor.total.text == "31", "D24 高低点共用骰底，保留真实结果与合计")
	var initiative := {"type":"initiativeRolled", "rollA":2, "rollB":1}
	var traveler := {"equipment":[{"kind":"oldLeatherBoots"}], "blessings":[]}
	actor.show_stats(traveler, 1, "a", "a", initiative, {})
	actor.animate("a", initiative, Battle.Visual.ROLL_LAND_AT)
	_check.call(actor.dice_grid.get_child(0).uses_d20 and actor.roll.text == "先攻 · D7"
		and actor.total.text == "2", "装备提升先攻上限后，低点数仍使用多面骰")


func _test_hand() -> void:
	var battle := _battle()
	state.phase = {"kind": "battle", "battle": battle}
	state.battleEnemy = {"name": "诡异肉块", "maxHp": 100, "attack": 3, "defense": 4}
	state.players.player1.scrolls = [
		{"kind": "might", "instanceId": "blade"}, {"kind": "battlefieldMedicine", "instanceId": "med"},
		{"kind": "decapitationOrder", "instanceId": "elite"}, {"kind": "guard", "instanceId": "shield"},
	]
	state.viewerPlayableScrollIds = {"beforeAttackRoll": ["blade", "med"], "beforeDefenseRoll": ["med", "shield"]}
	state.lastEvents = [{"id": 1, "type": "battleStarted"}]
	_broadcast()
	var panel_id := panel.get_instance_id()
	_check.call(panel.is_visible_in_tree() and not outcome.visible and main.playback_speed.is_visible_in_tree()
		and not panel.has_node("Stage/Margin/Layout/Header/Tools"), "battle uses the shared speed control without a skip toolbar")
	_check.call(panel.side_b.health.text.contains("5 / 100"), "monster maximum from authoritative view")
	_check.call(panel.hand.get_child_count() == 2, "intersect authority with visible hand, excluding elite-only scroll")
	var blade: ScrollCardNode = panel.hand.get_child(0)
	var med: ScrollCardNode = panel.hand.get_child(1)
	_check.call(blade.art.texture == main.roster._buttons.blade.art.texture and med.art.texture == main.roster._buttons.med.art.texture
		and blade.art.texture != med.art.texture, "战斗和地图按卷轴实例显示同一张独立插图")
	_check.call(blade.card_name == "力量卷轴" and blade.category_icon.texture == Battle.Sprites.scaled("sword", 12)
		and blade.tooltip_text.contains("攻击牌") and blade.tooltip_text.contains("本次攻击 +3")
		and med.category_icon.texture == Battle.Sprites.scaled("heart", 12), "battle cards use category art with full text in the tooltip")
	_check.call(not panel.journal_note.visible and panel.confirm.disabled and blade.disabled, "no generic choice hint and inputs locked during PvE opening")
	main._skip_playback()
	_check.call(not panel.opening.visible and not panel.initiative.visible, "skipping the opening removes both names immediately")
	_press(panel.confirm, {"type": "submitScrollChoice", "side": "a", "instanceIds": []})
	med.pressed.emit()
	blade.pressed.emit()
	_check.call(panel.count_badge.visible and panel.count_badge.text == "2" and panel.confirm.accessibility_name == "出牌并提交", "multiselect count")
	_broadcast()
	_check.call(panel.hand.get_child(0) == blade and panel.hand.get_child(1) == med and med.button_pressed and blade.button_pressed, "rebroadcast preserves button identities and draft")
	state.lastEvents = [{"id": 2, "type": "narration", "text": "战斗中"}]
	_broadcast()
	actions.clear()
	panel.confirm.pressed.emit()
	_check.call(actions.is_empty() and panel.confirm.disabled, "locked confirmation cannot dispatch")
	_step()
	_press(panel.confirm, {"type": "submitScrollChoice", "side": "a", "instanceIds": ["med", "blade"]})
	med.pressed.emit()
	_check.call(not med.button_pressed and panel.count_badge.visible and panel.count_badge.text == "1" and panel.confirm.accessibility_name == "出牌并提交", "second click deselects")
	med.pressed.emit()
	state.viewerPlayableScrollIds.beforeAttackRoll = ["med"]
	_broadcast()
	_check.call(panel.hand.get_child_count() == 1 and panel.hand.get_child(0) == med, "withdraw only ineligible card")
	_press(panel.confirm, {"type": "submitScrollChoice", "side": "a", "instanceIds": ["med"]})

	battle.round = 2
	battle.attacker = "b"
	_broadcast()
	_check.call(panel.hand.get_child_count() == 2 and not med.button_pressed and panel.confirm.accessibility_name == "直接掷骰" and not panel.count_badge.visible, "defense timing and round change reset draft")
	med.pressed.emit()
	state.lastEvents = [{"id": 3, "type": "battleStarted"}]
	_broadcast()
	_check.call(panel.confirm.accessibility_name == "直接掷骰" and not panel.count_badge.visible and not med.button_pressed, "distinct battle with identical participants and round resets draft")
	main._skip_playback()
	battle.attacker = "a"
	state.players.player1.equipment = [{"kind": "warcasterPauldron", "instanceId": "armor"}]
	state.viewerPlayableScrollIds.beforeAttackRoll = []
	_broadcast()
	_check.call(panel.hand.get_child_count() == 0 and panel.confirm.accessibility_name == "直接掷骰" and not panel.count_badge.visible, "blocked attack timing permits empty submission only")
	_check.call(panel.beat_text.is_visible_in_tree() and panel.beat_text.text == "受魔战肩影响，攻击时无法使用卷轴", "攻击时说明魔战肩的卷轴限制")
	_broadcast()
	_check.call(panel.hand.get_child_count() == 0, "empty authority list survives rebroadcast")
	battle.attacker = "b"
	state.viewerPlayableScrollIds.beforeDefenseRoll = []
	_broadcast()
	_check.call(panel.beat_text.text == "本回合没有可用卷轴", "穿着魔战肩防守时保留普通空手提示")
	battle.attacker = "a"
	state.players.player1.equipment = []
	_broadcast()
	_check.call(panel.beat_text.text == "本回合没有可用卷轴", "未穿魔战肩攻击时保留普通空手提示")
	battle.enemyAffix = "vigorous"
	state.battleEnemy = {"name": "生命旺盛的诡异肉块", "maxHp": 107, "attack": 3, "defense": 4}
	state.viewerPlayableScrollIds.beforeAttackRoll = ["blade", "med", "elite"]
	_broadcast()
	_check.call(panel.hand.get_child_count() == 3 and panel.hand.get_child(2).tooltip_text.contains("【精英与首领限定】"), "authorized elite scroll shows localized keywords")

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
	_check.call(panel.beat_text.text == "已提交 · 等待白石选牌" and not panel.confirm.visible and panel.hand.get_child_count() == 0, "choice handoff removes own hand and submit")
	battle.choiceA = {"status": "pending"}
	_broadcast()
	_check.call(panel.confirm.accessibility_name == "直接掷骰" and not panel.count_badge.visible and not panel.hand.get_child(0).button_pressed, "same-round handoff clears previous draft")
	room.seat = "player3"
	state.erase("viewerPlayableScrollIds")
	_broadcast()
	_check.call(panel.round_label.text == "第 2 回合" and panel.beat_text.text == "等待青岚选牌", "spectator waits for named participant")
	_check.call(panel.hand.get_child_count() == 0 and not panel.confirm.is_visible_in_tree(), "spectator has no cards or submit even with legacy fixture")
	_check.call(panel.get_instance_id() == panel_id, "one mounted panel through choices, events and battles")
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
		_check.call(scenery._backdrop.texture == background and background.get_size() == Vector2(480, 270), "battle tile selects the native panorama for " + region)
	var slime := load("res://assets/battle/enemies/slime.png").get_image() as Image
	slime.resize(128, 112, Image.INTERPOLATE_NEAREST)
	_check.call(not panel.side_b.portrait.flip_h and panel.side_b.portrait.texture.get_image().get_data() == slime.get_data(), "slime uses the left-facing battle portrait at exactly 2x")
	for seat in 4:
		var original := load("res://assets/battle/travelers/seat_%d.png" % seat).get_image() as Image
		original.resize(160, 160, Image.INTERPOLATE_NEAREST)
		var texture := Battle.Sprites.battle_traveler(Battle.Palette.SEAT_COLORS[seat])
		_check.call(texture.get_image().get_data() == original.get_data(), "seat %d uses its authored right-facing portrait at 2x" % seat)
	_check.call(Battle.Sprites.battle_traveler(Color.WHITE) == Battle.Sprites.battle_traveler(Battle.Palette.SEAT_COLORS[0]), "unknown seat color uses the first traveler")
	_check.call(Battle.Sprites.battle_enemy("unknown").get_image().get_data() == Battle.Sprites.scaled("skull", 24).get_image().get_data()
		and Battle.Sprites.battle_enemy("unknown", true).get_image().get_data() == Battle.Sprites.scaled("crown", 24).get_image().get_data(), "missing battle art retains ordinary and boss fallbacks")
	_check_enemy_catalog(battle)
	for elite: String in ["razorbackAlpha", "mireHexer", "cliffOgre", "frostWraith", "watcherWyvern", "thunderRoc", "obsidianSentinel"]:
		battle.enemyId = elite
		_broadcast()
		_check_enemy_portrait(elite)
		if elite == "watcherWyvern":
			var silhouette := panel.side_b.portrait.texture.get_image().get_used_rect()
			_check.call(silhouette.size.x >= 200 and silhouette.size.y >= 148 and silhouette.end.y == 154
				and absf(silhouette.get_center().x - 112) <= 1, "gliding wyvern fills its battle width and retains the 11px native hover gap")
	battle.kind = "boss"
	battle.erase("tileIndex")
	var boss_regions := {"banditChief": "foothill", "frostFang": "mountainside", "dragon": "summit"}
	for boss: String in boss_regions:
		battle.enemyId = boss
		_broadcast()
		_check.call(scenery.region == boss_regions[boss], "boss without tile context retains the scenery for " + boss)
		if boss == "banditChief":
			_check_enemy_portrait(boss)
			_check.call(not panel.side_b.giant and not panel.duel.vertical and panel.side_a.anchor_right == 0.5,
				"山匪头目仍与旅者左右对峙")
		else:
			_check.call(panel.side_b.portrait.texture == Battle.Giants.PORTRAITS[boss] and panel.side_a.giant
				and panel.duel.vertical and scenery._backdrop.texture == Battle.Giants.FLOORS[boss],
				"仅高大首领切换近景、背身和专属地面 " + boss)
		var native := load("res://assets/battle/enemies/%s.png" % boss) as Texture2D
		var card := Battle.Sprites.boss(boss)
		_check.call(card.get_size() == native.get_size() and card.get_image().get_data() == native.get_image().get_data(), "boss card uses the complete native image at 1x for " + boss)
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	var front := panel.side_a._actor_slot.get_global_rect()
	var head := panel.side_b._actor_slot.get_global_rect()
	_check.call(head.end.y < front.position.y and head.get_center().x == front.get_center().x and head.size.x > 6.0 * front.size.x,
		"龙头和背身旅者沿中轴上下对峙，角跨度大于六倍旅者宽度")
	_check.call(scenery._backdrop.material.get_shader_parameter("overhead") and
		scenery._backdrop.material.get_shader_parameter("shadow_depth") > front.end.y - head.end.y, "龙头投影覆盖旅者站位")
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
		_check.call(art.size == fighter.portrait.texture.get_size() * Battle.Giants.unit(field.size) and art.position.y < 0
			and field.encloses(fighter.inspect_button.get_global_rect()) and field.encloses(hud) and not hud.intersects(art)
			and not hud.intersects(panel.get_node("%Cards").get_global_rect()), "龙角出画，点击范围与血条保持在场内 %s" % canvas)
	window.size = restore_size
	window.content_scale_mode = restore_mode
	state.map = original_map


func _check_enemy_catalog(battle: Dictionary) -> void:
	const FLYING := ["caveBats", "frostWraith", "thunderEagle", "thunderRoc", "watcherWyvern"]
	var entries: Dictionary = Battle.Catalog.load_catalog().enemies
	var images := {}
	for id: String in entries:
		var path := "res://assets/battle/enemies/%s.png" % id
		if not ResourceLoader.exists(path):
			_check.call(false, "缺少正式战斗立绘 " + id)
			continue
		var original := (load(path) as Texture2D).get_image()
		var signature := hash(original.get_data())
		var margin := original.get_height() - original.get_used_rect().end.y
		_check.call(not images.has(signature) and margin == (11 if id in FLYING else 2)
			and Battle.Sprites.enemy_portrait(id).get_image().get_data() == original.get_data(),
			"敌情页使用独立原图，落地和悬空余量正确 " + id)
		images[signature] = true
		battle.enemyId = id
		_broadcast()
		var texture := Battle.Sprites.battle_enemy(id)
		original.resize(original.get_width() * 2, original.get_height() * 2, Image.INTERPOLATE_NEAREST)
		_check.call(texture.get_image().get_data() == original.get_data() and panel.side_b.portrait.texture == texture
			and not panel.side_b.portrait.flip_h and panel.side_b._actor_slot.size == texture.get_size(),
			"战斗按两倍原生像素显示同一立绘 " + id)
	_check.call(images.size() == 21 and images.size() == entries.size(), "21 种敌人全部有独立贴图")


func _check_enemy_portrait(enemy: String) -> void:
	var image := (load("res://assets/battle/enemies/%s.png" % enemy) as Texture2D).get_image()
	_check.call(panel.side_b._actor_slot.size == Vector2(image.get_size() * 2) and panel.side_b.portrait.size == panel.side_b._actor_slot.size, "native portrait and its battle slot agree at 2x for " + enemy)
	image.resize(image.get_width() * 2, image.get_height() * 2, Image.INTERPOLATE_NEAREST)
	_check.call(not panel.side_b.portrait.flip_h and panel.side_b.portrait.texture.get_image().get_data() == image.get_data(), "battle presents the authored left-facing portrait at 2x for " + enemy)


func _test_status_icons() -> void:
	var art := {}
	var affixes: Dictionary = Battle.Catalog.load_catalog().eliteAffixes
	var button: Button
	for kind: String in affixes:
		panel._show_status({"enemyId": "slime", "enemyAffix": kind})
		var current := panel.side_b.status.get_node("affix") as Button
		var path := "res://assets/icons/affix_%s.png" % kind
		var signature := hash(current.icon.get_image().get_data())
		_check.call((button == null or current == button) and current.icon.resource_path == path
			and current.icon.get_size() == Vector2(16, 16) and not art.has(signature)
			and current.tooltip_text.contains(affixes[kind].name) and current.accessibility_name == current.tooltip_text,
			"词条在同一个按钮上同步更新图标、提示及读屏 " + kind)
		button = current
		art[signature] = true
	panel._show_status({"enemyId": "uncannyFlesh", "nextPlayerAttackPenalty": 3, "enemyAttacksPerformed": 2})
	var frost := panel.side_a.status.get_node("frost") as Button
	var countdown := panel.side_b.status.get_node("disintegrate") as Button
	for status: Button in [frost, countdown]:
		var signature := hash(status.icon.get_image().get_data())
		_check.call(status.icon.resource_path == "res://assets/icons/status_%s.png" % status.name
			and status.icon.get_size() == Vector2(16, 16) and not art.has(signature)
			and status.text == ("3" if status == frost else "2"), "状态图标与原计数同时显示 " + status.name)
		art[signature] = true
	_check.call(art.size() == 9 and not button.visible and button.icon == null and button.tooltip_text.is_empty(),
		"七个词条、两个状态互不重复，无词条时清除上场图标")
	panel._show_status({})
	_check.call(not panel.side_a.status.visible and not panel.side_b.status.visible and frost.icon == null and countdown.icon == null,
		"新战斗无状态时不保留霜冻与崩解")
	_check.call(Battle.Sprites.affix_icon("missing") == Battle.Sprites.scaled("star", 16)
		and Battle.Sprites.equipment_icon("missing") == Battle.Sprites.scaled("bag", 24),
		"未收录的词条和类别仍可显示通用图标")


func _test_reward_categories() -> void:
	var gear := {"sword": "weapon", "bloodthirstyBattleplate": "armor", "postRoadBoots": "shoes", "fateCoin": "accessory"}
	var scrolls := {"might": "sword", "guard": "shield", "fate": "d6", "anywhereDoor": "scroll", "firstAidBandage": "heart"}
	var entries := []
	for kind: String in gear:
		entries.append(Outcome.LootCards.item("equipment", kind, "战斗奖励"))
	for kind: String in scrolls:
		entries.append(Outcome.LootCards.item("scroll", kind, "战斗奖励"))
	outcome.loot.present(entries)
	var images := {}
	for i in entries.size():
		var slot := outcome.loot.get_child(i)
		var kind: String = entries[i].kind
		var texture: Texture2D
		var name: String
		if gear.has(kind):
			var category: String = gear[kind]
			name = "eq_" + category
			texture = Battle.Sprites.equipment_icon(category)
			_check.call(texture.resource_path == "res://assets/icons/%s.png" % name, "空槽保留分类图标 " + category)
			var icon := slot.get_node("Stage/Art/Icon") as TextureRect
			var light := slot.get_node("Stage/Art").get_child(0) as Outcome.LootCards.Light
			var rarity: String = ContentCatalog.equipment_info(kind).rarity
			_check.call(icon.texture == Outcome.ShopArt.icon(kind) and icon.size == Vector2(96, 96)
				and icon.texture_filter == Control.TEXTURE_FILTER_NEAREST and light != null
				and light.tint == Outcome.Palette.RARITY_LINE[rarity] and not light.wide,
				"装备领奖使用三倍专属图标和对应稀有度光效 " + kind)
		else:
			name = scrolls[kind]
			texture = slot.get_node("Stage/Art/Scroll").category_icon.texture
			_check.call(texture == Battle.Sprites.scaled(name, 24), "领奖与手牌角标一致 " + kind)
		var signature := hash(texture.get_image().get_data())
		_check.call(texture.get_size() == Vector2(24, 24) and not images.has(signature), "独立类别图标 " + name)
		images[signature] = true
	outcome.loot.clear()


func _test_attack_stance() -> void:
	var battle := _battle()
	battle.round = 2
	state.phase = {"kind": "battle", "battle": battle}
	state.lastEvents = [
		{"id": 4, "type": "battleStarted"},
		{"id": 5, "type": "initiativeRolled", "rollA": 2, "rollB": 4, "firstAttacker": "b"},
		{"id": 6, "type": "attackRolled", "side": "b", "dice": [2], "total": 2},
		{"id": 7, "type": "defenseRolled", "side": "a", "dice": [6], "total": 6},
		{"id": 8, "type": "battleRoundAdvanced", "fromRound": 1, "fromAttacker": "b", "round": 2, "attacker": "a"},
	]
	_broadcast()
	var a := panel.side_a
	var b := panel.side_b
	var rest_a := a._actor_slot.position
	var rest_b := b._actor_slot.position
	_check.call(not a.attack_ring_visible and not b.attack_ring_visible, "battle opening has no attacker ring")
	_step()
	var roll_ms: float = main.playback.queue.remaining_ms()
	main._process((roll_ms * Battle.Visual.ROLL_LAND_AT - 1.0) / 1000.0)
	_check.call(main.audio.event_audio._played_id != 5, "先攻骰落定前不播放落骰音效")
	_check.call(not a.attack_ring_visible and not b.attack_ring_visible and a._actor_slot.position == rest_a and b._actor_slot.position == rest_b, "both stand at rest one millisecond before initiative lands")
	_check.call(a.inspect_button.tooltip_text == a.actor_name and b.inspect_button.accessibility_description == b.actor_name, "portraits identify both combatants without disclosing initiative early")
	main._process(0.001)
	var landing: AudioStreamPlayback = main.audio.event_audio.get_stream_playback()
	_check.call(landing != null and main.audio.event_audio.stream == main.audio.event_audio.LAND
		and main.audio.event_audio._played_id == 5, "先攻骰揭晓时播放落骰音效")
	_broadcast()
	_check.call(main.audio.event_audio.get_stream_playback() == landing, "重复广播不重播落骰音效")
	_check.call(b.is_attacking and b.attack_ring_visible and not a.is_attacking and not a.attack_ring_visible and panel.initiative.text == b.actor_name + "先攻", "initiative landing reveals the first attacker and its ring together")
	_check.call(a._actor_slot.position == rest_a and b._actor_slot.position == rest_b + Vector2(-5, 0), "only the first attacker steps toward the center")
	_step()
	_step()
	_check.call(not panel.duel.visible, "right-to-left duel waits for defense landing")
	main._process(0.25)
	_check.call(panel.duel.visible and panel.duel.text == "6 « 2", "left guard stays on the left when the right attacker rolls")
	_step()
	_check.call(a.attack_ring_visible and not b.attack_ring_visible, "round advance immediately passes the ring to the new attacker")
	main._process(0.15)
	_check.call(a.portrait.position.y == -5 and b.portrait.position.y == -5, "both combatants reach the hop apex halfway through handover")
	var mid_a := a._actor_slot.position
	var mid_b := b._actor_slot.position
	_check.call(mid_a.x > rest_a.x and mid_a.x < rest_a.x + 5 and mid_b.x > rest_b.x - 5 and mid_b.x < rest_b.x, "both grounded stances travel during the hop")
	_broadcast()
	_check.call(a._actor_slot.position == mid_a and b._actor_slot.position == mid_b and a.portrait.position.y == -5 and b.portrait.position.y == -5, "repeat broadcast preserves hop progress")
	main._skip_playback()
	_check.call(a.attack_ring_visible and not b.attack_ring_visible and a._actor_slot.position == rest_a + Vector2(5, 0) and b._actor_slot.position == rest_b, "skip settles both stances on the authoritative side")
	_check.call(a.portrait.position == Vector2.ZERO and b.portrait.position == Vector2.ZERO and not main.audio.event_audio.playing, "skipped hop lands immediately and silently")


func _test_visuals() -> void:
	var battle := _battle()
	battle.merge({"round": 2, "attacker": "b", "enemyAffix": "venomous", "nextPlayerAttackPenalty": 2, "enemyAttacksPerformed": 2}, true)
	battle.log.push_front("一席先前收到的日志")
	state.phase = {"kind": "battle", "battle": battle}
	state.viewerPlayableScrollIds = {"beforeAttackRoll": ["blade", "med", "elite"], "beforeDefenseRoll": ["med", "shield"]}
	state.battleEnemy = {"name": "淬毒的诡异肉块", "maxHp": 102, "attack": 3, "defense": 4}
	state.lastEvents = [
		{"id": 10, "type": "battleStarted"},
		{"id": 11, "type": "attackRolled", "side": "b", "sides": 8, "dice": [7], "total": 10},
		{"id": 12, "type": "attackRolled", "side": "a", "sides": 20, "dice": [17, 2], "base": 5, "flatBonus": -2, "total": 22},
		{"id": 13, "type": "defenseRolled", "side": "b", "sides": 6, "dice": [3], "total": 7},
		{"id": 14, "type": "battleHealed", "targetSide": "a", "amount": 2, "hpBefore": 14, "hpAfter": 16},
		{"id": 15, "type": "battleDamage", "targetSide": "b", "amount": 4, "hpBefore": 9, "hpAfter": 5},
		{"id": 16, "type": "battleRoundAdvanced", "fromRound": 1, "fromAttacker": "a"},
	]
	_broadcast()
	_check.call(panel.opening.visible and panel.opening.name_a.text == "青岚" and panel.opening.name_b.text == "淬毒的诡异肉块",
		"入场显示双方完整姓名和怪物词条")
	_check.call(panel.opening.name_a.get_theme_color("font_color") == Color(state.players.player1.color).lightened(0.38)
		and panel.opening.name_b.get_theme_color("font_color") == panel.Palette.ENEMY_NAME.lightened(0.38), "敌我按阵营着色")
	_check.call(panel.confirm.size == Vector2(76, 76) and panel.confirm.text.is_empty() and panel.beat_text.get_theme_font_size("font_size") == 12, "方形图标操作键")
	_check.call(not panel.initiative.visible and not panel.round_label.visible and panel.round_label.text == "第 1 回合" and not panel.confirm.visible,
		"入场不显示常驻标题、未来回合或预选操作")
	_check.call(panel.side_a.bar.value == 14 and panel.side_b.bar.value == 9 and panel.side_b.bar.max_value == 102, "pending HP on both sides, affixed maximum")
	_check.call(panel.side_a.status.get_node("frost").tooltip_text == "霜冻侵蚀 · 下一次攻击 -2" and panel.side_b.status.get_node("disintegrate").tooltip_text.contains("崩解倒计时 2 / 3 次攻击"), "frost and flesh countdown")
	var affix_button: Button = panel.side_b.status.get_node("affix")
	_check.call(affix_button.tooltip_text.contains("R · 怪物词条 · 淬毒的") and affix_button.tooltip_text.contains("【无视防御】") and affix_button.tooltip_text.contains("额外造成 1 点伤害"), "affix rarity, name, keyword, description")
	_check.call(panel.log_text.text.is_empty() and panel.log_text.get_parent() is ScrollContainer, "new battle with queued rolls does not disclose the settled log")
	affix_button.grab_focus()
	_check.call(panel.side_b.status_hint.visible and panel.side_b.status_hint.text == affix_button.tooltip_text, "keyboard focus reveals the full affix description")
	var processing: bool = main.is_processing()
	main.set_process(false)
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	main.set_process(processing)
	click_button(panel.side_b.inspect_button)
	var inspect = main.inspect_overlay
	var traits := PackedStringArray()
	for label: Label in inspect.get_node("%EnemyEntries").find_children("*", "Label", true, false):
		if label.is_visible_in_tree():
			traits.append(label.text)
	_check.call(inspect.is_visible_in_tree() and inspect.title.text == "淬毒的诡异肉块" and inspect._stats.info.attack == 3 and inspect._stats.info.defense == 4
		and "\n".join(traits).contains("崩解") and "\n".join(traits).contains("无视防御"), "portrait opens authoritative elite stats, abilities and affix")
	var affix_card: PanelContainer = inspect.get_node("%EnemyEntries").get_child(1)
	_check.call(affix_card.find_children("*", "TextureRect", true, false)[0].texture == affix_button.icon,
		"战斗和敌情页展示同一词条图标")
	_check.call(affix_card.get_theme_stylebox("panel").border_color == panel.Palette.RARITY_LINE.R
		and traits.has("淬毒的 · R") and "\n".join(traits).contains(ContentCatalog.keyword_info("ignoreDefense").rule), "identified affix card carries its rarity border and complete keyword rule")
	_step()
	_broadcast()
	_check.call(panel.side_a.actor_name == "青岚" and panel.side_a.is_attacking and not panel.side_b.is_attacking
		and panel.side_a.inspect_button.tooltip_text == "青岚 · 攻击方" and panel.side_a.inspect_button.accessibility_description == "青岚 · 攻击方"
		and panel.side_b.inspect_button.tooltip_text == "淬毒的诡异肉块 · 防守方" and panel.side_b.inspect_button.accessibility_description == "淬毒的诡异肉块 · 防守方", "portrait descriptions match the names and roles")
	_check.call(inspect.is_visible_in_tree() and main.playback.queue.current_event().id == 11, "battle detail remains open across event and room refresh")
	inspect.close_button.pressed.emit()
	_check.call(panel.is_visible_in_tree() and not inspect.visible and main.playback.queue.current_event().id == 11, "closing resumes interaction at the same event")
	_check.call(panel.side_a.total.text == "—" and panel.side_b.total.text == "—", "side mismatch never assigns opponent's roll")
	main.playback_speed.button_pressed = true
	_check.call(main.get_node("/root/GameClient").load_fast_playback() and main.playback_speed.text == "2×", "battle speed saved in the existing profile")
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	main.get_viewport().push_input(space, true)
	main._process(0.32)
	space.pressed = false
	main.get_viewport().push_input(space, true)
	main.playback_speed.button_pressed = false
	_check.call(main.playback.queue.current_event().id == 12 and main.playback.queue.progress() == 0.0
		and not main.get_node("/root/GameClient").load_fast_playback(), "2× 按住空格不叠加，排队中的 640ms 骰子用 320ms 落定")
	_check.call(panel.side_a.roll.text == "掷骰中…", "attacker tosses before showing the result")
	space.pressed = true
	main.get_viewport().push_input(space, true)
	main._process(0.010)
	main.get_window().focus_exited.emit()
	main._process(0.010)
	_check.call(is_equal_approx(main.playback.queue.progress(), 30.0 / 640.0)
		and not main.playback_speed.button_pressed, "窗口失焦释放空格加速，保留原倍速偏好")
	main.get_viewport().push_input(space, true)
	main._process(0.087)
	_check.call(main.audio.event_audio._played_id != 12 and not panel.side_a.total.visible, "两倍速下落骰前仍隐藏点数并保持安静")
	main._process(0.001)
	_check.call(main.audio.event_audio._played_id == 12 and main.audio.event_audio.stream == main.audio.event_audio.LAND
		and panel.side_a.total.visible and panel.side_a.total.text == "22", "两倍速下落骰音效与攻击点数同步")
	main._process(0.022)
	_check.call(main.audio.map_music.values().all(func(track): return track.pitch_scale == 1.0) and AudioServer.playback_speed_scale == 1.0,
		"按住空格只加速战斗演出，音乐音高与音频时钟保持原速")
	space.pressed = false
	main.get_viewport().push_input(space, true)
	_check.call(is_equal_approx(main.playback.queue.progress(), 250.0 / 640.0) and not main.playback_speed.button_pressed and not main.inputs.space_fast, "holding space temporarily doubles battle speed")
	_check.call(panel.side_a.roll.text == "攻击 · D20" and panel.side_a.total.text == "22" and panel.side_b.total.text == "—", "arena shows the attack role and total before the defense")
	_check.call(panel.log_text.text.contains("攻击 D20 · 基础 5 + 骰 17 + 2 − 修正 2 = 22") and not panel.log_text.text.contains("防御 D6"), "revealed roll arithmetic stays in the log without revealing the defense")
	_step()
	main._process(0.25)
	_check.call(panel.side_b.roll.text == "防御 · D6" and panel.side_b.total.text == "7" and panel.log_text.text.contains("防御 D6 · 骰 3 · 合计 7"), "legacy rolls show only supplied terms and total")
	_step()
	_check.call(panel.side_a.change.text == "+2" and panel.side_a.bar.value == 14 and panel.side_a.health.text.begins_with("16 /") and panel.side_a.hp_trail.visible and not panel.side_b.change.visible, "healing highlights target")
	_step()
	_check.call(panel.side_b.change.text == "−4" and panel.side_b.bar.value == 5 and not panel.side_a.change.visible, "damage highlights target")
	_check.call(panel.log_text.text.contains("攻 22 对 防 7 · 实际伤害 4") and not panel.log_text.text.contains("防 7 = 4"), "modified damage reports the actual result without manufacturing a subtraction")
	_check.call(panel.duel.text == "命中" and panel.side_b.hp_trail.visible and panel.beat_text.text.is_empty(), "paired damage highlights the hit on the field")
	var preview := panel.log_preview
	var journal_toggle := panel.log_button
	_check.call(preview.is_visible_in_tree() and preview.text == panel.log_text.text.get_slice("\n", 0)
		and not preview.text.contains("\n") and not panel.log_text.is_visible_in_tree(), "默认只显示最近一次结算")
	journal_toggle.button_pressed = true
	_check.call(panel.log_text.is_visible_in_tree() and not preview.visible, "journal expands to full scrollback")
	journal_toggle.button_pressed = false
	var trail_width := panel.side_b.hp_trail.size.x
	var attacker_feet := panel.side_a._actor_slot.position
	main._process(0.14)
	_check.call(panel.side_a._actor_slot.position == attacker_feet and panel.side_a.portrait.position == Vector2(20, -4) and panel.side_b.portrait.position == Vector2(12, 0), "lunge and recoil add to the grounded stance")
	main._process(0.29)
	_check.call(panel.side_b.hp_trail.size.x < trail_width and panel.side_b.change.modulate.a < 1.0, "trail shrinks and damage fades before the event ends")
	var log_at_impact := panel.log_text.text
	main._process(0.02)
	_check.call(log_at_impact.contains("9 → 5") and log_at_impact == panel.log_text.text, "the log records each visible hit once")
	_step()
	_check.call(not panel.initiative.visible, "initiative leaves the header after round one")
	_check.call(panel.round_label.text == "第 2 回合" and panel.side_b.is_attacking and panel.side_b.inspect_button.tooltip_text == "淬毒的诡异肉块 · 攻击方" and panel.side_a.total.text == "—", "round advance swaps roles and clears dice")
	_check.call(panel.confirm.visible and panel.confirm.disabled, "decision visible but locked until presentation finishes")
	_step()
	_check.call(panel.side_a.portrait.position == Vector2.ZERO and panel.side_b.portrait.position == Vector2.ZERO
		and panel.side_b.attack_ring_visible and not panel.side_a.attack_ring_visible and panel.side_a._actor_slot.position == attacker_feet - Vector2(5, 0), "natural handover settles the new attacker and returns the defender to rest")
	_check.call(not panel.confirm.disabled and not main.playback.is_playing(), "input restored after natural completion")
	_check.call(panel.log_text.text.contains("攻 22 对 防 7") and panel.log_text.text.contains("遭遇诡异肉块"), "after playback the log retains the calculations and the server's original notes")
	state.lastEvents = [{"id": 17, "type": "attackRolled", "side": "b", "sides": 6, "base": 4, "flatBonus": 1, "dice": [4], "total": 9}]
	_broadcast()
	_check.call(not panel.log_text.text.contains("基础 4 + 骰 4"), "queued roll is held until landing")
	state.lastEvents = []
	room.seat = "player2"
	battle.log = ["二席当前收到的日志"]
	_broadcast()
	_check.call(panel.log_text.text.contains("攻击 D20 · 基础 5 + 骰 17 + 2 − 修正 2 = 22")
		and panel.log_text.text.contains("基础 4 + 骰 4 + 修正 1 = 9") and panel.log_text.text.contains("二席当前收到的日志")
		and not panel.log_text.text.contains("一席先前收到的日志"), "empty-event seat handoff drains only public beats and replaces the previous seat's notes")
	room.seat = "player1"
	_broadcast()


func _test_ending(equipment_first: bool) -> void:
	var equipment_frame: StyleBox
	var battle := _battle()
	battle.enemyAffix = "vigorous"
	state.phase = {"kind": "battle", "battle": battle}
	state.viewerPlayableScrollIds = {"beforeAttackRoll": ["blade", "med", "elite"], "beforeDefenseRoll": ["med", "shield"]}
	state.battleEnemy = {"name": "生命旺盛的诡异肉块", "maxHp": 107, "attack": 3, "defense": 4}
	state.lastEvents = [{"id": 20, "type": "battleStarted"}]
	_broadcast()
	main._skip_playback()
	_check.call(not panel.log_text.text.contains("攻击 D20") and not panel.log_text.text.contains("二席当前收到的日志"), "a fresh battle begins with its own log")
	var old_panel_id := panel.get_instance_id()
	var notice := {"playerId": "player1", "enemyName": "生命旺盛的诡异肉块", "elite": true,
		"revealAfterEventId": 24, "rewards": [
			{"source": "affix", "name": "力量卷轴", "publicName": "一张卷轴", "resourceType": "scroll"},
			{"source": "battle", "name": "12 金币", "publicName": "12 金币", "resourceType": "gold"},
		]}
	if equipment_first:
		state.players.player1.equipment = [
			{"instanceId": "old", "kind": "borderLeather"}, {"instanceId": "sword", "kind": "blackIronGreatsword"},
		]
		state.phase = {"kind": "equipmentChoice", "choice": {
			"playerId": "player1", "offered": {"instanceId": "new", "kind": "bloodthirstyBattleplate"},
			"source": "reward", "revealAfterEventId": 21, "resume": {"kind": "showPveReward", "notice": notice},
		}}
	else:
		state.phase = {"kind": "pveReward", "notice": notice}
	state.erase("battleEnemy")
	state.erase("viewerPlayableScrollIds")
	state.lastEvents = [
		{"id": 21, "type": "attackRolled", "side": "a", "sides": 20, "dice": [19], "total": 23},
		{"id": 22, "type": "battleDamage", "targetSide": "b", "amount": 5, "hpBefore": 5, "hpAfter": 0},
		{"id": 23, "type": "battleEnded"},
		{"id": 24, "type": "scrollGranted", "playerId": "player1", "instanceId": "prize"},
		{"id": 25, "type": "narration", "text": "领取奖励"},
	]
	_broadcast()
	_check.call(panel.is_visible_in_tree() and panel.get_instance_id() == old_panel_id and not outcome.visible, "end broadcast keeps existing battle in front")
	_check.call(not panel.journal_note.visible and not panel.confirm.visible and not panel.hand.visible, "no input during killing blow")
	_check.call(panel.side_b.health.text.contains("5 / 107") and panel.side_b.actor_name == "生命旺盛的诡异肉块", "terminal broadcast retains authoritative enemy")
	state.lastEvents = []
	_broadcast()
	_step()
	_check.call(panel.side_b.health.text.contains("0 / 107") and panel.side_b.change.text == "−5" and panel.side_a.total.text == "23" and panel.log_text.text.contains("攻击 D20 · 骰 19 · 合计 23"), "lethal HP, damage and dice survive later empty broadcast")
	_check.call(not panel.side_a.attack_ring_visible and not panel.side_b.attack_ring_visible, "lethal damage removes both rings on impact")
	_step()
	_check.call(main.playback.queue.current_event().type == "battleEnded" and panel.visible and not outcome.visible, "battleEnded still owns overlay even with earlier reveal boundary")
	if equipment_first:
		main._skip_playback()
		_check.call(not panel.visible and outcome.is_visible_in_tree() and not main.playback.is_playing(), "in-battle skip opens equipment exit")
		_test_equipment_options()
		equipment_frame = outcome.get_theme_stylebox("panel")
		notice.statGrowth = true
		notice.rewards.append({"source": "boss", "name": "铁匠围裙", "publicName": "铁匠围裙", "resourceType": "equipment"})
		state.phase = {"kind": "pveReward", "notice": notice}
		state.lastEvents = []
		_broadcast()
		_check.call(outcome.kicker.text == "首领战胜利" and outcome.options.get_child(0).text == "收下奖励并选择成长", "equipment resumes boss reward with growth")
		_check.call(outcome.loot.get_child(2).get_node("Stage/Art/Icon").texture == Outcome.ShopArt.icon("blacksmithsApron"),
			"首领战利品按装备名称显示铁匠围裙原图")
	else:
		_step()
		_check.call(not panel.visible and not outcome.visible and not main.overlay_host.visible and main.playback.is_playing() and main.playback_speed.is_visible_in_tree(), "reward boundary still playing after battle exits")
		_step()
		_check.call(outcome.is_visible_in_tree() and main.playback.is_playing() and outcome.options.get_child(0).disabled, "later narration runs inside revealed reward")
		main._skip_playback()
		_check.call(outcome.kicker.text == "精英战胜利" and outcome.options.get_child(0).text == "收下奖励", "elite reward and ordinary acknowledgement")
	_check.call(main.playback.lingering_battle_enemy.is_empty(), "enemy memory released with battle")
	var first_card := outcome.loot.get_child(0)
	_check.call(outcome.get_theme_stylebox("panel") is StyleBoxEmpty, "victory backdrop is visible through the reward overlay")
	_check.call(outcome.loot.get_children().all(func(slot: Control) -> bool:
		return slot is VBoxContainer and slot.find_children("*", "PanelContainer", true, false).is_empty()),
		"战利品直接展示道具，不再套额外的面板")
	_check.call(outcome.title.text == "青岚击败了生命旺盛的诡异肉块" and outcome.loot.is_visible_in_tree()
		and outcome.loot.get_child_count() == notice.rewards.size() and outcome.loot.columns == notice.rewards.size(), "owner sees every reward card")
	_check.call(first_card.find_child("CardName", true, false).text == "力量卷轴"
		and outcome.loot.get_child(1).find_child("CardName", true, false).text == "+12 金币", "owner sees card and gold faces")
	var face := first_card.get_node("Stage/Art/Scroll") as ScrollCard
	_check.call(face.art.texture == Battle.Sprites.scroll_art("might", "attack")
		and face.category_icon.texture == Battle.Sprites.scroll_badge(ContentCatalog.scroll_info("might"))
		and face.face.size == ScrollCard.CARD_SIZE * 2 and face.disabled and face.focus_mode == Control.FOCUS_NONE,
		"战利品展示原生卡面与分类角标，放大两倍且不能点击使用")
	_check.call(not main.router.info.is_visible_in_tree() and not main.board.summary.is_visible_in_tree() and not main.roster.hand_list.visible
		and not outcome.body_scroll.is_ancestor_of(outcome.options), "透明领奖层收起下层的阶段提示，确认按钮在滚动区外")
	_check.call(not first_card.tooltip_text.is_empty(), "owner card contains its catalog effect")
	var ack: Button = outcome.options.get_child(0)
	_broadcast()
	_check.call(outcome.options.get_child(0) == ack and outcome.loot.get_child(0) == first_card, "reward faces and confirm survive repeat roomState")
	_press(ack, {"type": "acknowledgePveReward"})
	room.seat = "player3"
	_broadcast()
	_check.call(outcome.waiting.is_visible_in_tree() and outcome.waiting.text == "等待青岚确认奖励" and outcome.options.get_child_count() == 0, "spectator reward is read-only")
	var back := outcome.loot.get_child(0)
	var hidden_face := back.get_node("Stage/Art/Scroll") as ScrollCard
	_check.call(hidden_face.name_label.text == "一张卷轴" and hidden_face.back_mark.visible and back.tooltip_text.is_empty()
		and hidden_face.art.texture == null and hidden_face.category_icon.texture == null
		and back.accessibility_description.is_empty() and back.get_node("Source").text == "词条额外奖励",
		"spectator card uses public name and conceals art, rarity and effect")
	room.seat = "player1"
	state.lastEvents = []
	if notice.get("statGrowth", false):
		state.phase = {"kind": "statGrowthChoice", "choice": {"playerId": "player1", "stageId": "foothill"}}
		_broadcast()
		_check.call(outcome.is_visible_in_tree() and outcome.title.text == "青岚的永久成长" and main.router.guidance.text.contains("永久成长")
			and not outcome.loot.is_visible_in_tree() and outcome.details.is_visible_in_tree() and outcome.options.get_child_count() == 3, "boss acknowledgement restores growth choices")
		_check.call(equipment_frame is StyleBoxEmpty and outcome.get_theme_stylebox("panel") is StyleBoxTexture,
			"装备取舍和领奖均为透明背景，进入永久成长时恢复普通面板")
	else:
		state.phase = {"kind": "turnComplete"}
		_broadcast()
		_check.call(not main.overlay_host.visible and main.router.end_turn.is_visible_in_tree() and not main.router.end_turn.disabled, "acknowledged ordinary reward returns to board actions")


func _test_equipment_options() -> void:
	var offered := outcome.loot.get_child(1)
	_check.call(outcome.title.text.contains("青岚获得了嗜血战甲") and offered.get_node("Source").text.contains("SR · 防具")
		and offered.get_node("Note").text.contains("【无视防御】") and offered.get_node("Note").text.contains("防御骰上限 +1"),
		"new item details from catalog")
	_check.call(outcome.loot.get_child_count() == 2 and outcome.loot.get_child(0).find_child("CardName", true, false).text == "边境皮甲"
		and offered.get_node("Stage/Art/Icon").texture == Outcome.ShopArt.icon("bloodthirstyBattleplate")
		and outcome.options.columns == 2, "新旧装备并排对照，仅列出同类可替换装备")
	_check.call(outcome.options.get_child_count() == 2, "only same-category equipment plus decline")
	var replace: Button = outcome.options.get_child(0)
	var decline: Button = outcome.options.get_child(1)
	_check.call(replace.text == "替换边境皮甲" and replace.icon == Outcome.ShopArt.icon("borderLeather")
		and decline.text == "放弃新装备" and decline.accessibility_description.contains("+80 金币")
		and replace.accessibility_description.contains("防御"), "装备取舍显示独立图标、回收额和属性变化")
	state.lastEvents = [{"id": 26, "type": "narration", "text": "获得装备"}]
	_broadcast()
	_broadcast()
	_check.call(outcome.options.get_child(0) == replace and outcome.options.get_child(1) == decline and replace.disabled and decline.disabled, "equipment buttons reused and playback-locked")
	actions.clear()
	replace.pressed.emit()
	decline.pressed.emit()
	_check.call(actions.is_empty(), "locked equipment actions cannot dispatch")
	main._skip_playback()
	_press(replace, {"type": "chooseEquipment", "replaceInstanceId": "old"})
	_press(decline, {"type": "chooseEquipment"})
	state.phase.choice.offered.instanceId = "another"
	_broadcast()
	_check.call(outcome.options.get_child(0) != replace, "distinct offered item starts new choice instance")
	room.seat = "player2"
	_broadcast()
	_check.call(outcome.waiting.text == "等待青岚选择装备……" and outcome.waiting.is_visible_in_tree() and outcome.options.get_child_count() == 0, "other seat sees equipment decision read-only")
	room.seat = "player1"


func _test_restart() -> void:
	state.phase = {"kind": "battle", "battle": _battle()}
	state.viewerPlayableScrollIds = {"beforeAttackRoll": ["blade", "med"], "beforeDefenseRoll": ["med", "shield"]}
	state.battleEnemy = {"name": "旧敌人", "maxHp": 25}
	state.lastEvents = [{"id": 99, "type": "narration", "text": "旧局旁白"}]
	_broadcast()
	_check.call(main.router.message.text == "旧局旁白", "old caption exists before restart")
	state.phase = {"kind": "awaitingRoll"}
	state.viewerPlayableScrollIds = {"map": []}
	state.erase("battleEnemy")
	state.lastEvents = [{"id": 1, "type": "turnStarted"}]
	_broadcast()
	_check.call(main.playback.is_playing() and main.router.message.text == state.message.text, "ID rollback clears stale caption before new presentation")
	_check.call(main.playback.lingering_battle_enemy.is_empty() and not main.overlay_host.visible, "restart clears old combat presentation")
	state.phase = {"kind": "battle", "battle": _battle()}
	state.viewerPlayableScrollIds = {"beforeAttackRoll": ["blade", "med"], "beforeDefenseRoll": ["med", "shield"]}
	state.battleEnemy = {"name": "重开后的敌人", "maxHp": 100}
	_broadcast()
	_check.call(not main.playback.lingering_battle_enemy.is_empty(), "next game has its own enemy")
	main.get_node("/root/GameClient").room_closed.emit("关闭")
	_check.call(main.playback.lingering_battle_enemy.is_empty() and not panel.visible and not main.overlay_host.visible, "leaving the room resets enemy and overlay")


func _test_skip_damage() -> void:
	state.phase = {"kind": "battle", "battle": _battle()}
	state.phase.battle.log.push_front("先攻 3 : 2，青岚先攻。")
	state.viewerPlayableScrollIds = {"beforeAttackRoll": [], "beforeDefenseRoll": []}
	state.lastEvents = [
		{"id": 47, "type": "initiativeRolled", "rollA": 3, "rollB": 2, "firstAttacker": "a"},
		{"id": 48, "type": "attackRolled", "side": "a", "sides": 6, "base": 5, "dice": [3], "total": 8},
		{"id": 49, "type": "defenseRolled", "side": "b", "sides": 6, "base": 0, "dice": [2], "total": 2},
		{"id": 50, "type": "battleDamage", "targetSide": "b", "amount": 6, "hpBefore": 12, "hpAfter": 6},
		{"id": 51, "type": "battleDamage", "targetSide": "a", "amount": 1, "hpBefore": 17, "hpAfter": 16},
	]
	_broadcast()
	main._skip_playback()
	_check.call(not main.audio.event_audio.playing and not panel.confirm.disabled, "skip before die lands stays quiet and unlocks the choice")
	_check.call(panel.log_text.text.count("基础 5 + 骰 3 = 8") == 1 and panel.log_text.text.contains("遭遇诡异肉块"), "skip reveals the pending roll and keeps the authoritative log")
	_check.call(panel.log_text.text.count("先攻 3 : 2") == 1 and panel.log_text.text.count("攻 8 − 防 2 = 6") == 1 and panel.log_text.text.contains("青岚 · 实际伤害 1 · 生命 17 → 16"), "skipped initiative is recorded once and a second direct hit cannot reuse an attack calculation")
	_broadcast()
	_check.call(panel.log_text.text.count("基础 5 + 骰 3 = 8") == 1, "resending a skipped roll does not duplicate it")
	state.lastEvents = [{"id": 52, "type": "scrollConsumed", "playerId": "player1", "kind": "might"}]
	_broadcast()
	var cast_audio: AudioStreamPlayback = main.audio.event_audio.get_stream_playback()
	_check.call(panel.side_a.cast.visible and panel.side_a.cast_name.text == "力量卷轴"
		and panel.side_a.cast_icon.texture == Battle.Sprites.scroll_badge(ContentCatalog.scroll_info("might"))
		and not panel.side_b.cast.visible and main.audio.event_audio.stream == main.audio.event_audio.CAST, "the caster reveals the public card and plays the cast cue")
	main._process(0.21)
	var cast_position := panel.side_a.cast.position
	_broadcast()
	_check.call(panel.side_a.cast.position == cast_position and main.audio.event_audio.get_stream_playback() == cast_audio, "repeat cast broadcast preserves the animation and sound")
	main._skip_playback()
	_check.call(not panel.side_a.cast.visible and panel.side_a.cast_icon.texture == null and not main.audio.event_audio.playing, "skip clears casting immediately")
	var notice := {"playerId": "player1", "enemyName": "史莱姆", "elite": false, "rewards": [], "revealAfterEventId": 55}
	state.phase = {"kind": "pveReward", "notice": notice}
	state.lastEvents = [
		{"id": 53, "type": "battleDamage", "targetSide": "b", "amount": 5, "hpBefore": 2, "hpAfter": 0},
		{"id": 54, "type": "battleEnded", "outcome": "playerWon"},
		{"id": 55, "type": "narration", "text": "领取战利品"},
	]
	_broadcast()
	_check.call(panel.visible and panel.side_b.change.text == "−5" and panel.side_b.bar.value == 0 and main.audio.event_audio.stream == main.audio.event_audio.IMPACT, "terminal hit shows full damage and zero HP with impact")
	_check.call(panel.side_b.portrait.material == panel.side_b.flash and panel.duel.text == "击倒" and not panel.journal.hit.paired, "直伤击倒不借用上一组攻防骰")
	var hit_audio: AudioStreamPlayback = main.audio.event_audio.get_stream_playback()
	main._process(0.08)
	_broadcast()
	_check.call(panel.side_b.portrait.material == null and main.audio.event_audio.get_stream_playback() == hit_audio, "repeat damage after the flash does not replay the flash or sound")
	main._skip_playback()
	_broadcast()
	_check.call(not main.audio.event_audio.playing and main.audio.event_audio.stream == main.audio.event_audio.IMPACT and not panel.visible, "skipping lethal impact stops the sound and suppresses queued victory even on duplicate")
	_check.call(outcome.visible and not outcome.options.get_child(0).disabled and outcome.details.is_visible_in_tree()
		and outcome.details.text == "本场没有战利品。" and outcome.loot.get_child_count() == 0, "empty reward has a visible message and can be acknowledged after skip")


func _test_many_rewards() -> void:
	var rewards := [
		{"resourceType": "gold", "source": "battle", "name": "25 金币", "publicName": "25 金币"},
		{"resourceType": "gold", "source": "affix", "name": "5 金币", "publicName": "5 金币"},
	]
	var long_name := "名字特别长的未知卷轴仍需保留在奖励卡面上"
	for i in 6:
		rewards.append({"resourceType": "scroll", "source": "blessing", "name": long_name, "publicName": "一张卷轴"})
	state.phase = {"kind": "pveReward", "notice": {"playerId": "player1", "enemyName": "山匪",
		"revealAfterEventId": 55, "rewards": rewards}}
	state.lastEvents = [
		{"id": 56, "type": "goldChanged", "reason": "pveReward", "playerId": "player1", "from": 50, "to": 75},
		{"id": 57, "type": "goldChanged", "reason": "pveReward", "playerId": "player1", "from": 75, "to": 80},
	]
	_broadcast()
	_check.call(outcome.loot.get_child(0).tooltip_text == "50 → 75" and outcome.loot.get_child(1).tooltip_text.is_empty(), "balances follow their authoritative gold events")
	var first := outcome.loot.get_child(0)
	actions.clear()
	for down in [true, false]:
		var escape := InputEventKey.new()
		escape.keycode = KEY_ESCAPE
		escape.pressed = down
		main.get_viewport().push_input(escape, true)
	_check.call(outcome.loot.get_child(0) == first and first.modulate.a == 1.0 and outcome.loot.get_child(7).modulate.a == 1.0
		and outcome.visible and not main.playback.is_playing() and actions.is_empty(),
		"Esc 结束多件奖励进场，不重建奖励或代为领取")
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	var ack: Button = outcome.options.get_child(0)
	var position := ack.global_position
	var caption: Label = outcome.loot.get_child(7).find_child("CardName", true, false)
	_check.call(outcome.loot.get_child_count() == 8 and outcome.body_scroll.get_v_scroll_bar().visible
		and caption.text == long_name and caption.get_line_count() > 1
		and not caption.get_global_rect().intersects(outcome.loot.get_child(7).get_node("Source").get_global_rect()), "large hauls scroll and long names wrap")
	_check.call(outcome.loot.get_child(1).tooltip_text == "75 → 80", "skip shows the correct second gold balance")
	var key := InputEventKey.new()
	key.keycode = KEY_PAGEDOWN
	key.pressed = true
	main.get_viewport().push_input(key, true)
	await main.get_tree().process_frame
	_check.call(outcome.body_scroll.scroll_vertical > 0, "多件奖励可用 Page Down 翻看下一行")
	key.keycode = KEY_PAGEUP
	main.get_viewport().push_input(key, true)
	await main.get_tree().process_frame
	_check.call(outcome.body_scroll.scroll_vertical == 0 and ack.global_position == position and outcome.get_global_rect().encloses(ack.get_global_rect()), "claim remains accessible while inspecting later reward rows")
	outcome.minimize.pressed.emit()
	_check.call(not outcome.is_visible_in_tree() and main.roster.hand_list.is_visible_in_tree() and main.router.restore.is_visible_in_tree(), "minimize returns to the board without claiming rewards")
	main.router.restore.pressed.emit()
	_check.call(outcome.is_visible_in_tree() and outcome.options.get_child(0) == ack, "restoring the haul preserves the claim action")
	_press(ack, {"type": "acknowledgePveReward"})


func _test_pointer_input() -> void:
	state.phase = {"kind": "battle", "battle": _battle()}
	state.viewerPlayableScrollIds = {"beforeAttackRoll": ["blade"], "beforeDefenseRoll": ["med", "shield"]}
	state.lastEvents = []
	_broadcast()
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	var previous_speed: bool = main.playback_speed.button_pressed
	click_button(main.game_menu)
	_check.call(panel.is_visible_in_tree() and main.playback_speed.button_pressed == previous_speed
		and main.room_leave.is_visible_in_tree(), "battle uses the game menu without toggling speed")
	var blade: Button = panel.hand.get_child(0)
	click_button(blade)
	_check.call(blade.button_pressed and panel.count_badge.visible and panel.count_badge.text == "1" and panel.confirm.accessibility_name == "出牌并提交", "pointer click selects the laid-out card")
	actions.clear()
	click_button(main.playback_speed)
	_check.call(main.playback_speed.button_pressed and blade.button_pressed and panel.has_selected_cards()
		and actions.is_empty(), "切换战斗倍速不清空选牌，也不提交")
	click_button(main.playback_speed)
	click_button(panel.confirm)
	_check.call(actions == [{"type": "submitScrollChoice", "side": "a", "instanceIds": ["blade"]}], "pointer click submits through overlay")
	state.phase = {"kind": "turnComplete"}
	state.viewerPlayableScrollIds = {"map": ["med"]}
	_broadcast()
	await main.get_tree().process_frame
	actions.clear()
	click_button(main.router.end_turn)
	_check.call(actions == [{"type": "endTurn"}], "dismissed overlay releases pointer input to dock")


static func click_button(button: Button) -> void:
	_click_at(button.get_viewport(), button.get_global_rect().get_center())


static func _hover_at(viewport: Viewport, point: Vector2) -> void:
	var hover := InputEventMouseMotion.new()
	hover.position = point
	viewport.push_input(hover, true)


static func _click_at(viewport: Viewport, point: Vector2) -> void:
	_hover_at(viewport, point)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		viewport.push_input(event, true)


func _test_paged_hand() -> void:
	state.phase = {"kind": "battle", "battle": _battle()}
	state.players.player1.scrolls = []
	var allowed: Array[String] = []
	for index in 12:
		var id := "tactical-%d" % index
		state.players.player1.scrolls.append({"kind": "might", "instanceId": id})
		allowed.append(id)
	var rail := panel.hand
	state.viewerPlayableScrollIds = {"beforeAttackRoll": allowed.slice(0, 10)}
	_broadcast()
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	_check.call(rail.get_child_count() == 10 and not rail.next.visible and _all_full_size(rail)
		and rail.get_child(0).get_global_rect().intersects(rail.get_child(1).get_global_rect()), "ten unpaged cards overlap at their original size")
	state.viewerPlayableScrollIds.beforeAttackRoll = allowed
	_broadcast()
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	await _check_hand_layout()
	var first: ScrollCardNode = rail.get_child(0)
	var second: ScrollCardNode = rail.get_child(1)
	var third: ScrollCardNode = rail.get_child(2)
	var eighth: ScrollCardNode = rail.get_child(7)
	var ninth: ScrollCardNode = rail.get_child(8)
	_check.call(rail.next.is_visible_in_tree() and rail.previous.disabled and ninth.focus_mode == Control.FOCUS_NONE, "long battle hand shows eight focusable cards")
	var hit_rect := first.get_global_rect()
	var overlap := hit_rect.intersection(second.get_global_rect())
	_check.call(_all_full_size(rail) and overlap.size.x > 0 and overlap.size.x < hit_rect.size.x, "paged cards retain 72x92 faces with a shared horizontal strip")
	var viewport := first.get_viewport()
	var first_strip := Vector2((hit_rect.position.x + second.global_position.x) * 0.5, hit_rect.end.y - 9)
	var second_strip := Vector2((second.global_position.x + third.global_position.x) * 0.5, hit_rect.end.y - 9)
	_hover_at(viewport, first_strip)
	var hover_y := first.face.position.y
	_click_at(viewport, first_strip)
	_check.call(first.button_pressed and hover_y == -5 and first.face.position.y == -10 and first._selection_outline.is_visible_in_tree()
		and first._selection_outline.get_global_rect().encloses(first.face.get_global_rect())
		and rail.get_global_rect().encloses(first._selection_outline.get_global_rect()) and first.get_global_rect() == hit_rect, "selection lifts above hover with its entire outline visible and hit area fixed")
	# Under this visible edge, the next card also owns the same horizontal coordinates.
	_hover_at(viewport, second_strip)
	_check.call(viewport.gui_get_hovered_control() == second and not second.button_pressed, "neighbor's exposed strip takes hover without changing the draft")
	var raised_top := Vector2(lerpf(overlap.position.x, overlap.end.x, 0.75), first.face.global_position.y + 4)
	_check.call(raised_top.x > hit_rect.get_center().x and first.face.get_global_rect().has_point(raised_top)
		and second.get_global_rect().has_point(Vector2(raised_top.x, hit_rect.get_center().y)), "raised-edge click is over the next card's column")
	_click_at(viewport, raised_top)
	_check.call(not hit_rect.has_point(raised_top) and not first.button_pressed and not second.button_pressed and not first._selection_outline.visible
		and first.face.position.y == hover_y and first.get_global_rect() == hit_rect, "clicking the raised top deselects the card without moving its hit area")
	_click_at(viewport, first_strip)
	_click_at(viewport, second_strip)
	_check.call(first.button_pressed and second.button_pressed and not third.button_pressed and panel.count_badge.visible and panel.count_badge.text == "2" and panel.confirm.accessibility_name == "出牌并提交", "clicking adjacent exposed strips selects exactly those two cards")
	eighth.grab_focus()
	_check.call(eighth.find_next_valid_focus() == rail.next, "keyboard can reach next page after its last card")
	rail.next.grab_focus()
	_press_space()
	_check.call(rail.page == 1 and ninth.has_focus() and first.focus_mode == Control.FOCUS_NONE, "turning page focuses a visible card and skips parked cards")
	_check.call(panel.journal_note.is_visible_in_tree() and panel.journal_note.text.contains("本次攻击 +3"), "keyboard focus reveals the full card effect")
	_press_space()
	_broadcast()
	_check.call(rail.page == 1 and ninth.has_focus() and first.button_pressed and second.button_pressed and ninth.button_pressed and _all_full_size(rail), "rebroadcast preserves full-size cards, a multi-page draft and keyboard focus")
	_press(panel.confirm, {"type": "submitScrollChoice", "side": "a", "instanceIds": ["tactical-0", "tactical-1", "tactical-8"]})
	room.seat = "player3"
	_broadcast()
	_check.call(not rail.next.is_visible_in_tree() and rail.get_child_count() == 0 and not panel.journal_note.text.contains("本次攻击"), "handover clears card details and pager for spectators")
	room.seat = "player1"
	state.phase = {"kind": "turnComplete"}
	_broadcast()


func _check_hand_layout() -> void:
	var window := panel.get_window()
	var original_size := window.size
	var original_mode := window.content_scale_mode
	var original_name: String = state.players.player1.name
	state.players.player1.name = "踏雪穿林渡过北境山谷的远征队旅者"
	_broadcast()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for canvas: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = canvas
		await main.get_tree().process_frame
		await main.get_tree().process_frame
		var controls: Array[Control] = [panel.round_label, panel.side_a.bar, panel.side_b.bar, panel.duel, panel.hand, panel.confirm,
			panel.log_button, main.game_menu, main.playback_speed]
		var clear := Vector2i(panel.size) == canvas and panel.hand.get_parent_control().get_global_rect().encloses(panel.hand.get_global_rect())
		for i in controls.size():
			clear = clear and panel.get_global_rect().encloses(controls[i].get_global_rect())
			for j in range(i + 1, controls.size()):
				clear = clear and not controls[i].get_global_rect().intersects(controls[j].get_global_rect())
		_check.call(clear and panel.side_a.inspect_button.tooltip_text.begins_with(state.players.player1.name), "long name, health, duel area and playable hand fit %s" % canvas)
		var field_bottom := panel.side_a.get_parent_control().get_global_rect().end.y
		for fighter: Battle.Combatant in [panel.side_a, panel.side_b]:
			_check.call(fighter._actor_slot.get_global_rect().end.y + 7 <= field_bottom, "front edge of the attack ring fits above the footer at %s" % canvas)
			var hud := fighter._hud.get_global_rect()
			_check.call(absf(hud.get_center().x - fighter._actor_slot.get_global_rect().get_center().x) <= 0.5
				and hud.size.x < 220
				and fighter.get_global_rect().encloses(hud) and not hud.intersects(panel.hand.get_global_rect()), "compact HP and status row stays centered away from edges and hand at %s" % canvas)
			_check.call(hud.position.y >= fighter._actor_slot.get_global_rect().end.y + 7 and hud.end.y <= field_bottom
				and hud.encloses(fighter.bar.get_global_rect()), "HP row clears the ring and the footer at %s" % canvas)
	window.size = original_size
	window.content_scale_mode = original_mode
	state.players.player1.name = original_name
	_broadcast()
	await main.get_tree().process_frame
	await main.get_tree().process_frame


func _test_opening_names() -> void:
	var battle := _battle()
	battle.kind = "boss"
	state.phase = {"kind": "battle", "battle": battle}
	var a := panel.side_a
	var b := panel.side_b
	var was_processing := main.is_processing()
	main.set_process(false)
	var original_name: String = state.players.player1.name
	state.players.player1.name = "踏雪穿林渡过北境山谷的远征队旅者"
	for pass_index in 3:
		var id := 120 + 2 * pass_index
		battle.enemyId = ["banditChief", "frostFang", "dragon"][pass_index]
		state.battleEnemy = panel.Catalog.enemy_info(battle.enemyId)
		state.lastEvents = [
			{"id": id, "type": "battleStarted"},
			{"id": id + 1, "type": "initiativeRolled", "rollA": 8, "rollB": 3, "firstAttacker": "a"},
		]
		main.playback_speed.button_pressed = pass_index == 0
		var rate := 2.0 if pass_index == 0 else 1.0
		var music = main.audio.battle_music
		var before: int = music._random.state
		_broadcast()
		var tune: AudioStreamPlayback = music.get_stream_playback()
		_check.call(music._random.state != before and tune != null and music.stream in music.BOSS_TRACKS
			and music.stream not in music.TRACKS and music.stream.loop, "开场从首领专属曲库随机选曲 " + battle.enemyId)
		await main.get_tree().process_frame
		await main.get_tree().process_frame
		var intro := panel.opening
		_check.call(intro.is_visible_in_tree() and intro.name_a.text == a.actor_name and intro.name_b.text == b.actor_name
			and intro.versus.text == "VS" and not panel.initiative.visible and not panel.round_label.visible
			and not a.attack_ring_visible and not b.attack_ring_visible and not panel.confirm.visible,
			"开场只用一组对阵名，隐藏回合、先攻和操作")
		for name_label: Label in [intro.name_a, intro.name_b]:
			var rect := name_label.get_global_rect()
			_check.call(intro.get_global_rect().encloses(rect) and not rect.intersects(intro.versus.get_global_rect())
				and name_label.get_visible_line_count() == name_label.get_line_count(), "长名不裁切、不与 VS 相交")
		_check.call((intro.name_b.position.y < intro.name_a.position.y) == (pass_index > 0), "山匪头目左右排列，两场高大首领上敌下我")
		main._process(0.6 / rate)
		var alpha := intro.modulate.a
		_broadcast()
		_check.call(music.get_stream_playback() == tune and music.pitch_scale == 1.0,
			"首领战重复广播保持曲目和原速 " + battle.enemyId)
		_check.call(alpha > 0 and alpha < 1 and intro.modulate.a == alpha, "重复广播不重播淡出")
		main._process(0.1 / rate)
		_check.call(not intro.visible and panel.initiative.visible and not a.total.visible and not b.total.visible
			and not a.attack_ring_visible and not b.attack_ring_visible and panel.log_text.text.is_empty(),
			"700ms 后先攻骰同时滚动，落定前不透露胜方和修正结果")
		main._process(0.35 / rate)
		_check.call(a.total.text == "8" and b.total.text == "3" and a.attack_ring_visible and not b.attack_ring_visible
			and panel.log_text.text.count("先攻 8 : 3") == 1 and not panel.round_label.visible, "先攻含修正并在落定后显示金圈")
		_check.call((b._dice_stack.global_position.y < a._dice_stack.global_position.y) == (pass_index > 0), "先攻骰位置与对阵名一致")
		main._process(0.33 / rate)
		_check.call(panel.initiative.modulate.a > 0.0 and panel.initiative.modulate.a < 1.0
			and panel.initiative.modulate.a == a._dice_stack.modulate.a and b._dice_stack.modulate.a == a._dice_stack.modulate.a,
			"落定后提示、骰面和总点数一起淡出")
		match pass_index:
			0: main._process(0.081 / rate)
			1: main._skip_playback()
			2:
				room.seat = "player3"
				_broadcast()
		main.playback_speed.button_pressed = false
		_broadcast()
		_check.call(not intro.visible and not panel.initiative.visible and not a._dice_stack.visible and not b._dice_stack.visible
			and not main.playback.is_playing() and panel.round_label.visible and panel.round_label.text == "第 1 回合"
			and a.attack_ring_visible, "自然结束、内部收尾或切席后均只留回合与金圈")
		b.inspect_button.grab_focus()
		_check.call(b.status_hint.is_visible_in_tree() and b.status_hint.text == b.actor_name + " · 防守方"
			and b.inspect_button.accessibility_description == b.status_hint.text, "键盘聚焦和读屏提示完整姓名和攻守方")
		b.inspect_button.release_focus()
	state.players.player1.name = original_name
	main.set_process(was_processing)


func _all_full_size(rail: Container) -> bool:
	return rail.get_children().all(func(card: ScrollCardNode) -> bool:
		return card.size == Vector2(72, 92) and card.face.size == Vector2(72, 92))


func _press_space() -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.pressed = down
		main.get_viewport().push_input(key, true)
