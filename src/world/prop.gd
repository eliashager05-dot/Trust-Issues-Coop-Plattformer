class_name Prop
extends RigidBody3D
## A loose object. Comes back when it has been knocked out of the level.

@export var fall_height := -30.0

@onready var _start := global_transform


func _physics_process(_delta: float) -> void:
	if global_position.y < fall_height:
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		global_transform = _start
		reset_physics_interpolation()
