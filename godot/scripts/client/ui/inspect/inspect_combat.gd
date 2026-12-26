extends RefCounted

const Values = preload("res://scripts/shared/data/description_values.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const StageProgress = preload("res://scripts/client/ui/board/stage_progress.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Round = preload("res://scripts/shared/rules/battle_round.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const TravelerStats = preload("res://scripts/client/ui/board/traveler_stats.gd")
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")


## 档案中的骰数与赐福加成只计入手牌区已揭晓的卷轴。
static func visible_traveler(player: Dictionary, pending: Array) -> Dictionary:
	if pending.is_empty():
		return player
	var shown := player.duplicate()
	shown.scrolls = player.scrolls.filter(func(card): return Visual.is_revealed(card.instanceId, pending))
	return shown


static func dice(spec: Vector2i) -> String:
	return Values.dice(spec.x, spec.y)


## 详细档案在地图攻防明细下补充常驻骰数和骰面。
static func traveler(player: Dictionary, role: String, value: int, pending: Array, battle: Dictionary = {}) -> Dictionary:
	var rules := Rules.load_rules()
	var stats := TravelerStats.new(player, pending, battle)
	var effect := Round.attack_roll_effect(stats.visible, rules) if role == "attack" else {}
	var locked := not effect.is_empty()
	var result := stats.describe(role, value, not locked)
	var spec := Round.dice_spec(stats.visible, {}, rules, role, Round.new_roll_modifiers())
	if role == "defense" and stats.visible.equipment.any(func(item): return item.kind == "slimeSuit"):
		var handler: String = rules.equipment.slimeSuit.effects.beforeRoll.handler
		spec.y = mini(spec.y, int(rules.handlers[handler].parameters.defenseSidesCap))
	result.spec = spec
	result.die = dice(spec)
	var label := "攻击" if role == "attack" else "防御"
	if locked:
		var multiplier: int = rules.handlers[effect.handler].parameters.pairMultiplier
		result.hint += "\n攻击时固定 %s，异点取高，同点总和 × %d" % [result.die, multiplier]
	else:
		result.hint += "\n常驻%s骰 %s，临时效果在投骰时结算" % [label, result.die]
	return result


## 只对当前已展示的血量做试算。复制交战者和战斗记录，避免减伤、保命装备写回持有者。
static func enemy(info: Dictionary, battle: Dictionary, player: Dictionary, pending: Array) -> Dictionary:
	var result := info.duplicate()
	var rules := Rules.load_rules()
	var id: String = battle.get("enemyId", "")
	if id.is_empty() or not rules.enemies.has(id) or player.is_empty():
		return result
	var duel := battle.duplicate(true)
	duel.merge({"hpA": player.hp, "hpB": info.maxHp, "enemyAttacksPerformed": 0,
		"round": 1, "scrollsUsedA": 0, "scrollsUsedB": 0, "log": []})
	duel.hpA = Visual.visual_battle_hp(duel, "a", pending)
	duel.hpB = Visual.visual_battle_hp(duel, "b", pending)
	duel.round = Visual.visual_battle_round(duel, pending)
	# 巨石面板与战斗预警都显示它下一次出手的总值。
	if id == "rollingBoulder" and Visual.visual_attacker(duel, pending) == "a":
		duel.round += 1
	# 房间快照已结算整次交锋，头目的首击和熊的卷轴计数需等对应演出播到。
	for event: Dictionary in pending:
		if event.type == "attackRolled" and event.get("side") == "b":
			duel.enemyAttacksPerformed = maxi(0, duel.enemyAttacksPerformed - 1)
		if event.type == "scrollConsumed" and event.get("playerId") == duel.aPlayerId:
			duel.scrollsUsedA = maxi(0, duel.scrollsUsedA - 1)
	var draft := {"phase": {"battle": duel}, "players": {duel.aPlayerId: player.duplicate(true)},
		"lastEvents": [], "nextEventId": 1}
	var preview := Round.new(draft, rules)
	preview.enemy_stats.maxHp = info.maxHp
	result.hp = duel.hpB
	result.attacks = duel.enemyAttacksPerformed
	# 先算防御，避免巨龙技能影响另一侧的预览。
	for role: String in ["defense", "attack"]:
		# 预警试算的是怪物进攻时的伤害，即使查看时还轮到玩家攻击。
		duel.attacker = "b" if role == "attack" else "a"
		var mods := Round.new_roll_modifiers()
		var context := {"dieKind": role, "modifiers": mods, "dealDamage": preview._ability_damage}
		preview._enemy_hooks("beforeRoll", context)
		var spec := Round.dice_spec({}, duel, rules, role, mods)
		result[role] = 0 if mods.has("fixedTotal") else int(info[role])
		result[role + "Bonus"] = int(mods.get("fixedTotal", mods.flatBonus))
		if role == "attack" and id == "rollingBoulder":
			result.nextAttackTotal = mods.fixedTotal
		result[role + "Sides"] = spec.y
		result[role + "Dice"] = spec.x
	for event: Dictionary in draft.lastEvents:
		if event.type == "battleDamage" and event.has("abilitySource"):
			result.strike = event.amount
			result.target_defense = Selectors.combat_stat(player, "defense", rules)
	return result


class EnemyPage:
	var boss: bool
	var fighting: bool
	var hero_id: String
	var affix := {}
	var affix_icon := ""
	var stats: Dictionary
	var marks: Array[int] = []
	var gate: bool
	var conditions := ""
	var revive := false
	var frost := 0
	var key: Array


static func enemy_page(page: String, id: String, info: Dictionary, players: Dictionary, viewer: String, region: Dictionary, playback: Playback) -> EnemyPage:
	var view := EnemyPage.new()
	var battle := playback.lingering_battle
	view.boss = page == "boss"
	view.fighting = battle.get("enemyId") == id and battle.has("hpB")
	view.hero_id = battle.get("aPlayerId", viewer)
	view.affix = info.get("affix", {})
	view.stats = info
	if view.fighting:
		var form := Catalog.enemy_info(id, battle.enemyPhase) if battle.has("enemyPhase") else info
		var active := form.merged(playback.lingering_battle_enemy, true)
		view.stats = enemy(active, battle, players[view.hero_id], playback.queue.pending_events())
		if battle.has("enemyAffix"):
			view.affix = Catalog.affix_info(battle.enemyAffix)
			view.affix_icon = battle.enemyAffix
	view.marks = Giants.health_marks(id, view.stats.maxHp)
	view.gate = view.boss and not view.fighting
	if view.gate:
		view.conditions = StageProgress.new(region, players[viewer]).conditions
		view.revive = Blessings.respawns_in_place_on_defeat(players[viewer], Rules.load_rules())
	view.frost = battle.get("nextPlayerAttackPenalty", 0)
	view.key = [page, id, view.affix, view.stats, view.conditions, view.revive, view.hero_id, viewer, view.frost]
	return view


## 预警和阶段行使用同一份可见属性。只有门槛与文案发生变化时弹层才会重建条目。
class BossSkills:
	var warning := {}
	var phases: Array[Dictionary] = []

	func _init(id: String, enemy: Dictionary, mine: bool, frost: int) -> void:
		var hp := int(enemy.hp)
		var skills: Array = enemy.abilities
		match id:
			"dragon":
				var dragon := Values.Encounter.enemy(Rules.load_rules(), id, "beforeRoll")
				var initial := not Giants.threshold_passed(id, hp, dragon.rageHp)
				if hp > 0 and enemy.has("strike"):
					var target := "你" if mine else "参战旅者"
					_warning("巨龙下次攻击    ·    掷骰前触发", skills[2].name,
						"先从 %d 点伤害中扣除防御，再结算受击装备。\n%s的防御为 %d，预计在掷骰前受到 %d 点伤害。" % [
							dragon.strikeDamage, target, enemy.target_defense, enemy.strike], "dragonStrike")
				elif hp > 0:
					var next: int = dragon.rageHp if initial else dragon.strikeHp
					var hint := "攻击骰提升至 D%d，防御骰降至 D%d。" % [dragon.attackSides, dragon.defenseSides] if initial \
						else "每次攻击掷骰前，造成 %d 点伤害，先扣除目标防御。" % dragon.strikeDamage
					_warning("下一阶段    ·    生命低于 %d" % next, skills[1 if initial else 2].name,
						"再失去 %d 点生命就会触发。\n%s" % [hp - next + 1, hint], "dragonStrike")
				_phase("初始", skills[0].name, "防御骰从 D%d 提升至 D%d。" % [dragon.baseSides, dragon.initialSides],
					initial, "已进入暴怒")
				_phase("低于 %d" % dragon.rageHp, skills[1].name, "攻击总值 +%d，攻击骰改为 D%d。防御总值 −%d，防御骰恢复为 D%d。" % [
					dragon.attack, dragon.attackSides, dragon.defenseLoss, dragon.defenseSides], not initial)
				_phase("低于 %d" % dragon.strikeHp, skills[2].name,
					"攻击总值再 +%d。掷骰前造成 %d 点伤害，先扣除目标防御。" % [dragon.strikeAttack, dragon.strikeDamage],
					Giants.threshold_passed(id, hp, dragon.strikeHp), "未触发", true)
			"frostFang":
				var message: String = "参战旅者下次攻击总值 −%d。" % frost if frost > 0 else skills[1].description
				_warning("霜冻生效中" if frost > 0 else "巨兽命中预警", skills[1].name, message, "frostNail")
				var threshold := Giants.frost_threshold(enemy.maxHp)
				_phase("高于 %d" % threshold, skills[0].name, skills[0].description,
					not Giants.threshold_passed(id, hp, threshold), "已失效")
				_phase("命中后", skills[1].name, skills[1].description, true)
			"banditChief":
				var first: bool = enemy.attacks == 0
				var active: Dictionary = skills[1 if first else 0]
				_warning("头目首次攻击" if first else "攻击骰达到上限", active.name, active.description,
					"heavyStrike")
				_phase("达到上限", skills[0].name, Catalog.detail_text(skills[0]), true)
				_phase("首次攻击", skills[1].name, skills[1].description, first, "已触发")

	func _warning(timing: String, skill: String, explanation: String, icon: String) -> void:
		warning = {"timing":timing, "skill":skill, "explanation":explanation, "icon":icon}

	func _phase(trigger: String, skill: String, effect: String, active: bool, inactive := "未触发", danger := false) -> void:
		phases.append({"trigger":trigger, "skill":skill, "effect":effect, "active":active, "inactive":inactive, "danger":danger})
