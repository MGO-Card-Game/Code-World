class_name TradeOverlay
extends "res://scripts/client/ui/common/phase_modal.gd"

signal draft_closed

const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const TradeSide = preload("res://scripts/client/ui/trade/trade_side.gd")
const Trading = preload("res://scripts/shared/rules/trading.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")

var details := Label.new()
var left := TradeSide.new(false)
var right := TradeSide.new(true)
var notice := Label.new()
var primary := Button.new()
var cancel := Button.new()
var counter := Button.new()
var _description := Label.new()
var _previewed: Button
var _state := {}
var _viewer := ""
var _target := ""
var _editing := false
var _giving := false
var _pending := false
var _loading := false


func _ready() -> void:
	get_parent_control().resized.connect(_fit_panel)
	_fit_panel()
	emblem.texture = Sprites.scaled("rival", 24)
	title.reparent(header, false)
	header.move_child(title, 1)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	kicker.size_flags_horizontal = SIZE_FILL
	details.size_flags_horizontal = SIZE_EXPAND_FILL
	details.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	details.add_theme_color_override("font_color", Palette.MUTED)
	header.add_child(details)
	header.move_child(minimize, -1)
	divider.hide()
	body_scroll.hide()
	var panes := HBoxContainer.new()
	panes.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(panes)
	panes.add_child(left)
	var arrows := Control.new()
	arrows.custom_minimum_size.x = 38
	arrows.draw.connect(_draw_exchange.bind(arrows))
	panes.add_child(arrows)
	panes.add_child(right)
	for pane: TradeSide in [left, right]:
		pane.selection_changed.connect(_update_draft)
		pane.preview.connect(_preview)
		pane.inventory.get_v_scroll_bar().value_changed.connect(_scrolled.bind(pane), CONNECT_DEFERRED)
	_description.custom_minimum_size.y = 48
	_description.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.max_lines_visible = 2
	_description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var note_box := Palette.parchment_panel(8)
	note_box.content_margin_top = 6
	note_box.content_margin_bottom = 6
	_description.add_theme_stylebox_override("normal", note_box)
	_description.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	column.add_child(_description)
	var footer := HBoxContainer.new()
	footer.custom_minimum_size.y = 36
	footer.add_theme_constant_override("separation", 10)
	column.add_child(footer)
	notice.size_flags_horizontal = SIZE_EXPAND_FILL
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(notice)
	Palette.style_primary_button(primary, Palette.FONT_SIZE)
	Palette.style_wood_button(cancel, Palette.FONT_SIZE)
	Palette.style_wood_button(counter, Palette.FONT_SIZE)
	counter.text = "提出还价"
	for button: Button in [cancel, counter, primary]:
		button.custom_minimum_size = Vector2(118, 36)
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		footer.add_child(button)
	primary.pressed.connect(_on_primary)
	cancel.pressed.connect(_on_cancel)
	counter.pressed.connect(_on_counter)


func _fit_panel() -> void:
	var half := ((get_parent_control().size - Vector2(60, 92)) / 2).floor().min(Vector2(500, 256))
	if not _editing and not phase_key.is_empty() and phase_key[0] == "tradeOffer":
		var rows := maxi(left.items.get_child_count(), right.items.get_child_count())
		var extra := 12 if left.health.visible or right.health.visible else 0
		half.y = minf(half.y, 116 + 44 * rows + extra)
	offset_left = -half.x
	offset_right = half.x
	offset_top = -half.y
	offset_bottom = half.y


