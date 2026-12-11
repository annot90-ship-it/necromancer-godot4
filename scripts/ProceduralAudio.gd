extends Node
class_name ProceduralAudio

const SAMPLE_RATE: int = 22050
const MUSIC_DURATION_SECONDS: int = 24
const SFX_PLAYER_COUNT: int = 6

var music_player: AudioStreamPlayer = null
var sfx_players: Array[AudioStreamPlayer] = []
var sfx_stream_cache: Dictionary = {}
var next_sfx_player: int = 0

var music_volume: float = 0.45
var sfx_volume: float = 0.70
var muted: bool = false

func _ready() -> void:
	_ensure_audio_buses()
	_setup_players()
	_prebuild_common_sfx()
	apply_volumes()
	# All sound effects/music are in-memory WAV resources; no streaming generator is used.
	# No frame callback is needed: music is a looping WAV and effects play on demand.
	set_process(false)

func _ensure_audio_buses() -> void:
	if AudioServer.get_bus_index("Music") == -1:
		var idx: int = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Music")
		AudioServer.set_bus_send(idx, "Master")
	if AudioServer.get_bus_index("SFX") == -1:
		var idx2: int = AudioServer.bus_count
		AudioServer.add_bus(idx2)
		AudioServer.set_bus_name(idx2, "SFX")
		AudioServer.set_bus_send(idx2, "Master")

func _setup_players() -> void:
	music_player = AudioStreamPlayer.new()
	music_player.name = "MusicPlayer"
	music_player.bus = "Music"
	music_player.stream = _build_music_stream()
	add_child(music_player)
	music_player.play()

	for i: int in range(SFX_PLAYER_COUNT):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "SFXPlayer_%d" % i
		player.bus = "SFX"
		add_child(player)
		sfx_players.append(player)

func _build_music_stream() -> AudioStreamWAV:
	var frame_count: int = SAMPLE_RATE * MUSIC_DURATION_SECONDS
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(frame_count * 4)

	var chord_roots: Array[float] = [110.0, 98.0, 87.31, 82.41]
	for frame: int in range(frame_count):
		var time_sec: float = float(frame) / float(SAMPLE_RATE)
		var chord_idx: int = int(time_sec / 6.0) % chord_roots.size()
		var root_hz: float = chord_roots[chord_idx]
		var env: float = 0.65 + 0.35 * sin((time_sec / 6.0) * PI)
		var fade_in: float = minf(1.0, time_sec / 0.18)
		var fade_out: float = minf(1.0, (float(MUSIC_DURATION_SECONDS) - time_sec) / 0.18)
		env *= sin(fade_in * PI * 0.5) * sin(fade_out * PI * 0.5)
		var sample_phase: float = time_sec
		var s1: float = sin(sample_phase * root_hz * TAU) * 0.14
		var s2: float = sin(sample_phase * (root_hz * 1.5) * TAU) * 0.08
		var s3: float = sin(sample_phase * (root_hz * 1.189) * TAU) * 0.06
		var sample: int = roundi(clampf((s1 + s2 + s3) * env * 0.45, -1.0, 1.0) * 32767.0)
		var byte_offset: int = frame * 4
		pcm.encode_s16(byte_offset, sample)
		pcm.encode_s16(byte_offset + 2, sample)

	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = true
	stream.data = pcm
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frame_count
	return stream

func _prebuild_common_sfx() -> void:
	_get_tone_stream(640.0, 480.0, 0.06, 0.15)
	_get_tone_stream(240.0, 560.0, 0.18, 0.22)
	_get_tone_stream(150.0, 290.0, 0.22, 0.20)
	_get_tone_stream(520.0, 880.0, 0.16, 0.20)
	_get_tone_stream(330.0, 660.0, 0.28, 0.24)
	_get_tone_stream(180.0, 105.0, 0.09, 0.20)

