extends RefCounted

const Sim = preload("res://tests/room_simulation.gd")
const Client = preload("res://scripts/client/net/game_client.gd")
const Pointer = preload("res://tests/test_battle_pve.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Preview = preload("res://scripts/client/ui/overlays/equipment_preview.gd")
const A := "player1"
const B := "player2"

var check: Callable
var main: Node
var client: Client


func _init(check_fn: Callable, scene: Node, game_client: Client) -> void:
	check = check_fn
	main = scene
	client = game_client


func _settle() -> void:
	for frame in 4:
		await main.get_tree().process_frame


func run() -> void:
	var size := main.get_window().size
	var processing := main.is_processing()
	main.set_process(false)
	main.get_window().size = Vector2i(960, 540)
	main._fill_window()
	await _settle()
	for example: Array in [[1, "bust"], [6000, "gold"], [10000, "scroll"], [14000, "equipment"], [15500, "statGrowth"]]:
		await _spin(example[0], example[1], false)
	await _spin(14000, "equipment", true)
	await _growth()
	_count_kills()
	main.get_window().size = size
	main._fill_window()
	main.set_process(processing)
	await _settle()


func _spin(cursor: int, kind: String, full: bool) -> void:
	client.start_local_game(1)
	main._skip_playback()
	var game := client._local_host._game
	var state := game._state
	var hero: Dictionary = state.players[A]
	hero.gold = 500
	if full:
		for item: String in ["sword","shield","stormstepBoots","blackSunShard","fateCrown"]:
			Resources.grant_equipment(state, hero, game._data, item)
	state.rngSeed = cursor
	state.phase = {"kind":"casino","casino":{"playerId":A,"tileIndex":hero.position,"spins":0}}
	state.lastEvents = []
	client._publish_local_room()
	await _settle()
	var shop = main.shop_casino_overlay
	var wheel = shop.wheel
	check.call(wheel.is_visible_in_tree() and wheel.slices.size() == 5 and shop.details.text.contains("420 金币")
		and main.get_global_rect().encloses(shop.get_global_rect()), "转盘列出全部奖品与支付后余额 " + kind)
	Pointer.click_button(shop.options.buttons.spin)
	var snapshot := game.snapshot()
	var phase: Dictionary = snapshot.phase
	if full:
		check.call(phase.kind == "equipmentChoice" and not main.outcome_overlay.visible, "满槽先演出转盘，后取舍装备")
		phase = phase.choice.resume
	check.call(phase.casino.result.kind == kind and wheel.prize == kind and wheel.is_visible_in_tree()
		and shop.options.get_child_count() == 0 and not snapshot.lastEvents[0].has("wheelPrize"), "转动跟随实际奖项，原始事件不变 " + kind)
	main.playback.advance(650)
	shop.animate_spin(main.playback.queue.current_event(), main.playback.queue.progress())
	var angle: float = wheel.angle
	client._publish_local_room()
	check.call(is_equal_approx(wheel.angle, angle) and angle > 0 and game.snapshot() == snapshot, "重复广播不重转也不额外扣款")
	main.playback.advance(1320)
	shop.animate_spin(main.playback.queue.current_event(), main.playback.queue.progress())
	var segment: Dictionary = wheel.slices.filter(func(s): return s.kind == kind).front()
	check.call(wheel.settled and absf(wrapf(wheel.angle + segment.start + segment.arc / 2 - wheel.POINTER, -PI, PI)) < 0.001,
		"指针停在对应扇区中心 " + kind)
	main._skip_playback()
	await _settle()
	if full:
		var panel = main.outcome_overlay
		check.call(panel.is_visible_in_tree() and not wheel.is_visible_in_tree(), "跳过转动后显示满槽选择")
		Pointer.click_button(panel.options.buttons.decline)
		check.call(not main.playback.queue.current_event().has("wheelPrize"), "装备回收后不会再转一次")
		main._skip_playback()
		await _settle()
	check.call(shop.showing_rewards() and shop.options.buttons.has("result"), "回到正确的领奖界面")
	Pointer.click_button(shop.options.buttons.result)
	main._skip_playback()
	await _settle()
	check.call(wheel.is_visible_in_tree() and shop.details.text.contains("130 金币")
		and client.room.state.phase.casino.spins == 1, "领取后只计一次转动，显示下次价格")
	main._on_leave_room()


func _growth() -> void:
	client.start_local_game(1)
	main._skip_playback()
	var game := client._local_host._game
	var state := game._state
	state.phase = {"kind":"statGrowthChoice", "choice":{"playerId":A, "stageId":"foothill"}}
	state.lastEvents = []
	client._publish_local_room()
	await _settle()
	var panel = main.outcome_overlay
	check.call(panel.options.columns == 3 and panel.options.buttons.maxHp.accessibility_description.contains("20/20 → 25/25"),
		"三张成长卡同时展示，生命值与上限预览正确")
	Pointer.click_button(panel.options.buttons.maxHp)
	check.call(game._state.players[A].maxHp == 25 and game._state.players[A].hp == 25, "成长结果与预览一致")
	check.call(panel.showing_rewards() and panel.kicker.text == "永久成长" and not panel.options.visible, "只在实际结算后播放成长动画")
	main._skip_playback()
	check.call(not panel.visible, "跳过演出后回到棋盘")
	var player: Dictionary = game._state.players[A]
	player.blessings = [{"kind":"midasTouch","instanceId":"bonus"}]
	var copy := player.duplicate(true)
	var note := Preview.describe(player, {}, {"kind":"sword", "instanceId":"test"})
	var payout := int(20 * game._data.blessings.midasTouch.effects[0].multiplier)
	check.call(note.contains("+%d 金币" % payout) and player == copy, "回收预览计入点石成金，不改写原玩家")
	main._on_leave_room()


func _count_kills() -> void:
	var sim := Sim.new([1, 2])
	sim.open(3)
	var game := sim.host._game
	var move := {"type":"submitScrollChoice","side":"a","instanceIds":[]}
	for boss: bool in [false,true]:
		var state := game._state
		var hero: Dictionary = state.players[A]
		hero.position = 64 if boss else 1
		hero.baseAttack = 200
		Pve.start_battle(state, hero, "boss" if boss else "pve", "dragon" if boss else "slime",
			game._data, {"stageId":"summit" if boss else "foothill","tileIndex":hero.position})
		state.phase.battle.attacker = "a"
		state.phase.battle.hpB = 1
		sim.host._broadcast()
		var frame := sim.request("a", move)
		check.call(sim.host.receive("a", frame).is_empty() and sim.host.receive("a", frame).is_empty(), "同一份胜利操作重试")
		if not boss:
			check.call(not sim.rooms.b.has("enemyKills"), "只在终局发送统计")
	var kills: Dictionary = sim.rooms.a.get("enemyKills", {})
	check.call(kills.get(A) == 2 and kills.get(B) == 0 and kills.get("player3") == 0, "击杀包含普通怪和首领，重试不重复计数")
	sim.reconnect("b", "back")
	check.call(sim.rooms.back.get("enemyKills", {}).get(A) == 2, "重连仍能收到完整统计")
	sim.act("a", {"type":"restart"})
	check.call(game._enemy_kills.is_empty() and not sim.rooms.a.has("enemyKills"), "重开清空上局统计")
