extends "res://gameplay/defense/defensive_line.gd"

# Training spawns the line from left to right. Keep those roles even when a
# defender is on the ground; the nearest available neighbour covers the gap.
var line: Array[Guard] = []
var spacing := 0.0
var carrier_motion := Vector3.ZERO

func clear() -> void:
	super.clear()
	line.clear()

func channel_x(guard: Guard, ball_x: float) -> float:
	return guard.home.x + clampf((ball_x - guard.home.x) * 0.28, -spacing * 0.65, spacing * 0.65)

func assign(ball_carrier: Runner, motion: Vector3, guards: Array[Guard], supports: Array[Support]) -> void:
	if line.is_empty():
		line.assign(guards)
		spacing = (line.back().home.x - line.front().home.x) / (line.size() - 1)
	var changed := carrier != ball_carrier
	carrier = ball_carrier
	carrier_motion = motion
	var active: Array[Guard] = []
	for guard in line:
		if guard.available_to_track() and guard.wrong_foot_time < 0.0:
			active.append(guard)
	marks.clear()
	outside.clear()
	if changed:
		beaten = null
		cover_chaser = null
	seam_helper = null
	if active.is_empty():
		pressure = null
		return
	pressure = choose_point(active, changed)
	if beaten: cover_chaser = pressure
	assign_side(-1, active, supports)
	assign_side(1, active, supports)
	if not beaten:
		seam_helper = read_seam()

func read_seam() -> Guard:
	# A runner holding the seam gives the adjacent defender time to squeeze.
	# A runner travelling across it keeps the handoff and the outside pass live.
	var forward := -carrier_motion.z
	var gap := carrier.position.z - pressure.position.z
	if gap < -0.1 or forward < 1.0: return null
	var seconds := maxf(0.0, gap) / maxf(forward, forward + pressure.speed_z)
	if seconds > 1.45: return null
	var at := carrier.position + carrier_motion * seconds
	var slot := line.find(pressure)
	for side: int in [-1, 1]:
		var index := slot + side
		if index < 0 or index >= line.size(): continue
		var helper := line[index]
		if not helper.available_to_track() or helper.wrong_foot_time >= 0.0: continue
		var boundary := (channel_x(helper, at.x) + channel_x(pressure, at.x)) * 0.5
		if absf(at.x - boundary) > SWITCH_MARGIN: continue
		if marks.has(helper):
			if absf(carrier_motion.x) > forward * 0.40: continue
			if not pressure.fixed_on(carrier, carrier_motion) and absf(carrier.position.x - boundary) > 0.38: continue
		var shoulder_x := at.x + side * 0.62
		if absf(helper.position.x - shoulder_x) <= 1.15 + Guard.SHUFFLE_SPEED * (seconds + JOIN_WINDOW):
			return helper
	return null

func choose_point(active: Array[Guard], changed: bool) -> Guard:
	var bx := carrier.position.x
	var owner := active[0]
	for guard in active:
		if absf(channel_x(guard, bx) - bx) < absf(channel_x(owner, bx) - bx): owner = guard
	if changed or not is_instance_valid(pressure): return owner
	if pressure not in active:
		# A missed tackle leaves the adjacent channels responsible for cover.
		if not beaten and carrier.position.z < pressure.position.z - 0.65: beaten = pressure
		return nearest_cover(active, pressure)
	if beaten: return pressure

	var gap := carrier.position - pressure.position
	if gap.z < -0.65:
		beaten = pressure
		return nearest_cover(active, pressure)
	if owner == pressure: return pressure
	if pressure.fixed_on(carrier, carrier_motion): return pressure

	var idx := active.find(pressure)
	var direction := signi(active.find(owner) - idx)
	var neighbour := active[idx + direction]
	var boundary := (channel_x(pressure, bx) + channel_x(neighbour, bx)) * 0.5
	var depth := carrier.position.z - neighbour.position.z
	var seconds := clampf(depth / maxf(2.5, -carrier_motion.z), 0.0, 1.2)
	var can_contain := absf(bx - neighbour.position.x) <= 1.25 + Guard.CONTAIN_SPEED * seconds
	if (bx - boundary) * direction > SWITCH_MARGIN and depth >= -0.35 and can_contain:
		return neighbour
	return pressure

func nearest_cover(active: Array[Guard], lost: Guard) -> Guard:
	var slot := line.find(lost)
	var intercept := carrier.position + carrier_motion * 0.45
	var best := INF
	var helper := active.front() as Guard
	for side: int in [-1, 1]:
		var i := slot + side
		while i >= 0 and i < line.size():
			if line[i] in active:
				var cost := line[i].position.distance_squared_to(intercept)
				if cost < best:
					best = cost
					helper = line[i]
				break
			i += side
	return helper

