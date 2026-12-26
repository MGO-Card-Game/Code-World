extends "res://tests/support/pve_case.gd"

func run() -> void:
	_test_attack_stance()
	await _test_visuals()
	_test_ending(false)
	_test_ending(true)
	_test_skip_damage()
	await _test_many_rewards()
	_test_reward_categories()
	_test_restart()
	await _test_minimize_spectator()


func _prize(enemy: String, event_id: int) -> Dictionary:
	return {"playerId":"player1", "enemyName":enemy, "stageId":"foothill", "elite":false, "rewardTier":"ordinary",
		"revealAfterEventId":event_id, "scrollOptions":["might", "guard", "fate"],
		"rewards":[{"source":"battle", "name":"25 金币", "resourceType":"gold", "amount":25}]}


func _test_minimize_spectator() -> void:
	var processing: bool = main.is_processing()
	main.set_process(false)
	room.seat = "player2"
	state.phase = {"kind":"battle", "battle":_battle()}
	state.battleEnemy = {"name":"诡异肉块", "maxHp":100}
	state.erase("viewerPlayableScrollIds")
	state.lastEvents = [{"id":1, "type":"battleStarted"}]
	actions.clear()
	_broadcast()
	await Pointer.settle(main)
	var restore: Button = main.router.restore
	check.call(panel.minimize.is_visible_in_tree() and not panel.minimize.get_global_rect().intersects(panel.log_button.get_global_rect()),
		"联机旁观席能从战斗记录旁收起画面")
	var remaining: float = main.playback.queue.remaining_ms()
	Pointer.click_button(panel.minimize)
	await Pointer.settle(main)
	check.call(not main.overlay_host.visible and restore.is_visible_in_tree() and restore.text == "返回观战"
		and not main.router.movement_die.visible and not main.router.end_turn.visible
		and main.playback.queue.remaining_ms() == remaining, "收起观战只显示棋盘，不跳过开场或开放行动")
	Pointer.click_button(main.board_controls.journal)
	main._process(0.1)
	_broadcast()
	check.call(main.roster.journal.visible and main.playback.queue.remaining_ms() < remaining
		and restore.is_visible_in_tree() and not panel.visible, "战斗在后台继续，重复广播不关闭手记")
	Pointer.key(main.get_viewport(), KEY_ESCAPE)
	check.call(not main.roster.journal.visible and main.playback.is_playing(), "Esc 仅收起手记，不跳过战斗")
	Pointer.click_button(restore)
	check.call(panel.is_visible_in_tree() and not restore.visible and panel.opening.visible, "从棋盘恢复到当前演出")
	Pointer.click_button(panel.minimize)
	main._skip_playback()
	state.phase.battle.round = 2
	state.phase.battle.attacker = "b"
	state.lastEvents = [{"id":2, "type":"battleRoundAdvanced", "fromRound":1, "round":2, "fromAttacker":"a", "attacker":"b"}]
	_broadcast()
	_step()
	check.call(not panel.visible and restore.visible and main.overlay_host.can_inspect(), "换攻守不重新弹出战斗")
	main.overlay_host.open_resources(room.seat)
	await Pointer.settle(main)
	check.call(main.inspect_overlay.restore.is_visible_in_tree() and main.inspect_overlay.restore.text == "返回观战",
		"可从档案恢复观战")
	Pointer.click_button(main.inspect_overlay.restore)
	check.call(panel.is_visible_in_tree() and not main.inspect_overlay.visible and panel.log_text.text.contains("第 2 轮")
		and panel.log_text.text.contains("第 1 轮") and actions.is_empty(), "恢复保留前后回合记录，不向房主提交操作")
	Pointer.click_button(panel.minimize)
	state.phase = {"kind":"pveReward", "notice":_prize("诡异肉块", 3)}
	state.lastEvents = [{"id":3, "type":"battleEnded"}]
	_broadcast()
	check.call(not panel.visible and restore.text == "返回观战" and not outcome.visible, "最后一击继续收起，不提前打开结算")
	_step()
	check.call(outcome.is_visible_in_tree() and not restore.visible, "战斗结束自动交给战利品弹窗")
	state.phase = {"kind":"battle", "battle":_battle()}
	state.lastEvents = []
	_broadcast()
	check.call(panel.is_visible_in_tree() and panel.minimize.visible and not restore.visible, "下一场战斗重新显示")
	Pointer.click_button(panel.minimize)
	room.seat = "player1"
	_broadcast()
	check.call(panel.visible and not panel.minimize.visible and not restore.visible, "切到参战席恢复战斗且不能隐藏")
	main.get_node("/root/GameClient").room_closed.emit("关闭")
	main.set_process(processing)


