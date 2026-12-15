extends RefCounted

## 直接发出按钮信号也要经过界面权限判断，包括禁用按钮的反例。
var main: Node
var check: Callable
var state: Dictionary
var actions: Array[Dictionary] = []


func _init(check_fn: Callable, scene: Node, fixture: Dictionary) -> void:
	check = check_fn
	main = scene
	state = fixture


func _capture(action: Dictionary) -> void:
	actions.append(action)


func _press(button: Button, expected: Dictionary) -> void:
	check.call(button.is_visible_in_tree() and not button.disabled, "enabled: %s %s" % [button.text, expected])
	actions.clear()
	button.pressed.emit()
	check.call(actions == [expected], "exact action %s, received %s" % [expected, actions])


func _locked(button: Button) -> void:
	check.call(button.is_visible_in_tree() and button.disabled, "disabled: " + button.text)
	actions.clear()
	button.pressed.emit()
	check.call(actions.is_empty(), "disabled action ignored: " + button.text)


func _step() -> void:
	main._process(main.playback.queue.remaining_ms() / 1000.0)


## 为对手构造独立暗牌视图。阶段特有的脱敏规则仍由用例负责。
func _seat_view(viewer: String) -> Dictionary:
	var view := state.duplicate(true)
	for id: String in view.turnOrder:
		if id != viewer:
			view.players[id].scrolls = view.players[id].scrolls.map(func(card: Dictionary) -> Dictionary:
				return {"instanceId": card.instanceId, "hidden": true})
	return view


func _send_room(snapshot: Dictionary) -> void:
	main.get_node("/root/GameClient").room_changed.emit(JSON.parse_string(JSON.stringify(snapshot)))
