class_name Swatter
extends Node3D
## Something that swings or spins and knocks players off their feet.
##
## It has no collision shape. It compares its own pose with the players instead,
## so it hits on exactly the same tick on both machines.

enum Kind { WRECKING_BALL, SPINNING_BAR }

@export var kind := Kind.WRECKING_BALL
## Chain length of a ball, or reach of a bar to each side.
@export var length := 6.0
@export var radius := 0.8
@export var period := 3.5
@export var phase := 0.0
## How far a ball swings to each side.
@export_range(0.0, 85.0) var swing_degrees := 55.0
@export var push_speed := 9.0
@export var lift_speed := 5.0
@export var color := Color("3b4252")

var _last_pose := Transform3D.IDENTITY
var _delta := 1.0 / 120.0

@onready var _start := transform


func _ready() -> void:
	var paint := LevelPartShapes.paint(color, 0.4)
	if kind == Kind.WRECKING_BALL:
		add_child(LevelPartShapes.rod(
			Vector3.ZERO, Vector3.DOWN * (length - radius * 0.8), 0.07,
			LevelPartShapes.paint(Color("8d99ae"))
		))
		var ball := LevelPartShapes.ball(radius, paint)
		ball.position.y = -length
		add_child(ball)
		_add_face(ball)
	else:
		add_child(LevelPartShapes.rod(Vector3.LEFT * length, Vector3.RIGHT * length, radius, paint))
		for side: float in [-1.0, 1.0]:
			var handle := LevelPartShapes.ball(radius * 1.5, LevelPartShapes.paint(Color("ff4f79")))
			handle.position.x = side * length
			add_child(handle)
	transform = _pose_at(0.0)
	_last_pose = global_transform


func advance(clock: float, delta: float) -> void:
	_last_pose = global_transform
	_delta = delta
	transform = _pose_at(clock)


## Knocks the player over if it touches them. Returns true if it did.
func hit(player: Player) -> bool:
	var from := Vector3.DOWN * length
	var to := from + Vector3.UP * 0.01
	if kind == Kind.SPINNING_BAR:
		from = Vector3.LEFT * length
		to = Vector3.RIGHT * length
	var closest := Geometry3D.get_closest_points_between_segments(
		global_transform * from, global_transform * to,
		player.global_position + Vector3.UP * Player.RADIUS,
		player.global_position + Vector3.UP * (player.get_height() - Player.RADIUS + 0.01)
	)
	var gap := closest[1] - closest[0]
	if gap.length() > radius + Player.RADIUS:
		return false
	# Push the way this part of the swatter moves, and away from it.
	var local := global_transform.affine_inverse() * closest[0]
	var motion := (closest[0] - _last_pose * local) / _delta
	var push := motion.normalized() + gap.normalized() * 0.4
	push.y = 0.0
	return player.knock(push.normalized() * push_speed + Vector3.UP * lift_speed)


func _pose_at(clock: float) -> Transform3D:
	var turn := TAU * (clock / period + phase)
	if kind == Kind.SPINNING_BAR:
		return _start.rotated_local(Vector3.UP, fposmod(turn, TAU))
	return _start.rotated_local(Vector3.BACK, sin(turn) * deg_to_rad(swing_degrees))


func _add_face(ball: Node3D) -> void:
	for side: float in [-1.0, 1.0]:
		var eye := LevelPartShapes.ball(radius * 0.28, LevelPartShapes.paint(Color.WHITE, 0.2))
		eye.position = Vector3(side * 0.34, 0.25, 0.85) * radius
		ball.add_child(eye)
		var pupil := LevelPartShapes.ball(radius * 0.14, LevelPartShapes.paint(Color("16161d"), 0.1))
		pupil.position = Vector3(-side * 0.05, 0.0, 0.2) * radius
		eye.add_child(pupil)