func _test_reward_categories() -> void:
	var gear := {"sword": "weapon", "bloodthirstyBattleplate": "armor", "postRoadBoots": "shoes", "fateCoin": "accessory"}
	var scrolls := {"might": "sword", "guard": "shield", "fate": "d6", "anywhereDoor": "scroll", "firstAidBandage": "heart"}
	var entries := []
	for kind: String in gear:
		entries.append(Outcome.LootCards.item("equipment", kind, "战斗奖励"))
	for kind: String in scrolls:
		entries.append(Outcome.LootCards.item("scroll", kind, "战斗奖励"))
	outcome.loot.present(entries)
	var images := {}
	for i in entries.size():
		var slot := outcome.loot.get_child(i)
		var kind: String = entries[i].kind
		var texture: Texture2D
		var name: String
		if gear.has(kind):
			var category: String = gear[kind]
			name = "eq_" + category
			texture = Battle.Sprites.equipment_icon(category)
			check.call(texture.resource_path == "res://assets/icons/%s.png" % name, "空槽保留分类图标 " + category)
			var icon := slot.get_node("Stage/Art/Icon") as TextureRect
			var light := slot.get_node("Stage/Art").get_child(0) as Outcome.LootCards.Light
			var rarity: String = ContentCatalog.equipment_info(kind).rarity
			check.call(icon.texture == Outcome.ShopArt.icon(kind) and icon.size == Vector2(96, 96)
				and icon.texture_filter == Control.TEXTURE_FILTER_NEAREST and light != null
				and light.tint == Outcome.Palette.RARITY_LINE[rarity] and not light.wide,
				"装备领奖使用三倍专属图标和对应稀有度光效 " + kind)
		else:
			name = scrolls[kind]
			texture = slot.get_node("Stage/Art/Scroll").category_icon.texture
			check.call(texture == Battle.Sprites.scaled(name, 24), "领奖与手牌角标一致 " + kind)
		var signature := hash(texture.get_image().get_data())
		check.call(texture.get_size() == Vector2(24, 24) and not images.has(signature), "独立类别图标 " + name)
		images[signature] = true
	outcome.loot.clear()


func _test_attack_stance() -> void:
	var battle := _battle()
	battle.round = 2
	state.phase = {"kind": "battle", "battle": battle}
	state.lastEvents = [
		{"id": 4, "type": "battleStarted"},
		{"id": 5, "type": "initiativeRolled", "rollA": 2, "rollB": 4, "firstAttacker": "b"},
		{"id": 6, "type": "attackRolled", "side": "b", "dice": [2], "total": 2},
		{"id": 7, "type": "defenseRolled", "side": "a", "dice": [6], "total": 6},
		{"id": 8, "type": "battleRoundAdvanced", "fromRound": 1, "fromAttacker": "b", "round": 2, "attacker": "a"},
	]
	_broadcast()
	var a := panel.side_a
	var b := panel.side_b
	var rest_a := a._actor_slot.position
	var rest_b := b._actor_slot.position
	check.call(not a.attack_ring_visible and not b.attack_ring_visible, "battle opening has no attacker ring")
	_step()
	var roll_ms: float = main.playback.queue.remaining_ms()
	main._process((roll_ms * Battle.Visual.ROLL_LAND_AT - 1.0) / 1000.0)
	check.call((main.audio.event_audio.latest == null or main.audio.event_audio.latest.event_id != 5), "先攻骰落定前不播放落骰音效")
	check.call(not a.attack_ring_visible and not b.attack_ring_visible and a._actor_slot.position == rest_a and b._actor_slot.position == rest_b, "both stand at rest one millisecond before initiative lands")
	check.call(a.inspect_button.tooltip_text == a.actor_name and b.inspect_button.accessibility_description == b.actor_name, "portraits identify both combatants without disclosing initiative early")
	main._process(0.001)
	var landing: AudioStreamPlayback = main.audio.event_audio.latest.get_stream_playback()
	check.call(landing != null and main.audio.event_audio.latest.stream == main.audio.event_audio.LAND
		and main.audio.event_audio.latest.event_id == 5, "先攻骰揭晓时播放落骰音效")
	_broadcast()
	check.call(main.audio.event_audio.latest.get_stream_playback() == landing, "重复广播不重播落骰音效")
	check.call(b.is_attacking and b.attack_ring_visible and not a.is_attacking and not a.attack_ring_visible and panel.initiative.text == b.actor_name + "先攻", "initiative landing reveals the first attacker and its ring together")
	check.call(a._actor_slot.position == rest_a and b._actor_slot.position == rest_b + Vector2(-5, 0), "only the first attacker steps toward the center")
	_step()
	_step()
	check.call(not panel.duel.visible, "right-to-left duel waits for defense landing")
	main._process(0.25)
	check.call(panel.duel.visible and panel.duel.text == "6 « 2", "left guard stays on the left when the right attacker rolls")
	_step()
	check.call(a.attack_ring_visible and not b.attack_ring_visible, "round advance immediately passes the ring to the new attacker")
	main._process(0.15)
	check.call(a.portrait.position.y == -5 and b.portrait.position.y == -5, "both combatants reach the hop apex halfway through handover")
	var mid_a := a._actor_slot.position
	var mid_b := b._actor_slot.position
	check.call(mid_a.x > rest_a.x and mid_a.x < rest_a.x + 5 and mid_b.x > rest_b.x - 5 and mid_b.x < rest_b.x, "both grounded stances travel during the hop")
	_broadcast()
	check.call(a._actor_slot.position == mid_a and b._actor_slot.position == mid_b and a.portrait.position.y == -5 and b.portrait.position.y == -5, "repeat broadcast preserves hop progress")
	main._skip_playback()
	check.call(a.attack_ring_visible and not b.attack_ring_visible and a._actor_slot.position == rest_a + Vector2(5, 0) and b._actor_slot.position == rest_b, "skip settles both stances on the authoritative side")
	check.call(a.portrait.position == Vector2.ZERO and b.portrait.position == Vector2.ZERO and not main.audio.event_audio.playing(), "skipped hop lands immediately and silently")
	battle.round = 4
	state.lastEvents = [{"id": 9, "type": "battleRoundAdvanced", "fromRound": 2, "round": 4, "fromAttacker": "a", "attacker": "a"}]
	_broadcast()
	main._skip_playback()
	_broadcast()
	check.call(panel.log_text.text.begins_with("第 4 轮\n第 2 轮\n第 1 轮\n")
		and not panel.log_text.text.contains("第 3 轮"), "跳过一次主动攻击，日志跟随实际轮次，重复广播不重复记载")


