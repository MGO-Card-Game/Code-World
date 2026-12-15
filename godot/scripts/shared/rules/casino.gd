extends RefCounted

const Economy = preload("res://scripts/shared/rules/economy.gd")
const Growth = preload("res://scripts/shared/rules/growth.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const Random = preload("res://scripts/shared/rules/random.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const State = preload("res://scripts/shared/rules/state.gd")
const Weighted = preload("res://scripts/shared/rules/content/weighted.gd")


static func casino_spin_price(spins: int, data: Dictionary) -> int:
	var prices: Dictionary = data.casino.prices
	return Economy.round_gold(prices.base * pow(prices.multiplier, maxi(0, spins)), data)


static func spin_casino(state: Dictionary, data: Dictionary) -> bool:
	if state.phase.kind != "casino" or state.phase.casino.get("result") != null:
		return false
	var casino: Dictionary = state.phase.casino
	var player: Dictionary = state.players.get(casino.playerId, {})
	if player.is_empty() or player.position != casino.tileIndex:
		return false
	var price := casino_spin_price(casino.spins, data)
	if not Economy.spend_gold(state, player, price, "event"):
		return false
	# A full-slot choice resumes this same paid spin with its result still pending.
	casino.spins += 1
	var outcome := Weighted.pick_weighted(state, data.casino.outcomes)
	var prefix := "%s花费 %d 金币转动轮盘，" % [player.name, price]
	match outcome:
		"bust":
			casino.result = {"kind": outcome, "price": price}
			State.add_history(state, prefix + "指针停在空格，一无所获。", {}, data.limits.history)
		"gold":
			var payout := Economy.round_gold(price * data.casino.prices.goldPayoutMultiplier, data)
			var amount := Economy.grant_gold(state, player, payout, "event", data)
			casino.result = {"kind": outcome, "price": price, "amount": amount}
			State.add_history(state, prefix + "中了 %d 金币。" % amount, {}, data.limits.history)
		"scroll":
			var reward := Resources.grant_scroll(state, player, data, "", data.rarity.sources.casino)
			casino.result = {"kind": outcome, "price": price, "name": reward.name, "publicName": reward.publicName}
			Resources.announce_reward(state, player, prefix + "获得", reward, data)
		"equipment":
			var kind := Resources.pick_equipment(state, data, data.rarity.sources.casino)
			var reward := Resources.grant_equipment(state, player, data, kind, {"kind": "casino", "casino": casino})
			if reward.is_empty():
				return false
			casino.result = {"kind": outcome, "price": price, "name": reward.name}
			Resources.announce_reward(state, player, prefix + "获得", reward, data)
		"statGrowth":
			var options: Array = data.growth.options
			var option: String = options[Random.index(state, options.size())]
			if not Growth.apply_stat_growth(state, player, option, data):
				return false
			casino.result = {"kind": outcome, "price": price, "option": option}
			State.add_history(state, prefix + "转出头奖：%s！" % data.growth.stats[option].name, {}, data.limits.history)
		_:
			return Handlers.reject(state, Handlers.Registry.rejection("Unsupported casino outcome: " + outcome))
	return true


static func acknowledge_casino_result(state: Dictionary) -> bool:
	if state.phase.kind != "casino" or state.phase.casino.get("result") == null:
		return false
	state.phase.casino.erase("result")
	return true


static func leave_casino(state: Dictionary, data: Dictionary) -> bool:
	if state.phase.kind != "casino" or state.phase.casino.get("result") != null:
		return false
	var player: Dictionary = state.players.get(state.phase.casino.playerId, {})
	if player.is_empty():
		return false
	state.phase = {"kind": "turnComplete"}
	State.add_history(state, "%s离开了赌场。" % player.name, {}, data.limits.history)
	return true