func _draw_exchange(arrows: Control) -> void:
	var mid := (arrows.size * 0.5).floor()
	arrows.draw_rect(Rect2(mid.x - 1, 14, 2, arrows.size.y - 28), Palette.WOOD_LINE)
	arrows.draw_rect(Rect2(mid.x - 15, mid.y - 19, 30, 38), Palette.INK)
	arrows.draw_rect(Rect2(mid.x - 14, mid.y - 18, 28, 36), Palette.WOOD_INSET)
	arrows.draw_rect(Rect2(mid.x - 14, mid.y - 18, 28, 36), Palette.GOLD_DARK, false, 1)
	for dir: int in [1, -1]:
		var y := mid.y - dir * 7
		arrows.draw_rect(Rect2(mid.x - 9, y - 2, 18, 4), Palette.GOLD)
		for i in 4:
			arrows.draw_rect(Rect2(mid.x + dir * (4 + i * 2) - 1, y - 6 + i * 2, 2, 12 - 4 * i), Palette.GOLD_BRIGHT)
	for cy: float in [16.0, arrows.size.y - 20.0]:
		arrows.draw_rect(Rect2(mid.x - 3, cy, 6, 6), Palette.INK)
		arrows.draw_rect(Rect2(mid.x - 2, cy + 1, 4, 4), Palette.GOLD)


func _scrolled(_amount: float, pane: TradeSide) -> void:
	if not _editing or not pane.editor.is_visible_in_tree():
		return
	var viewport := pane.inventory.get_global_rect()
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and pane.inventory.is_ancestor_of(focus) and not viewport.intersects(focus.get_global_rect()):
		focus.release_focus()
	if is_instance_valid(_previewed) and pane.inventory.is_ancestor_of(_previewed) and not viewport.intersects(_previewed.get_global_rect()):
		_preview(null)


func _preview(button: Button) -> void:
	_previewed = button
	if not _editing or _loading:
		return
	if button != null:
		_description.text = "%s    ·    %s" % [button.accessibility_name, button.accessibility_description.replace("\n", "")]
		_description.add_theme_color_override("font_color", Palette.PARCHMENT_INK)
	else:
		var offered := left.selected_summary
		var requested := right.selected_summary
		if offered.is_empty() and requested.is_empty():
			_description.text = "点选双方的卷轴和装备，或输入金币。再次点选可移除。只填一栏即可赠送或请求赠送。"
		else:
			_description.text = "交出  %s    /    获得  %s" % [
				"无" if offered.is_empty() else offered, "无" if requested.is_empty() else requested]
		_description.add_theme_color_override("font_color", Palette.PARCHMENT_MUTED)
	_description.tooltip_text = _description.text


func _clear() -> void:
	_editing = false
	_previewed = null
	phase_key = []
	_state = {}
	_target = ""
	_viewer = ""
	for pane: TradeSide in [left, right]:
		pane.clear_offer()
	_description.text = ""
	_description.tooltip_text = ""
	notice.text = ""
	primary.accessibility_description = ""
	counter.accessibility_description = ""
	hide()


## 首次报价不更改房间阶段。只有点击发送，才占用本回合向此人的一次额度。
func open_draft(state: Dictionary, viewer: String, target: String, selected_id := "") -> bool:
	if not Trading.start_error(state, viewer, target).is_empty():
		return false
	_clear()
	phase_key = ["tradeDraft", int(state.turn), viewer, target, state.phase.kind]
	_state = state
	_viewer = viewer
	_target = target
	_pending = false
	var prefill := {}
	if not selected_id.is_empty():
		var other: Dictionary = state.players[target]
		if other.scrolls.any(func(c): return c.instanceId == selected_id and not c.get("temporary", false)):
			prefill.scrollIds = [selected_id]
		elif other.equipment.any(func(e): return e.instanceId == selected_id):
			prefill.equipmentIds = [selected_id]
	_edit({}, prefill)
	show()
	return true


func set_game_state(state: Dictionary, viewer: String, playback: Playback, pending := false) -> void:
	var kind: String = state.get("phase", {}).get("kind", "")
	_pending = pending
	if kind == "tradeOffer":
		var trade: Dictionary = state.phase.trade
		var key := [kind, int(state.turn), trade.fromId, trade.toId, int(trade.counterCount), viewer]
		if phase_key != key:
			_clear()
			phase_key = key
		_state = state
		_viewer = viewer
		_target = trade.fromId if viewer == trade.toId else trade.toId
		if _editing:
			_sync_editor()
		else:
			_review(trade)
		visible = playback.lingering_battle.is_empty() and not playback.is_playing()
	elif _editing and not state.is_empty() and phase_key == ["tradeDraft", int(state.turn), viewer, _target, kind] \
			and Trading.start_error(state, viewer, _target).is_empty():
		# 无关玩家重连时保留选择和焦点。持有人的资源有变化时，丢弃失效的草稿。
		if _inventory_changed(state, viewer) or _inventory_changed(state, _target):
			_clear()
			return
		_state = state
		_sync_editor()
		visible = not playback.is_playing()
	elif not phase_key.is_empty():
		_clear()