func _test_visuals() -> void:
	var battle := _battle()
	battle.merge({"round": 2, "attacker": "b", "enemyAffix": "venomous", "nextPlayerAttackPenalty": 2, "enemyAttacksPerformed": 2}, true)
	battle.log.push_front("一席先前收到的日志")
	state.phase = {"kind": "battle", "battle": battle}
	state.viewerPlayableScrollIds = {"beforeAttackRoll": ["blade", "med", "elite"], "beforeDefenseRoll": ["med", "shield"]}
	state.battleEnemy = {"name": "淬毒的诡异肉块", "maxHp": 102, "attack": 8, "defense": 0}
	state.lastEvents = [
		{"id": 10, "type": "battleStarted"},
		{"id": 11, "type": "attackRolled", "side": "b", "sides": 8, "dice": [7], "total": 10},
		{"id": 12, "type": "attackRolled", "side": "a", "sides": 20, "dice": [17, 2], "base": 5, "flatBonus": -2, "total": 22},
		{"id": 13, "type": "defenseRolled", "side": "b", "sides": 6, "dice": [3], "total": 7},
		{"id": 14, "type": "battleHealed", "targetSide": "a", "amount": 2, "hpBefore": 14, "hpAfter": 16},
		{"id": 15, "type": "battleDamage", "targetSide": "b", "amount": 4, "hpBefore": 9, "hpAfter": 5},
		{"id": 16, "type": "battleRoundAdvanced", "fromRound": 1, "fromAttacker": "a"},
	]
	_broadcast()
	check.call(panel.opening.visible and panel.opening.name_a.text == "青岚" and panel.opening.name_b.text == "淬毒的诡异肉块",
		"入场显示双方完整姓名和怪物词条")
	check.call(panel.opening.name_a.get_theme_color("font_color") == Color(state.players.player1.color).lightened(0.38)
		and panel.opening.name_b.get_theme_color("font_color") == panel.Palette.ENEMY_NAME.lightened(0.38), "敌我按阵营着色")
	check.call(panel.confirm.size == Vector2(76, 76) and panel.confirm.text.is_empty() and panel.beat_text.get_theme_font_size("font_size") == 12, "方形图标操作键")
	check.call(not panel.initiative.visible and not panel.has_node("Stage/Round") and not panel.confirm.visible,
		"入场不显示常驻标题、未来回合或预选操作")
	check.call(panel.side_a.bar.value == 14 and panel.side_b.bar.value == 9 and panel.side_b.bar.max_value == 102, "pending HP on both sides, affixed maximum")
	check.call(panel.side_a.status.get_node("frost").tooltip_text == "霜冻侵蚀 · 下次攻击总值 −2" and panel.side_b.status.get_node("disintegrate").tooltip_text.contains("崩解倒计时 2 / 3 次攻击"), "frost and flesh countdown")
	var affix_button: Button = panel.side_b.status.get_node("affix")
	check.call(affix_button.tooltip_text.contains("R · 怪物词条 · 淬毒的") and affix_button.tooltip_text.contains("本次伤害 +1") and affix_button.tooltip_text.count("本次伤害") == 1, "affix rarity, name and damage bonus")
	check.call(panel.log_text.text == "第 1 轮" and panel.log_text.get_parent() is ScrollContainer, "入场日志只写当前回合，不提前显示结算或下一回合")
	affix_button.grab_focus()
	check.call(panel.side_b.status_hint.visible and panel.side_b.status_hint.text == affix_button.tooltip_text, "keyboard focus reveals the full affix description")
	var processing: bool = main.is_processing()
	main.set_process(false)
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	main.set_process(processing)
	Pointer.click_button(panel.side_b.inspect_button)
	var inspect = main.inspect_overlay
	var traits := PackedStringArray()
	for label: Label in inspect.get_node("%EnemyEntries").find_children("*", "Label", true, false):
		if label.is_visible_in_tree():
			traits.append(label.text)
	check.call(inspect.is_visible_in_tree() and inspect.title.text == "淬毒的诡异肉块"
		and inspect._stats.info.attack == 8 and inspect._stats.info.attackBonus == 1 and inspect._stats.info.defense == 0 and inspect._stats.info.attackSides == 6
		and traits.has("崩解") and traits.has("膨胀") and "\n".join(traits).contains("本次伤害"),
		"第二次攻击尚未播放，敌方档案预览攻击 8 和总值修正 +1，同时展示膨胀、崩解和词条")
	var affix_card: PanelContainer = inspect.get_node("%EnemyEntries").get_child(1)
	check.call(affix_card.find_children("*", "TextureRect", true, false)[0].texture == affix_button.icon,
		"战斗和敌情页展示同一词条图标")
	check.call(affix_card.get_theme_stylebox("panel").border_color == panel.Palette.RARITY_LINE.R
		and traits.has("淬毒的 · R") and "\n".join(traits).contains(ContentCatalog.rule_term_info("damage").rule), "identified affix card carries its rarity border and complete damage rule")
	_step()
	_broadcast()
	check.call(panel.side_a.actor_name == "青岚" and panel.side_a.is_attacking and not panel.side_b.is_attacking
		and panel.side_a.inspect_button.tooltip_text == "青岚 · 攻击方" and panel.side_a.inspect_button.accessibility_description == "青岚 · 攻击方"
		and panel.side_b.inspect_button.tooltip_text == "淬毒的诡异肉块 · 防守方" and panel.side_b.inspect_button.accessibility_description == "淬毒的诡异肉块 · 防守方", "portrait descriptions match the names and roles")
	check.call(inspect.is_visible_in_tree() and main.playback.queue.current_event().id == 11, "battle detail remains open across event and room refresh")
	inspect.close_button.pressed.emit()
	check.call(panel.is_visible_in_tree() and not inspect.visible and main.playback.queue.current_event().id == 11, "closing resumes interaction at the same event")
	check.call(panel.side_a.total.text == "—" and panel.side_b.total.text == "—", "side mismatch never assigns opponent's roll")
	main.playback_speed.button_pressed = true
	check.call(main.get_node("/root/GameClient").load_fast_playback() and main.playback_speed.text == "2×", "battle speed saved in the existing profile")
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	main.get_viewport().push_input(space, true)
	main._process(0.32)
	space.pressed = false
	main.get_viewport().push_input(space, true)
	main.playback_speed.button_pressed = false
	check.call(main.playback.queue.current_event().id == 12 and main.playback.queue.progress() == 0.0
		and not main.get_node("/root/GameClient").load_fast_playback(), "2× 按住空格不叠加，排队中的 640ms 骰子用 320ms 落定")
	check.call(panel.side_a.roll.text == "掷骰中…", "attacker tosses before showing the result")
	space.pressed = true
	main.get_viewport().push_input(space, true)
	main._process(0.010)
	main.get_window().focus_exited.emit()
	main._process(0.010)
	check.call(is_equal_approx(main.playback.queue.progress(), 30.0 / 640.0)
		and not main.playback_speed.button_pressed, "窗口失焦释放空格加速，保留原倍速偏好")
	main.get_viewport().push_input(space, true)
	main._process(0.087)
	check.call((main.audio.event_audio.latest == null or main.audio.event_audio.latest.event_id != 12) and not panel.side_a.total.visible, "两倍速下落骰前仍隐藏点数并保持安静")
	main._process(0.001)
	check.call(main.audio.event_audio.latest.event_id == 12 and main.audio.event_audio.latest.stream == main.audio.event_audio.LAND
		and panel.side_a.total.visible and panel.side_a.total.text == "22", "两倍速下落骰音效与攻击点数同步")
	main._process(0.022)
	check.call(main.audio.map_music.values().all(func(track): return track.pitch_scale == 1.0) and AudioServer.playback_speed_scale == 1.0,
		"按住空格只加速战斗演出，音乐音高与音频时钟保持原速")
	space.pressed = false
	main.get_viewport().push_input(space, true)
	check.call(is_equal_approx(main.playback.queue.progress(), 250.0 / 640.0) and not main.playback_speed.button_pressed and not main.inputs.space_fast, "holding space temporarily doubles battle speed")
	check.call(panel.side_a.roll.text == "攻击骰 2D20" and panel.side_a.total.text == "22" and panel.side_b.total.text == "—", "arena shows the attack role and total before the defense")
	check.call(panel.log_text.text.contains("攻击总值 22 = 攻击 5 + 骰点总值 19 − 修正 2 · 2D20（17 + 2）") and not panel.log_text.text.contains("防御总值 7"), "revealed roll arithmetic stays in the log without revealing the defense")
	_step()
	main._process(0.25)
	check.call(panel.side_b.roll.text == "防御骰 D6" and panel.side_b.total.text == "7" and panel.log_text.text.contains("防御总值 7 · 骰点总值 3 · D6（3）"), "legacy rolls show only supplied terms and total")
	_step()
	check.call(panel.side_a.change.text == "+2" and panel.side_a.bar.value == 14 and panel.side_a.health.text.begins_with("16 /") and panel.side_a.hp_trail.visible and not panel.side_b.change.visible, "healing highlights target")
	check.call(panel.side_a.impact.kind == &"heal" and panel.side_a.impact.visible
		and not panel.side_b.impact.visible and panel.side_a.portrait.material == null, "治疗显示上升十字，立绘不闪白")
	_step()
	check.call(panel.side_b.change.text == "−4" and panel.side_b.bar.value == 5 and not panel.side_a.change.visible, "damage highlights target")
	check.call(panel.log_text.text.contains("攻击总值 22 对 防御总值 7 · 实际伤害 4") and not panel.log_text.text.contains("防御总值 7 = 4"), "modified damage reports the actual result without manufacturing a subtraction")
	check.call(panel.duel.text == "命中" and panel.side_b.hp_trail.visible and panel.beat_text.text.is_empty(), "paired damage highlights the hit on the field")
	var preview := panel.log_preview
	var journal_toggle := panel.log_button
	check.call(preview.is_visible_in_tree() and preview.text == panel.log_text.text.get_slice("\n", 1)
		and not preview.text.contains("\n") and not panel.log_text.is_visible_in_tree(), "默认只显示最近一次结算")
	journal_toggle.button_pressed = true
	check.call(panel.log_text.is_visible_in_tree() and not preview.visible, "journal expands to full scrollback")
	journal_toggle.button_pressed = false
	var trail_width := panel.side_b.hp_trail.size.x
	var attacker_feet := panel.side_a._actor_slot.position
	var stable := panel.side_b._hud.global_position
	check.call(panel.side_b.impact.strength == 1 and not panel.side_a.impact.visible, "实际 4 点按轻击处理，不使用 15 点骰差")
	main._process(0.14)
	check.call(panel.side_b._hud.global_position == stable, "轻击时生命条保持原位")
	check.call(panel.side_a._actor_slot.position == attacker_feet and panel.side_a.portrait.position == Vector2(20, -4) and panel.side_b.portrait.position == Vector2(12, 0), "lunge and recoil add to the grounded stance")
	main._process(0.29)
	check.call(panel.side_b.hp_trail.size.x < trail_width and panel.side_b.change.modulate.a < 1.0, "trail shrinks and damage fades before the event ends")
	var log_at_impact := panel.log_text.text
	main._process(0.02)
	check.call(log_at_impact.contains("9 → 5") and log_at_impact == panel.log_text.text, "the log records each visible hit once")
	_step()
	check.call(not panel.initiative.visible, "initiative leaves the header after round one")
	check.call(panel.log_text.text == "第 2 轮\n" + log_at_impact and panel.side_b.is_attacking
		and panel.side_b.inspect_button.tooltip_text == "淬毒的诡异肉块 · 攻击方" and panel.side_a.total.text == "—", "交接时新增轮次标题、交换攻守并清空骰子")
	check.call(panel.confirm.visible and panel.confirm.disabled, "decision visible but locked until presentation finishes")
	_step()
	check.call(panel.side_a.portrait.position == Vector2.ZERO and panel.side_b.portrait.position == Vector2.ZERO
		and panel.side_b.attack_ring_visible and not panel.side_a.attack_ring_visible and panel.side_a._actor_slot.position == attacker_feet - Vector2(5, 0), "natural handover settles the new attacker and returns the defender to rest")
	check.call(not panel.confirm.disabled and not main.playback.is_playing(), "input restored after natural completion")
	check.call(panel.log_text.text.contains("攻击总值 22 对 防御总值 7") and panel.log_text.text.contains("遭遇诡异肉块"), "after playback the log retains the calculations and the server's original notes")
	state.lastEvents = [{"id": 17, "type": "attackRolled", "side": "b", "sides": 6, "base": 4, "flatBonus": 1, "dice": [4], "total": 9}]
	_broadcast()
	check.call(not panel.log_text.text.contains("攻击 4 + 骰点总值 4"), "queued roll is held until landing")
	state.lastEvents = []
	room.seat = "player2"
	battle.log = ["二席当前收到的日志"]
	_broadcast()
	check.call(panel.log_text.text.contains("攻击总值 22 = 攻击 5 + 骰点总值 19 − 修正 2 · 2D20（17 + 2）")
		and panel.log_text.text.contains("攻击总值 9 = 攻击 4 + 骰点总值 4 + 修正 1") and panel.log_text.text.ends_with("补充记录\n二席当前收到的日志")
		and not panel.log_text.text.contains("一席先前收到的日志"), "empty-event seat handoff drains only public beats and replaces the previous seat's notes")
	room.seat = "player1"
	_broadcast()


