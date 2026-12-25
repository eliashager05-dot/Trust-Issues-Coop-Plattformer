class_name Rope
extends Node3D
## The physical rope between two players.
##
## The rope is a chain of RigidBody3D links joined by PinJoint3D. The links
## collide with the world, so the rope drapes over the floor and bends around
## ledges. Its ends are pinned to the players.
##
## Players are CharacterBody3D, which the physics engine treats as immovable, so
## joints alone could never pull them. apply_tension() closes that loop: it finds
## the shortest way the chain could run around the corners it lies on, and when
## that is longer than the rope, pulls both players along the direction the rope
## leaves them. Around a ledge that acts like a pulley.

## Emitted when a slack rope goes tight. Strength is the separating speed in m/s.
signal snapped_tight(strength: float)

const BUILD_DELAY_TICKS := 3
## Extra stretch over which the damping fades in, in metres.
const DAMPING_RAMP := 0.1
## What the rope can bend around.
const WORLD_LAYER := 1

@export_group("Shape")
@export_range(4, 40) var link_count := 16
@export var link_length := 0.36
@export var radius := 0.07
@export var link_mass := 0.25

@export_group("Tension")
## Spring frequency in rad/s. Higher is stiffer.
@export var stiffness := 15.0
## 1.0 absorbs all bounce, 0.0 is a bungee cord.
@export_range(0.0, 1.0) var damping_ratio := 0.35
## Stretch in metres that is ignored. A slack rope that is dragged around always
## stretches by a few centimetres, and that must not tug at the players.
@export var slack_tolerance := 0.05
## Stretch in metres at which the rope stops being elastic.
@export var hard_limit := 0.7
## Upper bound for one pull, in m/s². Protects against glitches.
@export var max_pull := 400.0

@export_group("Reeling")
## Metres of rope that pulling players can take in.
@export var max_reel := 3.3
@export var reel_in_speed := 2.4
@export var reel_out_speed := 4.0
## Reeling stalls while the rope pulls harder than this, in m/s².
@export var reel_strength := 90.0

@export_group("Collision")
@export_flags_3d_physics var link_layer := 4
@export_flags_3d_physics var link_mask := 9

var player_a: Player
var player_b: Player
## Current pull on each player, in m/s².
var tension := 0.0
## Metres of rope taken in right now.
var reel := 0.0

var _links: Array[RigidBody3D] = []
var _joints: Array[PinJoint3D] = []
var _was_tight := false
var _path_to_lay := PackedVector3Array()
var _ticks_until_build := 0


func attach(a: Player, b: Player) -> void:
	player_a = a
	player_b = b
	rebuild()


## Throws the chain away and lays a new one between the players. Used after a
## teleport, where dragging the old chain along would fling it around.
##
## The new chain appears a moment later. The physics engine first has to move the
## players to their new place, and it does that as one enormously fast motion
## that would whip any link already attached to them.
##
## The path, if given, says which corners the new chain has to go around. It
## should start at player A and end at player B.
func rebuild(path := PackedVector3Array()) -> void:
	_path_to_lay = path
	for node: Node in _joints + _links:
		remove_child(node)
		node.queue_free()
	_joints.clear()
	_links.clear()
	tension = 0.0
	reel = 0.0
	_was_tight = false
	_ticks_until_build = BUILD_DELAY_TICKS


func _build() -> void:
	var points := _initial_points() if _path_to_lay.size() < 3 else _points_along_path()
	for i in link_count:
		_links.append(_create_link(points[i], points[i + 1]))
	_joints.append(_create_joint(points[0], player_a, _links[0]))
	for i in range(1, link_count):
		_joints.append(_create_joint(points[i], _links[i - 1], _links[i]))
	_joints.append(_create_joint(points[link_count], _links[link_count - 1], player_b))
	if _path_to_lay.size() >= 3:
		# The links were squeezed onto a path that is shorter than the rope.
		_apply_link_length()


## Length of the relaxed rope, without what has been reeled in.
func rest_length() -> float:
	return link_count * link_length - reel


## Length the rope needs right now if it were pulled tight around its corners.
func current_length() -> float:
	return _path_length(get_taut_points())


## The chain with everything slack taken out: only the ends and real corners.
##
## The links themselves sag, swing and stretch under their own weight, so their
## raw length says little about how hard the rope pulls.
func get_taut_points() -> PackedVector3Array:
	var points := get_points()
	var space := get_world_3d().direct_space_state
	var last := points.size() - 1
	var taut := PackedVector3Array([points[0]])
	var from := 0
	while from < last:
		var to := last
		while to > from + 1:
			var ray := PhysicsRayQueryParameters3D.create(points[from], points[to], WORLD_LAYER)
			if space.intersect_ray(ray).is_empty():
				break
			to -= 1
		taut.append(points[to])
		from = to
	return taut


func _path_length(points: PackedVector3Array) -> float:
	var length := 0.0
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
	return length


func stretch() -> float:
	return current_length() - rest_length()


## The path of the rope: anchor, centre of every link, anchor.
func get_points() -> PackedVector3Array:
	var points := PackedVector3Array([player_a.rope_anchor.global_position])
	for link in _links:
		points.append(link.global_position)
	points.append(player_b.rope_anchor.global_position)
	return points


## Same path, but smoothed between physics ticks for drawing.
func get_visual_points() -> PackedVector3Array:
	var points := PackedVector3Array(
		[player_a.rope_anchor.get_global_transform_interpolated().origin]
	)
	for link in _links:
		points.append(link.get_global_transform_interpolated().origin)
	points.append(player_b.rope_anchor.get_global_transform_interpolated().origin)
	return points


