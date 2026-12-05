extends RefCounted

# The first two poses of the loose-ball and tackle reaches are still on foot.
const QUICK_PLANT := 2.0 / 15.0
const TURN_RATE := 4.5

static func target(entry: Vector3, stick: Vector2, limit: float) -> Vector3:
	if stick.is_zero_approx(): return entry
	var desired := Vector3(stick.x, 0, stick.y).normalized()
	var angle := clampf(entry.signed_angle_to(desired, Vector3.UP), -limit, limit)
	return entry.rotated(Vector3.UP, angle * minf(stick.length(), 1.0))

static func steer(line: Vector3, entry: Vector3, stick: Vector2, limit: float, dt: float) -> Vector3:
	if dt <= 0.0 or stick.is_zero_approx(): return line
	var angle := line.signed_angle_to(target(entry, stick, limit), Vector3.UP)
	return line.rotated(Vector3.UP, clampf(angle, -TURN_RATE * dt, TURN_RATE * dt))
