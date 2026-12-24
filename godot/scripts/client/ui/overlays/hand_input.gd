extends RefCounted

## 一次刷新中取舍、置换、出售共用的输入。草稿仍由弹层按 key 保存。
const Hand = preload("res://scripts/shared/rules/scroll_hand.gd")

var mine: bool
var owner_name: String
var cards := {}
var new_ids := []
var key: Array
var held := 0
var gold := 0
var _exchange_count: int
var _sale: bool


func _init(state: Dictionary, viewer: String, exchange_count: int) -> void:
	var overflow: bool = state.phase.kind == "handOverflow"
	var choice: Dictionary = state.phase.choice if overflow else {}
	var owner: String = choice.get("playerId", viewer)
	var player: Dictionary = state.players[owner]
	owner_name = player.get("name", "")
	mine = owner == viewer
	_exchange_count = exchange_count
	_sale = not overflow and exchange_count == 0
	if mine:
		gold = int(player.gold)
		held = Hand.count(player)
		# 新牌先排，旧牌按原手牌顺序。相同种类的卷轴不可按 kind 合并。
		for card: Dictionary in choice.get("cards", []):
			cards[card.instanceId] = card
			new_ids.append(card.instanceId)
		for card: Dictionary in player.scrolls:
			if not card.get("temporary", false) and not card.get("hidden", false):
				cards[card.instanceId] = card
	var mode := "exchangeHand" if exchange_count > 0 else ("handOverflow" if overflow else "sale")
	key = [mode, state.turn, viewer, owner, cards.keys()]


func capped(id: String, selected: Dictionary) -> bool:
	return _exchange_count > 0 and selected.size() >= _exchange_count and id not in selected


func can_confirm(count: int, limit: int) -> bool:
	if not mine or count <= 0:
		return false
	if _exchange_count > 0:
		return count == _exchange_count
	return _sale or cards.size() - count <= limit
