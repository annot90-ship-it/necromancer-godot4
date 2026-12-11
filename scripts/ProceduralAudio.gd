extends Node
class_name ProceduralAudio

const SAMPLE_RATE: int = 22050

var music_player: AudioStreamPlayer = null
var music_playback: AudioStreamGeneratorPlayback = null
var sfx_player: AudioStreamPlayer = null
var sfx_playback: AudioStreamGeneratorPlayback = null

var music_phase: float = 0.0
var music_time: float = 0.0
var active_sfx: Array = []

var music_volume: float = 0.45
var sfx_volume: float = 0.70
var muted: bool = false

func _ready() -> void:
	_ensure_audio_buses()
	_setup_players()
	apply_volumes()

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
	var m_gen: AudioStreamGenerator = AudioStreamGenerator.new()
	m_gen.mix_rate = float(SAMPLE_RATE)
	m_gen.buffer_length = 0.25
	music_player = AudioStreamPlayer.new()
	music_player.stream = m_gen
	music_player.bus = "Music"
	add_child(music_player)
	music_player.play()
	music_playback = music_player.get_stream_playback() as AudioStreamGeneratorPlayback

	var s_gen: AudioStreamGenerator = AudioStreamGenerator.new()
	s_gen.mix_rate = float(SAMPLE_RATE)
	s_gen.buffer_length = 0.18
	sfx_player = AudioStreamPlayer.new()
	sfx_player.stream = s_gen
	sfx_player.bus = "SFX"
	add_child(sfx_player)
	sfx_player.play()
	sfx_playback = sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback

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

func _process(_delta: float) -> void:
	_fill_music_buffer()
	_fill_sfx_buffer()

func _fill_music_buffer() -> void:
	if music_playback == null:
		return
	var avail: int = music_playback.get_frames_available()
	if avail <= 0:
		return
	var step: float = 1.0 / float(SAMPLE_RATE)
	var chord_roots: Array[float] = [110.0, 98.0, 87.31, 82.41]
	for _i: int in range(avail):
		var chord_idx: int = int(music_time / 6.0) % chord_roots.size()
		var root_hz: float = chord_roots[chord_idx]
		var env: float = 0.65 + 0.35 * sin((music_time / 6.0) * PI)
		var s1: float = sin(music_phase * root_hz * TAU) * 0.14
		var s2: float = sin(music_phase * (root_hz * 1.5) * TAU) * 0.08
		var s3: float = sin(music_phase * (root_hz * 1.189) * TAU) * 0.06
		var sample: float = (s1 + s2 + s3) * env * 0.45
		music_playback.push_frame(Vector2(sample, sample))
		music_phase += step
		music_time += step

func _fill_sfx_buffer() -> void:
	if sfx_playback == null:
		return
	var avail: int = sfx_playback.get_frames_available()
	if avail <= 0:
		return
	var step: float = 1.0 / float(SAMPLE_RATE)
	if active_sfx.is_empty():
		for _i: int in range(avail):
			sfx_playback.push_frame(Vector2.ZERO)
		return

	for _i: int in range(avail):
		var mix: float = 0.0
		for j: int in range(active_sfx.size() - 1, -1, -1):
			var voice: Dictionary = active_sfx[j] as Dictionary
			var t: float = float(voice["t"])
			var dur: float = float(voice["dur"])
			if t >= dur:
				active_sfx.remove_at(j)
				continue
			var k: float = t / dur
			var freq: float = lerpf(float(voice["f0"]), float(voice["f1"]), k)
			var amp: float = float(voice["amp"]) * (1.0 - k)
			var phase: float = float(voice["phase"]) + freq * step
			voice["phase"] = phase
			voice["t"] = t + step
			mix += sin(phase * TAU) * amp
		mix = clampf(mix, -0.8, 0.8)
		sfx_playback.push_frame(Vector2(mix, mix))

func play_tone(f0: float, f1: float, dur: float, amp: float = 0.22) -> void:
	if active_sfx.size() >= 10:
		active_sfx.remove_at(0)
	active_sfx.append({
		"f0": f0,
		"f1": f1,
		"dur": dur,
		"amp": amp,
		"t": 0.0,
		"phase": 0.0
	})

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
