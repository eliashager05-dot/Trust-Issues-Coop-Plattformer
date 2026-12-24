class_name LandingMarker
extends RayCast3D
## Shows where an airborne player will land, which makes 3D jumps readable.

@onready var _decal: MeshInstance3D = $Disc


func _physics_process(_delta: float) -> void:
	_decal.visible = is_colliding() and get_collision_normal().y > 0.3
	if not _decal.visible:
		return
	var distance := global_position.y - get_collision_point().y
	_decal.global_position = get_collision_point() + Vector3.UP * 0.03
	_decal.scale = Vector3.ONE * clampf(1.0 - distance * 0.06, 0.35, 1.0)
