extends RefCounted

## 播放器仍挂在场景树中。这里只管理播放与静音，不读写玩家配置。
const Deal = preload("res://scripts/client/ui/effects/opening_deal.gd")
const EventAudio = preload("res://scripts/client/audio/event_audio.gd")
const LoopAudio = preload("res://scripts/client/audio/loop_audio.gd")
const BattleMusic = preload("res://scripts/client/audio/battle_music.gd")
const Board = preload("res://scripts/client/ui/board/mountain_board.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Battle = preload("res://scripts/client/ui/battle/battle_panel.gd")

var _playback: Playback
var _board: Board
var _battle: Battle
var event_audio := EventAudio.new()
var preview := AudioStreamPlayer.new()
var _focused := true
var _mute_unfocused := false
var _master_silent := false
var battle_music := BattleMusic.new()
var map_music: Dictionary[String, LoopAudio] = {
	"foothill": LoopAudio.new(preload("res://assets/audio/foothill.tres"), &"Music", 0.22),
	"mountainside": LoopAudio.new(preload("res://assets/audio/mountainside.tres"), &"Music", 0.22),
	"summit": LoopAudio.new(preload("res://assets/audio/summit.tres"), &"Music", 0.22),
}
var lobby_music := LoopAudio.new(preload("res://assets/audio/lobby.ogg"), &"Music", 0.22, 0.85)
var campfire := LoopAudio.new(preload("res://assets/audio/campfire.ogg"), &"SFX", 0.16, 0.2)


func attach(parent: Node, playback: Playback, board: Board, battle: Battle, deal: Deal) -> void:
	_playback = playback
	_board = board
	_battle = battle
	parent.add_child(event_audio)
	playback.queue.event_completed.connect(event_audio.beats.completed)
	deal.launched.connect(func(index: int) -> void:
		event_audio.deal_step(_playback.queue.current_event().id, index))
	deal.revealed.connect(func(index: int, rarity: String) -> void:
		event_audio.deal_step(_playback.queue.current_event().id, index, rarity))
	deal.finished.connect(event_audio.finish_deal)
	preview.stream = EventAudio.LAND
	preview.bus = &"SFX"
	parent.add_child(preview)
	var window := parent.get_window()
	_focused = window.has_focus()
	window.focus_exited.connect(_focus_changed.bind(false))
	window.focus_entered.connect(_focus_changed.bind(true))
	parent.add_child(battle_music)
	for track: LoopAudio in map_music.values():
		parent.add_child(track)
	parent.add_child(lobby_music)
	parent.add_child(campfire)


func apply_mute(muted: bool, music_muted: bool) -> void:
	for track: LoopAudio in map_music.values():
		track.muted = music_muted
	lobby_music.muted = music_muted
	battle_music.muted = music_muted
	campfire.muted = muted
	event_audio.muted = muted


## 总线调节保留各播放器的混音和淡入淡出。失焦只临时静音，不覆盖玩家选择。
func apply_settings(settings: Dictionary) -> void:
	_mute_unfocused = settings.mute_unfocused
	_master_silent = settings.master == 0
	_focus_changed(_focused)
	for bus: String in ["Master", "Music", "SFX"]:
		var level: int = settings[bus.to_lower()]
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), linear_to_db(maxi(1, level) / 100.0))
	if settings.muted or _master_silent:
		preview.stop()
	apply_mute(settings.muted, settings.music_muted)


func _focus_changed(focused: bool) -> void:
	_focused = focused
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), _master_silent or (_mute_unfocused and not focused))


## 大厅和等候室共用两条音轨，建房、入座和重复广播不重新起播。
func present_lobby(active: bool) -> void:
	lobby_music.present(active)
	campfire.present(active)


func present_music(local_duo: bool, state: Dictionary, resumed: bool) -> void:
	var region := ""
	# 旁观别人的战斗时继续播放本席地图曲。
	var fighting := _battle.visible and not _battle.viewer_side.is_empty()
	battle_music.sync(_playback, fighting, int(state.get("turn", 0)), resumed)
	if not fighting and state.phase.kind != "gameOver":
		# 跨区移动落地前保留现状，首领战结束后不短暂恢复旧地区的曲子。
		if _playback.waiting_for_landing():
			return
		region = _board.music_region(local_duo)
	for id: String in map_music:
		map_music[id].present(id == region)


func present_event(viewer: String) -> void:
	event_audio.beats.present(_playback.queue, viewer, _battle.viewer_side, _board.movement_steps())


func reset_music(keep_board: bool, keep_event: bool) -> void:
	if not keep_event:
		battle_music.reset()
	if not keep_board:
		for track: LoopAudio in map_music.values():
			track.reset()
