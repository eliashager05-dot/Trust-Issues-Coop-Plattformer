class_name MovementSettings
extends Resource
## Every number that decides how a player feels to control.

@export_group("Running")
@export var max_speed := 6.0
@export var ground_acceleration := 48.0
@export var ground_friction := 40.0
## A standing player does not start sliding below this speed.
@export var grip_speed := 0.35
@export var air_acceleration := 16.0
## How quickly a swing dies down when the dangling player does nothing.
@export var swing_damping := 0.8

@export_group("Jumping")
@export var gravity := 24.0
@export var max_fall_speed := 32.0
@export var jump_speed := 9.2
## Upward speed is multiplied by this when jump is released early.
@export_range(0.0, 1.0) var short_hop_factor := 0.45
## Seconds after leaving a ledge during which a jump still counts.
@export var coyote_time := 0.1
## Seconds a jump press is remembered before landing.
@export var jump_buffer_time := 0.12

@export_group("Wall kick")
## A player held up by the rope can kick upwards off a wall.
@export var wall_kick_up_speed := 7.5
@export var wall_kick_cooldown := 0.45

@export_group("Pushing")
@export var push_strength := 3.0
