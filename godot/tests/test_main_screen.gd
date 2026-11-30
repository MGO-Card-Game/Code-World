extends RefCounted

## 主界面：手牌排布与点击落点、卡牌说明、冒险手记的按住与清空、棋子和阶段页签。

const ScrollCardNode = preload("res://scripts/ui/scroll_card.gd")
const KINDS := ["plunder", "remoteDice", "might", "guard", "fate", "steadfast", "anywhereDoor",
	"shortRangeTeleportCharm", "heavyStrike", "somersault", "frostNail", "regenerativeTonic", "reverseScale", "bodySwap"]
const A := "player1"
const B := "player2"

var check: Callable
var main: Node
var state: Dictionary
var code := "MAINS"


func _init(check_fn: Callable, scene: Node, fixture: Dictionary) -> void:
	check = check_fn
	main = scene
	state = fixture


func run() -> void:
	var actions: Array[Dictionary] = []
	var capture := func(action: Dictionary) -> void: actions.append(action)
	main.router.dispatch_callable = capture
	main.roster.dispatch_callable = capture
	await _test_hand_layouts()
	await _test_card_clicks()
	await _test_card_detail()
	_test_journal()
	_test_board_markers()
	await _test_board_fits()
	main.get_node("/root/GameClient").room_closed.emit("已关闭")


func _broadcast(viewer := A) -> void:
	main.get_node("/root/GameClient").room_changed.emit(JSON.parse_string(JSON.stringify({
		"code": code, "seat": viewer, "hostSeat": A, "status": "playing", "state": state})))


func _deal(count: int) -> void:
	state.players[A].scrolls = []
	state.viewerPlayableScrollIds.map = []
	for index in count:
		state.players[A].scrolls.append({"instanceId": "h%d" % index, "kind": KINDS[index]})
	state.lastEvents = []
	_broadcast()


func _settle() -> void:
	for frame in 3:
		await main.get_tree().process_frame


func _cards() -> Array:
	return main.roster.hand_list.get_children().filter(func(node: Node) -> bool: return node is ScrollCardNode)


## 当前页上的卡牌：停在屏幕外的不算。
func _on_page() -> Array:
	var rail: Rect2 = main.roster.hand_list.get_global_rect().grow(1.0)
	return _cards().filter(func(card: Control) -> bool: return rail.encloses(card.get_global_rect()))


## 每张牌没被下一张盖住的宽度。
func _exposed(cards: Array) -> float:
	var narrowest := 999.0
	for index in cards.size() - 1:
		narrowest = minf(narrowest, cards[index + 1].global_position.x - cards[index].global_position.x)
	return narrowest


func _test_hand_layouts() -> void:
	_deal(5)
	await _settle()
	var shown := _on_page()
	check.call(shown.size() == 5 and shown.all(func(card) -> bool: return not card.narrow) and _exposed(shown) == 58.0, "five cards keep full faces with a slight overlap")
	check.call(not main.roster.hand_list.next.is_visible_in_tree(), "no pager for a short hand")
	check.call(shown.all(func(card) -> bool: return card.sigil_label.text.length() == 1), "card faces show the type sigil and no rarity text")

	_deal(10)
	await _settle()
	shown = _on_page()
	check.call(shown.size() == 10 and shown.all(func(card) -> bool: return card.narrow) and _exposed(shown) >= 30.0, "ten cards switch to narrow faces and keep their names exposed")

	_deal(14)
	await _settle()
	var rail: Control = main.roster.hand_list
	shown = _on_page()
	check.call(shown.size() == 8 and _cards().size() == 14 and _exposed(shown) >= 30.0, "long hand pages by eight")
	check.call(rail.next.is_visible_in_tree() and rail.next.text.ends_with("6") and rail.previous.disabled, "pager counts hidden cards")
	rail.next.pressed.emit()
	await _settle()
	shown = _on_page()
	check.call(shown.size() == 6 and shown[0].card_name == "heavyStrike".replace("heavyStrike", "痛击") and rail.previous.text.ends_with("8") and rail.next.disabled, "second page shows the rest")
	_deal(5)
	await _settle()
	check.call(_on_page().size() == 5 and rail.page == 0 and not rail.next.visible, "page resets when the hand shrinks")


## 交叠时点哪张露出的部分就该点中哪张。
func _test_card_clicks() -> void:
	for count: int in [5, 10]:
		_deal(count)
		await _settle()
		var cards := _on_page()
		var hits: Array[int] = []
		var listeners: Array[Callable] = []
		for index in cards.size():
			var listener := func() -> void: hits.append(index)
			listeners.append(listener)
			cards[index].pressed.connect(listener)
		for index in cards.size():
			var point: Vector2 = cards[index].global_position + Vector2(12, 40)
			var viewport: Viewport = main.get_viewport()
			var motion := InputEventMouseMotion.new()
			motion.position = point
			viewport.push_input(motion, true)
			for down in [true, false]:
				var press := InputEventMouseButton.new()
				press.position = point
				press.button_index = MOUSE_BUTTON_LEFT
				press.pressed = down
				viewport.push_input(press, true)
			if main.inspect_overlay.visible:
				main._close_inspect()
				await _settle()
		check.call(hits == range(cards.size()), "each exposed strip clicks its own card with %d cards: %s" % [count, hits])
		for index in cards.size():
			cards[index].pressed.disconnect(listeners[index])


