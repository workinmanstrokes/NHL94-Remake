extends Node
# Plays the sounds in res://Audio (all made by Tools/make_audio.py, no outside samples).

const SFX: Array = ["pass", "slapshot", "onetimer", "pad_save", "hit_1", "hit_2", "hit_3", "boards", "post_ping", "whistle", "skate", "skate_stop",
	"goal_horn", "crowd_roar", "crowd_groan", "unstoppable_start", "unstoppable_warn", "unstoppable_end", "rival_start", "ready", "bell", "organ_charge", "ui_move", "ui_ok", "ui_back"]
const ALIAS: Dictionary = {"board_crack": ["hit_1", "hit_2", "hit_3"]}
# Small differences in pitch keep repeated sounds from feeling mechanical.
const VARY: Dictionary = {"pass": 0.08, "slapshot": 0.05, "skate": 0.18, "skate_stop": 0.10, "pad_save": 0.08, "boards": 0.10, "hit_1": 0.07, "hit_2": 0.07, "hit_3": 0.07}
const TRIM_DB: Dictionary = {"skate": -13.0, "skate_stop": -8.0, "crowd_roar": -3.0, "crowd_groan": -6.0, "whistle": -7.0, "organ_charge": -6.0, "ui_move": -6.0, "goal_horn": -4.0}
const VOICES: int = 12

var streams: Dictionary = {}
var players: Array[AudioStreamPlayer] = []
var next_player: int = 0
var music: AudioStreamPlayer; var music_name: String = ""; var music_tween: Tween
var crowd: AudioStreamPlayer; var wind: AudioStreamPlayer
var crowd_level: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Music", "SFX"]:
		AudioServer.add_bus(); AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	var lim = AudioEffectHardLimiter.new(); lim.ceiling_db = -0.8; AudioServer.add_bus_effect(0, lim)
	for key in SFX: streams[key] = load("res://Audio/%s.ogg" % key)
	for i in range(VOICES): players.append(_make_player("SFX"))
	music = _make_player("Music"); crowd = _loop("amb_crowd"); wind = _loop("amb_wind"); wind.volume_db = -17.0
	Settings.changed.connect(_apply_volumes); _apply_volumes()

func _make_player(bus: String) -> AudioStreamPlayer:
	var p = AudioStreamPlayer.new(); p.bus = bus; add_child(p); return p

func _loop(key: String) -> AudioStreamPlayer:
	var p = _make_player("SFX"); var s = load("res://Audio/%s.ogg" % key); s.loop = true; p.stream = s; p.volume_db = -60.0; p.play(); return p

func _apply_volumes() -> void:
	for pair in [["Music", Settings.get_value("music") * 0.62], ["SFX", Settings.get_value("sfx")]]:
		var i = AudioServer.get_bus_index(pair[0])
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(pair[1], 0.0001))); AudioServer.set_bus_mute(i, pair[1] <= 0.001)

func _process(delta: float) -> void:
	# the crowd swells and settles instead of switching
	crowd.volume_db = move_toward(crowd.volume_db, linear_to_db(maxf(crowd_level, 0.001)), 26.0 * delta)

func set_crowd(level: float) -> void:
	crowd_level = level

func play_music(key: String) -> void:
	if key == music_name: return
	music_name = key
	if music_tween: music_tween.kill()
	music_tween = create_tween()
	if music.playing: music_tween.tween_property(music, "volume_db", -40.0, 0.5)
	music_tween.tween_callback(_swap_music.bind(key)); music_tween.tween_property(music, "volume_db", 0.0, 0.7)

func _swap_music(key: String) -> void:
	var s = load("res://Audio/%s.ogg" % key); s.loop = true; music.stream = s; music.volume_db = -24.0; music.play()

func play_sfx(sfx_name: String, vol: float = 1.0) -> void:
	if ALIAS.has(sfx_name): sfx_name = ALIAS[sfx_name].pick_random()
	if not streams.has(sfx_name): return
	var p = players[next_player]; next_player = (next_player + 1) % VOICES
	var v = VARY.get(sfx_name, 0.0)
	p.stream = streams[sfx_name]; p.pitch_scale = 1.0 + randf_range(-v, v)
	p.volume_db = linear_to_db(clampf(vol, 0.03, 1.0)) + TRIM_DB.get(sfx_name, 0.0); p.play()
