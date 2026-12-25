@tool
class_name BouncePad
extends Block
## Throws anybody who lands on it into the air.

@export var bounce_speed := 15.0

var _squash := 0.0


func _process(delta: float) -> void:
	_squash = lerpf(_squash, 0.0, 1.0 - exp(-8.0 * delta))
	if _mesh:
		_mesh.scale.y = 1.0 + sin(_squash * 20.0) * _squash * 0.3


func bounce(player: Player) -> void:
	player.launch(bounce_speed)
	_squash = 1.0
