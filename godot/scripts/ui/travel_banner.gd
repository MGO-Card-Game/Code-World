extends PanelContainer

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Face = preload("res://scripts/ui/roll_face.gd")

const TERRAIN := {"start": "营地", "gate": "守关门", "battle": "战斗格", "elite": "精英格",
	"treasure": "宝箱格", "event": "事件格", "shop": "商店", "spring": "泉水", "blessing": "赐福格",
	"tunnel": "地道", "boss": "首领格"}

var die := Face.new()
var title := Label.new()
var route := Label.new()


func _init() -> void:
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	z_index = 3
	add_theme_stylebox_override("panel", Palette.pixel_box(Palette.SURFACE_RAISED_BG, Palette.GOLD, 12))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	row.add_child(die)
	var lines := VBoxContainer.new()
	row.add_child(lines)
	title.add_theme_color_override("font_color", Palette.GOLD_BRIGHT)
	title.add_theme_font_size_override("font_size", Palette.FONT_SIZE_TITLE)
	Palette.apply_text_shadow(title, 2)
	lines.add_child(title)
	lines.add_child(route)
	hide()


func show_roll(event: Dictionary, player_name: String, progress: float) -> void:
	show()
	die.show()
	var dice: Array = event.get("dice", [])
	var value := int(event.get("value", 0))
	die.present(value if dice.is_empty() else int(dice[0]), int(event.get("sides", 6)), progress)
	title.text = "%s · 移动骰" % player_name
	if progress < Face.LAND_AT:
		route.text = "掷骰中…"
	else:
		var faces := PackedStringArray()
		for face in dice:
			faces.append(str(int(face)))
		route.text = "骰面 %s   ·   移动 %d 格" % [" + ".join(faces), value]


func show_route(player_name: String, action: String, origin: Dictionary, destination: Dictionary, arrived: bool) -> void:
	show()
	die.hide()
	title.text = "%s · %s" % [player_name, "抵达" if arrived else action]
	route.text = "%d %s  →  %d %s" % [int(origin.id), origin.label, int(destination.id), destination.label]
	if arrived:
		var kind: String = destination.get("type", "")
		if TERRAIN.has(kind):
			title.text += " · " + TERRAIN[kind]