func _test_ending(equipment_first: bool) -> void:
	var equipment_frame: StyleBox
	var battle := _battle()
	battle.enemyAffix = "vigorous"
	state.phase = {"kind": "battle", "battle": battle}
	state.viewerPlayableScrollIds = {"beforeAttackRoll": ["blade", "med", "elite"], "beforeDefenseRoll": ["med", "shield"]}
	state.battleEnemy = {"name": "生命旺盛的诡异肉块", "maxHp": 107, "attack": 8, "defense": 0}
	state.lastEvents = [{"id": 20, "type": "battleStarted"}]
	_broadcast()
	main._skip_playback()
	check.call(not panel.log_text.text.contains("D20（") and not panel.log_text.text.contains("2D20（")
		and not panel.log_text.text.contains("二席当前收到的日志"), "a fresh battle begins with its own log")
	var old_panel_id := panel.get_instance_id()
	var victory := outcome.victory
	var notice := _prize("生命旺盛的诡异肉块", 24)
	notice.elite = true
	notice.rewardTier = "affixedElite"
	notice.scrollOptions = ["moonwalk", "limitBreak", "might"]
	notice.rewards.append({"source":"blessing", "name":"力量卷轴", "resourceType":"scroll", "kind":"might"})
	if equipment_first:
		state.players.player1.equipment = [
			{"instanceId": "old", "kind": "borderLeather"}, {"instanceId": "sword", "kind": "blackIronGreatsword"},
		]
		state.phase = {"kind": "equipmentChoice", "choice": {
			"playerId": "player1", "offered": {"instanceId": "new", "kind": "bloodthirstyBattleplate"},
			"source": "reward", "revealAfterEventId": 21, "resume": {"kind": "turnComplete"},
		}}
	else:
		state.phase = {"kind": "pveReward", "notice": notice}
	state.erase("battleEnemy")
	state.erase("viewerPlayableScrollIds")
	state.lastEvents = [
		{"id": 21, "type": "attackRolled", "side": "a", "sides": 20, "dice": [19], "total": 23},
		{"id": 22, "type": "battleDamage", "targetSide": "b", "amount": 5, "hpBefore": 5, "hpAfter": 0},
		{"id": 23, "type": "battleEnded"},
		{"id": 24, "type": "narration", "text": "战斗胜利"},
		{"id": 25, "type": "narration", "text": "领取奖励"},
	]
	_broadcast()
	check.call(panel.is_visible_in_tree() and panel.get_instance_id() == old_panel_id and not outcome.visible, "end broadcast keeps existing battle in front")
	check.call(not panel.journal_note.visible and not panel.confirm.visible and not panel.hand.visible, "no input during killing blow")
	check.call(panel.side_b.health.text.contains("5 / 107") and panel.side_b.actor_name == "生命旺盛的诡异肉块", "terminal broadcast retains authoritative enemy")
	state.lastEvents = []
	_broadcast()
	_step()
	check.call(panel.side_b.health.text.contains("0 / 107") and panel.side_b.change.text == "−5" and panel.side_a.total.text == "23" and panel.log_text.text.contains("攻击总值 23 · 骰点总值 19 · D20（19）"), "lethal HP, damage and dice survive later empty broadcast")
	check.call(not panel.side_a.attack_ring_visible and not panel.side_b.attack_ring_visible, "lethal damage removes both rings on impact")
	_step()
	check.call(main.playback.queue.current_event().type == "battleEnded" and panel.visible and not outcome.visible, "battleEnded still owns overlay even with earlier reveal boundary")
	if equipment_first:
		main._skip_playback()
		check.call(not panel.visible and outcome.is_visible_in_tree() and not main.playback.is_playing(), "in-battle skip opens equipment exit")
		_test_equipment_options()
		equipment_frame = outcome.get_theme_stylebox("panel")
		notice.statGrowth = true
		notice.elite = false
		notice.rewardTier = "boss"
		notice.rewards.append({"source":"boss", "name":"铁匠围裙", "resourceType":"equipment", "kind":"blacksmithsApron"})
		state.phase = {"kind": "pveReward", "notice": notice}
		state.lastEvents = []
		_broadcast()
		check.call(outcome.kicker.text == "战斗胜利" and victory.confirm.text == "继续选择成长", "首领沿用胜利标题并提示后续成长")
		check.call(victory.gear._icon == Outcome.ShopArt.icon("blacksmithsApron"),
			"首领战利品按装备名称显示铁匠围裙原图")
	else:
		_step()
		check.call(not panel.visible and not outcome.visible and not main.overlay_host.visible and main.playback.is_playing() and main.playback_speed.is_visible_in_tree(), "reward boundary still playing after battle exits")
		_step()
		check.call(outcome.is_visible_in_tree() and main.playback.is_playing() and victory.scroll.disabled, "later narration runs inside revealed reward")
		main._skip_playback()
		check.call(outcome.kicker.text == "战斗胜利" and victory.confirm.text == "继续" and not victory.scroll.disabled
			and victory.scroll.modulate.a == 1.0, "跳过胜利演出立即显示完整奖励并可开始选牌")
	check.call(main.playback.lingering_battle_enemy.is_empty(), "enemy memory released with battle")
	check.call(outcome.get_theme_stylebox("panel") is StyleBoxEmpty, "victory backdrop is visible through the reward overlay")
	check.call(outcome.title.text == "青岚击败了生命旺盛的诡异肉块" and victory.overview.is_visible_in_tree()
		and victory.coins.caption.text == "+25 金币" and victory.blessing.caption.text == "力量卷轴"
		and victory.blessing.status.text == "战争财阀" and not victory.blessing.tooltip_text.is_empty(), "确认前展示金币和赐福牌")
	check.call(not main.router.info.is_visible_in_tree() and not main.board.summary.is_visible_in_tree() and not main.roster.hand_list.visible
		and not outcome.body_scroll.is_ancestor_of(victory.confirm), "透明领奖层收起下层的阶段提示，确认按钮在滚动区外")
	_locked(victory.confirm)
	victory.scroll.pressed.emit()
	var card := victory.cards.get_child(1)
	card.pressed.emit()
	_broadcast()
	check.call(victory.cards.get_child(1) == card and card.selected and card.kind == "limitBreak"
		and card._picture == Battle.Sprites.scroll_art("limitBreak", ContentCatalog.scroll_info("limitBreak").category)
		and card._glyph == Battle.Sprites.scroll_badge(ContentCatalog.scroll_info("limitBreak")), "重复广播保留预选、原画与分类角标")
	_press(victory.confirm, {"type":"choosePveScroll", "option":"limitBreak", "rewardId":24})
	notice.selectedScroll = "limitBreak"
	_broadcast()
	_press(victory.confirm, {"type":"acknowledgePveReward", "rewardId":24})
	room.seat = "player3"
	_broadcast()
	check.call(victory.waiting.is_visible_in_tree() and victory.waiting.text == "等待青岚确认奖励" and not victory.confirm.visible,
		"spectator reward is read-only")
	check.call(victory.scroll.caption.text == "极限突破" and victory.scroll.status.text == "已选定"
		and victory.scroll.note.text.contains("失去 2 点生命") and victory.scroll.rarity_mark.accessibility_name == "SR"
		and victory.scroll.rarity_mark.is_visible_in_tree(), "战利品向全桌展示名字、稀有度与效果")
	room.seat = "player1"
	state.lastEvents = []
	if notice.get("statGrowth", false):
		state.phase = {"kind": "statGrowthChoice", "choice": {"playerId": "player1", "stageId": "foothill"}}
		_broadcast()
		check.call(outcome.is_visible_in_tree() and outcome.title.text == "青岚的永久成长" and main.router.guidance.text.contains("永久成长")
			and not outcome.loot.is_visible_in_tree() and outcome.details.is_visible_in_tree() and outcome.options.get_child_count() == 3, "boss acknowledgement restores growth choices")
		check.call(equipment_frame is StyleBoxEmpty and outcome.get_theme_stylebox("panel") is StyleBoxTexture,
			"装备取舍和领奖均为透明背景，进入永久成长时恢复普通面板")
	else:
		state.phase = {"kind": "turnComplete"}
		_broadcast()
		check.call(not main.overlay_host.visible and main.router.end_turn.is_visible_in_tree() and not main.router.end_turn.disabled, "acknowledged ordinary reward returns to board actions")


