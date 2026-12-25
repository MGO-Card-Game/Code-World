class_name InspectOverlay
extends PanelContainer

signal action_requested(action: Dictionary)
signal destination_requested(instance_id: String)
signal trade_requested(player_id: String, selected_id: String)
signal close_requested
signal restore_requested

const Trading = preload("res://scripts/shared/rules/trading.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Combat = preload("res://scripts/client/ui/inspect/inspect_combat.gd")
const Attribute = preload("res://scripts/client/ui/inspect/inspect_attribute.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Scenery = preload("res://scripts/client/ui/battle/battle_scenery.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Inventory = preload("res://scripts/client/ui/inspect/inspect_inventory.gd")
const MapUse = preload("res://scripts/client/ui/board/map_scroll_use.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")

@onready var inventory: Inventory = %Inventory
@onready var portrait: TextureRect = %Portrait
@onready var kicker: Label = %Kicker
@onready var title: Label = %Title
@onready var details: Label = %Details
@onready var use_card: Button = %UseCard
@onready var trade: Button = %Trade
@onready var close_button: Button = %Close
@onready var restore: Button = %Restore

var _attack := Attribute.new("攻击", "sword")
var _defense := Attribute.new("防御", "shield")
var _movement := Attribute.new("移动", "boot")
var _gold := Attribute.new("金币", "coin")
var _attack_die := _attack.die
var _defense_die := _defense.die
var _state: Dictionary
var _viewer := ""
var _playback: Playback
var _page := ""
var _player_id := ""
var _enemy_id := ""
var _enemy_info: Dictionary
var _region_id := ""
var _selected_id := ""
var _map_use: MapUse
var _blessing_slots: Array = []
var _entry_key: Array = []


@onready var _stats = %EnemyStats
@onready var _stats_home: Container = _stats.get_parent()
@onready var _columns: HBoxContainer = $Layout/Columns


func _ready() -> void:
	add_theme_stylebox_override("panel", Palette.wood_panel(18))
	for frame: PanelContainer in [%Shelf, %Cards, %ProfileStats, %BlessingPanel]:
		var box := Palette.inset_panel(8 if frame == %ProfileStats else 10)
		box.content_margin_top = 6 if frame == %Cards else (8 if frame == %ProfileStats else 10)
		box.content_margin_bottom = box.content_margin_top
		frame.add_theme_stylebox_override("panel", box)
	%IntelPanel.add_theme_stylebox_override("panel", Palette.flat_box(Palette.STONE_INSET, Palette.STONE_LINE, 2, 12))
	var parchment := Palette.parchment_panel(10)
	parchment.content_margin_top = 8
	parchment.content_margin_bottom = 8
	%DetailFrame.add_theme_stylebox_override("panel", parchment)
	%DetailTitle.add_theme_color_override("font_color", Palette.PARCHMENT_CRIMSON)
	%DetailTitle.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	details.add_theme_color_override("font_color", Palette.PARCHMENT_INK)
	details.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	%Reason.add_theme_color_override("font_color", Palette.PARCHMENT_CRIMSON)
	%Reason.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	%Threat.add_theme_stylebox_override("panel", Palette.flat_box(Palette.BOSS_CRIMSON, Palette.BOSS_CRIMSON_RIM, 2, 12))
	%Threat.draw.connect(_draw_threat_rivets)
	var badge_box := Palette.nameplate_box(2)
	badge_box.content_margin_left = 8
	badge_box.content_margin_right = 8
	%Badge.add_theme_stylebox_override("panel", badge_box)
	Palette.style_hp_bar(%HPBar)
	%Rule.draw.connect(_draw_rule)
	%Divider.draw.connect(func() -> void: Palette.draw_pixel_divider(%Divider, 0, 0, %Divider.size.x, true))
	_columns.draw.connect(_draw_book_spine)
	%Heart.texture = Sprites.scaled("heart", 12)
	for attribute: Attribute in [_attack, _defense, _movement, _gold]:
		%Attrs.add_child(attribute)
	%Center.resized.connect(_resize_landscape)
	%Center.draw.connect(_draw_portrait_shadow)
	Palette.style_primary_button(trade, Palette.FONT_SIZE)
	trade.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	trade.pressed.connect(func() -> void:
		if trade.is_visible_in_tree() and not trade.disabled:
			trade_requested.emit(_player_id, _selected_id))
	Palette.style_close_button(close_button, false)
	Palette.style_wood_button(restore, Palette.FONT_SIZE)
	Palette.style_primary_button(use_card, Palette.FONT_SIZE)
	close_button.pressed.connect(close_requested.emit)
	restore.pressed.connect(restore_requested.emit)
	inventory.selected.connect(_select_item)
	use_card.pressed.connect(_use_selected)


func _draw_rule() -> void:
	var rule: Control = %Rule
	if rule.size.x > 20:
		Palette.draw_pixel_divider(rule, 0, floorf((rule.size.y - 8) * 0.5), rule.size.x, _page == "resources")


func _draw_book_spine() -> void:
	if _page != "resources" or not %Profile.visible or not inventory.visible:
		return
	var x := roundf(%Profile.position.x + %Profile.size.x + 7.0)
	var h := _columns.size.y
	if h < 40:
		return
	_columns.draw_rect(Rect2(x - 3, 2, 6, h - 4), Palette.INK)
	_columns.draw_rect(Rect2(x - 1, 2, 2, h - 4), Palette.WOOD_LINE.darkened(0.25))
	for frac: float in [0.18, 0.5, 0.82]:
		var cy := roundf(h * frac)
		_columns.draw_rect(Rect2(x - 5, cy - 5, 10, 10), Palette.INK)
		_columns.draw_rect(Rect2(x - 4, cy - 4, 8, 8), Palette.GOLD_DARK)
		_columns.draw_rect(Rect2(x - 3, cy - 3, 6, 4), Palette.GOLD)
		_columns.draw_rect(Rect2(x - 2, cy - 2, 4, 2), Palette.GOLD_BRIGHT)


func _draw_threat_rivets() -> void:
	var t: Control = %Threat
	for pt: Vector2 in [Vector2(6, 6), Vector2(t.size.x - 10, 6), Vector2(6, t.size.y - 10), Vector2(t.size.x - 10, t.size.y - 10)]:
		t.draw_rect(Rect2(pt, Vector2(4, 4)), Palette.INK)
		t.draw_rect(Rect2(pt + Vector2(1, 1), Vector2(2, 2)), Palette.GOLD)


func open_resources(player_id: String, selected_id := "") -> void:
	_player_id = player_id
	_selected_id = selected_id
	%DetailScroll.scroll_vertical = 0
	%BlessingScroll.scroll_vertical = 0
	inventory.page = 0
	_open("resources")


func open_enemy(enemy: Dictionary, enemy_id := "") -> void:
	var battle := _playback.lingering_battle if _playback != null else {}
	_enemy_info = enemy
	_enemy_id = enemy_id if not enemy_id.is_empty() else enemy.get("id", battle.get("enemyId", ""))
	if _enemy_id.is_empty():
		var kind = Catalog.load_catalog().enemies.find_key(enemy)
		if kind != null:
			_enemy_id = kind
	var player: Dictionary = _state.get("players", {}).get(battle.get("aPlayerId", _viewer), {})
	var tile := _tile_at(int(battle.get("tileIndex", player.get("position", -1))))
	_region_id = battle.get("stageId", tile.get("region", ""))
	_open("enemy")


func open_boss(region_id: String) -> void:
	_region_id = region_id
	var region := _region()
	if region.is_empty():
		return
	_enemy_id = region.bossEnemyId
	_enemy_info = Catalog.enemy_info(_enemy_id)
	_open("boss")


func _open(page: String) -> void:
	_page = page
	trade.hide()
	var resources := page == "resources"
	var boss := page == "boss"
	add_theme_stylebox_override("panel", Palette.wood_panel(18) if resources else (Palette.boss_panel(18) if boss else Palette.stone_panel(18)))
	Palette.style_close_button(close_button, not resources)
	_style_kicker_tag(resources, boss)
	inventory.visible = resources
	%ProfileStats.visible = resources
	%BlessingGap.visible = resources
	%BlessingPanel.visible = resources
	%IntelFrame.visible = not resources
	%IntelScroll.scroll_vertical = 0
	_stats.visible = not resources
	%Badge.visible = true
	_entry_key = []
	%Threat.hide()
	var host: Container = %Profile if boss else _stats_home
	if host != _stats.get_parent():
		_stats.reparent(host, false)
		if not boss:
			host.move_child(_stats, 0)
	var bounds := Vector2(868, 492)
	var width := 278
	if page == "enemy":
		var battle := _playback.lingering_battle
		var affix := battle.has("enemyAffix") or _enemy_info.has("affix")
		var ability: bool = not _enemy_info.get("abilities", []).is_empty()
		var compact := not affix and not ability
		width = 226 if compact else 254
		bounds = Vector2(580, 256) if compact else Vector2(746, 456 if affix and ability else 366)
	%Profile.custom_minimum_size.x = width
	%PortraitFrame.size_flags_vertical = SIZE_FILL if resources else SIZE_EXPAND_FILL
	%PortraitFrame.custom_minimum_size.y = 164 if resources else 0
	_render()
	show()
	custom_minimum_size = bounds
	size = bounds
	position = ((get_parent().size - bounds) * 0.5).floor()
	_columns.queue_redraw()
	%Rule.queue_redraw()


func _style_kicker_tag(resources: bool, boss: bool) -> void:
	var bg := Color("1e3552") if resources else (Color("4c161e") if boss else Color("262238"))
	var rim := Color("4a78a8") if resources else (Palette.BOSS_CRIMSON_RIM if boss else Color("5a5274"))
	var box := Palette.flat_box(bg, rim, 1, 2)
	box.content_margin_left = 7
	box.content_margin_right = 7
	kicker.add_theme_stylebox_override("normal", box)
	var ctx_box := Palette.nameplate_box(3)
	ctx_box.content_margin_left = 8
	ctx_box.content_margin_right = 8
	%Context.add_theme_stylebox_override("normal", ctx_box)
	%Context.add_theme_color_override("font_color", Palette.TEXT)


func has_scroll_selection() -> bool:
	return inventory.scroll_buttons.has(_selected_id)


func dismiss() -> void:
	hide()
	_page = ""
	_selected_id = ""
	_map_use = null
	inventory.clear_items()


func sync(state: Dictionary, viewer: String, playback: Playback, can_restore: bool) -> void:
	_state = state
	_viewer = viewer
	_playback = playback
	restore.visible = can_restore
	restore.text = "返回战斗奖励" if state.get("phase", {}).get("kind") == "pveReward" else "返回当前决策"
	if can_restore and not playback.lingering_battle.is_empty():
		restore.text = "返回观战"
	if visible:
		_render()


func _render() -> void:
	if _page == "resources":
		_show_resources()
	elif _page in ["enemy", "boss"]:
		_show_enemy()
	title.custom_minimum_size.x = minf(384.0, Palette.FONT.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 4)
	title.tooltip_text = title.text
	title.accessibility_name = title.text


func _show_resources() -> void:
	var pending := _playback.queue.pending_events()
	var player := Combat.visible_traveler(_state.players[_player_id], pending)
	var mine := _player_id == _viewer
	_show_traveler(player, mine, pending)
	_show_inventory(player, mine, pending)


func _show_traveler(player: Dictionary, mine: bool, pending: Array) -> void:
	var derived: Dictionary = _state.playerDerived[_player_id]
	var color := Palette.player_color(player, Palette.ROSTER_PLAYER_FALLBACK)
	var shown_position := Visual.visual_position(player, pending)
	var tile := _tile_at(shown_position)
	_region_id = tile.get("region", "")
	var region := _region(shown_position)
	_region_id = region.get("id", _region_id)
	title.text = player.name
	kicker.text = "旅者档案"
	kicker.add_theme_color_override("font_color", Palette.INSPECT_ACCENT)
	var context := "战斗中" if not _playback.lingering_battle.is_empty() else "地图阶段"
	%Context.text = ("我的背包" if mine else "对手") + "    ·    " + context
	%Context.tooltip_text = region.get("name", "")
	%Emblem.texture = Sprites.scaled("bag", 24)
	_show_portrait(Sprites.traveler_portrait(color), color, "%02d  %s" % [
		shown_position, tile.get("label", "—")])

	var hp := Visual.visual_hp(player, pending, _playback.lingering_battle)
	var maximum := Visual.visual_max_hp(player, pending)
	%HPBar.max_value = maxi(1, maximum)
	%HPBar.value = hp
	%HP.text = "%d/%d" % [hp, maximum]
	_gold.present(Visual.visual_gold(player, pending))
	_show_stat(player, "attack", derived.attack, pending, _attack)
	_show_stat(player, "defense", derived.defense, pending, _defense)
	var movement := Vector2i(derived.movementDiceCount, derived.movementSides)
	_movement.present(0, movement, "移动骰 %s" % Combat.dice(movement))
	_show_blessings(player, derived.blessingCapacity, pending)


func _show_inventory(player: Dictionary, mine: bool, pending: Array) -> void:
	var selection := inventory.show_items(_state, _player_id, _viewer, pending, _selected_id, _playback.is_playing())
	if selection.is_empty():
		_selected_id = ""
		_show_details({})
	elif selection.scroll and mine:
		_show_scroll(selection.info)
	else:
		_show_details(selection.info)
	trade.visible = not mine and _state.activePlayerId == _viewer and _state.phase.kind in ["awaitingRoll", "turnComplete"]
	if trade.visible:
		var reason := Trading.start_error(_state, _viewer, _player_id)
		if _playback.is_playing():
			reason = "等待演出结束"
		trade.disabled = not reason.is_empty()
		trade.text = reason if trade.disabled else "发起交易"
		trade.tooltip_text = "向%s报价或赠送物品" % player.name
		if trade.disabled:
			trade.tooltip_text = reason
		elif not selection.is_empty():
			trade.tooltip_text = "临时卷轴不能交易，可另选资源" if selection.get("temporary", false) else "将选中物品放入希望获得的一栏"
		trade.accessibility_description = trade.tooltip_text


func _show_stat(player: Dictionary, role: String, value: int, pending: Array, attribute: Attribute) -> void:
	var stat := Combat.traveler(player, role, value, pending, _playback.lingering_battle)
	attribute.present(stat.value, stat.spec, stat.hint)


func _show_portrait(texture: Texture2D, edge: Color, location: String) -> void:
	portrait.texture = texture
	%Landscape.texture = Scenery.LANDSCAPES.get(_region_id, Scenery.LANDSCAPES.foothill)
	var frame: PanelContainer = %PortraitFrame
	var border := frame.get_theme_stylebox("panel") as StyleBoxFlat
	if border == null or border.border_color != edge:
		frame.add_theme_stylebox_override("panel", Palette.flat_box(Palette.FIELD_BG, edge, 2, 2))
	%Location.text = location
	%Badge.reset_size()
	_resize_landscape()


func _resize_landscape() -> void:
	if portrait.texture == null:
		return
	var canvas: Vector2 = %Center.size
	var native := portrait.texture.get_size()
	# 旅者图顶部自带留白。将脚底对齐平台，不裁掉斗篷。
	portrait.size = native * 2
	var bottom := floorf((canvas.y + portrait.size.y) * 0.5)
	portrait.position = Vector2(floorf((canvas.x - portrait.size.x) * 0.5), bottom - portrait.size.y)
	%Landscape.material.set_shader_parameter("canvas_size", canvas)
	%Landscape.material.set_shader_parameter("platform_y", bottom - 24)
	%Center.queue_redraw()


func _draw_portrait_shadow() -> void:
	if portrait.texture == null:
		return
	var center: Control = %Center
	var radius := clampi(portrait.texture.get_width() / 2, 10, 60)
	var x := floori(center.size.x * 0.5)
	var y := int(portrait.get_rect().end.y) - 6
	center.draw_rect(Rect2i(x - radius, y, radius * 2, 5), Palette.LOBBY_SHADOW)
	center.draw_rect(Rect2i(x - radius + 6, y + 5, radius * 2 - 12, 2), Palette.LOBBY_SHADOW)


func _show_blessings(player: Dictionary, capacity: int, pending: Array) -> void:
	var kinds := []
	for item: Dictionary in player.blessings:
		if Visual.is_revealed(item.instanceId, pending):
			kinds.append(item.kind)
	%BlessingHeading.text = "赐福 · %d/%d" % [kinds.size(), capacity]
	var extra := Blessings.attack_dice_bonus(player, Rules.load_rules()) if "scrollArsenal" in kinds else 0
	var slots := [kinds, capacity, extra]
	if _blessing_slots == slots:
		return
	_blessing_slots = slots
	_clear_entries(%Blessings)
	for kind: String in kinds:
		var info := Catalog.blessing_info(kind)
		var frame := PanelContainer.new()
		frame.add_theme_stylebox_override("panel", Palette.flat_box(Palette.WOOD_GROUND, Palette.WOOD_LINE, 1, 6))
		%Blessings.add_child(frame)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		frame.add_child(row)
		row.add_child(Sprites.icon(Sprites.reward_icon(kind)))
		var copy := VBoxContainer.new()
		copy.alignment = BoxContainer.ALIGNMENT_CENTER
		copy.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(copy)
		var heading: String = info.name
		if kind == "scrollArsenal":
			heading += " · 攻击骰 +%d 颗" % extra
		_add_label(copy, heading, Palette.HEALING)
		_add_label(copy, info.description, Palette.TEXT)
	if capacity > kinds.size() or kinds.is_empty():
		_add_label(%Blessings, "空赐福槽 · %d" % (capacity - kinds.size()) if capacity > kinds.size() else "暂无赐福槽", Palette.MUTED)


func _select_item(id: String) -> void:
	_selected_id = "" if _selected_id == id else id
	%DetailScroll.scroll_vertical = 0
	_show_resources()


func _show_details(info: Dictionary) -> void:
	_map_use = null
	_scroll_controls(false, "")
	if info.is_empty():
		%DetailTitle.text = "物品详情"
		%DetailType.text = ""
		%DetailType.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		details.text = "选择装备或卷轴查看效果。"
	else:
		_item_text(info)


func _item_text(info: Dictionary) -> void:
	%DetailTitle.text = info.name
	%DetailType.text = "%s · %s" % [Inventory.category_label(info), info.rarity]
	var rim: Color = Palette.RARITY_LINE[info.rarity]
	var tag := Palette.flat_box(Palette.WOOD_INSET, rim, 1, 2)
	tag.content_margin_left = 6
	tag.content_margin_right = 6
	%DetailType.add_theme_stylebox_override("normal", tag)
	%DetailType.add_theme_color_override("font_color", rim)
	details.text = Catalog.detail_text(info)


func _show_scroll(info: Dictionary) -> void:
	_item_text(info)
	var reason := MapUse.disabled_reason(_state, _viewer, _selected_id, info, _playback.is_playing())
	_map_use = MapUse.new(_selected_id, info)
	_scroll_controls(true, reason, info.get("keywords", []).size() + info.get("terms", []).size() > 1)
	use_card.text = "地图选点" if _map_use.mode == MapUse.Mode.PICK_TILE else "立即使用"


func _scroll_controls(selected: bool, reason: String, long_rules := false) -> void:
	# 多条规则的长说明需要额外空间，将操作并入标题，保持手牌位置不动。
	var host: Container = %Caption if selected and long_rules else %Detail
	if %Actions.get_parent() != host:
		%Actions.reparent(host, false)
	%Actions.visible = selected
	use_card.visible = selected
	use_card.disabled = not selected or not reason.is_empty()
	%Reason.text = reason
	%Reason.visible = not reason.is_empty()


func _tile_at(position_id: int) -> Dictionary:
	for tile: Dictionary in _state.get("map", {}).get("tiles", []):
		if int(tile.id) == position_id:
			return tile
	return {}


func _region(position_id := -1) -> Dictionary:
	for region: Dictionary in _state.get("map", {}).get("regions", []):
		if region.id == _region_id:
			return region
		if _region_id.is_empty() and region.startIndex <= position_id and position_id <= region.endIndex:
			return region
	return {}


func _use_selected() -> void:
	if _map_use == null or not use_card.is_visible_in_tree() or use_card.disabled or _player_id != _viewer:
		return
	if _map_use.mode == MapUse.Mode.PICK_TILE:
		destination_requested.emit(_selected_id)
		return
	var action := _map_use.action
	if _map_use.is_movement:
		close_requested.emit()
	action_requested.emit(action)


func _show_enemy() -> void:
	var region := _region()
	var view := Combat.enemy_page(_page, _enemy_id, _enemy_info, _state.players, _viewer, region, _playback)
	var enemy := view.stats
	var boss := view.boss
	title.text = enemy.get("name", "对手")
	kicker.text = "精英敌人" if enemy.get("tier") == "elite" else "山路敌人"
	if boss:
		kicker.text = "首领情报"
	kicker.add_theme_color_override("font_color", Color("ffc6b8") if boss else Palette.MUTED_COOL)
	%Context.text = "战斗中" if boss and view.fighting else region.get("name", "山路遭遇")
	if boss and view.fighting:
		var live_box := Palette.flat_box(Palette.BOSS_CRIMSON, Palette.BOSS_CRIMSON_RIM, 1, 3)
		live_box.content_margin_left = 8
		live_box.content_margin_right = 8
		%Context.add_theme_stylebox_override("normal", live_box)
		%Context.add_theme_color_override("font_color", Palette.DANGER)
	else:
		var ctx_box := Palette.nameplate_box(3)
		ctx_box.content_margin_left = 8
		ctx_box.content_margin_right = 8
		%Context.add_theme_stylebox_override("normal", ctx_box)
		%Context.add_theme_color_override("font_color", Palette.TEXT)
	%Context.tooltip_text = ""
	%Emblem.texture = Sprites.scaled("crown" if boss else "sword", 24)
	var edge: Color = Palette.REGION_PALETTES.get(_region_id, Palette.REGION_PALETTES.foothill)[2]
	_show_portrait(Sprites.boss(_enemy_id) if boss else Sprites.enemy_portrait(_enemy_id), edge, region.get("name", "山路遭遇"))
	%Badge.visible = boss
	_stats.present(enemy, boss, view.marks, _enemy_id)
	if _entry_key == view.key:
		return
	_entry_key = view.key
	_show_abilities(view, region)


func _show_abilities(view: Combat.EnemyPage, region: Dictionary) -> void:
	var affix := view.affix
	_clear_entries(%EnemyEntries)
	%Threat.hide()
	if view.gate:
		_add_entry(%EnemyEntries, "挑战条件", view.conditions, Palette.GOLD, Sprites.scaled("key", 12))
	if not affix.is_empty():
		_add_label(%EnemyEntries, "精英词条", Palette.GOLD)
		var icon := Sprites.affix_icon(view.affix_icon)
		_add_entry(%EnemyEntries, "%s · %s" % [affix.name, affix.rarity], Catalog.detail_text(affix), Palette.RARITY_LINE[affix.rarity], icon, true)
	if view.fighting and view.boss:
		_boss_skills(view)
		return
	var abilities: Array = view.stats.get("abilities", [])
	if abilities.is_empty():
		_add_label(%EnemyEntries, "无特殊能力", Palette.MUTED)
	else:
		_add_label(%EnemyEntries, "特殊能力", Palette.GOLD)
		for ability: Dictionary in abilities:
			_add_entry(%EnemyEntries, ability.name, Catalog.detail_text(ability), Palette.TEXT)
	if view.gate:
		var victory := "首位登顶者夺冠，所有人登顶后结算。" if region.id == "summit" else "胜利后进入下一阶段。"
		var percent := Combat.Values.number(100.0 / Rules.load_rules().limits.defeatDivisor)
		var defeat := "战败后恢复至生命上限的 %s%%（向上取整），返回本阶段营地。" % percent
		if view.revive:
			defeat = "战败后因「不屈意志」原地满血复活，自己的回合内可反复挑战。"
		_add_entry(%EnemyEntries, "挑战结果", victory + "主动撤退时留在原格，生命不变。" + defeat, Palette.ENEMY_NAME)


func _warning(timing: String, skill: String, explanation: String, symbol: Texture2D) -> void:
	%Threat.show()
	%Timing.text = timing
	%Timing.add_theme_color_override("font_color", Palette.DANGER)
	%Symbol.texture = symbol
	%Skill.text = skill
	%Warning.text = explanation.get_slice("\n", 0)
	%Estimate.text = explanation.get_slice("\n", 1) if explanation.contains("\n") else ""
	%Estimate.visible = not %Estimate.text.is_empty()


func _boss_skills(view: Combat.EnemyPage) -> void:
	_add_label(%EnemyEntries, "阶段能力", Palette.GOLD)
	var skills := Combat.BossSkills.new(_enemy_id, view.stats, view.hero_id == _viewer, view.frost)
	var warning := skills.warning
	if not warning.is_empty():
		_warning(warning.timing, warning.skill, warning.explanation, Sprites.scroll_art(warning.icon, "attack"))
	for row: Dictionary in skills.phases:
		_phase(row.trigger, row.skill, row.effect, row.active, row.inactive, Palette.DANGER if row.danger else Palette.GOLD_BRIGHT)
	if skills.phases.is_empty():
		for ability: Dictionary in view.stats.abilities:
			_add_entry(%EnemyEntries, ability.name, Catalog.detail_text(ability), Palette.TEXT)


func _phase(trigger: String, skill: String, effect: String, active: bool, inactive: String, accent: Color) -> void:
	var tint := accent if active else Palette.MUTED_COOL
	var danger := active and accent == Palette.DANGER
	var card := PanelContainer.new()
	var card_bg := Color("30141c") if danger else (Color("282019") if active else Palette.STONE_GROUND)
	var card_rim := Palette.BOSS_CRIMSON_RIM if danger else (Palette.GOLD if active else Palette.STONE_LINE)
	card.add_theme_stylebox_override("panel", Palette.flat_box(card_bg, card_rim, 2 if active else 1, 8))
	%EnemyEntries.add_child(card)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	card.add_child(line)
	var seal := PanelContainer.new()
	seal.custom_minimum_size = Vector2(78, 44)
	seal.size_flags_vertical = SIZE_SHRINK_CENTER
	seal.add_theme_stylebox_override("panel", Palette.flat_box(card_bg.darkened(0.22), card_rim, 1, 4))
	line.add_child(seal)
	var seal_box := VBoxContainer.new()
	seal_box.alignment = BoxContainer.ALIGNMENT_CENTER
	seal_box.add_theme_constant_override("separation", 2)
	seal.add_child(seal_box)
	var mark := Label.new()
	mark.text = trigger
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.add_theme_color_override("font_color", tint)
	seal_box.add_child(mark)
	var gem := Label.new()
	gem.text = "◆"
	gem.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gem.add_theme_color_override("font_color", tint)
	seal_box.add_child(gem)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 4)
	line.add_child(copy)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 6)
	copy.add_child(heading)
	_add_label(heading, skill, tint)
	var status := Label.new()
	status.text = "生效中" if active else inactive
	var badge_bg := Color("561c22") if danger else (Color("4c3718") if active else Palette.STONE_INSET)
	var badge_box := Palette.flat_box(badge_bg, card_rim, 1, 2)
	badge_box.content_margin_left = 6
	badge_box.content_margin_right = 6
	status.add_theme_stylebox_override("normal", badge_box)
	status.add_theme_color_override("font_color", tint)
	heading.add_child(status)
	_add_label(copy, effect, Palette.TEXT if active else Palette.MUTED_COOL)


static func _clear_entries(list: VBoxContainer) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()


static func _add_label(parent: Container, caption: String, tint: Color) -> void:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)


static func _add_entry(list: VBoxContainer, heading: String, effect: String, edge: Color, icon: Texture2D = null, outlined := false) -> void:
	var frame := PanelContainer.new()
	var fill := Palette.STONE_GROUND.lerp(edge, 0.14 if outlined else 0.04)
	var style := Palette.flat_box(fill, edge, Palette.UNIT if outlined else 1, 8)
	style.border_width_left = Palette.UNIT + 1 if outlined else Palette.UNIT
	frame.add_theme_stylebox_override("panel", style)
	frame.draw.connect(func() -> void:
		frame.draw_rect(Rect2(4, 3, maxf(0.0, frame.size.x - 8), 2), Color(edge, 0.22)))
	list.add_child(frame)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 3)
	frame.add_child(content)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	content.add_child(row)
	if icon != null:
		row.add_child(Sprites.icon(icon))
	_add_label(row, heading, edge)
	_add_label(content, effect, Palette.TEXT)
