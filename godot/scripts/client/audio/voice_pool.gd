extends Node

## 固定声部，不为连续动作创建临时节点。只抢占同级或更低优先级的旧声。
signal started(event_id: int, cue: StringName, step: int, voice: AudioStreamPlayer)

const CAPACITY := 6
enum Priority { UI, DETAIL, CAST, RESULT, CONTACT }

class Voice extends AudioStreamPlayer:
	var event_id := -1
	var cue := &""
	var step := 0
	var priority := 0
	var sequence := 0

var voices: Array[Voice] = []
var latest: Voice
var _sequence := 0
var muted := false:
	set(value):
		muted = value
		if value:
			stop_all()
var paused := false:
	set(value):
		paused = value
		# 暂停只冻结对局演出，菜单内的本地确认仍可播放。
		for voice: Voice in voices:
			if voice.priority != Priority.UI and voice.has_stream_playback():
				voice.stream_paused = value


func _ready() -> void:
	for i in CAPACITY:
		var voice := Voice.new()
		voice.bus = &"SFX"
		voices.append(voice)
		add_child(voice)


func playing() -> bool:
	for voice: Voice in voices:
		if voice.playing:
			return true
	return false


func stop_all() -> void:
	for voice: Voice in voices:
		voice.stop()
		voice.stream_paused = false
	latest = null


func stop_cue(cue: StringName) -> void:
	for voice: Voice in voices:
		if voice.cue == cue:
			voice.stop()


func play_cue(event_id: int, cue: StringName, step: int, stream: AudioStream, priority: int,
		gain_db: float, pitch := 1.0, limit := CAPACITY) -> void:
	if muted or (paused and priority != Priority.UI) or stream == null:
		return
	var voice := _allocate(cue, priority, limit)
	if voice == null:
		return
	voice.stop()
	voice.stream_paused = false
	voice.stream = stream
	voice.volume_db = gain_db
	voice.pitch_scale = pitch
	voice.event_id = event_id
	voice.cue = cue
	voice.step = step
	voice.priority = priority
	_sequence += 1
	voice.sequence = _sequence
	voice.play()
	latest = voice
	started.emit(event_id, cue, step, voice)


func _allocate(cue: StringName, priority: int, limit: int) -> Voice:
	var free: Voice
	var oldest: Voice
	var replace: Voice
	var count := 0
	for voice: Voice in voices:
		if not voice.playing:
			if free == null:
				free = voice
			continue
		if voice.cue == cue:
			count += 1
			if oldest == null or voice.sequence < oldest.sequence:
				oldest = voice
		if voice.priority <= priority and (replace == null or voice.priority < replace.priority
				or (voice.priority == replace.priority and voice.sequence < replace.sequence)):
			replace = voice
	if count >= limit:
		return oldest
	return free if free != null else replace
