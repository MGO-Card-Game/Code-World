extends RefCounted

## 只读一次战斗刷新所需的数据。当前演出可能仍在上一回合，不能直接用房主最新值绘制。
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")

var battle: Dictionary
var viewer_id: String
var viewer_side := ""
var can_minimize := false
var a: Dictionary
var b: Dictionary
var current: Dictionary
var pending: Array[Dictionary]
var progress: float
var kind: String
var approaching: bool
var attacker: String
var stance: String
var shown_round: int
var opening: bool
var attack: Dictionary
var defense: Dictionary
var hp_a: int
var hp_b: int
var pvp: bool
var playing: bool
var choosing_side := ""
var draft_key: Array
var mine := false
var cards := {}
var hint := ""
var note := ""


func _init(state: Dictionary, viewer: String, playback: Playback, same_screen: bool) -> void:
	viewer_id = viewer
	battle = playback.lingering_battle
	if battle.is_empty():
		return
	var players: Dictionary = state.get("players", {})
	if not viewer.is_empty():
		if viewer == battle.get("aPlayerId"):
			viewer_side = "a"
		elif viewer == battle.get("bPlayerId"):
			viewer_side = "b"
	can_minimize = not same_screen and viewer_side.is_empty() and players.has(viewer)
	a = players.get(battle.get("aPlayerId", ""), {})
	b = players.get(battle.get("bPlayerId", ""), {})
	if battle.has("enemyId"):
		b = playback.lingering_battle_enemy
		if b.is_empty():
			b = Catalog.enemy_info(battle.enemyId)
	_read_timeline(playback)
	_read_choice(state, playback.battle_instance)


func _read_timeline(playback: Playback) -> void:
	playing = playback.is_playing()
	pending = playback.queue.pending_events()
	current = playback.queue.current_event()
	progress = playback.queue.progress()
	kind = current.get("type", "")
	approaching = Visual.claw_approaching(current, progress)
	if approaching:
		# pending_events 返回独立列表。龙爪落地前将伤害视为尚未发生。
		pending.push_front(current)
	attacker = Visual.visual_attacker(battle, pending)
	if kind == "battleRoundAdvanced":
		attacker = current.get("attacker", attacker)
	var timeline := Visual.battle_timeline(playback.queue.seen_events())
	shown_round = Visual.visual_battle_round(battle, pending)
	attack = Visual.visual_roll("attack", timeline, pending)
	defense = Visual.visual_roll("defense", timeline, pending)
	hp_a = Visual.visual_battle_hp(battle, "a", pending)
	hp_b = Visual.visual_battle_hp(battle, "b", pending)
	var initiative_pending := pending.any(func(ev): return ev.type in ["initiativeRolled", "initiativeGranted"])
	opening = initiative_pending or kind in ["battleStarted", "initiativeRolled", "initiativeGranted"]
	stance = attacker
	if initiative_pending or kind in ["battleStarted", "battleEnded"]:
		stance = ""
	elif kind in ["initiativeRolled", "initiativeGranted"]:
		stance = current.get("firstAttacker", "")


func _read_choice(state: Dictionary, instance: int) -> void:
	var viewer := viewer_id
	pvp = battle.get("kind") == "pvp"
	var changing_seats := pvp and kind == "battleRoundAdvanced"
	if state.phase.kind == "battle" and not changing_seats and shown_round == int(battle.get("round", 0)):
		choosing_side = _pending_side()
	draft_key = [
		instance, state.get("turn"), battle.get("kind"), battle.get("aPlayerId"),
		battle.get("bPlayerId"), battle.get("enemyId"), battle.get("round"), choosing_side, viewer,
	]
	var owner: String = battle.get(choosing_side + "PlayerId", "")
	mine = not choosing_side.is_empty() and owner == viewer and not viewer.is_empty()
	if mine:
		var timing := "beforeAttackRoll" if choosing_side == battle.attacker else "beforeDefenseRoll"
		var allowed: Array = state.get("viewerPlayableScrollIds", {}).get(timing, [])
		var rules := Catalog.Rules.load_rules()
		for scroll: Dictionary in state.players[viewer].scrolls:
			if scroll.get("hidden", false):
				continue
			if scroll.instanceId in allowed:
				cards[scroll.instanceId] = scroll
			elif timing == "beforeAttackRoll" and Selectors.requires_weapon(rules.scrolls[scroll.kind]):
				var effect: Dictionary = rules.scrolls[scroll.kind].effects[0]
				if Catalog.Progress.weapon_throw(state.players[viewer], effect, rules).is_empty():
					note = "%s需要装备武器" % Catalog.scroll_name(scroll.kind)
		if cards.is_empty():
			var equipment: Array = state.players[viewer].get("equipment", [])
			if timing == "beforeAttackRoll" and equipment.any(func(item: Dictionary) -> bool: return item.kind == "warcasterPauldron"):
				hint = "受魔战肩影响，攻击时无法使用卷轴"
			elif not note.is_empty():
				hint = note
				note = ""
			else:
				hint = "本轮没有可用卷轴"
		var other := "choiceB" if choosing_side == "a" else "choiceA"
		if battle.get("kind") == "pvp" and battle.get(other, {}).get("status", "pending") != "pending":
			note = "对方已提交" if note.is_empty() else "对方已提交 · " + note
	elif not choosing_side.is_empty() and not playing:
		var who: String = state.players.get(owner, {}).get("name", "旅者")
		hint = "等待%s选牌" % who
		if pvp and not viewer_side.is_empty() and battle["choice" + viewer_side.to_upper()].status != "pending":
			hint = "已提交 · 等待%s选牌" % who


func _pending_side() -> String:
	var first: String = battle.get("attacker", "a")
	for side: String in [first, "b" if first == "a" else "a"]:
		if battle.get("choice" + side.to_upper(), {}).get("status") == "pending":
			return side
	return ""