func _test_card_detail() -> void:
	_deal(5)
	await _settle()
	var card: Button = _cards()[2]
	var rest := card.get_global_rect()
	card.mouse_entered.emit()
	check.call(main.router.card_detail.visible and main.router.card_detail.text.begins_with("力量卷轴：本次攻击 +3") and not main.router.message.visible, "hovered card explains itself in the dock")
	check.call(card.face.position.y < 0 and card.z_index > 0 and card.get_global_rect() == rest, "face lifts while the click area stays put")
	card.mouse_exited.emit()
	check.call(not main.router.card_detail.visible and main.router.message.visible and card.face.position.y == 0, "leaving restores the narration")
	card.mouse_entered.emit()
	_deal(2)
	check.call(not main.router.card_detail.visible and main.router.message.visible, "detail clears when the hovered card leaves the hand")


func _test_journal() -> void:
	state.history = [{"text": "旧事二"}, {"text": "旧事一"}]
	state.lastEvents = []
	_broadcast()
	var journal: Node = main.roster.journal
	check.call(journal.texts() == ["旧事二", "旧事一"], "journal lists history newest first")
	var next_id: int = main.playback.queue.watermark() + 1
	state.history = [{"text": "结局"}, {"text": "旧事二"}, {"text": "旧事一"}]
	state.lastEvents = [{"id": next_id, "type": "narration", "text": "途中"}]
	_broadcast()
	check.call(journal.texts() == ["旧事二", "旧事一"], "journal does not run ahead of playback")
	main._skip_playback()
	check.call(journal.texts() == ["结局", "旧事二", "旧事一"], "journal catches up after playback")
	state.history = [{"text": "另一席看到的内容"}]
	state.lastEvents = [{"id": next_id + 1, "type": "narration", "text": "换席"}]
	_broadcast(B)
	check.call(journal.texts().is_empty(), "seat change drops the previous seat's lines at once")
	main._skip_playback()
	check.call(journal.texts() == ["另一席看到的内容"], "new seat gets its own history")
	code = "MAIN2"
	state.history = []
	state.lastEvents = []
	_broadcast()
	check.call(journal.texts().is_empty(), "new room starts an empty journal")


## 在最小画布、4 人局、底栏各种状态下，整圈 32 格互不重叠，对局区不超出分给它的高度。
func _test_board_fits() -> void:
	state.map.tiles = []
	for index in 32:
		state.map.tiles.append({"id": index, "region": "foothill", "type": "event", "label": "岔路奇遇"})
	for extra: String in ["player3", "player4"]:
		var player: Dictionary = state.players[B].duplicate(true)
		player.id = extra
		state.players[extra] = player
		state.turnOrder.append(extra)
		state.playerDerived[extra] = state.playerDerived[B].duplicate(true)
	var encounter := {"kind": "encounterDecision", "encounter": {"tileIndex": 1, "aPlayerId": A, "bPlayerId": B,
		"choiceA": {"status": "pending"}, "choiceB": {"status": "pending"}}}
	for phase: Dictionary in [{"kind": "awaitingRoll"}, {"kind": "turnComplete"}, encounter]:
		state.phase = phase
		_deal(10)
		await _settle()
		var board: Control = main.board
		var tiles: Array = board.get_children().filter(func(node: Node) -> bool: return node.get_class() == "Button" and node.has_node("Art"))
		var clashes := 0
		for i in tiles.size():
			for j in range(i + 1, tiles.size()):
				clashes += int(tiles[i].get_rect().intersects(tiles[j].get_rect()))
		var boss: Control = board._boss_button
		var covered := tiles.filter(func(tile: Control) -> bool: return tile.get_rect().intersects(boss.get_rect()))
		var inside := tiles.all(func(tile: Control) -> bool: return Rect2(Vector2.ZERO, board.size).encloses(tile.get_rect()))
		check.call(tiles.size() == 32 and clashes == 0 and covered.is_empty() and inside,
			"full ring fits without overlap in %s: %d tiles, %d clashes, %d under boss card" % [phase.kind, tiles.size(), clashes, covered.size()])
		var area: Rect2 = main.game_panel.get_parent().get_global_rect().grow(0.5)
		check.call(area.encloses(main.game_panel.get_global_rect()), "game screen keeps its height in " + phase.kind)


func _test_board_markers() -> void:
	state.players[A].position = 1
	state.players[B].position = 1
	state.activePlayerId = A
	state.lastEvents = []
	_broadcast()
	main.board.region_tabs.get_child(0).pressed.emit()
	var camp: Button = main.board.get_child(1)
	var mine := camp.get_node(A) as TextureRect
	var theirs := camp.get_node(B) as TextureRect
	check.call(mine.active and not theirs.active, "only the active pawn is marked")
	check.call(absf(mine.position.x - theirs.position.x) >= 17.0 and mine.position.y < 0, "shared tile spreads pawns above the label")
	check.call(mine.texture != theirs.texture, "pawns wear their own player colour")
	check.call(main.board.region_tabs.get_child(0).travelers.get_child_count() == 2 and main.board.region_tabs.get_child(1).travelers.get_child_count() == 0, "stage tabs show who is there")
