extends RefCounted

## 一场胜利只生成一份战利品。打开卡面、比较装备是本地操作，房主只接受最终选择。
const State = preload("res://scripts/shared/rules/state.gd")
const Random = preload("res://scripts/shared/rules/random.gd")
const Rarity = preload("res://scripts/shared/rules/content/rarity.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Rewards = preload("res://scripts/shared/rules/rewards.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const CHOICE_COUNT := 3


static func draw_scrolls(cursor: Dictionary, weights: Dictionary, floor_grade: String, data: Dictionary) -> Array:
	var groups := Rarity.group_by_rarity(data.pools.scrolls, data.scrolls)
	var order: Array = data.rarity.order
	# 缺档不能像单抽一样自动重分权重。同档连出三次和保底注入都要有足够的不同候选。
	for grade: String in order:
		var needed := CHOICE_COUNT if weights[grade] > 0 else int(floor_grade == grade)
		if groups.get(grade, []).size() < needed:
			Handlers.reject(cursor, Handlers.Registry.rejection("卷轴三选一缺少 " + grade + " 候选"))
			return []
	var grades := []
	var best := -1
	for i in CHOICE_COUNT:
		var grade := Rarity.pick_grade(cursor, order, weights, groups)
		grades.append(grade)
		best = maxi(best, order.find(grade))
	# 先定三档，再补保底。出现 PR 后不再替换，也不消耗补偿随机数。
	if not floor_grade.is_empty() and best < order.find(floor_grade):
		grades[Random.index(cursor, CHOICE_COUNT)] = floor_grade
	var options := []
	for grade: String in grades:
		var pool: Array = groups[grade]
		options.append(pool.pop_at(Random.index(cursor, pool.size())))
	return options


static func _deposit(state: Dictionary, player: Dictionary, notice: Dictionary, amount: int, source: String, data: Dictionary) -> void:
	var coins := Economy.grant_gold(state, player, amount, "pveReward", data)
	if coins > 0:
		notice.rewards.append({"source":source, "resourceType":"gold", "amount":coins, "name":"%d 金币" % coins})


static func present(state: Dictionary, player: Dictionary, stage_id: String, enemy_name: String,
		tier: String, data: Dictionary, equipment_floor := "") -> bool:
	var stage := Economy.stage_rewards(stage_id, data)
	var boss := tier == "boss"
	var elite := tier in ["elite", "affixedElite"]
	var notice := {"playerId":player.id, "enemyName":enemy_name, "elite":elite, "rewardTier":tier,
		"stageId":stage_id, "revealAfterEventId":state.lastEvents.back().id, "rewards":[]}
	if boss:
		notice.statGrowth = true
	if boss or elite or State.next_random(state) < float(data.economy.ordinaryEquipmentChance):
		var pool: String = stage.affixEquipment if tier == "affixed" else stage.ordinaryEquipment
		if boss or elite:
			pool = data.rarity.sources.bossEquipment if boss else stage.eliteEquipment
		var kind := Resources.pick_equipment(state, data, pool, equipment_floor)
		var gear := Resources.offer_equipment(state, player, data, kind)
		if gear.is_empty():
			return false
		if gear.has("offered"):
			notice.equipmentChoice = {"playerId":player.id, "source":"reward", "offered":gear.offered}
		notice.rewards.append(Resources.notice_item(gear, "boss" if boss else "battle").merged({"kind":kind}))

	if boss:
		_deposit(state, player, notice, stage.bossGold, "boss", data)
	else:
		_deposit(state, player, notice, stage.pveGold, "battle", data)
		if elite:
			_deposit(state, player, notice, stage.eliteBonusGold, "elite", data)
		if tier in ["affixed", "affixedElite"]:
			_deposit(state, player, notice, stage.affixBonusGold, "affix", data)

	var floor_grade: String = data.economy.affixedEliteScrollFloor if tier == "affixedElite" else ""
	notice.scrollOptions = draw_scrolls(state, stage.scrollChoices[tier], floor_grade, data)
	if notice.scrollOptions.is_empty():
		return false
	for i in Blessings.bonus_pve_victory_scrolls(player, data):
		var kind := Resources.pick_scroll(state, data, stage.battleScroll)
		notice.rewards.append({"source":"blessing", "resourceType":"scroll", "kind":kind, "name":data.scrolls[kind].name})
	state.phase = {"kind":"pveReward", "notice":notice}
	var parts := PackedStringArray()
	for item: Dictionary in notice.rewards:
		if item.resourceType == "equipment":
			parts.append(("待取舍「%s」" if notice.has("equipmentChoice") else "获得「%s」") % item.name)
		elif item.resourceType == "gold":
			var prefix: String = {"battle":"获得", "boss":"获得", "elite":"精英额外奖励 ", "affix":"词条额外奖励 "}[item.source]
			parts.append(prefix + item.name)
	State.add_history(state, "%s击败%s，%s。" % [player.name, enemy_name, "，".join(parts)], {}, data.limits.history)
	return true


## 用本场结算前的事件编号标识奖励。同一回合多次移动、重开和重连都不会复用该编号。
static func can_respond(phase: Dictionary, action: Dictionary) -> bool:
	var id: Variant = action.get("rewardId")
	if phase.kind != "pveReward" or (id is not int and id is not float) or id != phase.notice.revealAfterEventId:
		return false
	var notice: Dictionary = phase.notice
	match action.type:
		"choosePveScroll":
			return not notice.has("selectedScroll") and action.size() == 3 and action.get("option") is String \
				and action.option in notice.scrollOptions
		"skipPveScroll":
			return not notice.has("selectedScroll") and action.size() == 2
		"choosePveEquipment":
			return notice.has("equipmentChoice") and (action.size() == 2 \
				or (action.size() == 3 and action.get("replaceInstanceId") is String and not action.replaceInstanceId.is_empty()))
		"acknowledgePveReward":
			return notice.has("selectedScroll") and not notice.has("equipmentChoice") and action.size() == 2
	return false


static func respond(state: Dictionary, action: Dictionary, data: Dictionary) -> bool:
	if not can_respond(state.phase, action):
		return false
	var notice: Dictionary = state.phase.notice
	match action.type:
		"choosePveEquipment":
			return _equip(state, notice, action.get("replaceInstanceId"), data)
		"acknowledgePveReward":
			return _claim(state, notice, data)
		_:
			# 缺少字段表示待选，空字符串表示已主动跳过。
			notice.selectedScroll = action.get("option", "")
	return true


static func _equip(state: Dictionary, notice: Dictionary, replace_id: Variant, data: Dictionary) -> bool:
	var player: Dictionary = state.players[notice.playerId]
	var before: int = player.gold
	if not Rewards.apply_equipment_choice(state, notice.equipmentChoice, replace_id, data):
		return false
	notice.erase("equipmentChoice")
	notice.equipmentDeclined = replace_id == null
	notice.salvageGold = player.gold - before
	return true


## 同一动作发放所选牌和预抽的赐福牌，交给现有的整批手牌整理。
static func _claim(state: Dictionary, notice: Dictionary, data: Dictionary) -> bool:
	var player: Dictionary = state.players[notice.playerId]
	var parts := PackedStringArray()
	if not notice.selectedScroll.is_empty():
		var card := Resources.grant_scroll(state, player, data, notice.selectedScroll, "", "pveReward")
		parts.append("选取了「%s」" % card.name)
	for reward: Dictionary in notice.rewards:
		if reward.source == "blessing":
			Resources.grant_scroll(state, player, data, reward.kind, "", "pveReward")
			parts.append("因战争财阀获得「%s」" % reward.name)
	if not parts.is_empty():
		State.add_history(state, player.name + "，".join(parts) + "。", {}, data.limits.history)
	return Rewards.acknowledge_pve_reward(state)


static func timeout(state: Dictionary, data: Dictionary) -> bool:
	var notice: Dictionary = state.phase.notice
	if notice.has("equipmentChoice") and not _equip(state, notice, null, data):
		return false
	if not notice.has("selectedScroll"):
		notice.selectedScroll = ""
	return _claim(state, notice, data)
