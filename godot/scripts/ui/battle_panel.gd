class_name BattlePanel
extends Control

signal action_requested(action: Dictionary)
signal inspected(side: String)
signal skip_requested

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Modal = preload("res://scripts/ui/phase_modal.gd")
const Catalog = preload("res://scripts/data/content_catalog.gd")
const Combatant = preload("res://scripts/ui/battle_combatant.gd")
const BattleDuel = preload("res://scripts/ui/battle_duel.gd")

const Playback = preload("res://scripts/anim/playback_controller.gd")
const Visual = preload("res://scripts/anim/visual_state.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const Face = preload("res://scripts/ui/roll_face.gd")
const HandRailNode = preload("res://scripts/ui/hand_rail.gd")
const ScrollCardNode = preload("res://scripts/ui/scroll_card.gd")
const KIND_LABELS := {"pve": "山路遭遇", "boss": "最终决战", "pvp": "旅者相遇战"}
const NAME_HOLD := 1.0
const NAME_FADE := 0.3

@onready var title: Label = %Title
@onready var kicker: Label = %Kicker
@onready var initiative: Label = %Initiative
@onready var round_label: Label = %Round
@onready var side_a: Combatant = %SideA
@onready var side_b: Combatant = %SideB
@onready var journal_note: Label = %JournalNote
@onready var beat_text: Label = %BeatText
@onready var duel: BattleDuel = %Duel
@onready var speed: Button = %Speed
@onready var skip: Button = %Skip
var hand := HandRailNode.new(true)
@onready var confirm: Button = %Confirm
@onready var log_text: Label = %LogText
var _log_key: Array = []
var _last_queued_id := -1
var _queued_public_beats: Array[Dictionary] = []
var _event_lines := PackedStringArray()
var _settled_log := PackedStringArray()
var _represented_notes: Dictionary[String, int] = {}
var _log_names := {}
var _paired_damage_id := -1
var _logged_attack: Dictionary = {}
var _logged_defense: Dictionary = {}
var _buttons: Dictionary[String, ScrollCardNode] = {}
var _selected: Array[String] = []
var _submission_note := ""
var _peeked_card := ""
var _draft_key: Array = []
var viewer_side := ""
var _choosing_side := ""
var _round_attacker := ""
var _both_standing := false
var _awaiting_intro := false
var _name_age := 0.0


func _ready() -> void:
	set_process(false)
	%LogHeading.icon = Sprites.scaled("scroll", 12)
	%LogHeading.toggled.connect(_set_journal_expanded)
	_set_journal_expanded(false)
	log_text.add_theme_constant_override("line_spacing", 4)
	resized.connect(_fit_title)
	beat_text.add_theme_font_size_override("font_size", 12)
	for i in 3:
		var entry := Label.new()
		entry.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		entry.clip_text = true
		entry.hide()
		Palette.apply_text_outline(entry, 1)
		%LogPreview.add_child(entry)
	for label: Label in [title, kicker, initiative, round_label, beat_text, journal_note, log_text]:
		Palette.apply_text_outline(label, 1)
	for label: Label in %MatchupA.get_parent().get_children():
		label.add_theme_color_override("font_color", Palette.MUTED)
		Palette.apply_text_outline(label, 1)
	Palette.apply_text_outline(duel, 2)
	duel.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	speed.toggled.connect(func(fast: bool) -> void: speed.text = "2×" if fast else "1×")
	side_a.inspect_button.pressed.connect(inspected.emit.bind("a"))
	side_b.inspect_button.pressed.connect(inspected.emit.bind("b"))
	side_a.setup_side("a")
	side_b.setup_side("b")
	%Cards.add_child(hand)
	hand.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm.set_script(Palette.CenteredIconButton)
	confirm.icon = Sprites.scaled("d6", 24)
	confirm.add_theme_stylebox_override("normal", Palette.primary_button_style())
	confirm.add_theme_stylebox_override("hover", Palette.primary_button_style(Palette.PRIMARY_HOVER_BG))
	confirm.add_theme_stylebox_override("pressed", Palette.primary_button_style(Palette.PRIMARY_PRESSED_BG, Palette.PRIMARY_PRESSED_BG))
	Palette.add_shadowed_caption(confirm, 1, {&"font_color": Palette.PRIMARY_TEXT, &"font_pressed_color": Palette.PRIMARY_PRESSED_TEXT})
	confirm.pressed.connect(_submit)
	skip.pressed.connect(skip_requested.emit)


func _set_journal_expanded(expanded: bool) -> void:
	%LogScroll.visible = expanded
	%LogPreview.visible = not expanded
	%JournalDock.anchor_left = 0.69 if expanded else 1.0
	%JournalDock.offset_left = 0 if expanded else -246
	%Journal.size_flags_vertical = SIZE_EXPAND_FILL if expanded else SIZE_SHRINK_END
	%Journal.add_theme_stylebox_override("panel", Palette.flat_box(Color(Palette.INK, 0.8 if expanded else 0.55), Palette.INK, 0, 6))


func _fit_title() -> void:
	var natural := ceilf(Palette.FONT.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x)
	title.custom_minimum_size.x = minf(natural, maxf(0, floorf(size.x * 0.66) - 138))


func reserve_seat_banner(enabled: bool) -> void:
	var inset := 20 if enabled else 8
	if $Stage/Margin.get_theme_constant("margin_top") != inset:
		$Stage/Margin.add_theme_constant_override("margin_top", inset)


func _set_name_alpha(value: float) -> void:
	for fighter: Combatant in [side_a, side_b]:
		fighter.heading.modulate.a = value
		fighter.heading.visible = value > 0.0


func dismiss_opening_names() -> void:
	set_process(false)
	_awaiting_intro = false
	_name_age = 0.0
	_set_name_alpha(0.0)


func _process(delta: float) -> void:
	# The queue may already be idle while the player considers their first hand.
	_name_age += delta
	var fade := smoothstep(NAME_HOLD, NAME_HOLD + NAME_FADE, _name_age)
	_set_name_alpha(1.0 - fade)
	if fade >= 1.0:
		set_process(false)


func set_game_state(state: Dictionary, viewer: String, playback: Playback) -> void:
	var battle := playback.lingering_battle
	visible = not battle.is_empty()
	if not visible:
		dismiss_opening_names()
		$Stage.position = Vector2.ZERO
		for fighter: Combatant in [side_a, side_b]:
			fighter.cast.hide()
			fighter.cast_icon.texture = null
			fighter.cast_name.text = ""
			fighter.set_stance("", false)
			fighter.portrait.position = Vector2.ZERO
		viewer_side = ""
		_draft_key.clear()
		if not _log_key.is_empty():
			_reset_log([])
		_selected.clear()
		_submission_note = ""
		_sync_cards({}, false)
		return
	viewer_side = ""
	if not viewer.is_empty():
		if viewer == battle.get("aPlayerId"):
			viewer_side = "a"
		elif viewer == battle.get("bPlayerId"):
			viewer_side = "b"
	var players: Dictionary = state.get("players", {})
	var a: Dictionary = players.get(battle.get("aPlayerId", ""), {})
	var b: Dictionary = players.get(battle.get("bPlayerId", ""), {})
	if battle.has("enemyId"):
		b = playback.lingering_battle_enemy
		if b.is_empty():
			b = Catalog.enemy_info(battle.enemyId)

	var pending := playback.queue.pending_events()
	var current := playback.queue.current_event()
	var attacker := Visual.visual_attacker(battle, pending)
	_round_attacker = attacker
	if current.get("type") == "battleRoundAdvanced":
		_round_attacker = current.get("attacker", attacker)
		# The stance changes on the beat. PvP keeps the outgoing round's dice and input lock until landing.
		if battle.kind == "pvp":
			pending.push_front(current)
			attacker = current.get("fromAttacker", attacker)
	var timeline := Visual.battle_timeline(playback.queue.seen_events())
	var shown_round := Visual.visual_battle_round(battle, pending)
	side_a.set_portrait(Sprites.battle_traveler(Color.from_string(a.get("color", ""), Palette.PIECE_FALLBACK)))
	if not battle.has("enemyId"):
		side_b.set_portrait(Sprites.battle_traveler(Color.from_string(b.get("color", ""), Palette.PIECE_FALLBACK), true))
	else:
		var is_boss: bool = battle.get("kind") == "boss"
		side_b.set_portrait(Sprites.battle_enemy(battle.enemyId, is_boss))
	kicker.text = KIND_LABELS.get(battle.get("kind", ""), "山路遭遇")
	%MatchupA.text = a.get("name", "—")
	%MatchupB.text = b.get("name", "—")
	%MatchupA.tooltip_text = %MatchupA.text
	%MatchupB.tooltip_text = %MatchupB.text
	title.text = kicker.text
	var region: String = battle.get("stageId", "foothill")
	var tile_id := int(battle.get("tileIndex", a.get("position", -1)))
	for tile: Dictionary in state.get("map", {}).get("tiles", []):
		if int(tile.id) == tile_id:
			region = tile.get("region", region)
			if battle.has("tileIndex"):
				title.text = tile.get("label", title.text)
			break
	if battle.get("kind") == "boss":
		region = $Stage/Scenery.BOSS_REGIONS.get(battle.get("enemyId"), region)
	$Stage/Scenery.set_region(region)
	kicker.visible = title.text != kicker.text
	title.tooltip_text = title.text
	_fit_title()
	initiative.visible = shown_round == 1 or current.get("type") == "initiativeRolled"
	round_label.text = "第 %d 轮" % shown_round
	initiative.text = "先攻 %d : %d" % [battle.get("initiativeA", 0), battle.get("initiativeB", 0)]
	var initiative_pending := not Visual.first_of_type(pending, "initiativeRolled").is_empty()
	if initiative_pending:
		initiative.text = "准备掷先攻骰"
	if current.get("type") == "battleEnded" and current.get("outcome") == "playerWon":
		initiative.text = "战斗胜利"
	for side: String in ["a", "b"]:
		var actor := side_a if side == "a" else side_b
		actor.cast.visible = current.get("type") == "scrollConsumed" and current.has("playerId") and current.playerId == battle.get(side + "PlayerId")
		if actor.cast.visible:
			actor.cast_name.text = Catalog.scroll_name(current.kind)
			actor.cast_icon.texture = Sprites.scroll_badge(Catalog.scroll_info(current.kind))
		else:
			actor.cast_icon.texture = null
			actor.cast_name.text = ""
	var attack := Visual.visual_roll("attack", timeline, pending)
	var defense := Visual.visual_roll("defense", timeline, pending)
	var hp_a := Visual.visual_battle_hp(battle, "a", pending)
	var hp_b := Visual.visual_battle_hp(battle, "b", pending)
	_both_standing = hp_a > 0 and hp_b > 0
	if initiative_pending or current.get("type") in ["battleStarted", "battleEnded"]:
		_round_attacker = ""
	elif current.get("type") == "initiativeRolled":
		_round_attacker = current.get("firstAttacker", "")
	side_a.show_stats(a, hp_a, "a", attacker, current, attack if attacker == "a" else defense)
	side_b.show_stats(b, hp_b, "b", attacker, current, attack if attacker == "b" else defense, battle.has("enemyId"))
	_show_status(battle)
	_log_names = {"a": a.get("name", "旅者"), "b": b.get("name", "对手")}
	var log_key := [playback.battle_instance, viewer]
	var log_events: Array = state.get("lastEvents", [])
	if _log_key.is_empty() or _log_key[0] != log_key[0]:
		var same_viewer: bool = _log_key.is_empty() or _log_key[1] == viewer
		dismiss_opening_names()
		_awaiting_intro = same_viewer and shown_round == 1
		_reset_log(log_key)
		if not current.is_empty() and (log_events.is_empty() or int(log_events.front().id) > int(current.id)):
			log_events = [current] + pending
		log_events = Visual.battle_timeline(log_events)
	elif _log_key != log_key:
		dismiss_opening_names()
		# Combat dice and HP changes are public. The server's prose belongs to the
		# individual RoomView and must be replaced when control moves to another seat.
		_log_key = log_key
		_settled_log.clear()
	if shown_round > 1:
		dismiss_opening_names()
	elif side_a.heading.visible and not initiative_pending and current.get("type", "") in ["", "narration"]:
		# A long frame can advance past the landing directly to the next beat.
		set_process(true)
	_update_log(log_events, current, battle.get("log", []))
	animate(current, playback.queue.progress())
	skip.visible = playback.is_playing()

	var choosing_side := ""
	if state.phase.kind == "battle" and shown_round == int(battle.get("round", 0)):
		choosing_side = _pending_side(battle)
	var key := [
		playback.battle_instance, state.get("turn"), battle.get("kind"), battle.get("aPlayerId"),
		battle.get("bPlayerId"), battle.get("enemyId"), battle.get("round"), choosing_side, viewer,
	]
	if _draft_key != key:
		_selected.clear()
		hand.page = 0
		hand.queue_sort()
		_peeked_card = ""
		_draft_key = key
	_choosing_side = choosing_side
	beat_text.text = ""
	%BeatIcon.texture = Sprites.scaled("sword", 24)
	_show_choice(state, battle, viewer, playback.is_playing())
	%Beat.visible = not hand.visible and not beat_text.text.is_empty()


func animate(event: Dictionary, progress: float) -> void:
	if not visible:
		return
	var kind: String = event.get("type", "")
	if _awaiting_intro and kind in ["battleStarted", "initiativeRolled"]:
		_awaiting_intro = false
		_set_name_alpha(1.0)
	if side_a.heading.visible or _awaiting_intro:
		if kind == "initiativeRolled" and progress >= Face.LAND_AT:
			set_process(true)
		elif kind not in ["", "narration", "battleStarted", "initiativeRolled"]:
			dismiss_opening_names()
	var shake := Vector2.ZERO
	if event.get("type") == "battleDamage" and int(event.get("amount", 0)) > 0 and progress * 560 < 120:
		var steps := [Vector2(2, 0), Vector2(-2, 1), Vector2(1, -1), Vector2(-1, 0)]
		shake = steps[floori(progress * 560 / 30)]
	$Stage.position = shake
	var is_roll: bool = event.get("type") in ["initiativeRolled", "attackRolled", "defenseRolled"]
	if (not is_roll or progress >= Face.LAND_AT) and _reveal_beats(int(event.get("id", -1))):
		_render_log()
	var paired_hit: bool = event.get("type") == "battleDamage" and _paired_damage_id == int(event.id)
	var attacker := _round_attacker
	if event.get("type") == "initiativeRolled" and progress < Face.LAND_AT:
		attacker = ""
	var from_attacker: String = event.get("fromAttacker", "") if event.get("type") == "battleRoundAdvanced" else ""
	side_a.set_stance(attacker, _both_standing, from_attacker, progress)
	side_b.set_stance(attacker, _both_standing, from_attacker, progress)
	side_a.animate("a", event, progress, paired_hit)
	side_b.animate("b", event, progress, paired_hit)
	if event.get("type") == "initiativeRolled":
		if progress < Face.LAND_AT:
			initiative.text = "掷先攻骰…"
		else:
			var first := side_a if event.get("firstAttacker") == "a" else side_b
			initiative.text = "先攻 %d : %d   ·   %s先行动" % [int(event.get("rollA", 0)), int(event.get("rollB", 0)), first.heading.text]
	if event.get("type") == "defenseRolled" and progress >= Face.LAND_AT and _logged_defense.get("id") == event.id and not _logged_attack.is_empty() and _logged_attack.side != event.side:
		if _logged_attack.side == "a":
			duel.show_exchange(_logged_attack.total, event.total, true)
		else:
			duel.show_exchange(event.total, _logged_attack.total, false)
	elif paired_hit:
		if int(event.hpAfter) == 0:
			duel.show_result("最后一击")
		else:
			duel.show_result("命中！" if int(event.amount) > 0 else "防住了！")
	else:
		duel.show_result("")


func _reset_log(key: Array) -> void:
	%LogHeading.button_pressed = false
	for entry: Label in %LogPreview.get_children():
		entry.hide()
		entry.text = ""
	_log_key = key
	_paired_damage_id = -1
	_last_queued_id = -1
	_queued_public_beats.clear()
	_event_lines.clear()
	_settled_log.clear()
	_represented_notes.clear()
	_logged_attack = {}
	_logged_defense = {}
	log_text.text = ""


func _update_log(events: Array, current: Dictionary, authority: Array) -> void:
	# Keep only the public fields needed for calculations. Seat handoff drains the
	# playback queue, and the next RoomView may already have an empty lastEvents.
	const FIELDS := ["id", "type", "side", "targetSide", "firstAttacker", "rollA", "rollB", "sides", "dice", "base", "flatBonus", "total", "amount", "hpBefore", "hpAfter", "outcome"]
	for event: Dictionary in events:
		var id := int(event.id)
		if id <= _last_queued_id:
			continue
		_last_queued_id = id
		if event.type in ["battleStarted", "initiativeRolled", "attackRolled", "defenseRolled", "battleDamage", "battleHealed", "battleRoundAdvanced", "battleEnded"]:
			var beat := {}
			for field: String in FIELDS:
				if event.has(field):
					beat[field] = event[field]
			_queued_public_beats.append(beat)
	_reveal_beats(_last_queued_id if current.is_empty() else int(current.id) - 1)
	if current.is_empty():
		_settled_log = PackedStringArray(authority)
	_render_log()


func _reveal_beats(through: int) -> bool:
	var changed := false
	while not _queued_public_beats.is_empty() and int(_queued_public_beats.front().id) <= through:
		changed = _record_beat(_queued_public_beats.pop_front()) or changed
	return changed


func _render_log() -> void:
	var lines := _event_lines.duplicate()
	var represented := _represented_notes.duplicate()
	for note in _settled_log:
		if represented.get(note, 0) > 0:
			represented[note] -= 1
		else:
			lines.append(note)
	log_text.text = "\n".join(lines)
	for entry: Label in %LogPreview.get_children():
		var index := entry.get_index()
		entry.visible = index < lines.size()
		entry.text = lines[index] if entry.visible else ""


func _record_beat(event: Dictionary) -> bool:
	var line := ""
	var represented_note := ""
	match event.get("type"):
		"initiativeRolled":
			line = "先攻 %d : %d，%s先攻。" % [int(event.rollA), int(event.rollB), _log_names.get(event.firstAttacker, "旅者")]
			represented_note = line
		"attackRolled", "defenseRolled":
			if event.type == "attackRolled":
				_logged_attack = event
				_logged_defense = {}
			else:
				_logged_defense = event
			line = "%s · %s" % [_log_names.get(event.side, "旅者"), _roll_breakdown(event)]
		"battleDamage":
			line = "%s · %s · 生命 %d → %d" % [_log_names.get(event.targetSide, "旅者"), _damage_breakdown(event), int(event.hpBefore), int(event.hpAfter)]
			if _has_defended_roll(event):
				_paired_damage_id = int(event.id)
				represented_note = "%s 攻击 %d 对 防御 %d，%s受到 %d 点伤害。" % [
					_log_names[_logged_attack.side], int(_logged_attack.total), int(_logged_defense.total), _log_names[event.targetSide], int(event.amount)]
			# An equipment cost or reflected hit must never reuse this exchange.
			_logged_attack = {}
			_logged_defense = {}
		"battleHealed":
			line = "%s · 治疗 %d · 生命 %d → %d" % [_log_names.get(event.targetSide, "旅者"), int(event.amount), int(event.hpBefore), int(event.hpAfter)]
		"battleStarted", "battleRoundAdvanced":
			_logged_attack = {}
			_logged_defense = {}
		"battleEnded":
			line = "战斗胜利" if event.get("outcome") == "playerWon" else "战斗结束"
	if not represented_note.is_empty():
		_represented_notes[represented_note] = _represented_notes.get(represented_note, 0) + 1
	if not line.is_empty():
		_event_lines.insert(0, line)
	return not line.is_empty()


static func _roll_breakdown(event: Dictionary) -> String:
	var faces := PackedStringArray()
	var dice_sum := 0
	for face in event.get("dice", []):
		faces.append(str(int(face)))
		dice_sum += int(face)
	var role := "攻击" if event.type == "attackRolled" else "防御"
	if event.has("sides"):
		role += " D%d" % int(event.sides)
	var dice := "骰 %s" % " + ".join(faces)
	var bonus := int(event.get("flatBonus", 0))
	var amount := int(event.total)
	if not faces.is_empty() and event.has("base") and int(event.base) + dice_sum + bonus == amount:
		var expression := "基础 %d + %s" % [int(event.base), dice]
		if bonus != 0:
			expression += " %s 修正 %d" % ["+" if bonus > 0 else "−", absi(bonus)]
		return "%s · %s = %d" % [role, expression, amount]
	var parts := PackedStringArray([role])
	if event.has("base"):
		parts.append("基础 %d" % int(event.base))
	if not faces.is_empty():
		parts.append(dice)
	if bonus != 0:
		parts.append("修正 %+d" % bonus)
	parts.append("合计 %d" % amount)
	return " · ".join(parts)


func _damage_breakdown(event: Dictionary) -> String:
	var amount := int(event.amount)
	var result := "防住（0）" if amount == 0 else "实际伤害 %d" % amount
	if not _has_defended_roll(event):
		return result
	var offense := int(_logged_attack.total)
	var guard := int(_logged_defense.total)
	if amount > 0 and offense - guard == amount:
		return "攻 %d − 防 %d = %d" % [offense, guard, amount]
	return "攻 %d 对 防 %d · %s" % [offense, guard, result]


func _has_defended_roll(event: Dictionary) -> bool:
	return not _logged_attack.is_empty() and _logged_defense.get("side") == event.targetSide and _logged_attack.side != event.targetSide


func _show_status(battle: Dictionary) -> void:
	var penalty := int(battle.get("nextPlayerAttackPenalty", 0))
	var frost := "霜冻侵蚀 · 下一次攻击 -%d" % penalty if penalty > 0 else ""
	side_a.set_status("frost", Sprites.status_icon("frost"), frost, str(penalty))
	var count := mini(3, int(battle.get("enemyAttacksPerformed", 0)))
	var countdown := "崩解倒计时 %d / 3 次攻击" % count if battle.get("enemyId") == "uncannyFlesh" else ""
	side_b.set_status("disintegrate", Sprites.status_icon("disintegrate"), countdown, str(count))
	var affix_id: String = battle.get("enemyAffix", "")
	var affix := Catalog.affix_info(affix_id)
	var description := ""
	if not affix.is_empty():
		description = "%s · 怪物词条 · %s  %s" % [affix.rarity, affix.name, Modal.card_description(affix)]
	side_b.set_status("affix", Sprites.affix_icon(affix_id), description, "", affix.get("rarity", "N"))


func _pending_side(battle: Dictionary) -> String:
	var attacker: String = battle.get("attacker", "a")
	for side: String in [attacker, "b" if attacker == "a" else "a"]:
		if battle.get("choice" + side.to_upper(), {}).get("status") == "pending":
			return side
	return ""


func _show_choice(state: Dictionary, battle: Dictionary, viewer: String, playing: bool) -> void:
	var owner: String = battle.get(_choosing_side + "PlayerId", "")
	var mine := not _choosing_side.is_empty() and owner == viewer and not viewer.is_empty()
	var cards := {}
	_submission_note = ""
	if mine:
		var timing := "beforeAttackRoll" if _choosing_side == battle.attacker else "beforeDefenseRoll"
		var allowed: Array = state.get("viewerPlayableScrollIds", {}).get(timing, [])
		for scroll: Dictionary in state.players[viewer].scrolls:
			if not scroll.get("hidden", false) and scroll.instanceId in allowed:
				cards[scroll.instanceId] = scroll.kind
		if cards.is_empty():
			beat_text.text = "本轮无可用卷轴"
			%BeatIcon.texture = Sprites.scaled("scroll", 24)
		var other := "choiceB" if _choosing_side == "a" else "choiceA"
		if battle.get("kind") == "pvp" and battle.get(other, {}).get("status", "pending") != "pending":
			_submission_note = "对方已提交"
	elif not _choosing_side.is_empty():
		beat_text.text = "等待%s决定是否使用卷轴……" % state.players.get(owner, {}).get("name", "旅者")
	_sync_cards(cards, playing)
	hand.visible = mine and not cards.is_empty()
	confirm.visible = mine
	confirm.disabled = playing or not mine
	_update_confirm_text()


func _sync_cards(cards: Dictionary, playing: bool) -> void:
	for id: String in _buttons.keys():
		if not cards.has(id):
			var old := _buttons[id]
			_buttons.erase(id)
			if _peeked_card == id:
				_peeked_card = ""
			hand.remove_child(old)
			old.queue_free()
			_selected.erase(id)
	var index := 0
	for id: String in cards:
		if not _buttons.has(id):
			var button := ScrollCardNode.new()
			button.toggle_mode = true
			button.pressed.connect(_toggle.bind(id))
			button.mouse_entered.connect(_peek.bind(id))
			button.focus_entered.connect(_peek.bind(id))
			button.mouse_exited.connect(_unpeek.bind(id))
			button.focus_exited.connect(_unpeek.bind(id))
			hand.add_child(button)
			_buttons[id] = button
		var button := _buttons[id]
		var info := Catalog.scroll_info(cards[id])
		button.show_card(info, not playing, cards[id])
		button.tooltip_text = "%s · %s · %s\n%s" % [info.name, info.rarity, info.categoryName, Modal.card_description(info)]
		button.accessibility_name = info.name
		button.accessibility_description = button.tooltip_text
		button.disabled = playing
		button.set_chosen(id in _selected)
		if button.get_index() != index:
			hand.move_child(button, index)
		index += 1
	_update_hand_hint()


func _peek(id: String) -> void:
	_peeked_card = id
	_update_hand_hint()


func _unpeek(id: String) -> void:
	if id == _peeked_card:
		_peeked_card = ""
		_update_hand_hint()


func _update_hand_hint() -> void:
	var card := _buttons.get(_peeked_card) as ScrollCardNode
	journal_note.text = card.tooltip_text if card != null else _submission_note
	journal_note.visible = not journal_note.text.is_empty()


func _toggle(id: String) -> void:
	if not hand.is_visible_in_tree() or not _buttons.has(id) or _buttons[id].disabled:
		return
	if id in _selected:
		_selected.erase(id)
	else:
		_selected.append(id)
	_buttons[id].set_chosen(id in _selected)
	_update_confirm_text()


func _update_confirm_text() -> void:
	confirm.text = "直接投骰" if _selected.is_empty() else "打出并确认 · %d" % _selected.size()


func _submit() -> void:
	if confirm.is_visible_in_tree() and not confirm.disabled:
		action_requested.emit({"type": "submitScrollChoice", "side": _choosing_side, "instanceIds": _selected.duplicate()})
