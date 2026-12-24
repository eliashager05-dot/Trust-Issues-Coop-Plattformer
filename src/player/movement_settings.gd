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
## A dangling player can pump a swing up to this speed.
@export var swing_max_speed := 11.0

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

@export_group("Pulling")
## A player who braces (pulls while standing still) keeps their feet up to this speed.
@export var brace_grip_speed := 1.5
## Whatever the rope or a partner does, nobody flies faster than this.
@export var max_flung_speed := 38.0

@export_group("Ledges")
## Heights above the feet between which hands can catch an edge.
@export var ledge_reach_min := 0.8
@export var ledge_reach_max := 1.6
## Distance from the edge down to the feet while hanging.
@export var ledge_hang_height := 1.25
## A rope pull above this, in m/s², tears the player off the ledge.
@export var ledge_grip := 60.0
@export var ledge_cooldown := 0.4
@export var climb_speed := 5.0

@export_group("Tumbling")
## Landing faster than this knocks a player over.
@export var tumble_landing_speed := 15.0
## A partner who lands on somebody's head faster than this knocks them over.
@export var tumble_head_bonk_speed := 11.0
## Falling faster than this makes a player give up on dignity.
@export var tumble_fall_speed := 20.0
## Rope yanks (separating speed in m/s) that knock a player over.
@export var tumble_yank_moving := 12.0
@export var tumble_yank_standing := 17.0
@export var tumble_min_time := 0.8
@export var tumble_max_time := 2.5
## Mashing jump gets a player up this many seconds sooner per press.
@export var tumble_mash_bonus := 0.15
## Time after getting up during which nothing can knock the player over.
@export var tumble_grace := 0.6
@export var tumble_friction := 7.0
@export_range(0.0, 1.0) var tumble_bounce := 0.45

@export_group("Pushing")
@export var push_strength := 3.0
