class_name Sfx
extends Node
## Sound: one-shots from a pool, fading loops, and the music box sequencer.

const NAMES := ["tine", "bell", "tick", "step", "static", "drone_shop", "drone_mem", "stinger", "blip",
	"thud", "buzz", "unlock", "jam", "door", "paper", "heartbeat", "hum", "creak", "chord", "riff", "click",
	"wind", "engine", "crow", "bark", "toll", "horn", "ring", "rain"]

## Oli's lullaby, in semitones from A4. -99 = rest. The first four notes open the nursery lock.
const MELODY := [0, 3, 7, 5, 3, 2, 0, -99, -5, 0, 2, 3, 2, -2, 0, -99]

var streams := {}
var pool: Array[AudioStreamPlayer] = []
var loops := {}

# Music box state
var box_playing := false
var box_speed := 1.0
var box_pitch := 1.0
var box_volume := -4.0
var _box_t := 0.0
var _box_i := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES:
		streams[n] = load("res://audio/%s.wav" % n)
	for i in 20:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)


func play(n: String, vol_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	for p in pool:
		if not p.playing:
			p.stream = streams[n]
			p.volume_db = vol_db
			p.pitch_scale = pitch
			p.play()
			return p
	return null


func note(semi: int, vol_db := -4.0, pitch_mul := 1.0) -> void:
	play("tine", vol_db, pow(2.0, semi / 12.0) * pitch_mul)


func loop(n: String, vol_db := 0.0, fade := 1.0, pitch := 1.0) -> void:
	var p: AudioStreamPlayer = loops.get(n)
	if p == null:
		p = AudioStreamPlayer.new()
		var s: AudioStreamWAV = streams[n].duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
		p.stream = s
		add_child(p)
		loops[n] = p
	p.pitch_scale = pitch
	if not p.playing:
		p.volume_db = -60.0
		p.play()
	var tw := create_tween()
	tw.tween_property(p, "volume_db", vol_db, fade)


func stop_loop(n: String, fade := 1.0) -> void:
	var p: AudioStreamPlayer = loops.get(n)
	if p == null or not p.playing:
		return
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -60.0, fade)
	tw.tween_callback(p.stop)


func set_loop_volume(n: String, vol_db: float) -> void:
	var p: AudioStreamPlayer = loops.get(n)
	if p:
		p.volume_db = vol_db


func box_start(from_beginning := true) -> void:
	if from_beginning:
		_box_i = 0
		_box_t = 0.0
	box_playing = true


func box_stop() -> void:
	box_playing = false


func _process(delta: float) -> void:
	if not box_playing:
		return
	_box_t -= delta * box_speed
	if _box_t <= 0.0:
		var semi: int = MELODY[_box_i]
		if semi != -99:
			note(semi, box_volume, box_pitch)
		_box_i = (_box_i + 1) % MELODY.size()
		_box_t += 0.36