func _test_equipment_options() -> void:
	var compare := outcome.comparison
	var offered := compare.offer
	var note := offered.find_child("Note", true, false) as Label
	check.call(outcome.title.text.contains("防具 1/1") and offered.find_child("CardName", true, false).text == "嗜血战甲"
		and note.text.contains("本次伤害 +1 或 +2") and note.text.contains("防御骰上限 +1"),
		"new item details from catalog")
	check.call(compare.owned.find_child("CardName", true, false).text == "边境皮甲"
		and offered.find_child("Icon", true, false).texture == Outcome.ShopArt.icon("bloodthirstyBattleplate")
		and compare.owned.find_child("Icon", true, false).texture == Outcome.ShopArt.icon("borderLeather")
		and compare.buttons.size() == 2 and not outcome.loot.visible, "独立对照仅列出同类装备")
	var replace: Button = compare.buttons.old
	var decline: Button = compare.buttons.decline
	check.call(replace.text.contains("换下边境皮甲") and replace.text.contains("+10 金币")
		and decline.text.contains("放弃新装备") and decline.text.contains("+40 金币")
		and compare.hint.text.contains("生命") and not outcome.body_scroll.is_ancestor_of(decline),
		"单槽默认预览属性变化，放弃与换下分别显示回收价")
	state.lastEvents = [{"id": 26, "type": "narration", "text": "获得装备"}]
	_broadcast()
	_broadcast()
	check.call(compare.buttons.old == replace and compare.buttons.decline == decline and replace.disabled and decline.disabled, "equipment buttons reused and playback-locked")
	actions.clear()
	replace.pressed.emit()
	decline.pressed.emit()
	check.call(actions.is_empty(), "locked equipment actions cannot dispatch")
	main._skip_playback()
	_press(replace, {"type": "chooseEquipment", "replaceInstanceId": "old"})
	_press(decline, {"type": "chooseEquipment"})
	state.phase.choice.offered.instanceId = "another"
	_broadcast()
	check.call(compare.buttons.old != replace, "distinct offered item starts new choice instance")
	room.seat = "player2"
	_broadcast()
	check.call(outcome.waiting.text == "等待青岚选择装备……" and outcome.waiting.is_visible_in_tree()
		and compare.buttons.is_empty() and compare.visible and not compare.footer.visible, "other seat sees equipment decision read-only")
	room.seat = "player1"


