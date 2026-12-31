extends Node
# Every sound is synthesised once at startup and then just played back, so a hit never stalls a frame.

const RATE: int = 22050
# name: [frequency 1, frequency 2, seconds, noise 0-1, end pitch multiplier]
const SOUNDS: Dictionary = {
	"pass": [320.0, 190.0, 0.06, 0.25, 1.0],
	"slapshot": [175.0, 85.0, 0.15, 0.60, 1.0],
	"onetimer": [260.0, 110.0, 0.19, 0.68, 1.0],
	"pad_save": [140.0, 95.0, 0.11, 0.45, 1.0],
	"board_crack": [90.0, 52.0, 0.22, 0.72, 1.0],
	"post_ping": [1520.0, 2280.0, 0.22, 0.04, 1.0],
	"whistle": [2820.0, 2960.0, 0.28, 0.14, 1.0],
	"goal_horn": [138.6, 207.6, 0.90, 0.18, 1.0],
	"organ_charge": [261.6, 392.0, 0.28, 0.0, 1.0],
	"unstoppable_start": [78.0, 156.0, 0.55, 0.22, 2.2],
	"unstoppable_warn": [440.0, 330.0, 0.12, 0.05, 1.0],
	"unstoppable_end": [196.0, 98.0, 0.30, 0.12, 0.5],
	"rival_start": [185.0, 131.0, 0.60, 0.30, 0.45],
}
const VOICES: int = 6

var streams: Dictionary = {}
var players: Array[AudioStreamPlayer] = []
var next_player: int = 0

func _ready() -> void:
	for key in SOUNDS: streams[key] = _build(SOUNDS[key])
	for i in range(VOICES):
		var p = AudioStreamPlayer.new(); add_child(p); players.append(p)

func _build(d: Array) -> AudioStreamWAV:
	var frames = int(RATE * d[2]); var data = PackedByteArray(); data.resize(frames * 2)
	var ph1 = 0.0; var ph2 = 0.0
	for i in range(frames):
		var k = float(i) / frames; var pitch = lerpf(1.0, d[4], k)
		ph1 += TAU * d[0] * pitch / RATE; ph2 += TAU * d[1] * pitch / RATE
		var wave = sin(ph1) * 0.6 + sin(ph2) * 0.4
		var sq = 1.0 if wave >= 0.0 else -1.0
		var sample = ((wave * 0.6 + sq * 0.4) * (1.0 - d[3]) + randf_range(-1.0, 1.0) * d[3]) * (1.0 - k) * 0.38
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	var w = AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = RATE; w.data = data
	return w

func play_sfx(sfx_name: String, vol: float = 1.0) -> void:
	if not streams.has(sfx_name): return
	var p = players[next_player]; next_player = (next_player + 1) % VOICES
	p.stream = streams[sfx_name]; p.volume_db = linear_to_db(clampf(vol, 0.05, 1.0)); p.play()
