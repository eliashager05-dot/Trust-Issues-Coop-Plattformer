class_name PlayerSounds
extends Node3D
## Everything a character has to say about what is happening to them.
##
## Purely cosmetic. It reads the player and never writes to it.
##
## The sounds are not positional: with split screen there are two cameras and
## only one pair of speakers. Each player gets a bus panned to their side.

const JUMPS: Array[AudioStream] = [
	preload("res://assets/audio/jump_1.wav"),
	preload("res://assets/audio/jump_2.wav"),
	preload("res://assets/audio/jump_3.wav"),
]
const STEPS: Array[AudioStream] = [
	preload("res://assets/audio/step_1.wav"),
	preload("res://assets/audio/step_2.wav"),
	preload("res://assets/audio/step_3.wav"),
]
const SOFT_LANDINGS: Array[AudioStream] = [
	preload("res://assets/audio/land_soft_1.wav"),
	preload("res://assets/audio/land_soft_2.wav"),
]
const HEAVY_LANDINGS: Array[AudioStream] = [
	preload("res://assets/audio/land_heavy_1.wav"),
	preload("res://assets/audio/land_heavy_2.wav"),
]
const BONKS: Array[AudioStream] = [
	preload("res://assets/audio/bonk_1.wav"),
	preload("res://assets/audio/bonk_2.wav"),
]
const WAAHS: Array[AudioStream] = [
	preload("res://assets/audio/waah_1.wav"),
	preload("res://assets/audio/waah_2.wav"),
	preload("res://assets/audio/waah_3.wav"),
]
const BUMPS: Array[AudioStream] = [
	preload("res://assets/audio/bump_1.wav"),
	preload("res://assets/audio/bump_2.wav"),
	preload("res://assets/audio/bump_3.wav"),
]
const GRABS: Array[AudioStream] = [preload("res://assets/audio/grab.wav")]
const HUPS: Array[AudioStream] = [preload("res://assets/audio/hup.wav")]
const RECOVERIES: Array[AudioStream] = [preload("res://assets/audio/recover.wav")]

## Landings slower than this make no sound, so walking over a bump stays quiet.
const QUIET_IMPACT := 2.0
## Impact speed at which a hit is as loud as it gets.
const LOUD_IMPACT := 18.0
const SILENT_DB := -50.0

## Higher is squeakier. Applies to the voice and, a little, to the feet.
@export_range(0.5, 2.0) var voice_pitch := 1.0
## -1 is the left speaker, 1 the right one.
@export_range(-1.0, 1.0) var pan := 0.0
@export var stride_length := 1.1
@export var heavy_landing_speed := 11.0
## Falling speed at which the slide whistle starts.
@export var scream_speed := 14.0

var _walked := 0.0
var _screaming := false
var _bus := &""

@onready var _player: Player = get_parent()
@onready var _body: AudioStreamPlayer = $Body
@onready var _impact: AudioStreamPlayer = $Impact
@onready var _voice: AudioStreamPlayer = $Voice
@onready var _feet: AudioStreamPlayer = $Feet
@onready var _whistle: AudioStreamPlayer = $Whistle


func _ready() -> void:
	_create_bus()
	_player.jumped.connect(_on_jumped)
	_player.landed.connect(_on_landed)
	_player.tumbled.connect(_on_tumbled)
	_player.bumped.connect(_on_bumped)
	_player.recovered.connect(func() -> void: _play(_voice, RECOVERIES, -9.0))
	_player.ledge_grabbed.connect(func() -> void: _play(_voice, GRABS, -4.0, voice_pitch))
	_player.climbed.connect(func() -> void: _play(_voice, HUPS, -5.0, voice_pitch))


func _exit_tree() -> void:
	var index := AudioServer.get_bus_index(_bus)
	if index > 0:
		AudioServer.remove_bus(index)


func _process(delta: float) -> void:
	_update_steps(delta)
	_update_scream(delta)


func _create_bus() -> void:
	_bus = StringName("Player%d" % get_instance_id())
	var index := AudioServer.bus_count
	AudioServer.add_bus(index)
	AudioServer.set_bus_name(index, _bus)
	AudioServer.set_bus_send(index, &"Master")
	var panner := AudioEffectPanner.new()
	panner.pan = pan
	AudioServer.add_bus_effect(index, panner)
	for speaker: AudioStreamPlayer in [_body, _impact, _voice, _feet, _whistle]:
		speaker.bus = _bus


func _update_steps(delta: float) -> void:
	if _player.state != Player.State.NORMAL or not _player.is_on_floor():
		return
	var speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	if speed < 0.5:
		# The first step after standing still comes quickly.
		_walked = stride_length * 0.7
		return
	_walked += speed * delta
	if _walked >= stride_length:
		_walked = fmod(_walked, stride_length)
		_play(_feet, STEPS, -17.0, lerpf(1.0, voice_pitch, 0.4))


func _update_scream(delta: float) -> void:
	var falling := not _player.is_on_floor() and _player.velocity.y < -scream_speed
	if falling and not _screaming:
		_whistle.volume_db = -10.0
		_whistle.pitch_scale = voice_pitch * randf_range(0.95, 1.05)
		_whistle.play()
	elif not falling and _whistle.playing:
		# A quick fade instead of a cut, which would click.
		_whistle.volume_db -= 400.0 * delta
		if _whistle.volume_db <= SILENT_DB:
			_whistle.stop()
	_screaming = falling


func _on_jumped() -> void:
	_play(_body, JUMPS, -9.0, voice_pitch)


func _on_landed(impact_speed: float) -> void:
	if impact_speed < QUIET_IMPACT:
		return
	if impact_speed < heavy_landing_speed:
		_play(_impact, SOFT_LANDINGS, _impact_volume(impact_speed) - 3.0)
	else:
		_play(_impact, HEAVY_LANDINGS, _impact_volume(impact_speed))


func _on_tumbled(impact_speed: float) -> void:
	_play(_body, BONKS, _impact_volume(impact_speed))
	_play(_voice, WAAHS, -4.0, voice_pitch)


func _on_bumped(impact_speed: float) -> void:
	_play(_impact, BUMPS, _impact_volume(impact_speed) - 2.0)


func _impact_volume(impact_speed: float) -> float:
	return lerpf(-15.0, -3.0, clampf(impact_speed / LOUD_IMPACT, 0.0, 1.0))


func _play(
	speaker: AudioStreamPlayer, variants: Array[AudioStream], volume: float, pitch := 1.0
) -> void:
	speaker.stream = variants.pick_random()
	speaker.volume_db = volume
	speaker.pitch_scale = pitch * randf_range(0.93, 1.07)
	speaker.play()