func _test_restart() -> void:
	state.phase = {"kind": "battle", "battle": _battle()}
	state.viewerPlayableScrollIds = {"beforeAttackRoll": ["blade", "med"], "beforeDefenseRoll": ["med", "shield"]}
	state.battleEnemy = {"name": "旧敌人", "maxHp": 25}
	state.lastEvents = [{"id": 99, "type": "narration", "text": "旧局旁白"}]
	_broadcast()
	check.call(main.router.message.text == "旧局旁白", "old caption exists before restart")
	state.phase = {"kind": "awaitingRoll"}
	state.viewerPlayableScrollIds = {"map": []}
	state.erase("battleEnemy")
	state.lastEvents = [{"id": 1, "type": "turnStarted"}]
	_broadcast()
	check.call(main.playback.is_playing() and main.router.message.text == state.message.text, "ID rollback clears stale caption before new presentation")
	check.call(main.playback.lingering_battle_enemy.is_empty() and not main.overlay_host.visible, "restart clears old combat presentation")
	state.phase = {"kind": "battle", "battle": _battle()}
	state.viewerPlayableScrollIds = {"beforeAttackRoll": ["blade", "med"], "beforeDefenseRoll": ["med", "shield"]}
	state.battleEnemy = {"name": "重开后的敌人", "maxHp": 100}
	_broadcast()
	check.call(not main.playback.lingering_battle_enemy.is_empty(), "next game has its own enemy")
	main.get_node("/root/GameClient").room_closed.emit("关闭")
	check.call(main.playback.lingering_battle_enemy.is_empty() and not panel.visible and not main.overlay_host.visible, "leaving the room resets enemy and overlay")