func _inventory_changed(state: Dictionary, id: String) -> bool:
	var before: Dictionary = _state.players[id]
	var after: Dictionary = state.players[id]
	return before.gold != after.gold or before.scrolls != after.scrolls or before.equipment != after.equipment


func _edit(give: Dictionary, want: Dictionary) -> void:
	_loading = true
	_editing = true
	_previewed = null
	var revising: bool = phase_key[0] == "tradeOffer"
	title.text = "修改交易条件" if revising else "发起交易"
	kicker.text = "还价 %d / %d" % [_state.phase.trade.counterCount + 1, Trading.MAX_COUNTERS] if revising else "自由报价"
	details.text = "向对方发送新条件，原报价随即失效" if revising else "每回合可向每位旅者报价一次"
	for pane: TradeSide in [left, right]:
		pane.clear_offer()
	left.set_player(_state.players[_viewer], "我愿意支付", true)
	right.set_player(_state.players[_target], "我希望获得", false)
	left.edit(_state.players[_viewer], give)
	right.edit(_state.players[_target], want)
	_description.show()
	_fit_panel()
	cancel.text = "返回原报价" if revising else "取消"
	cancel.show()
	counter.hide()
	primary.show()
	_loading = false
	_preview(null)
	_sync_editor()


func _sync_editor() -> void:
	cancel.disabled = _pending
	for pane: TradeSide in [left, right]:
		pane.lock(_pending)
	_update_draft()


func _proposal() -> Dictionary:
	return Trading.proposal(_target, left.selection(), right.selection(), phase_key[0] == "tradeOffer")


func _update_draft() -> void:
	if not _editing or _loading:
		return
	var a: Dictionary = _state.players[_viewer]
	var b: Dictionary = _state.players[_target]
	var action := _proposal()
	var give := Trading.create_trade_offer(a, action)
	var want := Trading.create_trade_offer(b, action, true)
	var error := Trading.offer_error(a, b, give, want, Rules.load_rules())
	var revising: bool = action.type == "counterTrade"
	if not give.is_empty() and not want.is_empty():
		left.update_totals(a, give, want)
		right.update_totals(b, want, give)
		if not is_instance_valid(_previewed):
			_preview(null)
		if revising and Trading.unchanged(_state.phase.trade, give, want):
			error = "请至少修改一项条件再还价"
	if _target in _state.get("unavailablePlayerIds", []):
		error = "等待对方回座后再发送"
	primary.disabled = _pending or not error.is_empty()
	primary.text = "发送还价" if revising else "发送报价"
	if _pending:
		_message("正在发送……", Palette.MUTED)
	elif not error.is_empty():
		var empty := not give.is_empty() and not want.is_empty() and not Trading.has_value(give) and not Trading.has_value(want)
		_message(error, Palette.MUTED if empty else Palette.DANGER)
	elif not Trading.has_value(want):
		_message("你将单方面赠送左栏资源，不会获得回报。", Palette.DANGER, true)
		primary.text = "发送赠礼" if not revising else "还价并赠送"
	elif not Trading.has_value(give):
		_message("你希望对方赠送右栏资源，需对方同意。", Palette.GOLD_BRIGHT)
		primary.text = "请求赠送" if not revising else "还价并索取"
	else:
		_message("对方接受后立即交换，请核对两栏。", Palette.HEALING)


