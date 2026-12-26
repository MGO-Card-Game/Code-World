extends RefCounted

## 用规则生成的实际环路复查地标、鼠标命中和当前席位可见的信息。
const Route = preload("res://scripts/client/playback/movement_route.gd")
const BoardMap = preload("res://scripts/shared/rules/map.gd")
const RulesData = preload("res://scripts/shared/data/rules_data.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Board = preload("res://scripts/client/ui/board/mountain_board.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Pointer = preload("res://tests/support/pointer.gd")
const A := "player1"
const B := "player2"

var check: Callable
var main: Node
var board: Board
var state: Dictionary


func _init(check_fn: Callable, scene: Node, fixture: Dictionary) -> void:
	check = check_fn
	main = scene
	board = scene.board
	state = fixture


func _test_route() -> void:
	var tiles: Array = BoardMap.generate_map(108, RulesData.load_rules().map).tiles
	var move := {"type":"playerMoved", "from":30, "to":0}
	var before := move.duplicate(true)
	var walk := Route.new(tiles, move, 6)
	walk.sample(0.06 + 0.66 * 0.625)
	check.call(walk.steps == 2 and walk.passed == 1 and walk.tile_id == 31 and walk.next_id == 0
		and is_equal_approx(walk.fraction, 0.25) and move == before, "旧回放门前截短，轨迹、棋子和跟拍共享修正后的步号")
	walk.sample(1)
	check.call(walk.tile_id == 0 and walk.passed == 2, "跳至落地不多走原骰点")
	walk.sample(0)
	check.call(walk.tile_id == 30 and walk.passed == 0, "同帧重采样不累计路程")
	var lap := Route.new(tiles, {"type":"playerMoved", "from":30, "to":30}, 32)
	lap.sample(1)
	check.call(lap.passed == 32 and lap.tile_id == 30 and lap.jump.is_empty(), "整圈同格落地仍有 32 步")
	var backward := Route.new(tiles, {"type":"playerMoved", "from":1, "to":31}, -2)
	backward.sample(0.46)
	check.call(backward.tile_id == 0 and backward.next_id == 31 and backward.steps == -2, "后退跨门保留负方向")
	var across := Route.new(tiles, {"type":"playerMoved", "from":1, "to":32}, 31)
	across.sample(0.40)
	check.call(across.jump == "teleport" and across.passed == 0 and across.tile_id == 32, "跨地区跳转没有中间步")
	var arrival := Route.new(tiles, move, 0, true)
	check.call(arrival.trip == 1.0 and arrival.tile_id == 0, "紧接的旁白只保持终点")


func run() -> void:
	_test_route()
	for i in 4:
		var id := "player%d" % (i + 1)
		if i >= 2:
			state.players[id] = state.players[B].duplicate(true)
			state.players[id].id = id
			state.turnOrder.append(id)
			state.playerDerived[id] = state.playerDerived[B].duplicate(true)
		state.players[id].position = 0
		state.players[id].color = "#" + Palette.SEAT_COLORS[i].to_html(false)
		state.players[id].name = "青红紫绿"[i] + "山".repeat(15)
	state.map = BoardMap.generate_map(108, RulesData.load_rules().map)
	var client := main.get_node("/root/GameClient")
	client.room_changed.emit({"code":"TRAIL", "seat":A, "hostSeat":A, "status":"playing", "state":state})
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	_test_path()
	_test_pawn_sizes()
	_test_trap_markers()
	_test_hints()
	await _test_region_controls()
	await _test_stage_progress()
	_test_landmarks()
	_test_player_effects()
	_test_crossing_gate()
	_test_movement()
	client.room_closed.emit("已关闭")


func _test_path() -> void:
	var trail := board.trail
	check.call(trail.samples.size() == 32 * trail.STEPS and trail.MARKS.size() == 8, "每区 32 段道路和 8 枚方向标")
	var closed := true
	for i in trail.samples.size():
		closed = closed and trail.samples[i].distance_to(trail.samples[i - 1]) < 16
	check.call(closed, "道路逐段平滑连接，包括最后一格到守关门")
	for i in 32:
		var button := board._tile_buttons[i]
		Pointer.hover_at(main.get_viewport(), button.global_position + button.size / 2)
		check.call(button.size == Vector2(42, 42) and button.get_rect().get_center() == trail.samples[i * trail.STEPS]
			and main.get_viewport().gui_get_hovered_control() == button
			and button.tooltip_text.begins_with("%d · %s\n" % [i, state.map.tiles[i].label])
			and button.accessibility_name == button.tooltip_text, "路点 %d 沿前进顺序居中，鼠标可以读取地名和效果" % i)
	var colors := {}
	var gate := board._tile_buttons[0]
	for id: String in state.turnOrder:
		var pawn: TextureRect = gate.get_node(id)
		colors[pawn.texture] = true
		check.call(gate.tooltip_text.contains(state.players[id].name) and pawn.texture.get_size() == Vector2(16, 16),
			"四人同格显示小棋子和完整昵称 " + id)
	check.call(colors.size() == 4, "四个同格棋子保留各自斗篷颜色")


func _test_pawn_sizes() -> void:
	var fixture := state.duplicate(true)
	for count in [1, 2, 3, 4, 1]:
		for i in 4:
			fixture.players[fixture.turnOrder[i]].position = 1 if i < count else 0
		board.set_game_state(fixture, "foothill", null, A)
		var correct := true
		for id: String in fixture.turnOrder:
			var tile: int = fixture.players[id].position
			var occupants: int = count if tile == 1 else 4 - count
			var side := 32 if occupants == 1 else 16
			var pawn: Board.Pawn = board._tile_buttons[tile].get_node(id)
			correct = correct and pawn.texture == Sprites.traveler(pawn.tint, side) and pawn.size == Vector2.ONE * side
		check.call(correct, "营地 %d 人时，分开和会合都按本格人数显示同款斗篷小人" % count)
	board.set_game_state(state, "foothill", null, A)


func _test_trap_markers() -> void:
	var fixture := state.duplicate(true)
	fixture.traps = {}
	for id in range(2, 32):
		var kind: String = ["plague","pitfallTrap","paralysisTrap","explosiveTrap"][id % 4]
		fixture.traps[str(id)] = {"kind":kind, "ownerId":fixture.turnOrder[id % 4]}
	for id in range(2, 32):
		for seat in fixture.turnOrder:
			fixture.players[seat].position = id
		board.set_game_state(fixture, "foothill", null, A)
		var tile := board._tile_buttons[id]
		var marker: Control = tile.get_node("Trap")
		var rect := marker.get_global_rect()
		var owner: String = fixture.traps[str(id)].ownerId
		var clear := board.get_global_rect().encloses(rect.grow(2)) and marker.tooltip_text.contains(fixture.players[owner].name)
		check.call(marker.accessibility_name == marker.tooltip_text and tile.accessibility_name.contains(marker.tooltip_text),
			"陷阱标记和地格读屏保留完整归属与效果 " + str(id))
		for seat: String in fixture.turnOrder:
			clear = clear and not rect.intersects(tile.get_node(seat).get_global_rect())
		for neighbor in [wrapi(id-1, 0, 32), wrapi(id+1, 0, 32)]:
			var other := board._tile_buttons[neighbor].get_node_or_null("Trap") as Control
			if other:
				clear = clear and not rect.intersects(other.get_global_rect())
		Pointer.hover_at(main.get_viewport(), rect.get_center())
		check.call(clear and main.get_viewport().gui_get_hovered_control() == marker
			and not rect.has_point(tile.get_global_rect().get_center()), "四人同格保留地格中心，标记可读且与棋子和相邻陷阱分开 " + str(id))
		# 标记外框比控件多两个像素。缩放锚定标记，仍应指向同一格，不能挡住驻留旅者。
		for zoom in [2, 3]:
			board.camera.zoom_at(zoom, rect.get_center())
			var bounds := marker.get_global_rect()
			var frame := bounds.grow(2 * zoom)
			var free := true
			for seat: String in fixture.turnOrder:
				free = free and not frame.intersects(tile.get_node(seat).get_global_rect())
			Pointer.hover_at(main.get_viewport(), bounds.get_center())
			check.call(free and bounds.get_center() == rect.get_center() and bounds.size == rect.size * zoom
				and main.get_viewport().gui_get_hovered_control() == marker
				and not frame.has_point(tile.get_global_rect().get_center()), "缩放时保留陷阱命中和地格中心 %d 倍 / %d 格" % [zoom, id])
		board.camera.overview()
	board.set_game_state(state, "foothill", null, A)
	check.call(not board._tile_buttons.any(func(button): return button.has_node("Trap")), "切回无陷阱快照清空全部标记")


func _test_hints() -> void:
	var chest: Dictionary = state.map.tiles.filter(func(t: Dictionary) -> bool: return t.type == "treasure").front()
	var button := board._tile_buttons[int(chest.id)]
	var art: TextureRect = button.get_node("Art")
	var progress: Dictionary = state.players[A].stageProgress.foothill
	state.players[B].stageProgress.foothill.openedTreasureTileIds = [chest.id]
	board.set_game_state(state, "foothill", null, A)
	check.call(button.tooltip_text.contains("本席尚未") and button.tooltip_text.contains("重复开启")
		and button.tooltip_text.contains("8% 概率遭遇宝箱怪") and not button.tooltip_text.contains("空箱"),
		"宝箱提示伏击概率，不沿用别人的领取记录")
	board.set_game_state(state, "foothill", null, B)
	check.call(button.tooltip_text.contains("本席已从") and button.tooltip_text.contains("重复开启"), "切席后仍能重开已领奖宝箱")
	progress.erase("openedTreasureTileIds")
	board.set_game_state(state, "foothill", null, A)
	check.call(not button.tooltip_text.contains("本席"), "领取记录缺失时不猜测奖励状态")
	progress.openedTreasureTileIds = [float(chest.id)]
	var playback := Playback.new()
	state.lastEvents = [{"id":1, "type":"movementRolled", "playerId":A, "value":3, "sides":6}]
	playback.sync_state(state)
	board.set_game_state(state, "foothill", playback, A)
	check.call(not button.accessibility_name.contains("本席") and button.get_node("Art").texture == Sprites.landmark("treasure"),
		"掷骰时贴图、悬停和读屏都不揭晓新奖励")
	playback.drain()
	board.set_game_state(state, "foothill", playback, A)
	check.call(button.tooltip_text.contains("本席已从"), "跳过演出后按本席最新记录显示")
	check.call(board._tile_buttons[int(chest.id)] == button and button.get_node("Art") == art
		and button.accessibility_name == button.tooltip_text, "切席与跳过保留同一地格和贴图节点，读屏与提示同步")
	state.lastEvents = []


func _test_region_controls() -> void:
	var client := main.get_node("/root/GameClient")
	var room := {"code":"TRAIL", "seat":A, "hostSeat":A, "status":"playing", "state":state}
	var actions: Array[Dictionary] = []
	main.router.dispatch_callable = func(action: Dictionary) -> void: actions.append(action)
	state.canOpenBossGate = true
	state.players[A].stageProgress.foothill.laps = 1
	client.room_changed.emit(room.duplicate(true))
	for region: Dictionary in state.map.regions:
		var preview: bool = region.id != "foothill"
		check.call(board._region_id == region.id and board.scenery.texture.get_size() == Vector2(480, 270)
			and board.scenery.texture.resource_path.ends_with("/map/backgrounds/%s.png" % region.id)
			and board.scenery.prop.mouse_filter == Control.MOUSE_FILTER_IGNORE, "独立地形与装饰 " + region.id)
		# 先从别区预览，再把其他旅者移到门上，门格始终是唯一情报入口。
		for occupied in [false, true]:
			state.players[B].position = region.gateIndex if occupied else region.entryIndex
			client.room_changed.emit(room.duplicate(true))
			var button := board._tile_buttons[0]
			check.call(button.has_node(B) == occupied and board.camera.get_child_count() == 32
				and button.focus_mode == Control.FOCUS_ALL and button.tooltip_text.contains("查看首领情报"),
				"门格支持键盘，未另设首领标记 " + region.id)
			Pointer.click_button(button)
			await main.get_tree().process_frame
			check.call(main.inspect_overlay.is_visible_in_tree() and main.inspect_overlay.title.text == main.inspect_overlay.Catalog.enemy_name(region.bossEnemyId)
				and main.inspect_overlay.portrait.texture == Sprites.boss(region.bossEnemyId) and actions.is_empty(),
				"点门只查看对应原尺寸情报 " + region.id)
			Pointer.click_button(main.inspect_overlay.close_button)
			await main.get_tree().process_frame
			check.call(not main.overlay_host.visible and main.router.boss_gate.is_visible_in_tree() != preview
				and main.router.movement_die.visible != preview and board.summary.visible == preview,
				"关闭详情恢复本区入口或地区预览 " + region.id)
		Pointer.click_button(main.board_controls.region_next)
	Pointer.click_button(main.router.boss_gate)
	check.call(actions == [{"type":"openBossGate"}], "回到本区后首领入口仍可操作")
	state.erase("canOpenBossGate")
	state.phase = {"kind":"turnComplete"}
	state.canUseCampShop = true
	client.room_changed.emit(room.duplicate(true))
	Pointer.click_button(main.board_controls.region_next)
	check.call(not main.router.camp_shop.is_visible_in_tree(), "预览其他地区隐藏本区旅商")
	Pointer.click_button(main.board_controls.region_prev)
	check.call(main.router.camp_shop.is_visible_in_tree(), "返回本区恢复旅商")
	state.erase("canUseCampShop")
	state.phase = {"kind":"awaitingRoll"}


func _test_stage_progress() -> void:
	var client := main.get_node("/root/GameClient")
	var fixture := state.duplicate(true)
	fixture.lastEvents = []
	fixture.phase = {"kind":"turnComplete"}
	var room := {"code":"TASKS", "seat":A, "hostSeat":A, "status":"playing", "state":fixture}
	var hero: Dictionary = fixture.players[A]
	var card: Button = main.roster._cards[A]
	var icons: Control = card.progress_icons
	var viewport := main.get_viewport()
	for region: Dictionary in fixture.map.regions:
		fixture.turn += 1
		hero.position = region.gateIndex
		var progress: Dictionary = hero.stageProgress[region.id]
		var goal: int = {"foothill":1, "mountainside":2, "summit":0}[region.id]
		progress.laps = maxi(goal - 1, 0)
		client.room_changed.emit(room.duplicate(true))
		await main.get_tree().process_frame
		await main.get_tree().process_frame
		check.call(icons.is_visible_in_tree() == (goal != 0) and icons.progress.target == goal
			and icons.progress.laps == progress.laps and card.hp_bar.large and card.accessibility_name.begins_with("本席"),
			"按本席所在地区显示任务图标 " + region.id)
		if goal > 0:
			Pointer.hover_at(viewport, icons.get_global_rect().get_center())
			check.call(viewport.gui_get_hovered_control() == card and card.tooltip_text.contains(
				"%s · 已绕场 %d/%d 圈" % [region.name, goal - 1, goal]), "悬停进度图标可读本席实际进度 " + region.id)
		Pointer.hover_at(viewport, Vector2(4, 4))
		for step in 40:
			if card.has_focus(true):
				break
			Pointer.key(viewport, KEY_TAB)
		check.call(card.has_focus(true) and card.focus_hint.is_visible_in_tree()
			and card.focus_hint.text.contains(region.name), "键盘聚焦提示进度 " + region.id)
		var gate := board._tile_buttons[0]
		gate.grab_focus()
		check.call(not card.focus_hint.visible and board._gate_hint.is_visible_in_tree()
			and board._gate_hint.text == "查看首领情报", "焦点移到门格时替换提示 " + region.id)
		Pointer.click_button(gate)
		var entries: Control = main.inspect_overlay.get_node("%EnemyEntries")
		var labels := entries.get_child(0).find_children("*", "Label", true, false)
		check.call(labels[0].text == "挑战条件" and labels[1].text.contains(region.name)
			and labels[1].text.contains("无需阶段任务" if goal == 0 else "再绕 1 圈"),
			"首领情报首先给出当前地区的目标与下一步 " + region.id)
		progress.laps = goal
		client.room_changed.emit(room.duplicate(true))
		labels = entries.get_child(0).find_children("*", "Label", true, false)
		check.call(labels[1].text.contains("购买钥匙") and not labels[1].text.contains("再绕"), "达标后更新情报 " + region.id)
		progress.bossKeyPurchased = true
		client.room_changed.emit(room.duplicate(true))
		labels = entries.get_child(0).find_children("*", "Label", true, false)
		check.call(labels[1].text.contains("发起挑战") and not labels[1].text.contains("购买钥匙"), "有钥匙时提示挑战 " + region.id)
		main.inspect_overlay.close_button.pressed.emit()
		check.call(icons.is_visible_in_tree() and icons.progress.has_key and icons.custom_minimum_size.x == 16
			and board.summary.text == fixture.map.tiles[region.gateIndex].label, "钥匙图标替代进度，中央仍只有格名 " + region.id)


func _test_landmarks() -> void:
	var kinds := {}
	for seed_value in [108, 175, 52, 2026]:
		state.map = BoardMap.generate_map(seed_value, RulesData.load_rules().map)
		for region: Dictionary in state.map.regions:
			for i in 4:
				state.players[state.turnOrder[i]].position = int(region.startIndex) + [31, 0, 1, 2][i]
			board.set_game_state(state, region.id, null, A)
			var clear := true
			var pawns := 0
			for i in 32:
				var kind: String = board._region_tiles[i].type
				kinds[kind] = true
				var button := board._tile_buttons[i]
				var art: TextureRect = button.get_node("Art")
				var box := art.get_global_rect()
				clear = clear and board.get_global_rect().encloses(box) and not box.intersects(board.scenery.prop.get_global_rect())
				if kind == "gate":
					clear = clear and art.texture == Sprites.landmark("gate_" + region.id)
				elif kind in Sprites.LANDMARKS:
					clear = clear and art.texture == Sprites.landmark(kind)
				for j in 32:
					var station := Rect2(board.global_position + board._pawn_points[j] - Vector2(22, 22), Vector2(44, 44))
					clear = clear and not station.intersects(box)
					if i != j:
						clear = clear and not box.intersects(board._tile_buttons[j].get_node("Art").get_global_rect())
				for child in button.get_children():
					if child is Board.Pawn:
						pawns += 1
			check.call(clear and pawns == 4, "地标与门外装饰、相邻格和所有站位互不遮挡 %d %s" % [seed_value, region.id])
	check.call(kinds.size() == 11 and kinds.has("tunnel") and kinds.has("forge"), "地图样本覆盖全部十一种路点")


func _test_player_effects() -> void:
	var roster = main.roster
	var card = roster._cards[A]
	var hero: Dictionary = state.players[A]
	var playback := Playback.new()
	hero.hp = 10
	hero.baseAttack = 7
	hero.baseDefense = 4
	hero.gold = 120
	hero.skipNextMovement = {"reason":"沼泽"}
	hero.nextMovementRollPenalty = 2
	state.unavailablePlayerIds = [A]
	state.lastEvents = [
		{"id":1,"type":"playerHpChanged","playerId":A,"from":16,"to":5},
		{"id":2,"type":"playerHpChanged","playerId":A,"from":5,"to":10},
		{"id":3,"type":"baseStatChanged","playerId":A,"stat":"attack","from":4,"to":7},
		{"id":4,"type":"baseStatChanged","playerId":A,"stat":"defense","from":2,"to":4},
		{"id":5,"type":"goldChanged","playerId":A,"from":70,"to":120},
	]
	playback.sync_state(state)
	roster.set_game_state(state, A, playback)
	var gray: Color = card.hp_bar.texture.get_image().get_pixel(22, 22)
	check.call(card.hp_bar.active and gray.r == gray.g and gray.g == gray.b and card.tooltip_text.contains("掉线"),
		"掉线头像灰化，仍可辨认行动者")
	playback.advance(240)
	roster.animate(playback.queue.progress())
	var ratio: float = card.hp_bar.painted_ratio
	check.call(card.hp_text.text == "5/18" and ratio > 5.0/18 and ratio < 16.0/18
		and not card.effect_line.visible, "伤害数字即时更新，血环递减，未播到的状态不可见")
	playback.sync_state(state)
	roster.set_game_state(state, A, playback)
	check.call(is_equal_approx(ratio, card.hp_bar.painted_ratio), "重复广播不重播血环")
	playback.advance(480)
	roster.set_game_state(state, A, playback)
	check.call(card.hp_text.text == "10/18" and card.hp_bar.healing > 0.95, "治疗亮起绿色")
	for stat: String in ["attack", "defense"]:
		playback.advance(430 if stat == "attack" else 380)
		roster.set_game_state(state, A, playback)
		check.call((card.attack_value.modulate != Color.WHITE) == (stat == "attack")
			and (card.defense_value.modulate != Color.WHITE) == (stat == "defense") and card.gold_value.text == "70",
			"只突出当前结算的属性 " + stat)
	playback.advance(380)
	roster.set_game_state(state, A, playback)
	check.call(card.effect_line.visible and card.effect_line.text == "+50 金币" and card.gold_value.text == "120"
		and card.get_global_rect().encloses(card.effect_line.get_global_rect())
		and not card.effect_line.get_global_rect().intersects(card.gold_value.get_global_rect()), "金币增量在属性下方独立显示 %s %s %s %s" % [
			card.get_global_rect(), card.effect_line.get_global_rect(), card.gold_value.get_global_rect(), card.effect_line.text])
	playback.drain()
	playback.sync_state(state)
	state.unavailablePlayerIds = []
	roster.set_game_state(state, A, playback)
	check.call(card.effect_line.text == "跳过下次移动骰 +1" and card.tooltip_text.contains("下次移动骰")
		and card.hp_bar.painted_ratio == card.hp_bar.ratio and card.hp_bar.healing == 0
		and card.hp_bar.texture == Sprites.map_portrait(Palette.SEAT_COLORS[0], false), "跳过后显示临时状态，重连恢复彩色头像")
	hero.erase("skipNextMovement")
	hero.erase("nextMovementRollPenalty")
	roster.set_game_state(state, B, playback)
	check.call(not card.effect_line.visible and not card.hp_bar.large and card.gold_value.modulate == Color.WHITE,
		"切席后无增量残留，无状态空行")


func _test_crossing_gate() -> void:
	var client := main.get_node("/root/GameClient")
	var hero: Dictionary = state.players[A]
	state.map = BoardMap.generate_map(108, RulesData.load_rules().map)
	state.lastEvents = []
	hero.position = 31
	hero.stageProgress.foothill.laps = 0
	var room := {"code":"CROSS", "seat":B, "hostSeat":A, "status":"playing", "state":state}
	client.room_changed.emit(room.duplicate(true))
	hero.position = 0
	hero.stageProgress.foothill.laps = 1
	state.lastEvents = [{"id":1, "type":"movementRolled", "playerId":A, "value":1, "sides":6},
		{"id":2, "type":"playerMoved", "playerId":A, "from":31, "to":0, "steps":1}]
	client.room_changed.emit(room.duplicate(true))
	var card: Button = main.roster._cards[A]
	card.pressed.emit()
	check.call(card.tooltip_text.contains("已绕场 0/1 圈"), "头像提示沿用落地前的圈数")
	main.roster.info_card.pressed.emit()
	check.call(main.inspect_overlay.is_visible_in_tree() and not main.inspect_overlay.get_node("%Badge").visible
		and card.progress_icons.progress.laps == 0 and not card.progress_icons.is_visible_in_tree(),
		"等待席查看档案、圈数或首领提示不会提前获知落点")
	main.inspect_overlay.close_button.pressed.emit()
	main._process(0.92)
	check.call(board.trail.trace[0] == board._points[31] and card.progress_icons.progress.laps == 0,
		"首尾连接按第 31 格出发，过门前不加圈")
	main._skip_playback()
	check.call(card.progress_icons.progress.laps == 1 and board._positions[A] == 0 and board.trail.trace.is_empty(),
		"落地后同步过门进度和实际位置")


func _test_movement() -> void:
	var client := main.get_node("/root/GameClient")
	var hero: Dictionary = state.players[A]
	state.map = BoardMap.generate_map(108, RulesData.load_rules().map)
	hero.position = 6
	state.phase = {"kind":"treasureReward", "notice":{"playerId":A, "tileLabel":"旧木宝箱",
		"empty":true, "rewards":[], "revealAfterEventId":2}}
	state.lastEvents = [
		{"id":1,"type":"movementRolled","playerId":A,"value":5,"sides":6,"dice":[5]},
		{"id":2,"type":"playerMoved","playerId":A,"from":1,"to":6,"steps":5},
	]
	var room := {"code":"WALKS", "seat":A, "hostSeat":A, "status":"playing", "state":state}
	client.room_changed.emit(room)
	main._process(0.24)
	main.roster._cards[A].pressed.emit()
	check.call(not main.overlay_host.visible and not main.roster.info_card.visible and board.travel.dice.visible, "本席掷骰时档案不抢占骰面")
	var chest: TextureRect = board._tile_buttons[6].get_node("Art")
	check.call(board.trail.trace.is_empty() and board.trail.pulse == 0 and not board.scenery.is_processing()
		and chest.texture == Sprites.landmark("treasure"), "骰子落定前不提示路线、目标和奖励")
	main._process(1.15)
	var moving: Board.Pawn = board._tile_buttons[board._positions[A]].get_node(A)
	check.call(moving.texture == Sprites.traveler(moving.tint, 32) and moving.position != moving.rest_position,
		"独自行进时仍使用两倍简化棋子并保留跳步")
	var trail := board.trail
	var trace := trail.trace.duplicate()
	check.call(trace.size() > 1 and trace[0] == board._points[1] and trace.size() < 5 * trail.STEPS
		and not trace.has(board._points[6]) and chest.texture == Sprites.landmark("treasure"), "只点亮已经走过的路段")
	check.call(board.travel.title.text.ends_with("… · 步行 5 格") and board.travel.title.accessibility_name.contains(hero.name),
		"行进提示截短昵称，保留移动方式与实际步数")
	client.room_changed.emit(room.duplicate(true))
	check.call(trace == trail.trace, "途中重复广播不重复点亮路段")
	main._process(0.39)
	check.call(trail.trace[-1] == board._points[6] and trail.pulse > 0.9 and chest.texture == Sprites.landmark("treasure_open"),
		"实际抵达宝箱格后才开箱和强调落点")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	main.get_viewport().push_input(esc, true)
	check.call(trail.trace.is_empty() and trail.pulse == 0 and board._positions[A] == 6 and not main.playback.is_playing()
		and chest.texture == Sprites.landmark("treasure") and main.outcome_overlay.visible, "Esc 跳过行进后释放开箱结算，不遗留高亮")

	state.map = BoardMap.generate_map(175, RulesData.load_rules().map)
	state.phase = {"kind":"turnComplete"}
	for entry: Array in [["playerMoved",6,3,"穿越地道"], ["playerMoved",3,20,"传送"], ["playerRetreated",20,1,"撤回"]]:
		hero.position = entry[2]
		state.lastEvents = [{"id":main.playback.queue.watermark() + 1, "type":entry[0],"playerId":A,"from":entry[1],"to":entry[2]}]
		client.room_changed.emit(room.duplicate(true))
		main._process(0.11)
		check.call(board.travel.title.text.contains(entry[3]) and trail.trace.is_empty() and trail.marker == board._points[entry[1]]
			and trail.pulse > 0, "跳转只强调起点 " + entry[3])
		main._process(0.23)
		check.call(trail.trace.is_empty() and trail.marker == board._points[entry[2]] and trail.pulse > 0,
			"跳转只强调终点 " + entry[3])
		main._skip_playback()
		client.room_changed.emit(room.duplicate(true))
		check.call(board._positions[A] == entry[2] and board.scenery.is_processing() and trail.pulse == 0
			and main.router.end_turn.is_visible_in_tree(), "跳过并收到重复广播后可结束回合 " + entry[3])

	state.activePlayerId = B
	state.turn += 1
	state.phase = {"kind":"awaitingRoll"}
	state.lastEvents = [{"id":main.playback.queue.watermark() + 1, "type":"turnStarted","playerId":B,"turn":state.turn}]
	room.seat = B
	client.room_changed.emit(room.duplicate(true))
	main._process(0.09)
	check.call(main.roster.hand_list.modulate.a < 1.0 and main.roster._cards[B].hp_bar.large
		and main.roster._cards[B].hp_bar.active, "换手后新席手牌与头像同步切换")
	main._skip_playback()
	check.call(main.roster.hand_list.modulate.a == 1.0 and main.roster._cards[B].hp_bar.emphasis == 1.0
		and main.roster._cards[A].hp_bar.emphasis == 0.0 and main.router.movement_die.visible,
		"跳过换手立即恢复新席头像、手牌与移动骰")
