class_name MapEventOverlay
extends "res://scripts/ui/reward_modal.gd"

const Playback = preload("res://scripts/anim/playback_controller.gd")
const Router = preload("res://scripts/ui/phase_overlay_router.gd")
const CATEGORIES := {"recovery": "休整", "hazard": "险情", "reward": "机遇", "boon": "际遇", "casino": "赌局"}
const CONTINUE_LABELS := {
	"casino": "走进赌场", "equipmentChoice": "处理装备", "mapEventScrollChoice": "选择卷轴",
	"mapEventEquipmentChoice": "决定是否交易", "mapEventTravelChoice": "决定是否启程",
	"mapEventHarmonyChoice": "选择调和方向", "resolveTile": "追踪精英",
}

var _event_items: Array = []


func _ready() -> void:
	super._ready()
	emblem.texture = Sprites.scaled("quest", 24)


func set_game_state(state: Dictionary, viewer: String, playback: Playback, router: Router) -> void:
	var phase: Dictionary = state.get("phase", {})
	var kind: String = phase.get("kind", "")
	var key := []
	var decision: Dictionary
	var ready_to_show := not playback.is_playing()
	match kind:
		"mapEventNotice":
			decision = phase.notice
			key = [kind, state.turn, viewer, decision.playerId, decision.kind, decision.get("revealAfterEventId")]
			ready_to_show = router.presentation_ready(decision.get("revealAfterEventId"))
		"mapEventScrollChoice", "mapEventEquipmentChoice", "mapEventTravelChoice", "mapEventHarmonyChoice":
			decision = phase.choice
			key = [kind, state.turn, viewer, decision.playerId, decision.eventKind, decision.effectIndex,
				decision.get("targetTileIndex")]
	if key != phase_key:
		_event_items = []
		_set_phase_key(key)
	if kind == "mapEventNotice" and _event_items.is_empty() and Catalog.map_event_info(decision.kind).get("category") == "reward":
		_event_items = _collect_rewards(decision, state, decision.playerId == viewer)
	visible = not key.is_empty() and ready_to_show and playback.lingering_battle.is_empty() and not playback.waiting_for_landing()
	if not visible:
		return
	var player: Dictionary = state.players[decision.playerId]
	var mine: bool = decision.playerId == viewer
	var event := Catalog.map_event_info(decision.kind if kind == "mapEventNotice" else decision.eventKind)
	_set_reward_layout(not _event_items.is_empty())
	waiting.visible = not mine
	options.visible = mine
	options.locked = playback.is_playing()
	skip.visible = options.locked
	kicker.text = event.name
	waiting.text = "等待%s确认……" % player.name
	match kind:
		"mapEventNotice":
			if _reward_layout:
				_show_receipt(decision, event, mine)
				return
			kicker.text = CATEGORIES[event.category]
			title.text = event.name
			var lines := PackedStringArray([event.description])
			for line: Dictionary in decision.lines:
				lines.append(line.text)
			details.text = "\n".join(lines)
			if mine:
				var label: String = CONTINUE_LABELS.get(decision.get("resume", {}).get("kind", ""), "继续前行")
				options.set_action("ack", "事件结算中……" if options.locked else label, {"type": "acknowledgeMapEvent"})
		"mapEventScrollChoice", "mapEventEquipmentChoice":
			_show_cards(kind == "mapEventScrollChoice", player, decision, mine)
		"mapEventTravelChoice":
			var target: String = state.map.tiles[int(decision.targetTileIndex)].label
			title.text = "%s是否搭乘商队？" % player.name
			details.text = "支付 %d 金币前往%s并进入商店。当前持有 %d 金币。" % [decision.price, target, player.gold]
			waiting.text = "等待%s决定是否启程……" % player.name
			if mine:
				options.set_action("accept", "支付 %d 金币 · 前往%s" % [decision.price, target],
					{"type": "chooseMapEventTravel", "accept": true}, player.gold < decision.price)
				options.set_action("decline", "放弃行程", {"type": "chooseMapEventTravel", "accept": false})
		"mapEventHarmonyChoice":
			var amount: int = decision.amount
			title.text = "%s要如何调和攻守？" % player.name
			details.text = "当前基础攻击 %d，基础防御 %d。可以转换 %d 点属性。" % [player.baseAttack, player.baseDefense, amount]
			waiting.text = "等待%s选择调和方向……" % player.name
			if mine:
				options.set_action("attack", "基础攻击 -%d → 基础防御 +%d" % [amount, amount],
					{"type": "chooseMapEventHarmony", "option": "attackToDefense"}, player.baseAttack < amount)
				options.set_action("defense", "基础防御 -%d → 基础攻击 +%d" % [amount, amount],
					{"type": "chooseMapEventHarmony", "option": "defenseToAttack"}, player.baseDefense < amount)
				options.set_action("decline", "放弃调和", {"type": "chooseMapEventHarmony", "option": "decline"})


