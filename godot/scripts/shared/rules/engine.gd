extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const Turns = preload("res://scripts/shared/rules/turns.gd")
const MapActions = preload("res://scripts/shared/rules/map_actions.gd")
const MapEvents = preload("res://scripts/shared/rules/map_events.gd")
const Encounters = preload("res://scripts/shared/rules/encounters.gd")
const Trading = preload("res://scripts/shared/rules/trading.gd")
const PvpPenalty = preload("res://scripts/shared/rules/pvp_penalty.gd")
const Tiles = preload("res://scripts/shared/rules/tiles.gd")
const Result = preload("res://scripts/shared/rules/action_result.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Rewards = preload("res://scripts/shared/rules/rewards.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Shop = preload("res://scripts/shared/rules/shop.gd")
const Forge = preload("res://scripts/shared/rules/forge.gd")
const Casino = preload("res://scripts/shared/rules/casino.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const Hand = preload("res://scripts/shared/rules/scroll_hand.gd")


## Same rejection contract as gameReducer. The host supplies the clock only for an unseeded restart.
static func game_reducer(state: Dictionary, action: Dictionary, data: Dictionary, clock_seed: int, last_rejection: Dictionary = {}) -> Dictionary:
	last_rejection.clear()
	if action.get("type") == "restart":
		var names := {}
		for player: Dictionary in state.players.values():
			names[player.id] = player.name
		var next := State.create_initial_game(int(action.get("seed", clock_seed)), names, state.players.keys(), data)
		return Turns.rebase_event_ids(next, state.nextEventId)
	var draft := Result.begin_action(state)
	var result: Variant = false
	match action.get("type"):
		"buyBossKey":
			result = MapActions.buy_boss_key(draft, data)
		"openBossGate":
			result = MapActions.open_boss_gate(draft, data)
		"chooseBossChallenge":
			result = MapActions.choose_boss_challenge(draft, action.get("challenge"), data)
		"rollMovement":
			result = MapActions.roll_movement(draft, data, action)
		"rollSpring":
			result = Tiles.roll_spring(draft, data)
		"useMapScroll":
			result = MapActions.new(draft, data).use_map_scroll(action)
		"chooseScrollTarget":
			result = MapActions.new(draft, data).choose_scroll_target(action.get("targetId"))
		"chooseScrollDiscard":
			result = MapActions.new(draft, data).choose_scroll_discard(action.get("instanceId"))
		"chooseHandDiscard":
			result = Hand.discard(draft, action.get("instanceIds"), data)
		"chooseEncounterOpponent":
			result = Encounters.choose_encounter_opponent(draft, action.get("opponentId"), data)
		"chooseEncounterIntent":
			result = Encounters.choose_encounter_intent(draft, action, data)
		"proposeTrade", "counterTrade":
			result = Trading.new(draft, data).propose(action)
		"respondTrade":
			result = Trading.new(draft, data).respond(action.get("accept"))
		"withdrawTrade":
			result = Trading.new(draft, data).cancel()
		"rollCoinRain":
			result = MapEvents.new(draft, data).roll_coin_rain()
		"chooseMapEventCheck":
			result = MapEvents.new(draft, data).choose_map_event_check(action.get("option"))
		"exchangeEventScrolls":
			result = MapEvents.new(draft, data).exchange_event_scrolls(action.get("instanceIds"))
		"chooseLakeGoddess":
			result = MapEvents.new(draft, data).choose_lake_goddess(action.get("option"))
		"acknowledgeMapEvent":
			result = MapEvents.new(draft, data).acknowledge_map_event()
		"chooseMapEventScroll":
			result = MapEvents.new(draft, data).choose_map_event_scroll(action.get("instanceId"))
		"chooseMapEventEquipment":
			result = MapEvents.new(draft, data).choose_map_event_equipment(action.get("instanceId"))
		"chooseMapEventTravel":
			result = MapEvents.new(draft, data).choose_map_event_travel(action.get("accept"))
		"chooseMapEventHarmony":
			result = MapEvents.new(draft, data).choose_map_event_harmony(action.get("option"))
		"buyShopItem":
			result = Economy.buy_shop_item(draft, action.get("item"), data)
		"buyShopOffer":
			result = Shop.buy_shop_offer(draft, action.get("offerId"), data)
		"sellScrolls":
			result = Shop.sell_scrolls(draft, action, data)
		"sellEquipment":
			result = Economy.sell_equipment(draft, action, data)
		"leaveShop":
			result = Shop.leave_shop(draft, data)
		"forgeEquipment":
			result = Forge.craft(draft, action, data)
		"leaveForge":
			result = Forge.leave(draft)
		"spinCasino":
			result = Casino.spin_casino(draft, data)
		"acknowledgeCasinoResult":
			result = Casino.acknowledge_casino_result(draft)
		"leaveCasino":
			result = Casino.leave_casino(draft, data)
		"retreatPve":
			result = Pve.retreat(draft, data)
		"submitScrollChoice":
			result = Pve.submit_scroll_choice(draft, action.get("side"), action.get("instanceIds", []), data)
			if result and draft.phase.kind == "pvpPenalty" and draft.phase.penalty.get("waived", false):
				result = PvpPenalty.new(draft, data, Tiles.resolve_tile).settle_waived_pvp_penalty()
		"choosePvpPenalty":
			result = PvpPenalty.new(draft, data, Tiles.resolve_tile).choose_pvp_penalty(action)
		"chooseEquipment":
			result = Rewards.choose_equipment(draft, action.get("replaceInstanceId"), data)
		"chooseBlessing":
			result = Rewards.choose_blessing(draft, action.get("replace"), action.get("replaceInstanceId"), data)
		"chooseStatGrowth":
			result = Rewards.choose_stat_growth(draft, action.get("option"), data)
		"acknowledgeTreasureReward":
			result = Rewards.acknowledge_treasure_reward(draft)
		"acknowledgeBlessingReward":
			result = Rewards.acknowledge_blessing_reward(draft)
		"choosePveScroll", "skipPveScroll", "choosePveEquipment", "acknowledgePveReward":
			result = Pve.PveRewards.respond(draft, action, data)
		"endTurn":
			if draft.phase.kind == "turnComplete":
				Turns.advance_completed_turn(draft, data)
				result = true
		_:
			result = Handlers.reject(draft, Handlers.Registry.rejection("Unsupported action: " + str(action.get("type"))))
	return Result.settle_action_result(draft, state, result, data, last_rejection)