func _test_skip_damage() -> void:
	state.phase = {"kind": "battle", "battle": _battle()}
	state.phase.battle.log.push_front("先攻 3 : 2，青岚先攻。")
	state.viewerPlayableScrollIds = {"beforeAttackRoll": [], "beforeDefenseRoll": []}
	state.lastEvents = [
		{"id": 47, "type": "initiativeRolled", "rollA": 3, "rollB": 2, "firstAttacker": "a"},
		{"id": 48, "type": "attackRolled", "side": "a", "sides": 6, "base": 5, "dice": [3], "total": 8},
		{"id": 49, "type": "defenseRolled", "side": "b", "sides": 6, "base": 0, "dice": [2], "total": 2},
		{"id": 50, "type": "battleDamage", "targetSide": "b", "amount": 6, "hpBefore": 12, "hpAfter": 6},
		{"id": 51, "type": "battleDamage", "targetSide": "a", "amount": 1, "hpBefore": 17, "hpAfter": 16},
	]
	_broadcast()
	main._skip_playback()
	check.call(not main.audio.event_audio.playing() and not panel.confirm.disabled, "skip before die lands stays quiet and unlocks the choice")
	check.call(panel.log_text.text.count("攻击总值 8 = 攻击 5 + 骰点总值 3") == 1 and panel.log_text.text.contains("遭遇诡异肉块"), "skip reveals the pending roll and keeps the authoritative log")
	check.call(panel.log_text.text.count("先攻 3 : 2") == 1 and panel.log_text.text.count("攻击总值 8 − 防御总值 2 = 6") == 1 and panel.log_text.text.contains("青岚 · 实际伤害 1 · 生命 17 → 16"), "skipped initiative is recorded once and a second direct hit cannot reuse an attack calculation")
	_broadcast()
	check.call(panel.log_text.text.count("攻击总值 8 = 攻击 5 + 骰点总值 3") == 1, "resending a skipped roll does not duplicate it")
	state.lastEvents = [{"id": 52, "type": "scrollConsumed", "playerId": "player1", "kind": "might"}]
	_broadcast()
	var cast_audio: AudioStreamPlayback = main.audio.event_audio.latest.get_stream_playback()
	check.call(panel.side_a.cast.visible and panel.side_a.cast_name.text == "力量卷轴"
		and panel.side_a.cast_icon.texture == Battle.Sprites.scroll_badge(ContentCatalog.scroll_info("might"))
		and not panel.side_b.cast.visible and main.audio.event_audio.latest.stream == main.audio.event_audio.CAST, "the caster reveals the public card and plays the cast cue")
	main._process(0.21)
	var cast_position := panel.side_a.cast.position
	_broadcast()
	check.call(panel.side_a.cast.position == cast_position and main.audio.event_audio.latest.get_stream_playback() == cast_audio, "repeat cast broadcast preserves the animation and sound")
	main._skip_playback()
	check.call(not panel.side_a.cast.visible and panel.side_a.cast_icon.texture == null and not main.audio.event_audio.playing(), "skip clears casting immediately")
	var notice := _prize("史莱姆", 55)
	state.phase = {"kind": "pveReward", "notice": notice}
	state.lastEvents = [
		{"id": 53, "type": "battleDamage", "targetSide": "b", "amount": 5, "hpBefore": 2, "hpAfter": 0},
		{"id": 54, "type": "battleEnded", "outcome": "playerWon"},
		{"id": 55, "type": "narration", "text": "领取战利品"},
	]
	_broadcast()
	check.call(panel.visible and panel.side_b.change.text == "−5" and panel.side_b.bar.value == 0 and main.audio.event_audio.latest.stream == main.audio.event_audio.IMPACT, "terminal hit shows full damage and zero HP with impact")
	check.call(panel.side_b.portrait.material == panel.side_b.flash and panel.duel.text == "击倒" and not panel.journal.hit.paired, "直伤击倒不借用上一组攻防骰")
	var hit_audio: AudioStreamPlayback = main.audio.event_audio.latest.get_stream_playback()
	var after_hit := []
	var observe := func(id: int, key: StringName, step: int, _voice: AudioStreamPlayer) -> void: after_hit.append([id, key, step])
	main.audio.event_audio.started.connect(observe)
	main._process(0.08)
	_broadcast()
	check.call(panel.side_b.portrait.material == null and main.audio.event_audio.latest.get_stream_playback() == hit_audio, "repeat damage after the flash does not replay the flash or sound")
	main._skip_playback()
	_broadcast()
	main.audio.event_audio.started.disconnect(observe)
	check.call(not main.audio.event_audio.playing() and main.audio.event_audio.latest == null and after_hit.is_empty()
		and not panel.visible, "skipping lethal impact stops the sound and suppresses queued victory even on duplicate")
	check.call(outcome.visible and outcome.victory.confirm.disabled and not outcome.victory.scroll.disabled
		and outcome.victory.cards.get_child_count() == 3, "跳过致命一击不代替玩家跳过奖励")


