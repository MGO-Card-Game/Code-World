extends RefCounted

const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")

## 原稿逐行从左到右。每组单独排版，顺序不依赖内容目录或商栈抽取顺序。
const SHEETS := {
	"armsA": [
		"sword", "militiaSabre", "monsterHunterBlade", "oldKnightSword",
		"blackIronGreatsword", "coldIronSpear", "formationBreakerAxe", "momentumHammer",
		"sigilCarversKnife", "rendingAxe", "twinRapier", "whetstoneDagger",
	],
	"armsB": [
		"dawnHalberd", "echoBlade", "oniBlade", "shadowlessSword",
		"starbreakerSword", "throneBreaker", "frayedBracers", "scavengersSatchel",
		"brassCompass", "huntersPointer", "crackedDieFace", "blankTalisman",
	],
	"armorA": [
		"ashenIronCuirass", "blacksmithsApron", "borderLeather", "ironRimShield",
		"shield", "crackedBulwark", "heavyBulwark", "towerShield",
		"namelessKnightArmor", "stoneheartArmor", "turtleShell", "wornIronArmor",
	],
	"armorB": [
		"bloodthirstyBattleplate", "dragonHeart", "duskBellPlate", "oathkeeperCloak",
		"parryShield", "slimeSuit", "waningMoonCuirass", "warcasterPauldron",
		"steadfastCloak", "ultimateWall", "undyingKingPlate", "charm",
	],
	"shoes": [
		"oldLeatherBoots", "headwindBoots", "houndstepBoots", "lynxBoots",
		"travelerBoots", "veteransMarchBoots", "windboundWraps", "gamekeepersBoots",
		"postRoadBoots", "runnersBoots", "stormstepBoots", "sunchaserBoots",
	],
	"trinkets": [
		"blackSunShard", "bloodOathRing", "engravedArmlet",
		"fateCoin", "fateCrown", "inkBambooBracelet",
		"lureHorn", "reverseHourglass", "warDrumEarring",
	],
	"provisions": [
		"attack", "defense", "maxHp",
		"mystery", "healing", "purse",
	],
	"trailGear": [
		"scoutShortbow", "shieldbreakerMace", "wickerVest", "spikedPauldron",
		"riposteKiteShield", "vanguardBoots", "iceClawBoots", "rangerBoots",
		"wolfFangPendant", "herbPouch", "resonanceBell", "twinJadePendant",
	],
	"summitGear": ["dragonFang", "galeBlade", "luckyCloak", "stoneRing"],
}
const PORTRAITS := ["foothill", "mountainside", "summit", "camp"]
const SCENES := {"foothill":"forest", "mountainside":"snow_market", "summit":"observatory", "camp":"campsite"}
const FOLDER := "res://assets/shop/"
## 经营场景按所在格的地区整套选取。SCENES 继续保留旅商背景和原分栏插图。
const MARKETS := {
	"foothill": {
		"room": preload("res://assets/shop/forest_counter.png"),
		"displays": preload("res://assets/shop/displays.png"),
		"nav": preload("res://assets/shop/forest_nav.png"),
		"paper": Color("ffe6a9"), "rim": Color("a96629"), "ink": Color("421e12"),
	},
	"mountainside": {
		"room": preload("res://assets/shop/cloud_counter.png"),
		"displays": preload("res://assets/shop/cloud_displays.png"),
		"nav": preload("res://assets/shop/cloud_nav.png"),
		"paper": Color("f0e6cd"), "rim": Color("668d9e"), "ink": Color("152835"),
	},
	"summit": {
		"room": preload("res://assets/shop/star_counter.png"),
		"displays": preload("res://assets/shop/star_displays.png"),
		"nav": preload("res://assets/shop/star_nav.png"),
		"paper": Color("e5dafb"), "rim": Color("b48948"), "ink": Color("29143c"),
	},
}
const UNIQUE_ICONS := {
	"kingsRing": preload("res://assets/shop/kings_ring.png"),
	"oniBladeAwakened": preload("res://assets/shop/oni_blade_awakened.png"),
	"luckySpear": preload("res://assets/shop/lucky_spear.png"),
	"longinusSpear": preload("res://assets/shop/longinus_spear.png"),
	"softArmor": preload("res://assets/shop/soft_armor.png"),
}
const ICON_SIZE := 32
const ATLAS_COLUMNS := 10
static var _tiles := {}


static func portrait(id: String) -> Texture2D:
	var path := FOLDER + ("snow_trader" if id == "mountainside" else id) + ".png"
	return load(path) if id in PORTRAITS and ResourceLoader.exists(path) else null


static func region(board: Dictionary, index: int) -> String:
	var tiles: Array = board.get("tiles", [])
	var id: String = tiles[index].get("region", "") if index >= 0 and index < tiles.size() else ""
	return id if MARKETS.has(id) else "foothill"


static func backdrop(id: String) -> Texture2D:
	var path: String = FOLDER + SCENES.get(id, "") + ".png"
	return load(path) if SCENES.has(id) and ResourceLoader.exists(path) else null


static func icon(kind: String) -> Texture2D:
	if _tiles.is_empty() and ResourceLoader.exists(FOLDER + "items.png"):
		var atlas: Texture2D = load(FOLDER + "items.png")
		for sheet: Array in SHEETS.values():
			for item: String in sheet:
				var i := _tiles.size()
				var tile := AtlasTexture.new()
				tile.atlas = atlas
				tile.filter_clip = true
				tile.region = Rect2i(i % ATLAS_COLUMNS * ICON_SIZE, i / ATLAS_COLUMNS * ICON_SIZE, ICON_SIZE, ICON_SIZE)
				_tiles[item] = tile
		# 独立图标最后登记，避免改变图集中其他物品的位置。
		_tiles.merge(UNIQUE_ICONS)
	return _tiles.get(kind)


static func equipment_icon(kind: String) -> Texture2D:
	var art := icon(kind)
	return art if art != null else Sprites.equipment_icon(Catalog.equipment_info(kind).get("category", ""))
