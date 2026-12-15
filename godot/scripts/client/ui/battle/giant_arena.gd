extends RefCounted

## 共享同一条崖沿、落脚线和两者之间的结算区，所有坐标均相对于 Field。
const PORTRAITS := {
	"frostFang": preload("res://assets/battle/giants/frostFang.png"),
	"dragon": preload("res://assets/battle/giants/dragon.png"),
}
const FLOORS := {
	"frostFang": preload("res://assets/battle/giants/ice_shelf.png"),
	"dragon": preload("res://assets/battle/giants/cloud_altar.png"),
}
const BACK := preload("res://assets/battle/giants/traveler_back.png")
const DRAGON_BODY := preload("res://assets/battle/giants/dragon_body.png")
const DRAGON_CLAW := preload("res://assets/battle/giants/dragon_claw.png")
const DIE_SIZE := 12
## 只替换兜帽与披风的三档蓝色，皮带、靴子、金属和轮廓共用底图。
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const CLOTH := [
	[Color("70313a"), Color("e46742"), Color("ffb774")],
	[Color("184770"), Color("3391c3"), Color("8ae9ed")],
	[Color("364a3d"), Color("8fc58a"), Color("c5efa3")],
	[Color("683687"), Color("bb76df"), Color("f1c3ff")],
]
static var _traveler_textures: Dictionary[int, Texture2D] = {}


static func unit(field: Vector2) -> int:
	return clampi(floori(minf(field.x / 392, field.y / 178)), 2, 4)


static func edge(field: Vector2) -> float:
	# 爪尖略低于冰沿。长画布也要裁去上缘，避免首领漂在半空。
	return minf(floorf(field.y * 0.40), unit(field) * 90.0)


static func altar(field: Vector2) -> float:
	return edge(field) + unit(field) * 9


static func feet(field: Vector2) -> float:
	return floorf(field.y - 27.0)


static func midpoint(field: Vector2) -> float:
	var chin := edge(field) + 5 * unit(field)
	var hood := feet(field) - BACK.get_height() * unit(field)
	return floorf((chin + hood) * 0.5)


static func dice_offset(field: Vector2) -> float:
	return clampf(floorf((midpoint(field) - edge(field) - unit(field) * 5) * 0.58), 27, 60)


static func traveler(color: Color) -> Texture2D:
	var seat := maxi(0, Palette.SEAT_COLORS.find(color))
	if not _traveler_textures.has(seat):
		# 无窗口渲染器会复用同一个 Image，换色只能修改副本。
		var image := BACK.get_image().duplicate() as Image
		for y in image.get_height():
			for x in image.get_width():
				var c := image.get_pixel(x, y)
				if c.a > 0.0 and c.g8 - c.r8 > 12 and c.b8 - c.r8 > 36:
					var shade := 2 if c.g8 > 190 else (1 if c.g8 > 94 else 0)
					image.set_pixel(x, y, CLOTH[seat][shade])
		_traveler_textures[seat] = ImageTexture.create_from_image(image)
	return _traveler_textures[seat]
