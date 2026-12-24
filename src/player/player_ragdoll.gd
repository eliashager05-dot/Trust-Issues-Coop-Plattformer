class_name PlayerRagdoll
extends Node
## Floppy rigid bodies that stand in for a character while it tumbles.
##
## The player itself stays a simple bouncing capsule, so a tumble costs nothing
## to synchronise online. The torso here chases that capsule but spins freely,
## and the arms and feet dangle from it. Nothing in here affects gameplay.

const RAGDOLL_LAYER := 16
const WORLD_LAYER := 1
const TORSO_CENTER := Vector3(0.0, 0.7, 0.0)
## Height of the curled up player's centre above their origin.
const PLAYER_CENTER := Vector3(0.0, 0.4, 0.0)
const CHASE_RATE := 20.0
const MAX_CHASE_SPEED := 50.0

var torso: RigidBody3D
## Arms and feet, in the same order as the nodes passed to start().
var limbs: Array[RigidBody3D] = []

var _player: Player
var _joints: Array[PinJoint3D] = []


func is_active() -> bool:
	return torso != null


## Takes over from the animated pose. Pivots are where the limbs are attached.
func start(player: Player, body: Node3D, nodes: Array[Node3D], pivots: Array[Vector3]) -> void:
	stop()
	_player = player
	var body_transform := body.global_transform.orthonormalized()
	torso = _create_part(0.3, 1.1, 3.0)
	torso.gravity_scale = 0.0
	torso.angular_damp = 0.8
	torso.global_transform = body_transform.translated_local(TORSO_CENTER)
	for i in nodes.size():
		# Limbs hang down from their node, like the arm meshes do.
		var limb := _create_part(0.1, 0.42, 0.3, Vector3.DOWN * 0.2 if i < 2 else Vector3.ZERO)
		limb.global_transform = nodes[i].global_transform.orthonormalized()
		limbs.append(limb)
		var joint := PinJoint3D.new()
		add_child(joint)
		joint.global_position = body_transform * pivots[i]
		joint.node_a = joint.get_path_to(torso)
		joint.node_b = joint.get_path_to(limb)
		_joints.append(joint)
	var spin := Vector3.UP.cross(player.velocity).limit_length(14.0)
	torso.angular_velocity = spin + Vector3(
		randf_range(-6.0, 6.0), randf_range(-3.0, 3.0), randf_range(-6.0, 6.0)
	)
	for limb in limbs:
		limb.linear_velocity = player.velocity


func stop() -> void:
	for node: Node in _joints:
		node.queue_free()
	for limb in limbs:
		limb.queue_free()
	if torso:
		torso.queue_free()
	_joints.clear()
	limbs.clear()
	torso = null


func _physics_process(delta: float) -> void:
	if torso == null:
		return
	var gap := _player.global_position + PLAYER_CENTER - torso.global_position
	torso.linear_velocity = (_player.velocity + gap * CHASE_RATE).limit_length(MAX_CHASE_SPEED)
	if _player.is_on_floor():
		# Roll like a ball in the direction of travel.
		var roll := Vector3.UP.cross(_player.velocity) / PLAYER_CENTER.y
		torso.angular_velocity = torso.angular_velocity.lerp(roll, 1.0 - exp(-6.0 * delta))


func _create_part(
	radius: float, height: float, mass: float, offset := Vector3.ZERO
) -> RigidBody3D:
	var part := RigidBody3D.new()
	part.mass = mass
	part.collision_layer = RAGDOLL_LAYER
	part.collision_mask = WORLD_LAYER
	part.can_sleep = false
	part.angular_damp = 2.0
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = height
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = offset
	part.add_child(collider)
	add_child(part)
	return part
