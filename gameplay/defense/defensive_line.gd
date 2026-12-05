extends RefCounted

const Guard = preload("res://gameplay/defense/gate_defender.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const Support = preload("res://gameplay/attack/support_run.gd")
const SWITCH_MARGIN := 0.85
const STANDING_CLEARANCE := 0.78

const Landing = preload("res://gameplay/ball/landing_marker.gd")
const KICK_READ_TIME := 0.14
var kick_guard: Guard
var kick_point := Vector3.ZERO

var carrier: Runner
const JOIN_WINDOW := 0.18
var seam_helper: Guard
var pressure: Guard
var marks: Dictionary[Guard, Runner] = {}
# A guard on the edge can have an uncovered attacker beyond their own mark.
var outside: Dictionary[Runner, Guard] = {}
var beaten: Guard
var cover_chaser: Guard

func clear() -> void:
	kick_guard = null
	carrier = null
	pressure = null
	seam_helper = null
	beaten = null
	cover_chaser = null
	marks.clear()
	outside.clear()

func assign(ball_carrier: Runner, motion: Vector3, guards: Array[Guard], supports: Array[Support]) -> void:
	var available: Array[Guard] = []
	for guard in guards:
		if guard.available_to_track(): available.append(guard)
	if available.is_empty():
		clear()
		return

	var nearest := available[0]
	var best := INF
	for guard in available:
		var distance := guard.position.distance_to(ball_carrier.position)
		# A small advantage for the incumbent prevents swaps on every crossing step.
		if (carrier == ball_carrier and guard == pressure) or marks.get(guard) == ball_carrier:
			distance -= SWITCH_MARGIN
		if distance < best:
			best = distance
			nearest = guard
	if carrier == ball_carrier and pressure in available:
		var gap := ball_carrier.position - pressure.position
		var closing := Vector3(pressure.speed_x, 0, pressure.speed_z) - motion
		var contact_near := gap.length() <= 1.8 or (gap - closing * 0.32).length() <= 1.8
		if contact_near and marks.size() == mini(available.size() - 1, supports.size()):
			var intact := true
			for guard in marks:
				if guard not in available: intact = false
			if intact: return

	carrier = ball_carrier
	pressure = nearest
	available.erase(pressure)
	var threats: Array[Runner] = []
	for member in supports: threats.append(member.runner)
	threats.sort_custom(func(a: Runner, b: Runner) -> bool:
		var ax := absf(a.position.x - carrier.position.x)
		var bx := absf(b.position.x - carrier.position.x)
		if is_equal_approx(ax, bx):
			return a.position.distance_squared_to(carrier.position) < b.position.distance_squared_to(carrier.position)
		return ax < bx)
	var previous := marks
	marks = {}
	outside.clear()
	for runner in threats:
		if available.is_empty():
			# The widest covered threat on this side has the two-on-one read.
			var edge := pressure
			var side := signf(runner.position.x - carrier.position.x)
			var widest := 0.0
			for guard in marks:
				var width := (marks[guard].position.x - carrier.position.x) * side
				if width > widest:
					widest = width
					edge = guard
			outside[runner] = edge
			continue
		best = INF
		for guard in available:
			var distance := guard.position.distance_to(runner.position)
			if previous.get(guard) == runner: distance -= SWITCH_MARGIN
			if distance < best:
				best = distance
				nearest = guard
		marks[nearest] = runner
		available.erase(nearest)

func read_line_break(motion: Vector3, guards: Array[Guard]) -> void:
	if not pressure: return
	if not beaten:
		if carrier.position.z >= pressure.position.z - 0.65: return
		beaten = pressure
	var intercept := carrier.position + motion * 0.75
	var best := INF
	var next: Guard
	for guard in guards:
		if guard == beaten or not guard.available_to_track(): continue
		var cost := guard.position.distance_to(intercept)
		if guard == cover_chaser: cost -= SWITCH_MARGIN
		if cost < best:
			best = cost
			next = guard
	cover_chaser = next

func pursuit_point(guard: Guard, motion: Vector3) -> Vector3:
	if not beaten: return Vector3.INF
	if guard == cover_chaser: return carrier.position + motion * 0.75
	if guard == beaten: return carrier.position + motion * 0.20
	# Keep the inside runners staggered by their original spacing for the cutback.
	var inset := clampf((guard.home.x - beaten.home.x) * 0.42, -7.0, 7.0)
	return carrier.position + Vector3(inset, 0.0, absf(inset) * 0.40)

func cover_point(guard: Guard, hold_channel := false) -> Vector3:
	if not is_instance_valid(pressure) or guard == pressure: return Vector3.INF
	if hold_channel:
		return guard.home + Vector3.RIGHT * (pressure.position.x - pressure.home.x)
	if not marks.has(guard):
		var inside := signf(guard.home.x - pressure.home.x)
		return Vector3(carrier.position.x + inside * 0.58, 0, pressure.position.z)
	var mark := marks[guard]
	var side := signf(mark.position.x - carrier.position.x)
	# Hold the inside shoulder a step deeper than the defender on the ball.
	var depth := maxf(guard.home.z, pressure.position.z - 0.8)
	return Vector3(mark.position.x - side * 0.45, 0, minf(mark.position.z - 0.75, depth))

func tackle_cover(guard: Guard, ball_at: Vector3) -> Vector3:
	var channel := guard.home.x
	if marks.has(guard):
		var receiver := marks[guard]
		channel = move_toward(receiver.position.x, ball_at.x, 0.45)
	# Leave room for the grounded players while staying across from the next receiver.
	return Vector3(channel, 0, maxf(-Guard.Pitch.DEAD_BALL + Guard.Pitch.CARRIER_RADIUS, ball_at.z - 2.0))

func limit_standing_step(guard: Guard, start: Vector3, teammates: Array[Guard], dt: float, _holding_line := false) -> void:
	if not guard.available_to_track(): return
	var step := guard.position - start
	var length := step.length()
	if length < 0.00001: return
	var heading := step / length
	var allowed := length
	for other in teammates:
		if other == guard or not other.available_to_track(): continue
		# Sweep this step against the teammate. Shortening the actual step also
		# preserves gate bounds and the clearance already reserved for the carrier.
		var gap := (other.position - start).slide(Vector3.UP)
		var along := gap.dot(heading)
		if along <= 0.0 or along > allowed + STANDING_CLEARANCE: continue
		var perpendicular_sq := maxf(0.0, gap.length_squared() - along * along)
		if perpendicular_sq >= STANDING_CLEARANCE * STANDING_CLEARANCE: continue
		var first := along - sqrt(STANDING_CLEARANCE * STANDING_CLEARANCE - perpendicular_sq)
		allowed = minf(allowed, maxf(0.0, first))
	if allowed < length:
		guard.position = start + heading * allowed
		guard.speed_x = heading.x * allowed / dt
		guard.speed_z = heading.z * allowed / dt

func press_on_pass(guard: Guard, ball_x: float) -> Vector3:
	if not is_instance_valid(pressure) or not guard.available_to_track(): return Vector3.INF
	var target := cover_point(guard)
	var limit_z := carrier.position.z - 0.85
	if guard == pressure:
		# The passer's defender follows the release across one shoulder.
		target = carrier.position
		target.x += clampf(ball_x - carrier.position.x, -1.2, 1.2)
	elif marks.has(guard):
		# Step with inside pressure, leaving the edge its own read on the pass.
		limit_z = minf(marks[guard].position.z - 0.85, pressure.position.z + 0.20)
	else:
		return Vector3.INF
	target.z = minf(guard.position.z + 0.9, limit_z)
	return target

func reads_receiver(guard: Guard, runner: Runner) -> bool:
	if not runner: return false
	if outside.get(runner) == guard: return true
	return marks.get(guard) == runner and outside.find_key(guard) != null

func read_pass(guard: Guard, runner: Runner, catch_at: Vector3, seconds: float) -> Vector3:
	var side := signf(runner.position.x - carrier.position.x)
	var meet := catch_at + Vector3(-side * 0.18, 0, -0.64)
	# Only come up if our feet can get there by the catch. Otherwise slide
	# across from the inside and keep depth for the next phase.
	var travel := guard.position.distance_to(meet)
	if travel <= Guard.SHUFFLE_SPEED * seconds + 0.30:
		return meet
	return Vector3(catch_at.x - side * 0.80, 0, minf(guard.position.z, meet.z))

func read_kick(ball: Runner.Ball, gravity: float, guards: Array[Guard]) -> void:
	var previous := kick_guard
	kick_guard = null
	var origin := ball.global_position
	var travel := ball.linear_velocity
	var horizontal := travel.slide(Vector3.UP)
	var turf := Landing.time_to_turf(origin, travel, gravity)
	var end := turf + 1.5
	var first := INF
	# Check the live flight through fielding height, then the likely roll. A bounce
	# or a block changes both the chosen runner and their meeting point on the next tick.
	for sample in range(ceili(end / 0.10) + 1):
		var t := minf(float(sample) * 0.10, end)
		var air := minf(t, turf)
		var height := origin.y + travel.y * air - 0.5 * gravity * air * air
		var can_plan_jump := t >= Runner.LEAP_PLANT + 0.5 * Runner.LEAP_AIR and travel.y < gravity * t
		if height > (Runner.HIGH_GRIP_HEIGHT if can_plan_jump else 1.65): continue
		var roll := (1.0 - exp(-ball.roll_drag() * (t - air))) / ball.roll_drag()
		var point := origin.slide(Vector3.UP) + horizontal * (air + roll)
		for guard in guards:
			if not guard.available_to_track() or guard.wrong_foot_time >= 0.0: continue
			if not guard.free_tracking and (absf(point.z - guard.home.z) > 0.85 or absf(point.x - guard.home.x) > guard.HALF_WIDTH + 0.65):
				continue
			var gap := point - guard.position
			var speed := guard.athlete.sprint_speed() if guard.free_tracking else Guard.SHUFFLE_SPEED
			var turn := (-guard.athlete.basis.z).angle_to(gap.normalized()) / 5.0 if gap.length() > 1.0 else 0.0
			var moving := Vector3(guard.speed_x, 0, guard.speed_z).dot(gap.normalized())
			var arrival := turn + maxf(0.0, gap.length() - 0.6) / speed
			if gap.length() > 1.0: arrival += maxf(0.0, speed - moving) / (2.0 * Guard.SHUFFLE_ACCELERATION)
			if arrival > t and t < end: continue
			var cost := maxf(arrival, t) + 0.12 * arrival
			if previous == guard: cost -= 0.12
			if cost < first:
				first = cost
				kick_guard = guard
				kick_point = point
		if is_finite(first): break
