extends SceneTree

const Client = preload("res://scripts/net/game_client.gd")
const EngineErrors = preload("res://tests/engine_errors.gd")
const Pointer = preload("res://tests/test_battle_pve.gd")

var client: Client
var main: Node
var identities: DirAccess
var errors := EngineErrors.new()
var failure := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	OS.add_logger(errors)
	identities = DirAccess.create_temp("dicebound_solo_")
	client = root.get_node("GameClient")
	client.identity_path = identities.get_current_dir().path_join("solo.cfg")
	if "--muted" in OS.get_cmdline_user_args():
		client.save_muted(true, true)
	client.error_received.connect(func(reason: String) -> void: failure = reason)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.lobby_panel.show_dev_tools = true
	await process_frame
	await process_frame
	await _play()
	main.free()
	client.leave_room()
	if FileAccess.file_exists(client.identity_path):
		DirAccess.remove_absolute(client.identity_path)
	identities = null
	await process_frame
	await process_frame
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	OS.remove_logger(errors)
	var passed := failure.is_empty() and errors.count == 0 and orphans == 0
	print("Solo debug smoke %s: %s, %d runtime errors, %d orphan nodes" % [
		"PASS" if passed else "FAIL", failure, errors.count, orphans])
	quit(0 if passed else 1)


func _play() -> void:
	if not await _update(Pointer.click_button.bind(main.solo_debug_button), "awaitingRoll"):
		return
	if not client.room.get("soloDebug", false) or not main.game_panel.is_visible_in_tree():
		failure = "lobby button did not open a solo game"
		return
	var before := client.room.duplicate(true)
	var key := InputEventKey.new()
	key.keycode = KEY_F3
	key.pressed = true
	root.push_input(key, true)
	if client.can_debug_local() or client.edit_local_game(client.room.seat, "stock").is_empty() \
			or client.room != before or not client._in_flight_request.is_empty() or main.local_menu.visible:
		failure = "online solo mode accepted an offline edit or opened its panel"
		return
	if not await _update(client.dispatch.bind({"type": "restart", "seed": 52}), "awaitingRoll"):
		return
	var first_seat: String = client.room.seat
	main._skip_playback()
	if not await _update(main.router.movement_die.pressed.emit, "treasureReward"):
		return
	main._skip_playback()
	if main.overlay_host.has_node("DebugSeat") or not main.game_menu.is_visible_in_tree() or not main.outcome_overlay.options.visible:
		failure = "reward overlay should expose the menu and action without a duplicate seat label"
		return
	if not await _update(main.outcome_overlay.options.get_child(0).pressed.emit, "turnComplete"):
		return
	main._skip_playback()
	if not await _update(main.router.end_turn.pressed.emit, "awaitingRoll"):
		return
	if client.room.seat == first_seat or not main.roster._cards[client.room.seat].hp_bar.large or main.game_room_code.visible:
		failure = "end turn did not hand the window to the other seat"
		return
	var hand: Array = client.room.state.players[first_seat].scrolls
	if hand.is_empty() or not hand.all(func(card: Dictionary) -> bool: return card.get("hidden", false) and not card.has("kind")):
		failure = "previous seat's hand was not concealed"
		return
	main._skip_playback()
	if not main.roster.journal.texts().front().begins_with("第 2 回合 · 轮到"):
		failure = "turn handoff missing from the receiving seat's journal"
		return
	if await _update(main.router.movement_die.pressed.emit, "mapEventNotice"):
		await _reward_cases()


## 由房间服实际生成各种奖励，鼠标领取后按本席快照复查背包，防止重复发奖。
func _reward_cases() -> void:
	var captures := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--captures="):
			captures = arg.trim_prefix("--captures=")
	for sample: Array in [
		[52, "treasureReward", ["+50 金币", "太空步"], "50 → 100"],
		[9, "mapEventNotice", ["回城卷轴"]],
		[24, "mapEventNotice", ["+250 金币"], "50 → 300"],
		[34, "blessingReward", ["命运垂青"]],
		[38, "mapEventNotice", ["旧骑士长剑"]],
		[41, "mapEventNotice", ["野味", "野味"]],
		[12, "treasureReward", ["箱子里空空如也。"]],
	]:
		if not await _first_roll(sample[0], sample[1]):
			return
		var overlay = main.map_event_overlay if sample[1] == "mapEventNotice" else main.outcome_overlay
		var names := []
		for slot in overlay.loot.get_children():
			names.append(slot.find_child("CardName", true, false).text)
		if not overlay.is_visible_in_tree() or not overlay.get_theme_stylebox("panel") is StyleBoxEmpty \
				or names != sample[2] or overlay.body_scroll.get_v_scroll_bar().visible:
			failure = "seed %d, unexpected reward layout or items %s" % [sample[0], names]
			return
		if sample.size() > 3 and overlay.loot.get_child(0).get_node("Note").text != sample[3]:
			failure = "wrong gold balance at seed %d" % sample[0]
			return
		if not captures.is_empty():
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(captures.path_join("reward-%d.png" % sample[0])) != OK:
				failure = "could not capture reward %d" % sample[0]
				return
		var player: Dictionary = client.room.state.players[client.room.seat].duplicate(true)
		if not await _update(Pointer.click_button.bind(overlay.options.get_child(0)), "turnComplete"):
			return
		if player != client.room.state.players[client.room.seat]:
			failure = "claiming twice changed inventory at seed %d" % sample[0]
			return
	if not await _first_roll(10, "shop"):
		return
	var shop = main.shop_casino_overlay
	if not await _update(Pointer.click_button.bind(shop.options.buttons["offer-0"]), "shop"):
		return
	var deadline := Time.get_ticks_msec() + 4000
	var saw_card := false
	while main.playback.is_playing() and Time.get_ticks_msec() < deadline:
		var face := main.outcome_overlay.loot.find_child("Scroll", true, false) as ScrollCard
		if face != null and face.is_visible_in_tree() and face.card_name == "八面骰印":
			saw_card = true
		await process_frame
	if not saw_card or not shop.is_visible_in_tree() or not shop.options.buttons["offer-0"].disabled:
		failure = "seed 10, purchase did not show the card and restore the sold shelf"
		return
	print("Reward smoke PASS: 7 receipts, inventory unchanged, shop purchase auto-return")


func _first_roll(seed_value: int, phase: String) -> bool:
	if not await _update(client.dispatch.bind({"type": "restart", "seed": seed_value}), "awaitingRoll"):
		return false
	main._skip_playback()
	await process_frame
	await process_frame
	if not await _update(Pointer.click_button.bind(main.router.movement_die), phase):
		return false
	main._skip_playback()
	for i in 4:
		await process_frame
	return true


func _update(send: Callable, expected_phase: String) -> bool:
	var before := client.room
	send.call()
	var deadline := Time.get_ticks_msec() + 4000
	while is_same(before, client.room) and failure.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	if failure.is_empty():
		if is_same(before, client.room):
			failure = "timed out waiting for " + expected_phase
		elif client.room.state.phase.kind != expected_phase:
			failure = "expected %s, received %s" % [expected_phase, client.room.state.phase.kind]
	return failure.is_empty()