## 只读取本次行动中、事件边界之后发给该玩家的物品。通知没有发放列表，
## 因此同一通知的后续空广播沿用已收到的条目，切席时全部丢弃。
func _collect_rewards(notice: Dictionary, state: Dictionary, mine: bool) -> Array:
	var entries := []
	var owner: String = notice.playerId
	var boundary := int(notice.get("revealAfterEventId", 0))
	for ev: Dictionary in state.get("lastEvents", []):
		if int(ev.id) <= boundary:
			continue
		if ev.type == "scrollTransferred" and ev.toId == owner:
			var donor: String = state.players[ev.fromId].name
			entries.append(_event_scroll(ev, mine, "来自" + donor))
		elif ev.get("playerId") == owner:
			match ev.type:
				"scrollGranted":
					entries.append(_event_scroll(ev, mine, "事件奖励"))
				"equipmentGranted":
					entries.append(LootCards.item("equipment", ev.kind, "事件奖励"))
				"goldChanged":
					if ev.get("reason") == "event" and ev.to > ev.from:
						entries.append(LootCards.coins(ev, "事件奖励"))
	var resume: Dictionary = notice.get("resume", {})
	if resume.get("kind") == "equipmentChoice" and resume.choice.playerId == owner:
		entries.append(LootCards.item("equipment", resume.choice.offered.kind, "待选择"))
	return entries


func _event_scroll(ev: Dictionary, mine: bool, source: String) -> Dictionary:
	return LootCards.item("scroll", ev.get("kind", "") if mine else "", source, "一张卷轴")


func _show_receipt(notice: Dictionary, event: Dictionary, mine: bool) -> void:
	kicker.text = event.name
	var lines := PackedStringArray()
	for line: Dictionary in notice.lines:
		# 篝火会发送两次相同的旁白，两张牌都展示，文案只读一次。
		var text: String = line.text if mine else line.get("secret", {}).get("publicText", line.text)
		if text not in lines:
			lines.append(text)
	title.text = "  ·  ".join(lines) if not lines.is_empty() else CATEGORIES[event.category]
	loot.present(_event_items)
	if mine:
		var label: String = CONTINUE_LABELS.get(notice.get("resume", {}).get("kind", ""), "收下奖励")
		_claim("acknowledgeMapEvent", label, "ack")


func _show_cards(scrolls: bool, player: Dictionary, choice: Dictionary, mine: bool) -> void:
	title.text = ("%s选择要复制的卷轴" if scrolls else "%s是否交出一件装备？") % player.name
	details.text = "保留原卷轴，复制品加入手牌。" if scrolls else "交出的装备会永久失去，基础防御永久 +1。"
	waiting.text = ("等待%s选择卷轴……" if scrolls else "等待%s决定是否交易……") % player.name
	if not mine:
		return
	var keys := []
	for card: Dictionary in (player.scrolls if scrolls else player.equipment):
		if card.instanceId not in choice.candidateIds or card.get("hidden", false):
			continue
		var info := Catalog.scroll_info(card.kind) if scrolls else Catalog.equipment_info(card.kind)
		keys.append(card.instanceId)
		var verb := "复制" if scrolls else "交出 · %s" % info.categoryName
		options.set_action(card.instanceId, "%s · %s\n%s" % [verb, info.name, card_description(info)],
			{"type": "chooseMapEventScroll" if scrolls else "chooseMapEventEquipment", "instanceId": card.instanceId},
			false, Sprites.scroll_thumbnail(card.kind) if scrolls else Sprites.equipment_icon(info.category))
	if not scrolls:
		keys.append("decline")
		options.set_action("decline", "拒绝交易", {"type": "chooseMapEventEquipment"})
	options.keep_order(keys)
