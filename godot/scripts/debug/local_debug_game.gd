extends "res://scripts/shared/session/local_game.gd"

## 仅供开发版的本机双人会话使用。普通房主没有这些方法，也不接受调试动作。
const Resources = preload("res://scripts/shared/rules/resources.gd")
const CATEGORIES := ["weapon", "armor", "shoes", "accessory"]
# 固定选择有可见属性加成的装备，不推进对局随机数。饰品优先补不同种类。
const KIT := ["sword", "shield", "windboundWraps", "charm", "inkBambooBracelet"]
const MAP_PHASES := ["awaitingRoll", "turnComplete"]


func edit_reason(seat: String, command: String, value: Variant = null) -> String:
	if not OS.is_debug_build() or not has_seat(seat) or _seats.size() != 2:
		return "仅开发版的本机双人对局可用"
	var player: Dictionary = _state.players[seat]
	var phase: Dictionary = _state.phase
	var kind: String = phase.kind
	if kind == "gameOver":
		return "对局已结束，请先重新开局"
	if kind == "pvpPenalty":
		return "请先选择战败代价，再修改对局"
	if kind in ["tradeOffer", "tradeConfirmation"] and command in ["grant", "stock", "clear", "fill", "move"]:
		return "请先完成或取消交易，再修改手牌、装备或位置"
	match command:
		"grant", "stock", "clear":
			if kind == "handOverflow" or _state.has("pendingHands"):
				return "请先完成手牌取舍"
			if command == "grant" and (value is not String or not _data.scrolls.has(value)):
				return "请选择有效的卷轴"
			if command == "grant" and Resources.Hand.full(player, _data):
				return "常驻手牌已满，请先腾出位置"
			if kind in ["scrollTargetChoice", "scrollDiscardChoice", "mapEventScrollChoice"]:
				return "请先完成当前卷轴选择"
			if command == "clear":
				if kind == "battle":
					var battle: Dictionary = phase.battle
					for side: String in ["a", "b"]:
						if battle.get(side + "PlayerId") == seat and battle["choice" + side.to_upper()].status != "pending":
							# 不通过禁用状态透露对手选了牌还是空过。
							return "该席已提交选择，请先结算本轮"
				if kind in ["treasureReward", "pveReward", "mapEventNotice", "equipmentChoice", "casino", "shop"]:
					return "请先处理当前物品或奖励"
				if player.scrolls.is_empty():
					return "手牌已空"
		"fill":
			if value != null and (value is not String or value not in CATEGORIES):
				return "请选择有效的装备类别"
			if kind in ["equipmentChoice", "mapEventEquipmentChoice"]:
				return "请先完成装备选择"
			if _missing_items(player, value).is_empty():
				return "装备槽已满"
		"one", "heal":
			return ""
		"move":
			if kind not in MAP_PHASES:
				return "请先完成当前阶段，再移动棋子"
			if value is not int or value < 0 or value >= _state.map.tiles.size():
				return "请选择有效的地图格"
			if player.position == value:
				return "目标已在该格"
		_:
			return "未知调试操作"
	return ""


func _missing_items(player: Dictionary, category: Variant) -> Array[String]:
	var result: Array[String] = []
	var equipped := {}
	var remaining: Dictionary = _data.slots.duplicate()
	for item: Dictionary in player.equipment:
		equipped[item.kind] = true
		remaining[_data.equipment[item.kind].category] -= 1
	for kind: String in KIT:
		var slot: String = _data.equipment[kind].category
		if (category == null or slot == category) and remaining[slot] > 0 and not equipped.has(kind):
			result.append(kind)
			remaining[slot] -= 1
	return result


func _give(state: Dictionary, player: Dictionary, kind: String) -> void:
	player.scrolls.append({"kind":kind, "instanceId":State.make_instance_id(state, "dbg-scroll")})


func edit(seat: String, command: String, value: Variant = null) -> String:
	var reason := edit_reason(seat, command, value)
	if not reason.is_empty():
		return reason
	var draft := State.clone_game_state(_state)
	var player: Dictionary = draft.players[seat]
	var old_max := int(player.maxHp)
	match command:
		"grant":
			_give(draft, player, value)
		"stock":
			# 掉落池不含部分特殊卷轴，调试手牌必须覆盖完整目录。
			for kind: String in _data.scrolls:
				for i in 3:
					_give(draft, player, kind)
		"clear":
			player.scrolls.clear()
		"fill":
			for kind: String in _missing_items(player, value):
				var item := {"kind":kind, "instanceId":State.make_instance_id(draft, "dbg-equip")}
				if not Resources.apply_equipment_stats(draft, player, item, _data):
					return "装备属性未能应用，已保留原状态"
		"one", "heal":
			player.hp = 1 if command == "one" else player.maxHp
		"move":
			player.position = value
	if draft.phase.kind == "battle" and command in ["one", "heal", "fill"]:
		var battle: Dictionary = draft.phase.battle
		for side: String in ["a", "b"]:
			if battle.get(side + "PlayerId") == seat:
				var hp_key := "hp" + side.to_upper()
				# PvP 有独立战斗血量，补装时只增加上限差值，不能抹去本轮所受伤害。
				if command == "fill":
					battle[hp_key] = clampi(battle[hp_key] + player.maxHp - old_max, 1, player.maxHp)
				else:
					battle[hp_key] = player.hp
	# 正式装备计算会产生属性事件。调试改动不占用这些事件编号，也不播放旧事件。
	draft.lastEvents = []
	draft.nextEventId = _state.nextEventId
	_state = draft
	return ""
