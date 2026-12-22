extends Node3D
# The captain. Walks on the deck (ship coordinates) or on an island (world coordinates).

const SPEED := 4.5

var _legs: Array[Node3D] = []
var _walk := 0.0

func _ready() -> void:
	var coat := Color(0.35, 0.03, 0.03)
	var black := Color(0.03, 0.025, 0.025)
	for x in [-0.14, 0.14]:
		var hip := Node3D.new()
		hip.position = Vector3(x, 0.75, 0)
		add_child(hip)
		_legs.append(hip)
		MeshKit.add(hip, MeshKit.box(Vector3(0.18, 0.75, 0.2)), black, Vector3(0, -0.375, 0))
	MeshKit.add(self, MeshKit.box(Vector3(0.52, 0.7, 0.3)), coat, Vector3(0, 1.1, 0))
	MeshKit.add(self, MeshKit.box(Vector3(0.34, 0.34, 0.3)), Color(0.55, 0.35, 0.22), Vector3(0, 1.64, 0))
	MeshKit.add(self, MeshKit.cylinder(0.38, 0.38, 0.06, 10), black, Vector3(0, 1.82, 0))
	MeshKit.add(self, MeshKit.cylinder(0.17, 0.22, 0.22, 10), black, Vector3(0, 1.94, 0))

# height_at(x, z) returns the ground height, or -INF where one cannot stand.
# max_rise is the steepest slope that can be climbed.
func walk(delta: float, direction: Vector3, height_at: Callable, max_rise: float) -> void:
	var moving := direction.length() > 0.1
	if moving:
		var scale_factor := maxf(global_basis.get_scale().x, 0.1)
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 1.0 - exp(-12.0 * delta))
		# Faster on land, where there is more ground to cover
		var left := SPEED * (1.6 if scale_factor < 1.05 and scale_factor > 0.95 else 1.0) * delta / scale_factor
		while left > 0.0:  # small steps, so walls hold even at low frame rates
			var step := minf(left, 0.08)
			left -= step
			# Try the full step first, then slide along one axis
			for move in [direction, Vector3(direction.x, 0, 0), Vector3(0, 0, direction.z)]:
				var next: Vector3 = position + move * step
				var h: float = height_at.call(next.x, next.z)
				if h > -1000.0 and h - position.y < max_rise * step + 0.02 and position.y - h < 1.0:
					position = Vector3(next.x, h, next.z)
					break
	_walk = _walk + delta * 10.0 if moving else 0.0
	_legs[0].rotation.x = sin(_walk) * 0.6
	_legs[1].rotation.x = -sin(_walk) * 0.6
