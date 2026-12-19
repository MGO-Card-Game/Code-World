extends RefCounted

## Transport-independent frame format. Peer handles and verified member IDs
## belong to the transport. They are never accepted from a game action.
const VERSION := 1
const MAX_REQUEST_BYTES := 64 * 1024
const VIEW_FIELDS := [
	"players", "turnOrder", "unavailablePlayerIds", "activePlayerId", "startingPlayerId",
	"turn", "phase", "lastMovementRoll", "movementOrigin", "message", "history", "lastEvents",
	"playerDerived", "viewerPlayableScrollIds", "battleEnemy", "pvpPenaltyAmounts",
	"canOpenBossGate", "canUseCampShop", "bossGateKeyPrice", "casinoSpinPrice",
]
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Game = preload("res://scripts/shared/session/local_game.gd")

static var _content := ""


static func versions() -> Dictionary:
	if _content.is_empty():
		var hashes := PackedStringArray()
		for path: String in [Rules.PATH, Catalog.CATALOG_PATH]:
			var content := FileAccess.get_file_as_string(path)
			if content.is_empty():
				return {}
			hashes.append(content.replace("\r\n", "\n").sha256_text())
		_content = "".join(hashes).sha256_text()
	return {"protocol": VERSION, "content": _content}


static func version_error(remote: Dictionary) -> String:
	var local := versions()
	if local.is_empty(): return "无法读取本机规则或内容目录"
	if remote.get("protocol") != VERSION: return "联机协议版本不同，请使用相同版本的游戏"
	if remote.get("content") != local.content: return "地图或规则版本不同，请更新游戏内容"
	return ""


static func encode(message: Dictionary) -> PackedByteArray:
	return JSON.stringify(message, "", false, true).to_utf8_buffer()


## Keep the original bytes until acknowledged. A later view may belong to
## another turn, game or decision even when the same button is still enabled.
static func request(room: Dictionary, action: Dictionary) -> PackedByteArray:
	return encode({"gameId": room.gameId, "revision": room.revision,
		"requestId": room.nextRequestId, "action": action})


static func _integer(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= 0 \
		and value <= 9007199254740991 and value == floor(value)


static func decode_request(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty() or bytes.size() > MAX_REQUEST_BYTES:
		return {}
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or json.data is not Dictionary:
		return {}
	var frame: Dictionary = json.data
	if frame.size() != 4 or frame.get("gameId") is not String or not _integer(frame.get("revision")) \
			or not _integer(frame.get("requestId")) or frame.requestId < 1 or frame.get("action") is not Dictionary:
		return {}
	var action: Dictionary = frame.action
	if action.get("type") is not String:
		return {}
	# Only JSON primitives belonging to GameAction may reach the reducer.
	# In particular, no client-supplied seed, seat, snapshot or editor command.
	for key: String in action:
		var value: Variant = action[key]
		match key:
			"type", "instanceId", "opponentId", "targetId", "side", "intent", "replaceInstanceId", \
			"option", "choice", "resourceType", "item", "operation", "equipmentId", "scrollId":
				if value is not String or value.length() > 128: return {}
			"distance", "targetPosition", "gold", "offerId":
				if not _integer(value): return {}
			"accept", "challenge", "replace":
				if value is not bool: return {}
			"instanceIds", "scrollInstanceIds", "equipmentInstanceIds":
				if value is not Array: return {}
				for id: Variant in value:
					if id is not String or id.length() > 128: return {}
			_: return {}
	return frame


## Always start with an isolated seat view, even for the owner's screen.
static func public_state(game: Game, viewer: String, include_events: bool) -> Dictionary:
	var view := game.view_for(viewer)
	if view.is_empty(): return {}
	var result := {}
	for key: String in VIEW_FIELDS:
		if view.has(key):
			result[key] = view[key]
	result.map = {"columns": view.map.columns, "regions": view.map.regions, "tiles": view.map.tiles}
	if not include_events:
		result.lastEvents = []
	# Face-down cards need UI keys, but sales and transfers must not let a
	# third party track a particular card between inventories.
	var backs := {}
	for player: Dictionary in result.players.values():
		if player.id != viewer:
			for index in player.scrolls.size():
				var card: Dictionary = player.scrolls[index]
				var key := "back-%s-%d" % [player.id, index]
				backs[card.instanceId] = key
				player.scrolls[index] = {"hidden": true, "instanceId": key}
	var phase: Dictionary = result.phase
	if phase.kind == "tradeConfirmation" and viewer not in [phase.trade.aPlayerId, phase.trade.bPlayerId]:
		for offer: Dictionary in [phase.trade.offerA, phase.trade.offerB]:
			for index in offer.scrolls.size():
				offer.scrolls[index] = {"hidden": true, "instanceId": "offer-%d" % index}
	if phase.kind == "mapEventNotice" and phase.notice.playerId != viewer:
		phase.notice.erase("resume")
	if phase.kind == "equipmentChoice" and phase.choice.playerId != viewer:
		phase.choice.erase("resume")
	if phase.kind == "scrollDiscardChoice" and phase.choice.targetPlayerId != viewer \
			or phase.kind == "mapEventScrollChoice" and phase.choice.playerId != viewer:
		phase.choice.candidateIds = []
	for event: Dictionary in result.lastEvents:
		if event.type in ["scrollGranted", "scrollTransferred"] and not event.has("kind"):
			event.instanceId = backs.get(event.instanceId, "event-%d" % event.id)
	return result
