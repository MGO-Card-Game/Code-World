extends Node

## 只由 check-export-isolation.ps1 挂到临时工程，随实际游戏主场景启动。
const DEBUG_DIR := "res://scripts/debug/"
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
const EventArt = preload("res://scripts/client/ui/map_event/map_event_art.gd")
const ShopArt = preload("res://scripts/client/ui/art/shop_art.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Tooltip = preload("res://scripts/client/ui/common/scroll_tooltip.gd")


func _ready() -> void:
	_verify.call_deferred()


func _check_chinese_wrap() -> bool:
	# Without exported ICU data the first line ends after "选 1".
	var label := RichTextLabel.new()
	Tooltip.configure_text(label)
	add_child(label)
	label.size = Vector2(220, 160)
	label.text = "选 1 名其他玩家，其下次掷骰移动固定走 1 格。"
	await get_tree().process_frame
	var valid := label.get_character_line(4) == 0 and label.get_character_line(label.text.length() - 1) == 1
	label.queue_free()
	return valid


func _verify() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	var main = get_tree().current_scene
	var client = get_node("/root/GameClient")
	var debug := OS.is_debug_build()
	var report := {"debug":debug, "release":OS.has_feature("release"), "devTools":args.has("--dev-tools"),
		"version":Engine.get_version_info().string, "scripts":[]}
	for stem: String in ["local_debug_game", "local_debug_panel", "debug_picker"]:
		if ResourceLoader.exists(DEBUG_DIR + stem + ".gd"):
			report.scripts.append(stem)
	client.start_local_game(108)
	main._skip_playback()
	await get_tree().process_frame
	var before: Dictionary = client._local_host._game.snapshot()
	report.local = client.is_local_game() and main.game_panel.is_visible_in_tree() and client.room.seat == "player2"
	var speed: Button = main.playback_speed
	var previous := speed.button_pressed
	speed.button_pressed = not previous
	report.speed = speed.is_visible_in_tree() and client.load_fast_playback() == (not previous) \
		and speed.text == ("1×" if previous else "2×") and main.speed_badge.text == speed.text \
		and client._local_host._game.snapshot() == before
	speed.button_pressed = previous
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_F3
		event.pressed = down
		get_viewport().push_input(event, true)
	await get_tree().process_frame
	report.chineseWrap = await _check_chinese_wrap()
	var valid: bool = report.chineseWrap and report.local and report.speed and debug == args.has("--expect-debug") and debug != report.release \
		and report.scripts.size() == (0 if args.has("--expect-stripped") else 3)
	report.shaders = []
	for stem: String in ["battle_landscape", "board_shade", "impact_flash", "map_landscape", "trail_surface"]:
		var shader := load("res://shaders/%s.gdshader" % stem) as Shader
		if shader != null and not shader.code.is_empty():
			report.shaders.append(stem)
	valid = valid and report.shaders.size() == 5
	if debug:
		var panel = main.local_menu.debug_panel
		report.open = client.can_debug_local() and panel != null and panel.is_visible_in_tree()
		if report.open:
			panel.commands.stock.pressed.emit()
			panel.commands.fill.pressed.emit()
			panel.close_button.pressed.emit()
		report.cards = client.room.state.players.player2.scrolls.size()
		report.gear = client.room.state.players.player2.equipment.size()
		var opening: Array = before.players.player2.scrolls
		var hand: Array = client.room.state.players.player2.scrolls
		valid = valid and report.open and hand.slice(0, opening.size()) == opening \
			and report.cards == opening.size() + 3 * Catalog.load_catalog().scrolls.size() \
			and report.gear == 5 and not main.local_menu.visible
	else:
		report.locked = not client.can_debug_local() and not client._local_host._game.has_method("edit")
		report.f3Closed = not main.local_menu.visible
		main.game_menu.pressed.emit()
		report.noEntry = main.local_menu.visible and main.local_menu.debug_button == null and main.local_menu.debug_panel == null
		main.local_menu.resume.pressed.emit()
		report.blocked = 0
		for pair: Array in [["grant", "might"], ["stock", null], ["clear", null], ["one", null], ["heal", null], ["fill", null], ["move", 95]]:
			for seat: String in ["player1", "player2"]:
				if not client.edit_local_game(seat, pair[0], pair[1]).is_empty():
					report.blocked += 1
		report.unchanged = before == client._local_host._game.snapshot()
		if report.scripts.has("local_debug_game"):
			var game = load(DEBUG_DIR + "local_debug_game.gd").new(108)
			report.directBlocked = not game.edit("player2", "stock").is_empty() and game.snapshot() == before
			valid = valid and report.directBlocked
		client.dispatch({"type":"rollMovement"})
		main._skip_playback()
		report.battle = client.room.state.phase.kind == "battle" and client.room.state.phase.battle.enemyId == "wolf"
		valid = valid and report.locked and report.f3Closed and report.noEntry and report.blocked == 14 and report.unchanged and report.battle
	if debug:
		client.start_local_game(108)
		main._skip_playback()
		client.dispatch({"type":"rollMovement"})
		main._skip_playback()
	await get_tree().process_frame
	var battle = main.battle_panel
	report.battleUI = battle.is_visible_in_tree() and battle.confirm.is_visible_in_tree() and battle.confirm.text.is_empty() \
		and battle.confirm.icon != null and battle.log_text.text.begins_with("第 1 轮\n") and battle.log_button.is_visible_in_tree() \
		and not main.overlay_host.has_node("DebugSeat") and main.game_menu.is_visible_in_tree() and main.speed_badge.is_visible_in_tree()
	valid = valid and report.battleUI
	report.giants = []
	for enemy: String in Giants.PORTRAITS:
		client.start_local_game(108)
		main._skip_playback()
		var host = client._local_host._game
		var state: Dictionary = host._state
		var player: Dictionary = state.players[state.activePlayerId]
		state.lastEvents = []
		if not Pve.start_battle(state, player, "boss", enemy, host._data):
			continue
		if enemy == "dragon":
			state.phase.battle.hpB = 39
			state.phase.battle.attacker = "b"
		client._publish_local_room()
		main._skip_playback()
		await get_tree().process_frame
		if battle.is_visible_in_tree() and battle.duel.vertical == (enemy == "frostFang") and battle.side_b.boss_name.is_visible_in_tree() \
				and battle.side_a.portrait.texture == Giants.traveler(Color(player.color), Giants.SUMMIT_HERO if enemy == "dragon" else Giants.BACK) \
				and battle.side_b.portrait.texture == Giants.PORTRAITS[enemy] \
				and battle.get_node("Stage/Scenery")._backdrop.texture == Giants.FLOORS[enemy]:
			report.giants.append(enemy)
		if enemy == "dragon":
			var material = battle.get_node("Stage/Scenery")._backdrop.material
			client.dispatch({"type":"submitScrollChoice", "side":"a", "instanceIds":[]})
			main._process(0.20 / battle.presentation_rate)
			report.dragonStrike = material.get_shader_parameter("ledge_y") > 0.0 and battle.duel.inline_dice \
				and battle.strike.is_visible_in_tree() and battle.strike.active \
				and main.playback.queue.current_event().get("abilitySource") == "dragon" and battle.side_a.change.visible
			main._skip_playback()
			report.dragonStrike = report.dragonStrike and not battle.strike.active
	valid = valid and report.giants.size() == 2 and report.get("dragonStrike", false)
	# 插画按事件 ID 动态加载，验证导出资源覆盖整个目录和两种显示方式。
	var events: Dictionary = Catalog.load_catalog().mapEvents
	var art := EventArt.new()
	report.eventArt = 0
	for id: String in events:
		art.set_event(id, events[id].category)
		if art.picture != null and art.picture.get_size() == Vector2(144, 144):
			report.eventArt += 1
	valid = valid and report.eventArt == events.size() and report.eventArt > 0
	for sample: Array in [[14, "fallingRocks", false], [41, "campfire", true]]:
		client.start_local_game(sample[0])
		main._skip_playback()
		client.dispatch({"type":"rollMovement"})
		main._skip_playback()
		await get_tree().process_frame
		var modal = main.map_event_overlay
		valid = valid and modal.is_visible_in_tree() and modal.art.id == sample[1] \
			and modal.showing_rewards() == sample[2] and not modal.options.buttons.ack.disabled
	# 商栈场景和货架图集按需加载，需要在导出后的资源包内复核。
	report.shopScenes = 0
	for id: String in ShopArt.PORTRAITS:
		if ShopArt.portrait(id) != null and ShopArt.backdrop(id) != null:
			report.shopScenes += 1
	report.shopItems = 0
	var goods: Array = Catalog.load_catalog().equipment.keys() + Catalog.load_catalog().statGrowth.keys() + ["mystery", "healing", "purse"]
	for id: String in goods:
		if ShopArt.icon(id) != null:
			report.shopItems += 1
	valid = valid and report.shopScenes == 4 and report.shopItems == goods.size()
	client.start_local_game(10)
	main._skip_playback()
	client.dispatch({"type":"rollMovement"})
	main._skip_playback()
	await get_tree().process_frame
	var shop = main.shop_casino_overlay
	report.shop = shop.is_visible_in_tree() and shop.scenery.picture != null and shop.counter.place == "foothill" \
		and shop.options.buttons.size() == 6 and not shop.options.buttons["offer-0"].disabled
	report.shopMenu = main.game_menu.is_visible_in_tree() and not main.overlay_host.has_node("DebugSeat") \
		and main.game_menu.get_global_rect().end.x + 8 == speed.global_position.x
	main.game_menu.pressed.emit()
	report.shopMenu = report.shopMenu and main.local_menu.visible and not main.game_menu.visible
	main.local_menu.resume.pressed.emit()
	report.shopMenu = report.shopMenu and main.game_menu.is_visible_in_tree() and shop.is_visible_in_tree()
	if report.shop:
		shop.options.buttons["offer-0"].pressed.emit()
		main._skip_playback()
		report.shop = shop.is_visible_in_tree() and shop.options.buttons["offer-0"].disabled \
			and client.room.state.players[client.room.seat].gold == 10
	valid = valid and report.shop and report.shopMenu
	report.regionalShops = []
	for region: String in ["mountainside", "summit"]:
		if await _check_market(main, client, region):
			report.regionalShops.append(region)
	valid = valid and report.regionalShops.size() == 2
	report.workshop = await _check_workshop(main, client)
	valid = valid and report.workshop
	if DisplayServer.get_name() != "headless":
		report.displays = []
		var window := get_window()
		var original := window.current_screen
		if window.mode == Window.MODE_WINDOWED:
			for index in DisplayServer.get_screen_count():
				window.current_screen = index
				await get_tree().process_frame
				await get_tree().process_frame
				report.displays.append([window.current_screen, DisplayServer.screen_get_dpi(index)])
				valid = valid and window.current_screen == index and main.size == Vector2(960, 540)
			window.current_screen = original
		report.output = str(window.size)
		report.canvas = str(main.size)
		valid = valid and main.size == Vector2(960, 540)
	print("Isolation %s %s" % ["PASS" if valid else "FAIL", JSON.stringify(report)])
	get_tree().quit(0 if valid else 1)


## 导出包中也要按实际格子加载店景、陈列台和按钮，并能从店主菜单回到可买的同一货架。
func _check_market(main, client, region: String) -> bool:
	client.start_local_game(10)
	main._skip_playback()
	var state: Dictionary = client._local_host._game._state
	var hero: Dictionary = state.players[state.activePlayerId]
	for tile: Dictionary in state.map.tiles:
		if tile.type == "shop" and tile.region == region:
			hero.position = tile.id - 1
			hero.forcedMovementRoll = 1
			hero.gold = 850
			break
	client._publish_local_room()
	client.dispatch({"type":"rollMovement"})
	main._skip_playback()
	await get_tree().process_frame
	var shop = main.shop_casino_overlay
	var theme: Dictionary = ShopArt.MARKETS[region]
	if not shop.is_visible_in_tree() or shop.counter.place != region or shop.scenery.picture != theme.room \
			or theme.displays.get_size() != Vector2(288, 128) or theme.nav.get_size() != Vector2(78, 72) \
			or shop.options.buttons.size() != 6 or not shop.counter.market.merchant.is_visible_in_tree():
		return false
	shop.counter.market.merchant.pressed.emit()
	if not shop.counter.sell.is_visible_in_tree() or not shop.counter.market.close_menu():
		return false
	var price: int = client.room.state.phase.shop.offers[0].price
	shop.options.buttons["offer-0"].pressed.emit()
	main._skip_playback()
	return shop.is_visible_in_tree() and shop.options.buttons["offer-0"].disabled \
		and client.room.state.players[client.room.seat].gold == 850 - price


## 真实导出资源中验证新工具、等比视口和一次完整的选材与铭刻。
func _check_workshop(main, client) -> bool:
	var window := get_window()
	if window.content_scale_size != Vector2i(960, 540) or window.content_scale_aspect != Window.CONTENT_SCALE_ASPECT_KEEP:
		return false
	client.start_local_game(59)
	var game = client._local_host._game
	var hero: Dictionary = game._state.players[client.room.seat]
	hero.gold = 240
	hero.scrolls.clear()
	Resources.grant_equipment(game._state, hero, game._data, "echoBlade")
	Resources.grant_scroll(game._state, hero, game._data, "precision")
	client._publish_local_room()
	main._skip_playback()
	client.dispatch({"type":"rollMovement"})
	main._skip_playback()
	await get_tree().process_frame
	var forge = main.overlay_host.forge_overlay
	if not forge.is_visible_in_tree() or forge.BACKDROP.get_size() != Vector2(480, 270) \
			or forge.Fixtures.Tools.get_size() != Vector2(128, 64) or forge.inscribe.disabled:
		return false
	forge.inscribe.pressed.emit()
	if not forge.preview.text.contains("精准卷轴") or not forge.balance.text.contains("160"):
		return false
	forge.submit.pressed.emit()
	main._skip_playback()
	var after: Dictionary = client.room.state.players[client.room.seat]
	return after.gold == 160 and after.scrolls.is_empty() and after.equipment.front().get("inscription") == "precision" \
		and not forge.submit.visible and forge.stage.is_visible_in_tree()
