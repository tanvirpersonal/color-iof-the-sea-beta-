class_name Waves
# Single source of truth for the sea. The shader receives these values from main.gd.

const DIRS := [Vector2(1.0, 0.1), Vector2(0.8, 0.6), Vector2(0.95, -0.35), Vector2(0.4, 0.9), Vector2(0.7, -0.7), Vector2(-0.1, 1.0)]
const LENGTHS := [90.0, 55.0, 34.0, 21.0, 13.0, 8.0]
const CALM := [0.35, 0.25, 0.15, 0.10, 0.06, 0.03]
const STORM := [2.4, 1.5, 0.8, 0.45, 0.22, 0.1]
const CHOP := 0.75

static var storm := 0.0  # 0 = calm, 1 = storm

# xy = direction, z = wave number, w = amplitude
static func params() -> PackedVector4Array:
	var out := PackedVector4Array()
	for i in DIRS.size():
		var d: Vector2 = DIRS[i].normalized()
		out.append(Vector4(d.x, d.y, TAU / LENGTHS[i], lerpf(CALM[i], STORM[i], storm)))
	return out

static func height(x: float, z: float, t: float) -> float:
	var waves := params()
	var p := Vector2(x, z)
	# Gerstner waves move points sideways, so search for the point that lands on (x, z)
	var q := p
	for n in 3:
		var offset := Vector2.ZERO
		for w in waves:
			var d := Vector2(w.x, w.y)
			offset += d * (CHOP * w.w * cos(w.z * d.dot(q) - sqrt(9.8 * w.z) * t))
		q = p - offset
	var h := 0.0
	for w in waves:
		h += w.w * sin(w.z * Vector2(w.x, w.y).dot(q) - sqrt(9.8 * w.z) * t)
	return h
