class_name BattlePanel
extends Control

signal action_requested(action: Dictionary)
signal inspected(side: String)

const Tooltip = preload("res://scripts/client/ui/common/scroll_tooltip.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Modal = preload("res://scripts/client/ui/common/phase_modal.gd")
const Encounter = preload("res://scripts/shared/data/encounter_values.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const BattleView = preload("res://scripts/client/ui/battle/battle_view.gd")
const Combatant = preload("res://scripts/client/ui/battle/battle_combatant.gd")
const BattleDuel = preload("res://scripts/client/ui/battle/battle_duel.gd")

const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const RollSequence = preload("res://scripts/client/playback/roll_sequence.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const HandRailNode = preload("res://scripts/client/ui/common/hand_rail.gd")
const ScrollCardNode = preload("res://scripts/client/ui/common/scroll_card.gd")
const Journal = preload("res://scripts/client/ui/battle/battle_journal.gd")
const Opening = preload("res://scripts/client/ui/battle/battle_opening.gd")
const Giants = preload("res://scripts/client/ui/battle/giant_arena.gd")
const DragonStrike = preload("res://scripts/client/ui/battle/dragon_strike.gd")
const Impact = preload("res://scripts/client/ui/battle/battle_impact.gd")
const ScrollCast = preload("res://scripts/client/ui/effects/scroll_cast.gd")
const RollComparison = preload("res://scripts/client/ui/battle/roll_comparison.gd")
const HANDOFF_SECONDS := 2.8

@onready var opening: Opening = %Opening
@onready var initiative: Label = %Initiative
@onready var side_a: Combatant = %SideA
@onready var side_b: Combatant = %SideB
@onready var _scenery_origin: Vector2 = $Stage/Scenery.position
@onready var journal_note: Label = %JournalNote
@onready var beat_text: Label = %BeatText
@onready var duel: BattleDuel = %Duel
@onready var confirm: Button = %Confirm
@onready var retreat: Button = %Retreat
@onready var retreat_review: CenterContainer = %RetreatReview
@onready var count_badge: Label = %Count
@onready var minimize: Button = %Minimize
@onready var log_button: Button = %LogHeading
@onready var log_preview: Label = %LogPreview
@onready var log_text: Label = %LogText

var presentation_rate := 1.0
var hand := HandRailNode.new(true)
var journal := Journal.new()
var strike := DragonStrike.new()
var cast := ScrollCast.new()
var comparison := RollComparison.new()
var _buttons: Dictionary[String, ScrollCardNode] = {}
var _selected: Array[String] = []
var _submission_note := ""
var tooltip := Tooltip.new()
var _draft_key: Array = []
var viewer_side := ""
var spectator_minimized := false
var _choosing_side := ""
var _round_attacker := ""
var _both_standing := false
var _verdict := false
var _preparing_thrust := false
var _opening := false
var _last_viewer := ""
var _handoff := ""
var _handoff_remaining := 0.0
var _playing := false
var _request_pending := false
var _pvp := false


func _ready() -> void:
	set_process(false)
	Palette.style_ghost_button(minimize)
	minimize.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	log_button.toggled.connect(_set_journal_expanded)
	log_text.add_theme_constant_override("line_spacing", 6)
	var journal_box := Palette.parchment_panel(16)
	journal_box.content_margin_top = 18
	journal_box.content_margin_bottom = 16
	%Journal.add_theme_stylebox_override("panel", journal_box)
	%Journal.draw.connect(func() -> void: Palette.draw_scroll_rods(%Journal, Rect2(Vector2.ZERO, %Journal.size)))
	var j_heading: Label = %Journal/Column/Heading
	j_heading.add_theme_color_override("font_color", Palette.PARCHMENT_CRIMSON)
	j_heading.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	var j_sep := StyleBoxLine.new()
	j_sep.color = Palette.PARCHMENT_RULE
	j_sep.thickness = 2
	%Journal/Column/Divider.add_theme_stylebox_override("separator", j_sep)
	log_text.add_theme_color_override("font_color", Palette.PARCHMENT_INK)
	log_text.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	log_text.add_theme_constant_override("outline_size", 0)
	log_text.minimum_size_changed.connect(_fit_journal)
	resized.connect(_fit_journal)
	side_a.resized.connect(_fit_journal)
	side_a.resized.connect(_place_prompts)
	# 舞台先于战场改尺寸，等旅者就位再按剑尖位置排牌。
	side_a.resized.connect(cast.layout_cards)
	for label: Label in [beat_text, journal_note, log_preview, count_badge, %ToolHint]:
		Palette.apply_text_outline(label, 1)
	for label: Label in [initiative, duel]:
		Palette.apply_text_outline(label, 2)
	duel.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	side_a.inspect_button.pressed.connect(inspected.emit.bind("a"))
	side_b.inspect_button.pressed.connect(inspected.emit.bind("b"))
	side_a.setup_side("a")
	side_b.setup_side("b")
	# 前肢叠在胸口和石沿前，飘字、骰子和结算判定留在动作上方。
	side_b.add_child(strike)
	side_b.move_child(strike, 1)
	$Stage.add_child(cast)
	$Stage.add_child(comparison)
	tooltip.compact_hand = true
	tooltip.avoid.assign([side_a.bar.get_parent(), side_b.bar.get_parent(), journal_note, log_preview])
	add_child(tooltip)
	%Cards.add_child(hand)
	hand.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Palette.style_pedestal_button(confirm)
	count_badge.add_theme_stylebox_override("normal", Palette.wax_seal_box(2))
	count_badge.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	confirm.pressed.connect(_submit)
	confirm.focus_entered.connect(_update_hand_hint)
	confirm.focus_exited.connect(_update_hand_hint)
	Palette.style_wood_button(retreat)
	retreat.icon = Sprites.scaled("tent", 24)
	retreat.accessibility_description = retreat.tooltip_text
	Palette.style_primary_button(%KeepFighting, Palette.FONT_SIZE)
	Palette.style_ghost_button(%ConfirmRetreat, true)
	%RetreatReview/Panel.add_theme_stylebox_override("panel", Palette.wood_panel(16))
	for button: Button in [retreat, %KeepFighting, %ConfirmRetreat]:
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	retreat.pressed.connect(_review_retreat)
	%KeepFighting.pressed.connect(_cancel_retreat)
	%ConfirmRetreat.pressed.connect(_retreat)
	visibility_changed.connect(_hide_tool_hint)


func bind_tools(menu: Button, speed: Button) -> void:
	for button: Button in [menu, speed, log_button]:
		button.focus_entered.connect(_tool_focus.bind(button))
		button.focus_exited.connect(_hide_tool_hint)
		if button != menu:
			button.pressed.connect(_tool_focus.bind(button))


func _tool_focus(button: Button) -> void:
	%ToolHint.visible = is_visible_in_tree() and button.has_focus() and not %Journal.visible
	%ToolHint.text = button.tooltip_text


func _hide_tool_hint() -> void:
	%ToolHint.hide()


func _set_journal_expanded(expanded: bool) -> void:
	%Journal.visible = expanded
	log_button.accessibility_description = "收起战斗记录" if expanded else "查看完整战斗记录"
	log_button.tooltip_text = log_button.accessibility_description
	if expanded:
		_hide_tool_hint()
		%LogScroll.scroll_vertical = 0
		_fit_journal()
	_update_hand_hint()


func _fit_journal() -> void:
	if not %Journal.visible:
		return
	var half_width := minf(260, floorf(size.x * 0.1875))
	if side_a.giant:
		var width := clampf(floorf(size.x * 0.315), 300, 450)
		if side_a.summit:
			# 超宽画布的龙头仍靠右，记录面板只覆盖眼睛右侧的翼根。
			width = minf(width, 180 * side_a.summit.step)
		%Journal.offset_right = floorf(size.x / 2) - 12
		%Journal.offset_left = %Journal.offset_right - width
	else:
		%Journal.offset_left = -half_width
		%Journal.offset_right = half_width
	var body_height := ceilf(log_text.get_combined_minimum_size().y)
	var header_height: float = %Journal.get_combined_minimum_size().y
	%Journal.offset_bottom = minf(size.y - 164, %Journal.offset_top + header_height + body_height + 4)


func _place_prompts() -> void:
	$Stage/Scenery.fit_field(side_a.size)
	var field := side_a.size
	var baseline := Giants.midpoint(field) if side_a.giant else minf(floorf(field.y / 2), field.y - 218)
	var center := 0.0
	if side_a.summit:
		baseline = side_a.summit.exchange.y
		center = side_a.summit.exchange.x - field.x / 2
	duel.arrow_pixel = Giants.unit(field)
	var verdict := side_a.summit.verdict - Vector2(field.x / 2, 0) if side_a.summit and _verdict else Vector2(center, baseline)
	duel.offset_left = verdict.x - 100
	duel.offset_right = verdict.x + 100
	var half_line := 24 if side_a.summit else 21
	duel.offset_top = verdict.y - half_line
	duel.offset_bottom = verdict.y + half_line
	var half_height := 8 if side_a.giant else 28
	if side_a.summit:
		baseline -= 10 * Giants.unit(field) + 12
	initiative.offset_left = center - 174
	initiative.offset_right = center + 174
	initiative.offset_top = baseline - half_height
	initiative.offset_bottom = baseline + half_height


func _review_retreat() -> void:
	if not retreat.is_visible_in_tree() or retreat.disabled:
		return
	close_popups()
	%Actions.hide()
	retreat_review.show()
	%KeepFighting.grab_focus()


func _cancel_retreat() -> void:
	retreat_review.hide()
	%Actions.show()
	if retreat.is_visible_in_tree() and not retreat.disabled:
		retreat.grab_focus()


func _retreat() -> void:
	if retreat_review.is_visible_in_tree() and not _request_pending and not _playing:
		set_request_pending(true)
		action_requested.emit({"type":"retreatPve"})


func close_popups() -> bool:
	var was_open := log_button.button_pressed or retreat_review.visible
	if retreat_review.visible:
		_cancel_retreat()
	log_button.button_pressed = false
	_hide_tool_hint()
	return was_open


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not %Journal.visible:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not %Journal.get_global_rect().has_point(event.position) and not log_button.get_global_rect().has_point(event.position):
			close_popups()
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		var step := maxi(1, int(%LogScroll.size.y) - 24)
		%LogScroll.scroll_vertical += step if event.keycode == KEY_PAGEDOWN else -step
		get_viewport().set_input_as_handled()


func _render_log() -> void:
	log_text.text = journal.full_text()
	%Journal/Column/Heading.text = "战斗记录" if not log_text.text.is_empty() else "等待首次结算"
	log_preview.text = journal.latest
	_update_hand_hint()


func _process(delta: float) -> void:
	# 交接只提示，不占用事件队列或延迟出牌。
	if _playing:
		return
	_handoff_remaining -= delta * presentation_rate
	if _handoff_remaining <= 0.0:
		_clear_handoff()
		_update_hand_hint()


func _clear_handoff() -> void:
	_handoff = ""
	_handoff_remaining = 0.0
	set_process(false)


func set_game_state(state: Dictionary, viewer: String, playback: Playback, same_screen := false,
		request_pending := false, minimized := false) -> void:
	_request_pending = request_pending
	var view := BattleView.new(state, viewer, playback, same_screen)
	viewer_side = view.viewer_side
	# 收起观战仍接收新回合和战斗记录。只有战斗真正结束才清空演出。
	minimize.visible = view.can_minimize
	spectator_minimized = view.can_minimize and minimized
	visible = not view.battle.is_empty() and not spectator_minimized
	var handoff := same_screen and not _last_viewer.is_empty() and viewer != _last_viewer
	if not view.battle.is_empty() or state.get("phase", {}).get("kind") != "battle":
		_last_viewer = viewer
	if view.battle.is_empty():
		_clear_battle()
		return

	var giant_id := _bind_stage(state, view)
	_bind_cast(state, playback, view, giant_id)
	_bind_stats(state, playback, view, giant_id)
	_show_status(view.battle, view.pending)
	animate(view.current, view.progress)
	_bind_choice(state, view, handoff)


func _clear_battle() -> void:
	_clear_handoff()
	cast.clear()
	comparison.hide()
	close_popups()
	opening.hide()
	initiative.hide()
	$Stage/Scenery.position = _scenery_origin
	strike.present(null, -1.0)
	for fighter: Combatant in [side_a, side_b]:
		fighter.impact.bind("", {}, {})
		fighter.cast.hide()
		fighter.cast_icon.texture = null
		fighter.cast_name.text = ""
		fighter.set_stance("", false)
		fighter.portrait.position = Vector2.ZERO
	_draft_key.clear()
	journal.reset()
	_selected.clear()
	_submission_note = ""
	_sync_cards({}, false)
	_render_log()


func _bind_stage(state: Dictionary, view: BattleView) -> String:
	var battle := view.battle
	var a := view.a
	var b := view.b
	var giant_id: String = battle.get("enemyId", "") if battle.get("kind") == "boss" else ""
	if not Giants.PORTRAITS.has(giant_id):
		giant_id = ""
	var giant := not giant_id.is_empty()
	if giant != side_a.giant:
		$Stage/Margin.add_theme_constant_override("margin_top", 0 if giant else 54)
	duel.vertical = giant_id == "frostFang"
	duel.inline_dice = giant_id == "dragon"
	# 只有紧接本次防御骰的正常攻防才起跳，卷轴直伤、断线回座都不补演。
	var following: Dictionary = {} if view.pending.is_empty() else view.pending.front()
	_preparing_thrust = duel.inline_dice and view.kind == "defenseRolled" and view.current.get("side") == "b" \
		and following.get("type") == "battleDamage" and following.get("targetSide") == "b"
	side_b.get_parent_control().clip_contents = not duel.inline_dice
	var color := Palette.player_color(a, Palette.PIECE_FALLBACK)
	side_a.set_portrait(Giants.traveler(color, Giants.SUMMIT_HERO if duel.inline_dice else Giants.BACK) if giant else Sprites.battle_traveler(color), giant_id)
	if giant:
		side_b.set_portrait(Giants.PORTRAITS[giant_id], giant_id)
	elif not battle.has("enemyId"):
		side_b.set_portrait(Sprites.battle_traveler(Palette.player_color(b, Palette.PIECE_FALLBACK), true))
	else:
		var is_boss: bool = battle.get("kind") == "boss"
		var portrait: String = battle.enemyId
		if battle.has("enemyPhase"):
			portrait = Catalog.enemy_info(battle.enemyId, battle.enemyPhase).portrait
		side_b.set_portrait(Sprites.battle_enemy(portrait, is_boss))
	var region: String = battle.get("stageId", "foothill")
	var tile_id := int(battle.get("tileIndex", a.get("position", -1)))
	for tile: Dictionary in state.get("map", {}).get("tiles", []):
		if int(tile.id) == tile_id:
			region = tile.get("region", region)
			break
	if battle.get("kind") == "boss":
		region = $Stage/Scenery.BOSS_REGIONS.get(battle.get("enemyId"), region)
	$Stage/Scenery.set_region(region, giant_id)
	_opening = view.opening
	opening.visible = view.kind == "battleStarted"
	initiative.visible = view.kind in ["initiativeRolled", "initiativeGranted"]
	side_b.boss_name.visible = giant and not opening.visible
	_place_prompts()
	return giant_id


func _bind_cast(state: Dictionary, playback: Playback, view: BattleView, giant_id: String) -> void:
	var battle := view.battle
	var current := view.current
	var actors := {}
	for side: String in ["a", "b"]:
		var actor := side_a if side == "a" else side_b
		if battle.has(side + "PlayerId"):
			actors[battle[side + "PlayerId"]] = actor.portrait
		actor.cast.visible = ScrollCast.public_batch(current) and current.playerId == battle.get(side + "PlayerId")
		if actor.cast.visible:
			actor.cast_name.text = Catalog.scroll_name(current.kind)
			actor.cast_icon.texture = Sprites.scroll_badge(Catalog.scroll_info(current.kind))
		else:
			actor.cast_icon.texture = null
			actor.cast_name.text = ""
	cast.sync(state, view.viewer_id, playback, hand, _buttons, actors, true, giant_id)


func _bind_stats(state: Dictionary, playback: Playback, view: BattleView, giant_id: String) -> void:
	_both_standing = view.hp_a > 0 and view.hp_b > 0
	_round_attacker = view.stance
	var a := view.a
	var b := view.b
	var names := {"a": a.get("name", "旅者"), "b": b.get("name", "对手")}
	if journal.sync(playback.battle_instance, view.viewer_id, names, state.get("lastEvents", []),
			view.current, view.pending, view.battle.get("log", []), view.progress, view.shown_round,
			view.battle.get("prophecyRolls", [])):
		close_popups()
		_clear_handoff()
	_render_log()
	side_a.show_stats(a, view.hp_a, "a", view.attacker, {} if view.approaching else view.current,
		view.attack if view.attacker == "a" else view.defense, false, journal.hit)
	side_b.show_stats(b, view.hp_b, "b", view.attacker, view.current,
		view.attack if view.attacker == "b" else view.defense, view.battle.has("enemyId"), journal.hit)
	var boss: String = view.battle.get("enemyId", "") if view.battle.get("kind") == "boss" else ""
	side_a.impact.bind("a", {} if view.approaching else view.current, journal.hit, boss, view.hp_b)
	side_b.impact.bind("b", view.current, journal.hit)
	if opening.visible:
		opening.present(side_a.actor_name, side_b.actor_name, side_a.accent, side_b.accent, giant_id)


func _bind_choice(state: Dictionary, view: BattleView, handoff: bool) -> void:
	var viewer := view.viewer_id
	_pvp = view.pvp
	if _draft_key != view.draft_key:
		if retreat_review.visible:
			_cancel_retreat()
		_selected.clear()
		hand.page = 0
		hand.queue_sort()
		tooltip.clear()
		_draft_key = view.draft_key
	_choosing_side = view.choosing_side
	_playing = view.playing
	if _pvp and handoff and not viewer_side.is_empty():
		# 操作区常驻，换席时不能让上一个人的键盘焦点继续落在提交键上。
		confirm.release_focus()
		_handoff = "请%s接手 · %s" % [state.players[viewer].name, "进攻" if viewer_side == view.battle.attacker else "防守"]
		_handoff_remaining = HANDOFF_SECONDS
		set_process(true)
	_show_choice(state, view, viewer)
	%Beat.visible = not hand.visible and not beat_text.text.is_empty()


func animate(event: Dictionary, progress: float) -> void:
	if not visible:
		return
	cast.animate(progress)
	comparison.present(event, progress, side_a)
	if journal.reveal(event, progress):
		_render_log()
	var striking := side_b.summit != null and Visual.is_dragon_strike(event)
	var arm_progress := progress if striking else -1.0
	var stopped: bool = striking and event.amount == 0
	if striking:
		if progress < Visual.CLAW_LAND_AT:
			event = {}
		else:
			progress = inverse_lerp(Visual.CLAW_LAND_AT, 1.0, progress)
	var kind: String = event.get("type", "")
	if kind == "battleStarted":
		opening.animate(progress)
	# 只偏移立绘和背景。背景各边预留两像素，生命条、裁决和输入热区保持固定。
	var shake := Impact.shake(event, progress)
	$Stage/Scenery.position = _scenery_origin + shake.clampf(-2, 2)
	var hit: bool = kind == "battleDamage" and journal.hit.get("id") == event.id
	var show_verdict: bool = hit or kind == "battleEnded"
	if _verdict != show_verdict:
		_verdict = show_verdict
		if side_a.summit:
			_place_prompts()
	var paired_hit: bool = hit and journal.hit.paired
	var attacker := _round_attacker
	if kind == "initiativeRolled" and progress < Visual.ROLL_LAND_AT:
		attacker = ""
	var from_attacker: String = event.get("fromAttacker", "") if kind == "battleRoundAdvanced" else ""
	side_a.set_stance(attacker, _both_standing, from_attacker, progress)
	side_b.set_stance(attacker, _both_standing, from_attacker, progress)
	# 防御骰落定后才向前跃起。伤害事件开始的一帧，剑尖已经到达下颌。
	var thrust := smoothstep(0.79, 1.0, progress) if _preparing_thrust else 0.0
	if side_a.summit and paired_hit and attacker == "a":
		thrust = 1.0 - smoothstep(0.25, 0.61, progress)
	if thrust <= 0.05:
		thrust = 0.0
	side_a.animate("a", event, progress, paired_hit, thrust, shake)
	side_b.animate("b", event, progress, paired_hit or striking, thrust, shake)
	strike.present(side_b.summit, arm_progress, stopped, side_b.portrait.position)
	if side_b.summit:
		strike.modulate = side_b.portrait.modulate
	elif side_b.giant:
		$Stage/Scenery.shift_shadow(side_b.advance_y())
	if kind in ["initiativeRolled", "initiativeGranted"]:
		var first := side_a if event.get("firstAttacker") == "a" else side_b
		if kind == "initiativeGranted":
			initiative.text = "逐风者 · %s先攻" % first.actor_name
		else:
			initiative.text = "掷先攻骰" if progress < Visual.ROLL_LAND_AT else "%s先攻" % first.actor_name
		initiative.add_theme_font_size_override("font_size", 12 if side_a.giant or initiative.text.length() > 14 else 24)
		initiative.modulate.a = 1.0 - smoothstep(0.76, 1.0, progress)
	if kind == "defenseRolled" and thrust == 0 and progress >= RollSequence.reveal_at(event) \
			and journal.defense.get("id") == event.id and not journal.attack.is_empty() and journal.attack.side != event.side:
		if journal.attack.side == "a":
			duel.show_exchange(journal.attack.total, event.total, true)
		else:
			duel.show_exchange(event.total, journal.attack.total, false)
	elif hit:
		duel.show_result(journal.hit.verdict)
	elif kind == "battleEnded":
		duel.show_result(Journal.outcome_text(event))
	else:
		duel.show_result("")


func _show_status(battle: Dictionary, pending: Array = []) -> void:
	var penalty := int(battle.get("nextPlayerAttackPenalty", 0))
	var frost := "霜冻侵蚀 · 下次攻击总值 −%d" % penalty if penalty > 0 else ""
	# 冰冻食人魔和霜牙巨兽共用霜冻图标。受击演出前不提前揭示冻伤。
	if battle.has("nextDefenseDieSidesPenaltyA") and not pending.any(
			func(e): return e.type == "battleDamage" and e.targetSide == "a"):
		penalty = int(battle.nextDefenseDieSidesPenaltyA)
		frost = "冻伤 · 下次防御骰上限 −%d" % penalty
	side_a.set_status("frost", Sprites.status_icon("frost"), frost, str(penalty))
	var count := 0
	var countdown := ""
	if battle.get("enemyId") == "uncannyFlesh":
		var limit: int = Encounter.enemy(Catalog.Rules.load_rules(), "uncannyFlesh", "afterAttack").collapseAt
		count = mini(limit, int(battle.get("enemyAttacksPerformed", 0)))
		countdown = "崩解倒计时 %d / %d 次攻击" % [count, limit]
	side_b.set_status("disintegrate", Sprites.status_icon("disintegrate"), countdown, str(count))
	var affix_id: String = battle.get("enemyAffix", "")
	var affix := Catalog.affix_info(affix_id)
	var description := ""
	if not affix.is_empty():
		description = "%s · 怪物词条 · %s  %s" % [affix.rarity, affix.name, Modal.card_description(affix)]
	side_b.set_status("affix", Sprites.affix_icon(affix_id), description)


func _show_choice(state: Dictionary, view: BattleView, viewer: String) -> void:
	var mine := view.mine
	_submission_note = view.note
	if _submission_note.is_empty() and not view.pvp:
		_submission_note = _enemy_intent(view)
	beat_text.text = view.hint
	%BeatIcon.texture = Sprites.scaled("scroll" if mine and view.cards.is_empty() else "sword", 24)
	var locked := _playing or _request_pending
	_sync_cards(view.cards, locked, state.players.get(viewer, {}))
	hand.visible = mine and not view.cards.is_empty() and not _opening
	confirm.visible = mine and not _opening
	confirm.disabled = locked or not mine
	retreat.visible = mine and not _opening and Selectors.can_retreat(view.battle)
	retreat.disabled = locked
	if retreat.visible:
		var player: Dictionary = state.players[viewer]
		%RetreatNote.text = "撤退后留在原格，生命保持 %d/%d。\n已用卷轴不返还，本场没有战利品。" % [
			player.hp, player.maxHp]
		%ConfirmRetreat.accessibility_description = %RetreatNote.text
	%ConfirmRetreat.disabled = locked
	%KeepFighting.disabled = _request_pending
	if _playing:
		beat_text.text = ""
	_update_confirm()
	_update_hand_hint()


func _enemy_intent(view: BattleView) -> String:
	var battle := view.battle
	match battle.get("enemyId", ""):
		"rollingBoulder":
			var next := view.shown_round + int(view.attacker == "a")
			var factor: int = Encounter.enemy(Catalog.Rules.load_rules(), "rollingBoulder", "beforeRoll").factor
			return "势不可挡 · 第 %d 轮攻击总值 %d" % [next, next * factor]
		"cockatrice":
			if view.shown_round == 1:
				return "石化凝视 · 本轮进场攻击和防御归零，骰点与临时加成保留"
		"hibernatingBear":
			if view.shown_round == 1:
				return "冬眠 · 本轮攻防为零，不掷攻防骰"
		"banditLackey":
			if battle.has("stolenGold"):
				return "已被偷走 %d 金币 · 击败山贼喽啰后取回" % battle.stolenGold
		"wyvernRider":
			if battle.get("enemyPhase", 1) == 2 and not battle.get("dragonStrikeUsed", false):
				var damage: int = Encounter.enemy(Catalog.Rules.load_rules(), "wyvernRider", "beforeRoll").strikeDamage
				return "巨龙打击 · 下次攻击前先造成 %d 点伤害，可防御和减伤" % damage
	return ""


func set_request_pending(pending: bool) -> void:
	_request_pending = pending
	retreat.disabled = pending or _playing
	%ConfirmRetreat.disabled = pending or _playing
	%KeepFighting.disabled = pending
	if not is_visible_in_tree() or not confirm.visible:
		return
	confirm.disabled = pending or _playing
	for button: ScrollCardNode in _buttons.values():
		button.disabled = confirm.disabled
	_update_hand_hint()


func _sync_cards(cards: Dictionary, playing: bool, player: Dictionary = {}) -> void:
	for id: String in _buttons.keys():
		if not cards.has(id):
			var old := _buttons[id]
			_buttons.erase(id)
			hand.remove_child(old)
			old.queue_free()
			_selected.erase(id)
	var index := 0
	var rules := Catalog.Rules.load_rules()
	for id: String in cards:
		if not _buttons.has(id):
			var button := ScrollCardNode.new()
			button.toggle_mode = true
			button.pressed.connect(_toggle.bind(id))
			hand.add_child(button)
			_buttons[id] = button
		var button := _buttons[id]
		var info := Catalog.held_scroll_info(cards[id])
		button.show_card(info, not playing, cards[id].kind)
		var note := ""
		var definition: Dictionary = rules.scrolls[cards[id].kind]
		if Selectors.requires_weapon(definition):
			var hit := Catalog.Progress.weapon_throw(player, definition.effects[0], rules)
			if not hit.is_empty():
				note = "%s (%s) · 造成 %d 点伤害" % [rules.equipment[hit.kind].name, hit.rarity, hit.amount]
		button.accessibility_name = "%s · %s · %s" % [info.name, info.rarity, info.categoryName]
		button.accessibility_description = Catalog.detail_text(info) + ("\n" + note if not note.is_empty() else "")
		button.disabled = playing
		tooltip.bind(button, info, note)
		button.set_chosen(id in _selected)
		if button.get_index() != index:
			hand.move_child(button, index)
		index += 1
	_update_hand_hint()


func _update_hand_hint() -> void:
	tooltip.blocked = _opening or _playing or _request_pending or %Journal.visible
	var hint := _submission_note
	if not _handoff.is_empty():
		hint = _handoff
	if confirm.has_focus() and not confirm.disabled:
		hint = confirm.tooltip_text
	if _request_pending and confirm.visible:
		hint = "已提交，等待确认"
	journal_note.text = "" if _opening or _playing else hint
	var passing := not _handoff.is_empty() and hint == _handoff
	var font_size := 24 if passing else 12
	if journal_note.get_theme_font_size("font_size") != font_size:
		journal_note.add_theme_font_size_override("font_size", font_size)
		journal_note.add_theme_color_override("font_color", Palette.GOLD_BRIGHT if passing else Palette.TEXT)
	journal_note.visible = not journal_note.text.is_empty()
	log_preview.visible = not _opening and not %Journal.visible and not journal_note.visible and not log_preview.text.is_empty()


func _toggle(id: String) -> void:
	if not hand.is_visible_in_tree() or not _buttons.has(id) or _buttons[id].disabled:
		return
	if id in _selected:
		_selected.erase(id)
	else:
		_selected.append(id)
	_buttons[id].set_chosen(id in _selected)
	_update_confirm()


func _update_confirm() -> void:
	var selected := not _selected.is_empty()
	confirm.icon = Sprites.battle_action(selected)
	count_badge.visible = selected
	count_badge.text = str(_selected.size()) if selected else ""
	confirm.accessibility_name = "出牌并提交" if selected else "直接掷骰"
	confirm.accessibility_description = "已选 %d 张卷轴" % _selected.size() if selected else "不使用卷轴，确认本次选择"
	confirm.tooltip_text = "%s · %s" % [confirm.accessibility_name, confirm.accessibility_description]


func has_selected_cards() -> bool:
	return not _selected.is_empty()


func _submit() -> void:
	if confirm.is_visible_in_tree() and not confirm.disabled:
		_clear_handoff()
		if _pvp:
			set_request_pending(true)
		action_requested.emit({"type": "submitScrollChoice", "side": _choosing_side, "instanceIds": _selected.duplicate()})