func _message(text: String, tint: Color, giving := false) -> void:
	if giving != _giving:
		_giving = giving
		Palette.style_primary_button(primary, Palette.FONT_SIZE, giving)
	primary.accessibility_description = text if primary.visible else ""
	counter.accessibility_description = text if counter.visible and counter.disabled else ""
	notice.text = text
	notice.add_theme_color_override("font_color", tint)


func _review(trade: Dictionary) -> void:
	var responding: bool = _viewer == trade.toId
	var sending: bool = _viewer == trade.fromId
	var mine: bool = responding or sending
	var a: Dictionary = _state.players[trade.toId if responding else trade.fromId]
	var b: Dictionary = _state.players[trade.fromId if responding else trade.toId]
	var outgoing: Dictionary = trade.want if responding else trade.give
	var incoming: Dictionary = trade.give if responding else trade.want
	var available: int = Trading.MAX_COUNTERS - int(trade.counterCount)
	var offline: bool = _target in _state.get("unavailablePlayerIds", [])
	title.text = "交易报价" if mine else "旁观交易"
	kicker.text = "原始报价" if trade.counterCount == 0 else "第 %d 次还价" % trade.counterCount
	details.text = "可还价 %d 次" % available if available > 0 else "已达还价上限"
	_description.hide()
	_description.text = ""
	_description.tooltip_text = ""
	left.set_player(a, "我将交出" if mine else "报价方交出", true)
	right.set_player(b, "我将获得" if mine else "收件方交出", false)
	left.show_offer(a, outgoing, incoming)
	right.show_offer(b, incoming, outgoing)
	_fit_panel()
	cancel.visible = mine
	cancel.text = "拒绝交易" if responding else "撤回报价"
	cancel.disabled = _pending
	counter.visible = responding and available > 0
	counter.disabled = _pending or offline
	primary.visible = responding
	primary.disabled = _pending or offline
	primary.text = "接受交易"
	if _pending:
		_message("等待房间确认……", Palette.MUTED)
	elif not mine:
		_message("等待%s回应%s的报价……" % [b.name, a.name], Palette.MUTED)
	elif sending:
		_message("等待%s%s……" % [b.name, "回座" if offline else "回应报价"], Palette.MUTED)
	elif offline:
		_message("对方已离线，可等待回座或拒绝交易。", Palette.MUTED)
	elif not Trading.has_value(incoming):
		_message("对方请求你单方面赠送，接受后你将不会获得回报。", Palette.DANGER, true)
		primary.text = "同意赠送"
	elif not Trading.has_value(outgoing):
		_message("对方赠送右栏资源，你无需支付。", Palette.HEALING)
		primary.text = "收下赠礼"
	else:
		_message("接受后立即交换双方所列资源。", Palette.GOLD_BRIGHT)


static func _selected(offer: Dictionary) -> Dictionary:
	return {"gold":offer.gold, "scrollIds":offer.scrolls.map(func(c): return c.instanceId),
		"equipmentIds":offer.equipment.map(func(e): return e.instanceId)}


func _on_counter() -> void:
	if counter.is_visible_in_tree() and not counter.disabled:
		var trade: Dictionary = _state.phase.trade
		_edit(_selected(trade.want), _selected(trade.give))


func _on_primary() -> void:
	if not primary.is_visible_in_tree() or primary.disabled:
		return
	if _editing:
		action_requested.emit(_proposal())
	else:
		action_requested.emit({"type":"respondTrade", "accept":true})


func _on_cancel() -> void:
	if not cancel.is_visible_in_tree() or cancel.disabled:
		return
	if cancel_edit():
		return
	if _state.phase.trade.toId == _viewer:
		action_requested.emit({"type":"respondTrade", "accept":false})
	else:
		action_requested.emit({"type":"withdrawTrade"})


func cancel_edit() -> bool:
	if not _editing or not is_visible_in_tree():
		return false
	if _pending:
		return true
	_editing = false
	if phase_key[0] == "tradeOffer":
		_previewed = null
		_review(_state.phase.trade)
		if counter.visible and not counter.disabled:
			counter.grab_focus()
	else:
		_clear()
		draft_closed.emit()
	return true
