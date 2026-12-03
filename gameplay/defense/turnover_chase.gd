extends RefCounted

const Guard = preload("res://gameplay/defense/gate_defender.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const Support = preload("res://gameplay/attack/support_run.gd")

# The return travels towards the entry gate (+Z). Give the point chaser the
# carrier's line, then stagger the cover runners inside their own channels.
static func advance(dt: float, carrier: Guard, guards: Array[Guard], members: Array[Support],
		controlled: Runner, motion: Vector3, gate: Vector3, tackler: Runner) -> Support:
	var at := carrier.global_position
	var travel := Vector3(carrier.speed_x, 0, carrier.speed_z)
	var point := controlled
	var best := controlled.time_to_play(motion, at, travel) if controlled.leap_time < 0.0 else INF
	for member in members:
		if member.runner.leap_time >= 0.0: continue
		var time := member.runner.time_to_play(member.motion, at, travel)
		if time < best:
			best = time
			point = member.runner
	var contact: Support
	for member in members:
		if member.runner == tackler: continue
		var target := at + travel * clampf(best, 0.12, 0.8)
		if tackler or member.runner != point:
			var width := member.lane_x - at.x
			target.x += width * 0.55
			target.z += (3.0 if tackler else 1.4) + minf(4.0, absf(width) * 0.22)
		target.x = clampf(target.x, carrier.lateral_bounds.x, carrier.lateral_bounds.y)
		target.z = minf(target.z, gate.z + 1.0)
		member.runner.advance_catch_leap(dt)
		member.advance(dt, at, travel, false, target)
		var gap := (at - member.runner.global_position).slide(Vector3.UP)
		if not tackler and not contact and member.runner.leap_time < 0.0 and gap.length_squared() <= 0.92 * 0.92:
			if (-member.runner.global_basis.z).dot(gap.normalized()) > 0.45 and member.motion.dot(gap.normalized()) > 0.25:
				contact = member
	for guard in guards:
		if guard == carrier: continue
		if guard.athlete.committed_to_jump():
			guard.travel_with_jump(dt)
		elif guard.available_to_track() and guard.wrong_foot_time < 0.0:
			var width := guard.home.x - carrier.home.x
			var target := Vector3(lerpf(guard.home.x, at.x, 0.18), 0, at.z - 2.0 - absf(width) * 0.18)
			var desired := ((target - guard.position) * 2.5).limit_length(guard.athlete.sprint_speed())
			var pace := Vector3(guard.speed_x, 0, guard.speed_z).move_toward(desired, 18.0 * dt)
			guard.position = Support.Pitch.constrain_carrier(guard.position, pace * dt)
			guard.speed_x = pace.x
			guard.speed_z = pace.z
			guard.proximity = 0.0
			if pace.length_squared() > 0.25:
				guard.athlete.rotation.y = rotate_toward(guard.athlete.rotation.y, atan2(-pace.x, -pace.z), 6.0 * dt)
		guard.advance(dt)
		if (guard.dive_time >= 0.0 and guard.missed_dive_finished()) or guard.ready_to_reset(at):
			guard.begin_recovery()
		elif guard.waiting_for_clearance and guard.global_position.distance_squared_to(at) > 0.80 * 0.80:
			guard.waiting_for_clearance = false
			guard.collision_layer = Guard.Physics.Layer.DUMMY
	return contact
