class_name RopeVisual
extends MeshInstance3D
## Draws the rope as one smooth tube through the physics links.

const SIDES := 8
const STEPS_PER_LINK := 3

@export var material: ShaderMaterial
## Pull in m/s² at which the rope is drawn fully strained.
@export var strained_pull := 60.0

var _mesh := ImmediateMesh.new()
var _strain := 0.0

@onready var _rope: Rope = get_parent()


func _ready() -> void:
	mesh = _mesh
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_transform = Transform3D.IDENTITY


func _process(delta: float) -> void:
	if _rope.player_a == null:
		return
	var target := clampf(_rope.tension / strained_pull, 0.0, 1.0)
	_strain = lerpf(_strain, target, 1.0 - exp(-12.0 * delta))
	material.set_shader_parameter(&"strain", _strain)
	_draw_tube(_smooth(_rope.get_visual_points()))


func _smooth(points: PackedVector3Array) -> PackedVector3Array:
	var smooth := PackedVector3Array()
	var last := points.size() - 1
	for i in last:
		var before := points[maxi(i - 1, 0)]
		var after := points[mini(i + 2, last)]
		for step in STEPS_PER_LINK:
			var weight := float(step) / STEPS_PER_LINK
			smooth.append(points[i].cubic_interpolate(points[i + 1], before, after, weight))
	smooth.append(points[last])
	return smooth


func _draw_tube(path: PackedVector3Array) -> void:
	_mesh.clear_surfaces()
	var rings: Array[PackedVector3Array] = []
	var lengths := PackedFloat32Array()
	var length := 0.0
	var side := Vector3.ZERO
	for i in path.size():
		var tangent := path[maxi(i - 1, 0)].direction_to(path[mini(i + 1, path.size() - 1)])
		# Carry the previous side vector along so the tube never twists.
		side = side.slide(tangent) if i > 0 and not tangent.is_zero_approx() else side
		if side.length_squared() < 0.0001:
			side = tangent.cross(Vector3.UP if absf(tangent.y) < 0.9 else Vector3.RIGHT)
		side = side.normalized()
		var up := tangent.cross(side).normalized()
		var ring := PackedVector3Array()
		for s in SIDES + 1:
			var angle := TAU * s / SIDES
			ring.append(side * cos(angle) + up * sin(angle))
		rings.append(ring)
		if i > 0:
			length += path[i - 1].distance_to(path[i])
		lengths.append(length)

	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	for i in range(1, path.size()):
		for s in SIDES:
			for corner: Vector2i in [
				Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1),
				Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1),
			]:
				var ring_index := i - 1 + corner.x
				var normal := rings[ring_index][s + corner.y]
				_mesh.surface_set_normal(normal)
				_mesh.surface_set_uv(
					Vector2(float(s + corner.y) / SIDES, lengths[ring_index])
				)
				_mesh.surface_add_vertex(path[ring_index] + normal * _rope.radius)
	_mesh.surface_end()
