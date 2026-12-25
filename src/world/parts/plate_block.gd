@tool
class_name PlateBlock
extends MovingBlock
## Moves along travel while a pressure plate is held down, and back otherwise.

@export_group("Plates")
@export var plates: Array[PressurePlate] = []
## Seconds from one end to the other.
@export var move_time := 1.6

## 0 at the start, 1 at the end of travel.
var progress := 0.0


func advance(_clock: float, delta: float) -> void:
	var held := plates.any(func(plate: PressurePlate) -> bool: return plate.is_pressed)
	progress = move_toward(progress, 1.0 if held else 0.0, delta / move_time)
	transform = _start.translated_local(travel * smoothstep(0.0, 1.0, progress))
