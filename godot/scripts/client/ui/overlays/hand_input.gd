extends RefCounted

## 一次刷新中取舍、置换、出售共用的输入。草稿仍由弹层按 key 保存。
const Hand = preload("res://scripts/shared/rules/scroll_hand.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")

var mine: bool
var owner_name: String
var cards := {}
var new_ids := []
var key: Array
var held := 0
var limit: int
var limit_reduced: bool
var gold := 0
var _exchange_count: int
var _sale: bool


func _init(state: Dictionary, viewer: String, exchange_count: int) -> void:
	var overflow: bool = state.phase.kind == "handOverflow"
	var choice: Dictionary = state.phase.choice if overflow else {}
	var owner: String = choice.get("playerId", viewer)
	var player: Dictionary = state.players[owner]
	limit = Hand.limit(player, Rules.load_rules())
	limit_reduced = choice.get("limitReduced", false)
	owner_name = player.get("name", "")
	mine = owner == viewer
	_exchange_count = exchange_count
	_sale = not overflow and exchange_count == 0
	if mine:
		gold = int(player.gold)
		held = Hand.count(player)
		# 换下扩容赐福时所有牌都是旧牌，仍按原手牌顺序显示。
		var pending: Array = choice.get("cards", [])
		var owned: Array = player.scrolls
		if limit_reduced:
			held += pending.size()
			owned = owned + pending
		else:
			for card: Dictionary in pending:
				cards[card.instanceId] = card
				new_ids.append(card.instanceId)
		for card: Dictionary in owned:
			if not card.get("temporary", false) and not card.get("hidden", false):
				cards[card.instanceId] = card
	var mode := "exchangeHand" if exchange_count > 0 else ("handOverflow" if overflow else "sale")
	key = [mode, state.turn, viewer, owner, limit, limit_reduced, cards.keys()]


func capped(id: String, selected: Dictionary) -> bool:
	return _exchange_count > 0 and selected.size() >= _exchange_count and id not in selected


func can_confirm(count: int, limit: int) -> bool:
	if not mine or count <= 0:
		return false
	if _exchange_count > 0:
		return count == _exchange_count
	return _sale or cards.size() - count <= limit
