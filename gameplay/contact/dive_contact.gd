extends RefCounted

const Runner = preload("res://gameplay/characters/player.gd")
const START := 1.0 / 15.0
const END := 7.0 / 15.0

var previous := PackedVector3Array()
var clock := 0.0
var fraction := INF
var target: Runner
var read_fingers := false
var fingers := PackedInt32Array()
var touched_hands := 0
var brush_time := -INF
var brush_side := 0
var glance_fraction := INF

func sample(tackler: Runner, carrier: Runner) -> PackedVector3Array:
	# Sample in the translating carrier frame so travelling together adds no sweep.
	var points := PackedVector3Array()
	for arm in [tackler.left_arm, tackler.right_arm]:
		for i in 3:
			points.append(tackler.skeleton.to_global(tackler.joint_position(arm[i])) - carrier.global_position)
	for bone: int in [carrier.pelvis, carrier.chest, carrier.legs[0][0], carrier.legs[0][1], carrier.legs[1][0], carrier.legs[1][1]]:
		points.append(carrier.skeleton.to_global(carrier.joint_position(bone)) - carrier.global_position)
	if read_fingers:
		for finger in fingers:
			points.append(tackler.skeleton.to_global(tackler.joint_position(finger)) - carrier.global_position)
	return points

func start(tackler: Runner, carrier: Runner, rear_quarter_chase := false) -> void:
	read_fingers = rear_quarter_chase
	if read_fingers and fingers.is_empty():
		for side in ["l", "r"]:
			fingers.append(tackler.skeleton.find_bone("middle_03_" + side))
	read_fingers = read_fingers and not fingers.has(-1)
	touched_hands = 0
	brush_time = -INF
	glance_fraction = INF
	previous = sample(tackler, carrier)
	target = carrier
	clock = 0.0
	fraction = INF

# If possession changed and the last tick was never queried, discard that
# interval. A new possession cannot inherit a hit from an earlier flight.
func resume(tackler: Runner, time: float) -> void:
	if time <= END and not is_equal_approx(clock, time) and is_instance_valid(target):
		previous = sample(tackler, target)
		clock = time
		fraction = INF
		touched_hands = 0
		brush_time = -INF
		glance_fraction = INF

func read(tackler: Runner, carrier: Runner, time: float) -> float:
	if not is_instance_valid(target) or target != carrier: return INF
	if is_equal_approx(time, clock): return fraction
	if clock >= END: return INF
	var current := sample(tackler, carrier)
	fraction = INF
	glance_fraction = INF
	if time >= START and time > clock:
		var first := clampf((START - clock) / (time - clock), 0.0, 1.0)
		var last := clampf((END - clock) / (time - clock), 0.0, 1.0)
		var travel := 0.0
		for i in current.size():
			travel = maxf(travel, previous[i].distance_to(current[i]))
		var steps := clampi(ceili(travel * (last - first) / 0.035), 1, 40)
		var pose := current.duplicate()
		for step in range(steps + 1):
			var t := lerpf(first, last, float(step) / steps)
			for i in pose.size():
				pose[i] = previous[i].lerp(current[i], t)
			if wrap_at(pose):
				fraction = t
				break
			if read_fingers:
				for hand in 2:
					if finger_brushes(pose, pose[12 + hand]):
						touched_hands |= 1 << hand
						brush_time = lerpf(clock, time, t)
						brush_side = 1 if pose[12 + hand].dot(carrier.global_basis.x) > 0.0 else -1
		# Give the wrists the entire authored reach to bind. Only a recent,
		# single-handed touch can turn the end of an otherwise missed dive.
		if time >= END and is_inf(fraction) and touched_hands in [1, 2] and END - brush_time <= 1.0 / 15.0:
			glance_fraction = last
	previous = current
	clock = time
	return fraction

func finger_brushes(p: PackedVector3Array, tip: Vector3) -> bool:
	# Distal finger pad against the lower jersey and the two moving thighs.
	for body: int in [6, 8, 10]:
		var end := p[body + 1]
		if body == 6: end = p[body].lerp(end, 0.45)
		var nearest := Geometry3D.get_closest_point_to_segment(tip, p[body], end)
		var radius := 0.16 if body == 6 else 0.14
		if tip.distance_squared_to(nearest) <= (radius + 0.018) ** 2: return true
	return false

func wrap_at(p: PackedVector3Array) -> bool:
	for shoulder: int in [0, 3]:
		var wrist := p[shoulder + 2]
		for body: int in [6, 8, 10]:
			var nearest := Geometry3D.get_closest_point_to_segment(wrist, p[body], p[body + 1])
			var gap := wrist.distance_to(nearest)
			var radius := 0.23 if body == 6 else 0.14
			if gap <= radius: return true
		for i in range(shoulder, shoulder + 2):
			var pair := Geometry3D.get_closest_points_between_segments(p[i], p[i + 1], p[6], p[7])
			if pair[0].distance_squared_to(pair[1]) <= 0.12 * 0.12: return true
	return false
