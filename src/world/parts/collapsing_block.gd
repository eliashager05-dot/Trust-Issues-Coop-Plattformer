@tool
class_name CollapsingBlock
extends MovingBlock
## Shakes when somebody steps on it, then drops, then comes back.

const NEVER := -1000.0

@export_group("Collapse")
@export var shake_time := 0.7
@export var gone_time := 3.5
@export var drop_distance := 14.0

## Clock time at which somebody stepped on it.
var triggered_at := NEVER


## Returns true if this really starts a collapse.
func trigger(clock: float) -> bool:
	if clock - triggered_at < shake_time + gone_time and clock >= triggered_at:
		return false
	triggered_at = clock
	return true


func pose_at(clock: float) -> Transform3D:
	var pose := super(clock)
	var age := clock - triggered_at
	if age < 0.0 or age > shake_time + gone_time:
		return pose
	if age < shake_time:
		var shake := 0.05 * age / shake_time
		return pose.translated_local(Vector3(sin(age * 70.0) * shake, 0.0, cos(age * 55.0) * shake))
	var fallen := 0.5 * 24.0 * pow(age - shake_time, 2.0)
	return pose.translated_local(Vector3.DOWN * minf(fallen, drop_distance))


func advance(clock: float, delta: float) -> void:
	super(clock, delta)
	# At the bottom it hides, so nothing is seen or felt when it jumps back.
	var age := clock - triggered_at
	var fall_time := sqrt(2.0 * drop_distance / 24.0)
	var gone := age > shake_time + fall_time and age < shake_time + gone_time
	visible = not gone
	_shape.disabled = gone