func assign_side(side: int, active: Array[Guard], supports: Array[Support]) -> void:
	var bx := carrier.position.x
	var threats: Array[Runner] = []
	for member in supports:
		if (member.runner.position.x - bx) * side > 0: threats.append(member.runner)
	threats.sort_custom(func(a: Runner, b: Runner) -> bool: return side * a.position.x < side * b.position.x)
	var slot := active.find(pressure) + side
	var edge := pressure
	for threat in threats:
		if slot >= 0 and slot < active.size() and active[slot] == beaten: slot += side
		if slot < 0 or slot >= active.size():
			outside[threat] = edge
		else:
			edge = active[slot]
			marks[edge] = threat
			slot += side

func cover_point(guard: Guard, _hold_channel := false) -> Vector3:
	if not pressure or guard == pressure: return Vector3.INF
	var bx := carrier.position.x
	var x := channel_x(guard, bx)
	if marks.has(guard):
		var threat_x := marks[guard].position.x
		var inside := threat_x - signf(threat_x - bx) * 0.45
		x += clampf(inside - x, -spacing * 0.30, spacing * 0.30)
	var to_line := maxf(0.0, carrier.position.z - pressure.position.z)
	var time_to_line := to_line / maxf(3.0, -carrier_motion.z)
	var urgency := 1.0 - smoothstep(0.45, 2.2, time_to_line)
	var places := absi(line.find(guard) - line.find(pressure))
	var drop := 0.15 + maxi(0, places - 1) * lerpf(0.12, 0.75, urgency)
	var depth := maxf(-Guard.Pitch.HALF_LENGTH + 0.35, pressure.position.z - drop)
	return Vector3(x, 0, depth)

func pursuit_point(guard: Guard, motion: Vector3) -> Vector3:
	if beaten and (guard == beaten or guard == cover_chaser):
		return carrier.position + motion * (0.55 if guard == cover_chaser else 0.20)
	return Vector3.INF

func press_on_pass(guard: Guard, ball_x: float) -> Vector3:
	if not pressure or not guard.available_to_track(): return Vector3.INF
	if guard == pressure: return super.press_on_pass(guard, ball_x)
	var target := cover_point(guard)
	target.x += channel_x(guard, ball_x) - channel_x(guard, carrier.position.x)
	target.z = minf(target.z + 0.9, carrier.position.z - 0.85)
	return target

func reads_receiver(guard: Guard, runner: Runner) -> bool:
	if not runner or marks.get(guard) != runner or not guard.available_to_track(): return false
	# A jam needs someone beyond the marker who can cover the vacated edge.
	var direction := signi(line.find(guard) - line.find(pressure))
	var next := line.find(guard) + direction
	if next < 0 or next >= line.size() or outside.find_key(guard) != null: return false
	var cover := line[next]
	return cover.available_to_track() and cover.wrong_foot_time < 0.0 and cover.position.z <= guard.position.z + 0.8 and cover.position.distance_to(guard.position) <= spacing * 1.25

func read_pass(guard: Guard, runner: Runner, catch_at: Vector3, seconds: float) -> Vector3:
	var meet := catch_at + Vector3(-signf(runner.position.x - carrier.position.x) * 0.22, 0, -0.65)
	var outward := signf(guard.home.x - pressure.home.x)
	var inside_shoulder := (meet.x - guard.position.x) * outward <= 0.30
	if inside_shoulder and guard.position.distance_to(meet) <= Guard.SHUFFLE_SPEED * seconds + 0.30: return meet
	return press_on_pass(guard, catch_at.x)

func limit_standing_step(guard: Guard, start: Vector3, teammates: Array[Guard], dt: float, holding_line := false) -> void:
	if holding_line and not beaten and guard.available_to_track():
		var slot := line.find(guard)
		if slot >= 0:
			var direction := int(signf(guard.position.x - start.x))
			var neighbour := slot + direction
			while direction != 0 and neighbour >= 0 and neighbour < line.size():
				var other := line[neighbour]
				if other.available_to_track():
					var edge := (channel_x(guard, carrier.position.x) + channel_x(other, carrier.position.x)) * 0.5 + direction * (SWITCH_MARGIN + 0.65)
					var room := maxf(0.0, minf(direction * (edge - start.x), direction * (other.position.x - start.x) - STANDING_CLEARANCE))
					guard.position.x = start.x + direction * minf(room, absf(guard.position.x - start.x))
					guard.speed_x = (guard.position.x - start.x) / dt
					break
				neighbour += direction
	super.limit_standing_step(guard, start, teammates, dt)