func _test_many_rewards() -> void:
	var rewards := [
		{"resourceType": "gold", "source": "treasure", "name": "25 金币"},
		{"resourceType": "gold", "source": "blessing", "name": "5 金币"},
	]
	var long_name := "名字特别长的未知卷轴仍需保留在奖励卡面上"
	for i in 6:
		rewards.append({"resourceType": "scroll", "source": "blessing", "name": long_name})
	state.phase = {"kind": "treasureReward", "notice": {"playerId": "player1", "tileLabel": "宝箱", "empty": false,
		"revealAfterEventId": 55, "rewards": rewards}}
	state.lastEvents = [
		{"id": 56, "type": "goldChanged", "reason": "treasure", "playerId": "player1", "from": 50, "to": 75},
		{"id": 57, "type": "goldChanged", "reason": "treasure", "playerId": "player1", "from": 75, "to": 80},
	]
	_broadcast()
	check.call(outcome.loot.get_child(0).tooltip_text == "50 → 75" and outcome.loot.get_child(1).tooltip_text.is_empty(), "balances follow their authoritative gold events")
	var first := outcome.loot.get_child(0)
	actions.clear()
	for down in [true, false]:
		var escape := InputEventKey.new()
		escape.keycode = KEY_ESCAPE
		escape.pressed = down
		main.get_viewport().push_input(escape, true)
	check.call(outcome.loot.get_child(0) == first and first.modulate.a == 1.0 and outcome.loot.get_child(7).modulate.a == 1.0
		and outcome.visible and not main.playback.is_playing() and actions.is_empty(),
		"Esc 结束多件奖励进场，不重建奖励或代为领取")
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	var ack: Button = outcome.options.get_child(0)
	var position := ack.global_position
	var caption: Label = outcome.loot.get_child(7).find_child("CardName", true, false)
	check.call(outcome.loot.get_child_count() == 8 and outcome.body_scroll.get_v_scroll_bar().visible
		and caption.text == long_name and caption.get_line_count() > 1
		and not caption.get_global_rect().intersects(outcome.loot.get_child(7).get_node("Source").get_global_rect()), "large hauls scroll and long names wrap")
	check.call(outcome.loot.get_child(1).tooltip_text == "75 → 80", "skip shows the correct second gold balance")
	var key := InputEventKey.new()
	key.keycode = KEY_PAGEDOWN
	key.pressed = true
	main.get_viewport().push_input(key, true)
	await main.get_tree().process_frame
	check.call(outcome.body_scroll.scroll_vertical > 0, "多件奖励可用 Page Down 翻看下一行")
	key.keycode = KEY_PAGEUP
	main.get_viewport().push_input(key, true)
	await main.get_tree().process_frame
	check.call(outcome.body_scroll.scroll_vertical == 0 and ack.global_position == position and outcome.get_global_rect().encloses(ack.get_global_rect()), "claim remains accessible while inspecting later reward rows")
	outcome.minimize.pressed.emit()
	check.call(not outcome.is_visible_in_tree() and main.roster.hand_list.is_visible_in_tree() and main.router.restore.is_visible_in_tree(), "minimize returns to the board without claiming rewards")
	main.router.restore.pressed.emit()
	check.call(outcome.is_visible_in_tree() and outcome.options.get_child(0) == ack, "restoring the haul preserves the claim action")
	_press(ack, {"type": "acknowledgeTreasureReward"})
