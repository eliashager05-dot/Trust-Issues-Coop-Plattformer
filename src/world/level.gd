class_name Level
extends Node3D
## What the game needs to know about any level.

## Players below this height have fallen out of the level.
@export var fall_height := -14.0
@export var spawn_points: Array[Marker3D] = []


func get_spawn_transforms() -> Array[Transform3D]:
	var transforms: Array[Transform3D] = []
	for point in spawn_points:
		transforms.append(point.global_transform)
	return transforms
