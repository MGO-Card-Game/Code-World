extends RefCounted

## 只用本轮已公开的攻防。伤害取结算值，保命、减免与溢出均不从骰差或血量倒推。
static func resolve(event: Dictionary, offense: Dictionary, guard: Dictionary) -> Dictionary:
	var target: String = event.get("targetSide", "")
	var paired: bool = offense.has("total") and guard.has("total") and target in ["a", "b"] \
		and guard.get("side") == target and offense.get("side") in ["a", "b"] and offense.side != target
	var attack := int(offense.get("total", 0))
	var defense := int(event.get("effectiveDefense", guard.get("total", 0)))
	var amount := int(event.get("amount", 0))
	var kind := &"impact"
	if event.get("preventAttackDamage", false):
		kind = &"zero"
	elif amount == 0:
		kind = (&"guard" if attack <= defense else &"absorb") if paired else &"zero"
	return {"paired":paired, "attack":attack, "defense":defense, "amount":amount, "kind":kind,
		"defeated":int(event.get("hpBefore", 0)) > 0 and int(event.get("hpAfter", -1)) == 0}


## 队列的历史还含待播事件。只向前找最近一组，反伤、跨轮和换战不能借用旧骰。
static func from_history(event: Dictionary, history: Array) -> Dictionary:
	var guard := {}
	for i in range(history.size() - 1, -1, -1):
		var prior: Dictionary = history[i]
		if int(prior.id) >= int(event.id):
			continue
		match prior.type:
			"defenseRolled":
				if guard.is_empty():
					guard = prior
			"attackRolled":
				return resolve(event, prior, guard)
			"battleDamage", "battleRoundAdvanced", "battleStarted", "battleEnded":
				break
	return resolve(event, {}, {})
