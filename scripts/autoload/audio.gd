extends Node
## Audio manager. Two always-running music loops (lounge + tense, same melody) are
## cross-faded by boss proximity/detection; a low-pass on the Music bus makes the
## "muffled" mix used at the CRT and inside the elevator. Title screen uses a separate
## atmospheric loop. SFX use a small voice pool.

const MUSIC_DIR := "res://audio/music/"
const SFX_DIR := "res://audio/sfx/"
const VOICES := 10

var music_bus := 0
var sfx_bus := 0
var lowpass: AudioEffectLowPassFilter
var normal_player: AudioStreamPlayer
var tense_player: AudioStreamPlayer
var title_player: AudioStreamPlayer
var hum_player: AudioStreamPlayer
var pool: Array[AudioStreamPlayer] = []
var cache := {}
var mode := "normal"
var tension := 0.0
var _tension_target := 0.0
var _cutoff_target := 20000.0
var _music_on := false
# headphones: the developer's own walkman track, on its own bus (never muffled), over the office music
var walkman_bus := 0
var walkman_player: AudioStreamPlayer
var walkman_level := 0.0
var _walkman_target := 0.0
const WALKMAN_DIR := "res://audio/walkman/"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	music_bus = _make_bus("Music")
	sfx_bus = _make_bus("SFX")
	walkman_bus = _make_bus("Walkman")
	walkman_player = AudioStreamPlayer.new()
	walkman_player.bus = "Walkman"
	walkman_player.volume_db = -80.0
	add_child(walkman_player)
	lowpass = AudioEffectLowPassFilter.new()
	lowpass.cutoff_hz = 20000.0
	lowpass.resonance = 0.5
	AudioServer.add_bus_effect(music_bus, lowpass)
	normal_player = _music_player("lounge.ogg")
	tense_player = _music_player("lounge_tense.ogg")
	title_player = _music_player("title_theme.ogg")
	hum_player = AudioStreamPlayer.new()
	hum_player.stream = _load(SFX_DIR + "hum.ogg", true)
	hum_player.bus = "SFX"
	hum_player.volume_db = -26.0
	add_child(hum_player)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		pool.append(p)
	apply_volumes()


func _make_bus(bus_name: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		return idx
	AudioServer.add_bus()
	idx = AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")
	return idx


func _load(path: String, loop := false) -> AudioStream:
	if cache.has(path):
		return cache[path]
	if not ResourceLoader.exists(path):
		cache[path] = null
		return null
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		s = s.duplicate()
		s.loop = loop
	cache[path] = s
	return s


func _music_player(file: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _load(MUSIC_DIR + file, true)
	p.bus = "Music"
	p.volume_db = -80.0
	add_child(p)
	return p


func apply_volumes() -> void:
	if not is_inside_tree():
		return
	AudioServer.set_bus_volume_db(music_bus, linear_to_db(maxf(0.0001, float(Game.settings.music_vol))))
	AudioServer.set_bus_volume_db(walkman_bus, linear_to_db(maxf(0.0001, float(Game.settings.music_vol))))
	AudioServer.set_bus_volume_db(sfx_bus, linear_to_db(maxf(0.0001, float(Game.settings.sfx_vol))))


func start_music() -> void:
	if _music_on:
		return
	_music_on = true
	if normal_player.stream:
		normal_player.play()
	if tense_player.stream:
		tense_player.play()
	hum_player.play()


func stop_music() -> void:
	_music_on = false
	normal_player.stop()
	tense_player.stop()
	hum_player.stop()
	if title_player:
		title_player.stop()
		title_player.volume_db = -80.0


## normal | muffled | off | title
func set_music_mode(m: String) -> void:
	mode = m
	if m == "muffled":
		_cutoff_target = 700.0
	else:
		_cutoff_target = 20000.0
	if m == "off":
		stop_music()
		return
	if m == "title":
		# Atmospheric menu bed — office lounge stays stopped.
		_music_on = false
		normal_player.stop()
		tense_player.stop()
		hum_player.stop()
		if title_player and title_player.stream:
			if not title_player.playing:
				title_player.play()
			title_player.volume_db = -5.0
		return
	if title_player and title_player.playing:
		title_player.stop()
		title_player.volume_db = -80.0
	if not _music_on:
		start_music()


func set_tension(detection: float, dist: float) -> void:
	_tension_target = clampf(maxf(clampf((9.0 - dist) / 7.0, 0.0, 1.0) * 0.8, detection * 1.2), 0.0, 1.0)


func _process(delta: float) -> void:
	tension = move_toward(tension, _tension_target, delta * 0.8)
	_tension_target = move_toward(_tension_target, 0.0, delta * 0.2)
	var cur := lowpass.cutoff_hz
	lowpass.cutoff_hz = exp(lerpf(log(cur), log(_cutoff_target), clampf(delta * 4.0, 0.0, 1.0)))
	if _music_on:
		var base := -7.0 if mode == "muffled" else -4.0
		var duck := 1.0 - 0.9 * walkman_level        # the office fades away under the headphones
		normal_player.volume_db = base + linear_to_db(maxf(0.001, (1.0 - tension) * duck))
		var tense_db := base + linear_to_db(maxf(0.001, tension * duck))
		# On Low, stop decoding the unused tense loop until the boss actually pressures you.
		if Game.quality() == 0 and tension < 0.04 and _tension_target < 0.04:
			tense_player.volume_db = -80.0
			if tense_player.playing:
				tense_player.stop()
		else:
			if not tense_player.playing and tense_player.stream and _music_on:
				tense_player.play()
			tense_player.volume_db = tense_db
		hum_player.volume_db = -28.0 if mode == "muffled" else -24.0
	walkman_level = move_toward(walkman_level, _walkman_target, delta * 1.5)
	if walkman_player.playing:
		walkman_player.volume_db = -2.0 + linear_to_db(maxf(0.0001, walkman_level))
		if walkman_level <= 0.0 and _walkman_target <= 0.0:
			walkman_player.stop()


## Headphones on: fade in a walkman track (audio/walkman/<track>.ogg), looping.
func walkman_on(track: String) -> bool:
	var s := _load(WALKMAN_DIR + track + ".ogg", true)
	if s == null:
		return false
	if walkman_player.stream != s or not walkman_player.playing:
		walkman_player.stream = s
		walkman_player.play()
	_walkman_target = 1.0
	return true


func walkman_off() -> void:
	_walkman_target = 0.0


## Old-school clicky keyboard: a random key variant (or space/enter) with a little jitter.
func keyboard(keycode := 0, vol_db := -3.0) -> void:
	var n := "kb_%d" % randi_range(1, 6)
	if keycode == KEY_SPACE:
		n = "kb_space"
	elif keycode == KEY_ENTER or keycode == KEY_KP_ENTER:
		n = "kb_enter"
	sfx(n, vol_db + randf_range(-2.0, 1.0), randf_range(0.95, 1.05))


func keyboard_stream() -> AudioStream:
	return _load(SFX_DIR + "kb_%d.ogg" % randi_range(1, 6))


func sfx(sfx_name: String, vol_db := 0.0, pitch := 1.0) -> void:
	var s := _load(SFX_DIR + sfx_name + ".ogg")
	if s == null:
		return
	var best: AudioStreamPlayer = pool[0]
	for p in pool:
		if not p.playing:
			best = p
			break
	best.stream = s
	best.volume_db = vol_db
	best.pitch_scale = pitch
	best.play()