func _tone_cache_key(f0: float, f1: float, dur: float, amp: float) -> String:
	return "%d:%d:%d:%d" % [
		roundi(f0 * 10.0),
		roundi(f1 * 10.0),
		roundi(dur * 10000.0),
		roundi(amp * 10000.0)
	]

func _get_tone_stream(f0: float, f1: float, dur: float, amp: float) -> AudioStreamWAV:
	var key: String = _tone_cache_key(f0, f1, dur, amp)
	if sfx_stream_cache.has(key):
		return sfx_stream_cache[key] as AudioStreamWAV

	var frame_count: int = maxi(1, roundi(dur * float(SAMPLE_RATE)))
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(frame_count * 4)
	var phase: float = 0.0
	var step: float = 1.0 / float(SAMPLE_RATE)
	for frame: int in range(frame_count):
		var t: float = float(frame) * step
		var k: float = clampf(t / maxf(0.001, dur), 0.0, 1.0)
		var freq: float = lerpf(f0, f1, k)
		phase += freq * step
		var fade_in: float = sin(minf(1.0, t / 0.012) * PI * 0.5)
		var fade_out: float = sin(minf(1.0, (dur - t) / 0.035) * PI * 0.5)
		var envelope: float = fade_in * fade_out
		var sample: int = roundi(clampf(sin(phase * TAU) * amp * envelope, -1.0, 1.0) * 32767.0)
		var byte_offset: int = frame * 4
		pcm.encode_s16(byte_offset, sample)
		pcm.encode_s16(byte_offset + 2, sample)

	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = true
	stream.data = pcm
	sfx_stream_cache[key] = stream
	return stream

func set_music_volume(val: float) -> void:
	music_volume = clampf(val, 0.0, 1.0)
	apply_volumes()

func set_sfx_volume(val: float) -> void:
	sfx_volume = clampf(val, 0.0, 1.0)
	apply_volumes()

func set_muted(is_muted: bool) -> void:
	muted = is_muted
	apply_volumes()

func apply_volumes() -> void:
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, muted)
	var m_idx: int = AudioServer.get_bus_index("Music")
	if m_idx >= 0:
		AudioServer.set_bus_mute(m_idx, music_volume <= 0.005)
		AudioServer.set_bus_volume_db(m_idx, linear_to_db(maxf(0.001, music_volume)))
	var s_idx: int = AudioServer.get_bus_index("SFX")
	if s_idx >= 0:
		AudioServer.set_bus_mute(s_idx, sfx_volume <= 0.005)
		AudioServer.set_bus_volume_db(s_idx, linear_to_db(maxf(0.001, sfx_volume)))

func play_tone(f0: float, f1: float, dur: float, amp: float = 0.22) -> void:
	if sfx_players.is_empty():
		return
	var stream: AudioStreamWAV = _get_tone_stream(f0, f1, dur, amp)
	var chosen: AudioStreamPlayer = null
	for offset: int in range(sfx_players.size()):
		var idx: int = (next_sfx_player + offset) % sfx_players.size()
		var candidate: AudioStreamPlayer = sfx_players[idx]
		if not candidate.playing:
			chosen = candidate
			next_sfx_player = (idx + 1) % sfx_players.size()
			break
	if chosen == null:
		chosen = sfx_players[next_sfx_player]
		next_sfx_player = (next_sfx_player + 1) % sfx_players.size()
	chosen.stream = stream
	chosen.play()

func play_ui_click() -> void:
	play_tone(640.0, 480.0, 0.06, 0.15)

func play_cast() -> void:
	play_tone(240.0, 560.0, 0.18, 0.22)

func play_summon() -> void:
	play_tone(150.0, 290.0, 0.22, 0.20)

func play_loot() -> void:
	play_tone(520.0, 880.0, 0.16, 0.20)

func play_level_up() -> void:
	play_tone(330.0, 660.0, 0.28, 0.24)

func play_hit() -> void:
	play_tone(180.0, 105.0, 0.09, 0.20)
