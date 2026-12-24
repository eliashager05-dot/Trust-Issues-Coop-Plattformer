class_name RopeSounds
extends Node
## Creaking, twanging and the ratchet of a rope being pulled in.
##
## Purely cosmetic. It reads the rope and never writes to it.

const SNAPS: Array[AudioStream] = [
	preload("res://assets/audio/snap_1.wav"),
	preload("res://assets/audio/snap_2.wav"),
]
const CLICKS: Array[AudioStream] = [
	preload("res://assets/audio/ratchet_1.wav"),
	preload("res://assets/audio/ratchet_2.wav"),
	preload("res://assets/audio/ratchet_3.wav"),
]
const CREAK: AudioStreamWAV = preload("res://assets/audio/creak_loop.wav")
const SILENT_DB := -50.0

## Pull in m/s² at which the creak is loudest. One dangling player is about 24.
@export var strained_pull := 60.0
@export var loudest_creak_db := -11.0
## Separating speed in m/s below which a tightening rope makes no sound.
@export var quietest_snap := 1.5
## Metres of rope between two ratchet clicks.
@export var click_distance := 0.25
@export var snap_cooldown := 0.2

var _strain := 0.0
var _snap_wait := 0.0
var _clicked_at := 0.0

@onready var _rope: Rope = get_parent()
@onready var _creak: AudioStreamPlayer = $Creak
@onready var _snap: AudioStreamPlayer = $Snap
@onready var _ratchet: AudioStreamPlayer = $Ratchet


func _ready() -> void:
	# Set here, so that looping does not depend on import settings.
	var loop: AudioStreamWAV = CREAK.duplicate()
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = roundi(CREAK.get_length() * CREAK.mix_rate)
	_creak.stream = loop
	_clicked_at = _rope.reel
	_rope.snapped_tight.connect(_on_snapped_tight)


func _process(delta: float) -> void:
	_snap_wait -= delta
	_update_creak(delta)
	_update_ratchet()


func _update_creak(delta: float) -> void:
	var target := clampf(_rope.tension / strained_pull, 0.0, 1.0)
	_strain = lerpf(_strain, target, 1.0 - exp(-7.0 * delta))
	if _strain < 0.02:
		if _creak.playing:
			_creak.stop()
		return
	_creak.volume_db = maxf(loudest_creak_db + linear_to_db(_strain), SILENT_DB)
	_creak.pitch_scale = lerpf(0.75, 1.35, _strain)
	if not _creak.playing:
		_creak.play(randf() * CREAK.get_length())


func _update_ratchet() -> void:
	var change := _rope.reel - _clicked_at
	if absf(change) < click_distance:
		return
	_clicked_at = _rope.reel
	# Pulling in sounds tighter than letting out.
	var pitch := 1.0 + _rope.reel * 0.08 if change > 0.0 else 0.8
	_play(_ratchet, CLICKS, -13.0, pitch)


func _on_snapped_tight(strength: float) -> void:
	if strength < quietest_snap or _snap_wait > 0.0:
		return
	_snap_wait = snap_cooldown
	var loudness := clampf(strength / 12.0, 0.0, 1.0)
	_play(_snap, SNAPS, lerpf(-18.0, -5.0, loudness), lerpf(1.2, 0.85, loudness))


func _play(
	speaker: AudioStreamPlayer, variants: Array[AudioStream], volume: float, pitch: float
) -> void:
	speaker.stream = variants.pick_random()
	speaker.volume_db = volume
	speaker.pitch_scale = pitch * randf_range(0.95, 1.05)
	speaker.play()
