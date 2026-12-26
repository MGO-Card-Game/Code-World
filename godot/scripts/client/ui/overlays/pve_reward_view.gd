extends VBoxContainer

## 总览和两个详情页共用同一份公开快照。翻牌、查看行囊、返回和悬停都不向房主发请求。
signal action_requested(action: Dictionary)
signal heading_changed(heading: String, subtitle: String)

const Tooltip = preload("res://scripts/client/ui/common/scroll_tooltip.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Art = preload("res://scripts/client/ui/art/victory_art.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Hand = preload("res://scripts/shared/rules/scroll_hand.gd")
const ShopArt = preload("res://scripts/client/ui/art/shop_art.gd")
const Row = preload("res://scripts/client/ui/overlays/victory_reward_row.gd")
const Card = preload("res://scripts/client/ui/overlays/reward_scroll_card.gd")
const Comparison = preload("res://scripts/client/ui/overlays/replacement_choice.gd")
const GOLD_LABELS := {"battle":"基础", "boss":"首领", "elite":"精英", "affix":"词条"}
enum Page { OVERVIEW, CARDS, EQUIPMENT }

var page := Page.OVERVIEW
var overview := VBoxContainer.new()
var coins := Row.new()
var gear := Row.new()
var blessing := Row.new()
var scroll := Row.new()
var cards := HBoxContainer.new()
var tooltip := Tooltip.new(true)
var comparison := Comparison.new()
var footer := VBoxContainer.new()
var tools := HBoxContainer.new()
var bag := Palette.CenteredIconButton.new()
var close_equipment := Button.new()
var capacity := Label.new()
var back := Button.new()
var skip := Button.new()
var confirm := Button.new()
var waiting := Label.new()
var _actions := HBoxContainer.new()
var _notice := {}
var _player := {}
var _mine := false
var _locked := false
var _draft := ""
var _arrival: Tween
var presentation_rate := 1.0:
	set(value):
		presentation_rate = value
		if _arrival != null and _arrival.is_valid():
			_arrival.set_speed_scale(value)


func _init() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	size_flags_horizontal = SIZE_SHRINK_CENTER
	overview.add_theme_constant_override("separation", 8)
	for row in [coins, gear, blessing, scroll]:
		overview.add_child(row)
	scroll.pressed.connect(_open.bind(Page.CARDS))
	gear.pressed.connect(_open.bind(Page.EQUIPMENT))
	cards.add_theme_constant_override("separation", 26)
	add_child(overview)
	add_child(cards)
	add_child(comparison)
	comparison.chosen.connect(_equipment_decided)
	footer.add_child(_actions)
	footer.add_child(comparison.footer)
	_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	_actions.add_theme_constant_override("separation", 20)
	for button in [back, confirm, skip]:
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		button.custom_minimum_size = Vector2(120, 40)
		Palette.style_ghost_button(button, button == skip)
		_actions.add_child(button)
	back.text = "返回总览"
	back.pressed.connect(go_back)
	skip.text = "跳过卷轴"
	skip.tooltip_text = "放弃本次三选一，保留其他奖励"
	skip.accessibility_description = skip.tooltip_text
	skip.pressed.connect(_skip)
	confirm.custom_minimum_size.x = 198
	Palette.style_primary_button(confirm)
	confirm.pressed.connect(_confirm)
	waiting.custom_minimum_size.y = 40
	waiting.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	waiting.add_theme_color_override("font_color", Palette.TEXT)
	_actions.add_child(waiting)
	tools.size_flags_horizontal = SIZE_EXPAND | SIZE_SHRINK_BEGIN
	tools.size_flags_vertical = SIZE_SHRINK_BEGIN
	tools.add_theme_constant_override("separation", 10)
	bag.text = "查看行囊"
	bag.icon = Sprites.scaled("bag", 24)
	close_equipment.text = "返回总览"
	close_equipment.pressed.connect(go_back)
	for tool in [bag, close_equipment]:
		tool.custom_minimum_size = Vector2(98, 32)
		tool.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		Palette.style_ghost_button(tool)
		tools.add_child(tool)
	capacity.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Palette.apply_text_shadow(capacity, 1)
	tools.add_child(capacity)
	clear()


func draw_backdrop(canvas: Control, progress := 1.0) -> void:
	Art.backdrop(canvas, _notice.stageId, page != Page.OVERVIEW, progress)


func animate_rewards(progress: float) -> void:
	for row: Row in [coins, gear, blessing, scroll]:
		row.reveal = progress


func _reveal_items(list: BoxContainer) -> void:
	_arrival = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_arrival.set_speed_scale(presentation_rate)
	var delay := 0.0
	for item: Control in list.get_children():
		if item.visible:
			item.modulate.a = 0
			_arrival.tween_property(item, "modulate:a", 1.0, 0.17).set_delay(delay)
			delay += 0.05


func finish_reveal() -> void:
	if _arrival != null and _arrival.is_valid():
		_arrival.set_speed_scale(1.0).custom_step(1.0)
	_arrival = null


func clear() -> void:
	finish_reveal()
	hide()
	tools.hide()
	footer.hide()
	comparison.clear()
	_notice = {}
	_player = {}
	_draft = ""
	page = Page.OVERVIEW
	for card in cards.get_children():
		cards.remove_child(card)
		card.queue_free()


func present(notice: Dictionary, player: Dictionary, mine: bool, locked: bool) -> void:
	var first := _notice.is_empty()
	var changed := _notice != notice or _mine != mine
	_player = player
	_mine = mine
	_locked = locked
	_notice = notice
	if first:
		show()
		tools.show()
		footer.show()
		for kind: String in notice.scrollOptions:
			var card := Card.new(kind)
			cards.add_child(card)
			tooltip.bind(card, Catalog.scroll_info(kind))
			card.pressed.connect(_select.bind(card))
	if changed:
		_summary()
		_open(Page.OVERVIEW)
		if first:
			_reveal_items(overview)
	else:
		_lock()


func _summary() -> void:
	var amounts := PackedStringArray()
	var total := 0
	gear.hide()
	blessing.hide()
	for reward: Dictionary in _notice.rewards:
		match reward.resourceType:
			"gold":
				total += int(reward.amount)
				amounts.append("%s +%d" % [GOLD_LABELS[reward.source], reward.amount])
			"equipment":
				var info := Catalog.equipment_info(reward.kind)
				var pending := _notice.has("equipmentChoice")
				var tag := "待取舍" if pending else "已装备"
				if _notice.get("equipmentDeclined", false):
					tag = "已回收"
				if _notice.get("salvageGold", 0) > 0:
					tag += "  +%d 金币" % _notice.salvageGold
				gear.present_item(ShopArt.icon(reward.kind), info, tag, Row.Mode.PENDING if pending else Row.Mode.LABEL)
				gear.show()
			"scroll":
				var info := Catalog.scroll_info(reward.kind)
				blessing.present_item(Sprites.scroll_thumbnail(reward.kind), info, "战争财阀")
				blessing.show()
	coins.present(Sprites.reward_icon("gold"), "+%d 金币" % total, "     ".join(amounts), "已入账", Palette.GOLD_BRIGHT, Row.Mode.LABEL, 48)
	if not _notice.has("selectedScroll"):
		scroll.present(null, "选择一张卷轴", _guarantee(), "待选择" if _mine else "查看候选", Palette.GOLD_BRIGHT, Row.Mode.PENDING)
	elif _notice.selectedScroll.is_empty():
		scroll.present(Sprites.scaled("scroll", 32), "已跳过卷轴", "保留本场其他奖励", "查看候选", Palette.MUTED, Row.Mode.DETAILS)
	else:
		var info := Catalog.scroll_info(_notice.selectedScroll)
		scroll.present_item(Sprites.scroll_thumbnail(_notice.selectedScroll), info, "已选定", Row.Mode.DETAILS)
	var crowded := gear.visible and blessing.visible
	for row in overview.get_children():
		row.custom_minimum_size.y = (62 if row == coins else 76) if crowded else 84


func _hand_limit() -> void:
	capacity.visible = _mine
	var limit := Hand.limit(_player, Rules.load_rules())
	var held := Hand.count(_player)
	var pending := not _notice.has("selectedScroll")
	var taking: bool = not _notice.get("selectedScroll", "").is_empty()
	var incoming := int(blessing.visible) + int(taking)
	var extra := held + incoming + int(pending) - limit
	capacity.text = "手牌  %d / %d" % [held, limit]
	capacity.add_theme_color_override("font_color", Palette.GOLD_BRIGHT if extra > 0 else Palette.TEXT)
	if extra > 0:
		capacity.text += "    ·    %s后需弃 %d 张" % ["选牌" if pending else "领取", extra]
	if held + incoming > limit:
		confirm.text = "整理手牌"
	else:
		confirm.text = "继续选择成长" if _notice.get("statGrowth", false) else "继续"


func _guarantee() -> String:
	match _notice.rewardTier:
		"affixedElite": return "三选一  ·  至少一张 SR 或以上"
		"boss": return "三选一  ·  三张均为 SR 或以上"
		_: return "三选一  ·  可跳过"


func _open(next: Page) -> void:
	if next != Page.OVERVIEW and (not is_visible_in_tree() or _locked):
		return
	if next == Page.EQUIPMENT and not _notice.has("equipmentChoice"):
		return
	finish_reveal()
	page = next
	comparison.clear()
	overview.visible = page == Page.OVERVIEW
	cards.visible = page == Page.CARDS
	close_equipment.visible = page == Page.EQUIPMENT
	var choosing := _mine and not _notice.has("selectedScroll")
	back.visible = cards.visible
	skip.visible = cards.visible and choosing
	confirm.visible = (overview.visible and _mine) or (cards.visible and choosing)
	waiting.visible = not _mine
	_actions.visible = page != Page.EQUIPMENT or not _mine
	var title := "战斗胜利"
	var subtitle := "%s击败了%s" % [_player.name, _notice.enemyName]
	match page:
		Page.OVERVIEW:
			_hand_limit()
			waiting.text = "等待%s确认奖励" % _player.name
		Page.CARDS:
			title = "选择一张卷轴" if choosing else "卷轴奖励"
			subtitle = _guarantee()
			waiting.text = "等待%s选择卷轴" % _player.name
			if _notice.has("selectedScroll"):
				subtitle = "已跳过" if _notice.selectedScroll.is_empty() else "已选定「%s」" % Catalog.scroll_name(_notice.selectedScroll)
				waiting.text = "等待%s确认奖励" % _player.name
			_draft = _notice.get("selectedScroll", _draft)
			for card: Card in cards.get_children():
				card.set_selected(card.kind == _draft)
			_reveal_items(cards)
		Page.EQUIPMENT:
			var choice: Dictionary = _notice.equipmentChoice
			var info := Catalog.equipment_info(choice.offered.kind)
			var owned: Array = _player.equipment.filter(func(item): return Catalog.equipment_info(item.kind).category == info.category)
			title = "装备取舍"
			subtitle = "%s  ·  %s槽已满" % [_player.name, info.categoryName]
			comparison.present(_player, choice, owned, false, _mine, _locked)
			waiting.text = "等待%s选择装备" % _player.name
	_lock()
	heading_changed.emit(title, subtitle)
	if next == Page.CARDS:
		var index := maxi(0, _notice.scrollOptions.find(_draft))
		if choosing and cards.get_child_count() > index:
			cards.get_child(index).grab_focus()
		else:
			back.grab_focus()
	elif next == Page.EQUIPMENT:
		close_equipment.grab_focus()


func go_back() -> bool:
	if not is_visible_in_tree() or page == Page.OVERVIEW:
		return false
	# 等待回执时仍由子页消费 Esc，不能穿透到下层菜单。
	if _locked:
		return true
	var origin := scroll if page == Page.CARDS else gear
	_open(Page.OVERVIEW)
	if origin.is_visible_in_tree() and not origin.disabled:
		origin.grab_focus()
	return true


func _lock() -> void:
	tooltip.blocked = _locked or not cards.visible
	var read_only := not _mine or _notice.has("selectedScroll")
	for card: Card in cards.get_children():
		card.disabled = read_only or _locked
	for row: Row in overview.get_children():
		row.disabled = _locked or not row.actionable
	skip.disabled = _locked or read_only
	back.disabled = _locked
	bag.disabled = _locked
	close_equipment.disabled = _locked
	var incomplete := not _notice.has("selectedScroll") or _notice.has("equipmentChoice")
	confirm.disabled = _locked or not _mine or ((_draft.is_empty() or read_only) if cards.visible else incomplete)
	if cards.visible and not read_only:
		confirm.text = "请先选一张卷轴" if _draft.is_empty() else "确认选择"
	confirm.accessibility_description = ""
	if confirm.visible:
		if _locked:
			confirm.accessibility_description = "结算中，请稍候"
		elif overview.visible and incomplete:
			var tasks := PackedStringArray()
			if _notice.has("equipmentChoice"):
				tasks.append("处理装备")
			if not _notice.has("selectedScroll"):
				tasks.append("选择或跳过卷轴")
			confirm.accessibility_description = "先" + "、".join(tasks)
		elif cards.visible and not _draft.is_empty():
			confirm.accessibility_description = "已预选「%s」" % Catalog.scroll_name(_draft)
		else:
			confirm.accessibility_description = confirm.text
	confirm.tooltip_text = confirm.accessibility_description if confirm.disabled else ""
	comparison.set_locked(_locked)


func _select(card: Card) -> void:
	if not card.is_visible_in_tree() or card.disabled:
		return
	_draft = card.kind
	for other: Card in cards.get_children():
		other.set_selected(other == card)
	_lock()


func _send(action: Dictionary) -> void:
	if is_visible_in_tree() and not _locked and _mine:
		action.rewardId = int(_notice.revealAfterEventId)
		action_requested.emit(action)


func _confirm() -> void:
	if confirm.is_visible_in_tree() and not confirm.disabled:
		if cards.visible:
			_send({"type":"choosePveScroll", "option":_draft})
		else:
			_send({"type":"acknowledgePveReward"})


func _skip() -> void:
	if skip.is_visible_in_tree() and not skip.disabled:
		_send({"type":"skipPveScroll"})


func _equipment_decided(action: Dictionary) -> void:
	_send(action.merged({"type":"choosePveEquipment"}, true))
