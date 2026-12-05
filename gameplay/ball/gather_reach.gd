extends RefCounted

const Ball = preload("res://gameplay/ball/rugby_ball.gd")
const SKIN := Vector3(0.045, 0.045, 0.045)
var previous := PackedVector3Array()
var previous_frame := -2
var previous_ball := Vector3.INF
var previous_release := -1

# Four points relative to the oval: palm and outer forearm on each side.
# Sweep both actor and ball over the same interval; independent sweeps could
# award a ball that crossed the right spot before the runner arrived.
func touches(ball: Ball, points: PackedVector3Array, allow_single: bool, hand: int) -> bool:
	var frame := Engine.get_physics_frames()
	var continuous := previous_frame == frame - 1 and previous_release == ball.release_number and previous_ball.distance_squared_to(ball.global_position) < 1.0
	var inverse := ball.global_basis.inverse()
	var radii := Ball.RADII + SKIN
	var steps := 1
	for i in points.size():
		points[i] -= ball.global_position
		if continuous:
			steps = maxi(steps, ceili(previous[i].distance_to(points[i]) / 0.07))
	# Resets and teleports are discontinuities, not catchable paths.
	if steps > 12: continuous = false
	if not continuous: steps = 1
	var caught := false
	for step in range(1, steps + 1):
		var local := PackedVector3Array()
		for i in points.size():
			var offset := previous[i].lerp(points[i], float(step) / steps) if continuous else points[i]
			local.append((inverse * offset) / radii)
		if in_hands(local, allow_single, hand):
			caught = true
			break
	previous = points
	previous_ball = ball.global_position
	previous_frame = frame
	previous_release = ball.release_number
	return caught

static func in_hands(p: PackedVector3Array, allow_single: bool, hand: int) -> bool:
	var left := p[0].length_squared() <= 1.0
	var right := p[2].length_squared() <= 1.0
	if hand != 0: return left if hand < 0 else right
	if (left and right) or (allow_single and (left or right)): return true
	# A cradle requires the oval between the forearms. An outside elbow
	# brushing the ball is insufficient.
	var l := Geometry3D.get_closest_point_to_segment(Vector3.ZERO, p[0], p[1])
	var r := Geometry3D.get_closest_point_to_segment(Vector3.ZERO, p[2], p[3])
	return l.dot(r) <= 0.0 and maxf(l.length_squared(), r.length_squared()) <= 1.4
