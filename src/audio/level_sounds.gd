class_name LevelSounds
extends Node
## What the level itself has to say, and the band that never stops playing.
##
## Purely cosmetic. It listens to the level and never changes it.

const CHECKPOINTS: Array[AudioStream] = [preload("res://assets/audio/checkpoint.wav")]
const DUCKS: Array[AudioStream] = [preload("res://assets/audio/duck.wav")]
const BOUNCES: Array[AudioStream] = [
	preload("res://assets/audio/boioing_1.wav"),
	preload("res://assets/audio/boioing_2.wav"),
]
const CRUMBLES: Array[AudioStream] = [
	preload("res://assets/audio/crumble_1.wav"),
	preload("res://assets/audio/crumble_2.wav"),
]
const WHACKS: Array[AudioStream] = [
	preload("res://assets/audio/whack_1.wav"),
	preload("res://assets/audio/whack_2.wav"),
]
const PLATE_DOWN: Array[AudioStream] = [preload("res://assets/audio/plate_down.wav")]
const PLATE_UP: Array[AudioStream] = [preload("res://assets/audio/plate_up.wav")]
const FANFARES: Array[AudioStream] = [preload("res://assets/audio/fanfare.wav")]
const MUSIC: AudioStreamWAV = preload("res://assets/audio/music_loop.wav")

## Sounds that one speaker can overlap, for example a whole crumbling bridge.
const VOICES := 4

@export var music_db := -20.0

@onready var _tunes: AudioStreamPlayer = $Tunes
@onready var _ducks: AudioStreamPlayer = $Ducks
@onready var _hits: AudioStreamPlayer = $Hits
@onready var _blocks: AudioStreamPlayer = $Blocks
@onready var _music: AudioStreamPlayer = $Music


func _ready() -> void:
	for speaker: AudioStreamPlayer in [_tunes, _ducks, _hits, _blocks]:
		var voices := AudioStreamPolyphonic.new()
		voices.polyphony = VOICES
		speaker.stream = voices
		speaker.play()
	# Set here, so that looping does not depend on import settings.
	var loop: AudioStreamWAV = MUSIC.duplicate()
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = roundi(MUSIC.get_length() * MUSIC.mix_rate)
	_music.stream = loop
	_music.volume_db = music_db
	_music.play()


func setup(level: Level) -> void:
	level.checkpoint_reached.connect(func(_index: int) -> void: _play(_tunes, CHECKPOINTS, -7.0, 0.0))
	level.duck_found.connect(
		func(_found: int, _total: int) -> void: _play(_ducks, DUCKS, -6.0, 0.04)
	)
	level.bounced.connect(func(_player: Player) -> void: _play(_hits, BOUNCES, -6.0))
	level.whacked.connect(func(_player: Player) -> void: _play(_hits, WHACKS, -3.0))
	level.cracked.connect(func() -> void: _play(_blocks, CRUMBLES, -8.0))
	level.plate_pressed.connect(func() -> void: _play(_blocks, PLATE_DOWN, -8.0))
	level.plate_released.connect(func() -> void: _play(_blocks, PLATE_UP, -10.0))
	level.goal_reached.connect(func() -> void: _play(_tunes, FANFARES, -5.0, 0.0))


func _play(
	speaker: AudioStreamPlayer, variants: Array[AudioStream], volume: float, variation := 0.07
) -> void:
	var voices := speaker.get_stream_playback() as AudioStreamPlaybackPolyphonic
	var pitch := randf_range(1.0 - variation, 1.0 + variation)
	voices.play_stream(variants.pick_random(), 0.0, volume, pitch)