func get_links() -> Array[RigidBody3D]:
	return _links


## Pulls both players for one tick. Call between apply_command() and move().
func apply_tension(delta: float) -> void:
	if _links.is_empty():
		_ticks_until_build -= 1
		if _ticks_until_build <= 0:
			_build()
	_update_reel(delta)
	var points := get_taut_points()
	var over := _path_length(points) - rest_length() - slack_tolerance
	if over <= 0.0 or _links.is_empty():
		tension = 0.0
		_was_tight = false
		player_a.apply_rope_impulse(Vector3.ZERO, delta)
		player_b.apply_rope_impulse(Vector3.ZERO, delta)
		return

	var last := points.size() - 1
	var pull_a := points[0].direction_to(points[1])
	var pull_b := points[last].direction_to(points[last - 1])
	var separating := -(player_a.velocity.dot(pull_a) + player_b.velocity.dot(pull_b))

	if not _was_tight and separating > 0.5:
		snapped_tight.emit(separating)
	_was_tight = true

	var damping := 2.0 * damping_ratio * stiffness * minf(over / DAMPING_RAMP, 1.0)
	var impulse := (stiffness * stiffness * over + damping * separating) * delta
	if over > hard_limit:
		# Inelastic stop. Both players weigh the same, so each takes half.
		impulse = maxf(impulse, separating * 0.5)
	impulse = clampf(impulse, 0.0, max_pull * delta)
	tension = impulse / delta
	player_a.apply_rope_impulse(pull_a * impulse, delta)
	player_b.apply_rope_impulse(pull_b * impulse, delta)


## Takes rope in while anyone pulls and pays it out again afterwards.
func _update_reel(delta: float) -> void:
	var before := reel
	if not (player_a.is_pulling or player_b.is_pulling):
		reel = maxf(reel - reel_out_speed * delta, 0.0)
	elif tension < reel_strength:
		reel = minf(reel + reel_in_speed * delta, max_reel)
	if reel != before and not _links.is_empty():
		_apply_link_length()


## Moves the joints along the links, so the whole chain really gets shorter.
func _apply_link_length() -> void:
	var half := Vector3.UP * rest_length() / link_count * 0.5
	for i in _joints.size():
		var joint := _joints[i].get_rid()
		if i > 0:
			PhysicsServer3D.pin_joint_set_local_a(joint, half)
		if i < link_count:
			PhysicsServer3D.pin_joint_set_local_b(joint, -half)


## Evenly spaced points from player A to player B around the given corners.
func _points_along_path() -> PackedVector3Array:
	_path_to_lay[0] = player_a.rope_anchor.global_position
	_path_to_lay[-1] = player_b.rope_anchor.global_position
	var step := _path_length(_path_to_lay) / link_count
	var points := PackedVector3Array([_path_to_lay[0]])
	var walked := 0.0
	for i in range(1, _path_to_lay.size()):
		var from := _path_to_lay[i - 1]
		var length := from.distance_to(_path_to_lay[i])
		while points.size() < link_count and points.size() * step <= walked + length:
			points.append(from.move_toward(_path_to_lay[i], points.size() * step - walked))
		walked += length
	points.append(_path_to_lay[-1])
	return points


## An upright arc with the full length of the rope, so a new rope starts relaxed
## and flops to the floor instead of being squeezed between the players.
func _initial_points() -> PackedVector3Array:
	var from := player_a.rope_anchor.global_position
	var to := player_b.rope_anchor.global_position
	var chord := from.distance_to(to)
	var along := from.direction_to(to) if chord > 0.01 else Vector3.RIGHT
	var up := Vector3.UP.slide(along).normalized()
	if up.is_zero_approx():
		up = Vector3.RIGHT

	# Find the half angle of the arc: sin(angle) / angle = chord / length.
	var flat := 0.001
	var round_trip := PI - 0.001
	for i in 30:
		var middle := (flat + round_trip) * 0.5
		if sin(middle) / middle > chord / rest_length():
			flat = middle
		else:
			round_trip = middle
	var half_angle := flat
	var arc_radius := rest_length() * 0.5 / half_angle

	var center := (from + to) * 0.5 - up * arc_radius * cos(half_angle)
	var points := PackedVector3Array()
	for i in link_count + 1:
		var angle := lerpf(-half_angle, half_angle, float(i) / link_count)
		points.append(center + (along * sin(angle) + up * cos(angle)) * arc_radius)
	return points


func _create_link(from: Vector3, to: Vector3) -> RigidBody3D:
	var link := RigidBody3D.new()
	link.mass = link_mass
	link.collision_layer = link_layer
	link.collision_mask = link_mask
	link.continuous_cd = true
	link.can_sleep = false
	link.linear_damp = 0.4
	link.angular_damp = 3.0
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = link_length
	var collider := CollisionShape3D.new()
	collider.shape = shape
	link.add_child(collider)
	add_child(link)
	link.global_transform = Transform3D(
		Basis(Quaternion(Vector3.UP, from.direction_to(to))), (from + to) * 0.5
	)
	return link


func _create_joint(at: Vector3, a: PhysicsBody3D, b: PhysicsBody3D) -> PinJoint3D:
	var joint := PinJoint3D.new()
	add_child(joint)
	joint.global_position = at
	joint.node_a = joint.get_path_to(a)
	joint.node_b = joint.get_path_to(b)
	return joint
