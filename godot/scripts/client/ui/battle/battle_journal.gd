extends RefCounted

## 只缓存已公开的攻防事件。当前席位的规则说明单独保存，交接时整批替换。
const Values = preload("res://scripts/shared/data/description_values.gd")
const Result = preload("res://scripts/client/playback/battle_result.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const RollSequence = preload("res://scripts/client/playback/roll_sequence.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")

var _log_key: Array = []
var _last_queued_id := -1
var _queued_public_beats: Array[Dictionary] = []
var _event_lines := PackedStringArray()
var _round := 0
var _last_attacker := ""
var _settled_log := PackedStringArray()
var _represented_notes: Dictionary[String, int] = {}
var _log_names := {}
var attack: Dictionary = {}
var defense: Dictionary = {}
var hit: Dictionary = {}
var latest := ""


func reset() -> void:
	_log_key = []
	_last_queued_id = -1
	_queued_public_beats.clear()
	_event_lines.clear()
	_round = 0
	_last_attacker = ""
	_settled_log.clear()
	_represented_notes.clear()
	attack = {}
	defense = {}
	hit = {}
	latest = ""


func sync(instance: int, viewer: String, names: Dictionary, events: Array, current: Dictionary,
		pending: Array, authority: Array, progress: float, shown_round: int, previous_rolls: Array = []) -> bool:
	var key := [instance, viewer]
	var changed_view := _log_key != key
	if _log_key.is_empty() or _log_key[0] != instance:
		reset()
		if not current.is_empty() and (events.is_empty() or int(events.front().id) > int(current.id)):
			events = [current] + pending
		events = Visual.battle_timeline(events)
		if events.is_empty() and current.is_empty() and not previous_rolls.is_empty():
			# 只恢复已公开的上一轮记录，不重播骰子或重新应用伤害。
			_start_round(maxi(1, shown_round - 1))
			for roll: Dictionary in previous_rolls:
				_event_lines.insert(1, "%s · %s" % [names.get(roll.side, "旅者"), _roll_breakdown(roll)])
		# 中途回座可能只收到本次交锋。先按交接前的轮归档，再随演出推进。
		var advance := Visual.first_of_type(events, "battleRoundAdvanced")
		_start_round(maxi(1, int(advance.get("fromRound", shown_round))))
	elif changed_view:
		_settled_log.clear()
	_log_key = key
	_log_names = names
	const FIELDS := ["id", "type", "round", "side", "targetSide", "firstAttacker", "note", "rollA", "rollB",
		"enemyPhase", "enemyAfter", "abilitySource",
		"sides", "dice", "die", "pairMultiplier", "base", "flatBonus", "total", "effectiveDefense", "amount",
		"hpBefore", "hpAfter", "outcome", "weaponThrow", "trueDamage", "prophecy", "perDie", "beforeSunder",
		"ignoreDefensePercent", "sacrificialSlash", "opponentDefeated", "attackNote", "preventAttackDamage"]
	for event: Dictionary in events:
		var id := int(event.id)
		if id <= _last_queued_id:
			continue
		_last_queued_id = id
		if event.type in ["initiativeRolled", "initiativeGranted", "attackRolled", "defenseRolled", "battleDamage", "battleHealed", "battleRoundAdvanced", "battleEnded"]:
			var beat := {}
			for field: String in FIELDS:
				if event.has(field):
					beat[field] = event[field]
			_queued_public_beats.append(beat)
	if current.is_empty():
		_reveal_beats(_last_queued_id)
		_start_round(shown_round)
		_settled_log = PackedStringArray(authority)
	else:
		_reveal_beats(int(current.id) - 1)
		reveal(current, progress)
	return changed_view


func reveal(event: Dictionary, progress: float) -> bool:
	if Visual.claw_approaching(event, progress):
		return false
	if event.get("type") in ["initiativeRolled", "attackRolled", "defenseRolled"] and progress < RollSequence.reveal_at(event):
		return false
	return _reveal_beats(int(event.get("id", -1)))


func _reveal_beats(through: int) -> bool:
	var changed := false
	while not _queued_public_beats.is_empty() and int(_queued_public_beats.front().id) <= through:
		changed = _record_beat(_queued_public_beats.pop_front()) or changed
	return changed


func full_text() -> String:
	var lines := _event_lines.duplicate()
	var represented := _represented_notes.duplicate()
	for note in _settled_log:
		if represented.get(note, 0) > 0:
			represented[note] -= 1
		else:
			# 房主补充的文字没有轮号，单独列出，避免误归到最早一轮。
			if lines.size() == _event_lines.size():
				lines.append("补充记录")
			lines.append(note)
	return "\n".join(lines)


func _start_round(number: int) -> void:
	if number <= _round:
		return
	_round = number
	_last_attacker = ""
	_event_lines.insert(0, "第 %d 轮" % number)
	attack = {}
	defense = {}


func _record_beat(event: Dictionary) -> bool:
	var line := ""
	var represented_note := ""
	match event.get("type"):
		"initiativeGranted":
			line = event.note
			represented_note = line
		"initiativeRolled":
			var winner: String = _log_names.get(event.firstAttacker, "旅者")
			line = "先攻 %d : %d · %s先手" % [int(event.rollA), int(event.rollB), winner]
			represented_note = "先攻 %d : %d，%s先攻。" % [int(event.rollA), int(event.rollB), winner]
		"attackRolled", "defenseRolled":
			if event.type == "attackRolled":
				attack = event
				defense = {}
			else:
				defense = event
			line = "%s · %s" % [_log_names.get(event.side, "旅者"), _roll_breakdown(event)]
			if event.has("beforeSunder"):
				represented_note = "卸甲使防御总值从 %d 降至 %d。" % [int(event.beforeSunder), int(event.total)]
		"battleDamage":
			hit = damage_result(event, attack, defense)
			line = "%s · %s · 生命 %d → %d" % [_log_names.get(event.targetSide, "旅者"), hit.detail, int(event.hpBefore), int(event.hpAfter)]
			latest = line
			if hit.paired:
				hit.follow_up = _last_attacker == attack.side
				_last_attacker = attack.side
				represented_note = "%s 攻击总值 %d 对 防御总值 %d，%s受到 %d 点伤害。" % [
					_log_names[attack.side], int(attack.total), int(defense.total), _log_names[event.targetSide], int(event.amount)]
				if event.has("attackNote"):
					represented_note = event.attackNote + "。" + represented_note
			elif event.get("sacrificialSlash", false):
				represented_note = "%s使用舍身斩，自己受到 %d 点伤害。" % [_log_names[event.targetSide], int(event.amount)]
			# 一次攻防只对应一笔伤害，后续反伤、生命代价等独立结算。
			attack = {}
			defense = {}
		"battleHealed":
			if event.has("enemyPhase"):
				_log_names.b = event.enemyAfter.name
				line = event.note
				represented_note = line
				attack = {}
				defense = {}
			else:
				line = "%s · 治疗 %d · 生命 %d → %d" % [_log_names.get(event.targetSide, "旅者"), int(event.amount), int(event.hpBefore), int(event.hpAfter)]
			latest = line
		"battleRoundAdvanced":
			_start_round(int(event.get("round", _round + 1)))
			return true
		"battleEnded":
			line = event.get("note", outcome_text(event))
	if not represented_note.is_empty():
		_represented_notes[represented_note] = _represented_notes.get(represented_note, 0) + 1
	if not line.is_empty():
		# 首行始终是当前轮，轮内的记录按时间倒序排列。
		_event_lines.insert(1, line)
	return not line.is_empty()


static func outcome_text(event: Dictionary) -> String:
	match event.get("outcome"):
		"playerWon": return "战斗胜利"
		"playerRetreated": return "主动撤退"
		_: return "战斗结束"


static func _roll_breakdown(event: Dictionary) -> String:
	var faces := PackedStringArray()
	var dice_sum := 0
	for face in event.get("dice", []):
		faces.append(str(int(face)))
		dice_sum += int(face)
	var role := "攻击" if event.type == "attackRolled" else "防御"
	var total := "%s总值 %d" % [role, int(event.total)]
	var dice := " + ".join(faces)
	if event.has("dice") and faces.is_empty():
		if event.has("beforeSunder"):
			return "卸甲前防御总值 %d，减半后 %d · 不掷骰" % [int(event.beforeSunder), int(event.total)]
		return total + " · 不掷骰"
	if event.has("pairMultiplier") and faces.size() == 2:
		if faces[0] == faces[1]:
			dice = "对子 (%s + %s) × %d" % [faces[0], faces[1], int(event.pairMultiplier)]
		else:
			dice = "取高(%s, %s)" % [faces[0], faces[1]]
	if event.has("sides") and not faces.is_empty():
		dice = "%s（%s）" % [Values.dice(faces.size(), int(event.sides)), dice]
	# base 已含属性修正，die 为规则实际采用的骰点总值（幸运之枪可能不等于骰面之和）。
	var points := int(event.get("die", dice_sum))
	var bonus := int(event.get("flatBonus", 0))
	var has_roll := event.has("die") or not faces.is_empty()
	var parts := PackedStringArray()
	if event.has("base"):
		parts.append("%s %d" % [role, int(event.base)])
	if has_roll:
		parts.append("骰点总值 %d" % points)
	if has_roll and event.has("base") and int(event.base) + points + bonus == int(event.get("beforeSunder", event.total)):
		if event.has("beforeSunder"):
			total = "卸甲前防御总值 %d" % int(event.beforeSunder)
		total += " = " + " + ".join(parts)
		if bonus != 0:
			total += " %s 修正 %d" % ["+" if bonus > 0 else "−", absi(bonus)]
		if event.has("beforeSunder"):
			total += "，减半后 %d" % int(event.total)
	else:
		# 旧事件缺少分项时只展示已有信息，不补算属性。
		if bonus != 0:
			parts.append("修正 " + Values.signed(bonus))
		if not parts.is_empty():
			total += " · " + " · ".join(parts)
	if event.has("prophecy"):
		var attempts := PackedStringArray()
		var detail := ""
		for group: Dictionary in event.prophecy.attempts:
			var values := PackedStringArray()
			for face in group.dice:
				values.append(str(int(face)))
			attempts.append("[%s] 共 %d 点" % [", ".join(values), int(group.sum)])
			if group.has("perDie"):
				detail += "\n第 %d 组 " % attempts.size() + _pairs(group.perDie)
		return total + "\n预言 %s，选第 %d 组" % [" / ".join(attempts), 1 + int(event.prophecy.selected)] + detail
	if event.has("perDie"):
		dice += "\n" + _pairs(event.perDie)
	return total if dice.is_empty() else total + " · " + dice


static func _pairs(per_die: Dictionary) -> String:
	var pairs := PackedStringArray()
	var rows: Array = per_die.attempts
	for i in per_die.selected.size():
		var picked := int(per_die.selected[i])
		pairs.append("%d/%d→%d" % [int(rows[0][i]), int(rows[1][i]), int(rows[picked][i])])
	return ("逐颗取低 " if per_die.mode == "lowest" else "逐颗取高 ") + "、".join(pairs)


## 伤害用规则结算值，生命变化另记。溢出伤害、保命与减伤都不能从骰差反推。
static func damage_result(event: Dictionary, offense: Dictionary, guard: Dictionary) -> Dictionary:
	var result := Result.resolve(event, offense, guard)
	var amount: int = result.amount
	var paired: bool = result.paired
	var atk: int = result.attack
	var def: int = result.defense
	var defeated: bool = result.defeated
	var verdict := "击倒" if defeated else "命中"
	var floating := "−%d" % amount
	var detail := "实际伤害 %d" % amount
	if amount == 0:
		verdict = "未受伤害"
		floating = "0"
		match result.kind:
			&"guard":
				verdict = "防御成功"
				floating = "格挡"
				detail = "伤害 0"
			&"absorb":
				verdict = "伤害抵消"
	if defeated:
		detail = "造成 %d 点伤害" % amount
	if paired:
		var defense_label := "实际抵扣" if event.has("effectiveDefense") else "防御总值"
		if amount > 0 and atk - def == amount:
			detail = "攻击总值 %d − %s %d = %d" % [atk, defense_label, def, amount]
			if defeated:
				detail += " · 造成 %d 点伤害" % amount
		else:
			detail = "攻击总值 %d 对 %s %d · %s" % [atk, defense_label, def, detail]
		if event.has("attackNote"):
			detail = event.attackNote + " · " + detail
		elif event.has("effectiveDefense"):
			detail = ("舍身斩 · " if event.get("ignoreDefensePercent") == 100 else "里·鬼切 · ") + detail
	if event.get("sacrificialSlash", false):
		detail = "舍身斩 · 自己受到 %d 点伤害" % amount
		if defeated and event.get("opponentDefeated", false):
			detail += "，双方同时倒下，出牌者落败"
	if event.get("trueDamage", false):
		detail = "真实伤害 %d" % amount
	if event.get("abilitySource") == "wyvernRider":
		detail = "巨龙打击 · 受到 %d 点伤害" % amount
	if event.has("weaponThrow"):
		var weapon: Dictionary = event.weaponThrow
		detail = "蛮力投掷 · 收回%s (%s) · %s" % [Catalog.equipment_info(weapon.kind).name, weapon.rarity, detail]
	return {"id": int(event.get("id", -1)), "paired": paired, "kind": result.kind,
		"verdict": verdict, "floating": floating, "detail": detail}
