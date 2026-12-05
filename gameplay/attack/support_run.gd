extends RefCounted

const Runner = preload("res://gameplay/characters/player.gd")
const Pitch = preload("res://gameplay/field/pitch.gd")
const WIDTH := 5.0
const DEPTH := 2.0
const FORMATION_RESPONSE := 3.0
const SHOW_STRIDE := 0.32
const DOWN_RUN_TIME := 1.25
const TOUCH_LIMIT := Pitch.HALF_WIDTH - 0.7

var runner: Runner
var motion := Vector3.ZERO
var lane_x := 0.0
var back_line := INF
var channel_limits := Vector2.ZERO
var side := 1
var flight_left := 0.0
var flight_pace := 0.0
var pickup_dip := 0.0
var scoop_hand := 0
var down_target := Vector3.INF
var down_age := 0.0
var down_pace := 0.0

func offer_down_line(gap: Vector3, carrier: Runner, carrier_motion: Vector3) -> void:
	down_target = gap
	down_age = 0.0
	# Spend the depth the runner actually has as they show for a legal pass.
	var depth := runner.position.z - carrier.position.z
	down_pace = clampf(-carrier_motion.z + (depth - 0.5) / 0.85, 1.8, runner.sprint_speed())

func down_velocity(at: Vector3, incoming: Vector3, age: float, dt: float) -> Vector3:
	var direction := Vector3.FORWARD
	if age >= SHOW_STRIDE:
		var remaining := (down_target - at).slide(Vector3.UP)
		direction = remaining.normalized() if remaining.z < 0.0 else incoming.normalized()
	return incoming.move_toward(direction * down_pace, 18.0 * dt)

func run_on_velocity(incoming: Vector3, pace: float, dt: float) -> Vector3:
	var travel := incoming.limit_length(runner.sprint_speed())
	if pace > 0.0:
		var available := sqrt(maxf(0.0, runner.sprint_speed() ** 2 - travel.x ** 2))
		var target_z := minf(travel.z, -minf(pace, available))
		travel.z = move_toward(travel.z, target_z, 12.0 * dt)
	return travel

func catch_position(flight: float, pace := 0.0) -> Vector3:
	if not down_target.is_finite() and (pace <= 0.0 or -motion.z >= pace):
		return Pitch.constrain_carrier(runner.position, motion * flight)
	# Lead the same acceleration or down-line cut the receiver will use in flight.
	var at := runner.position
	var travel := motion
	var elapsed := 0.0
	while elapsed < flight:
		var step := minf(1.0 / Engine.physics_ticks_per_second, flight - elapsed)
		if down_target.is_finite():
			travel = down_velocity(at, travel, down_age + elapsed, step)
		else:
			travel = run_on_velocity(travel, pace, step)
		at = Pitch.constrain_carrier(at, travel * step)
		elapsed += step
	return at

static func channel_pass_time(width: float) -> float:
	return clampf(0.22 + width / 16.0, 0.40, 0.60)

# Outside runners leave more time for the ball to travel through hands.
# Use live width so crossing a channel changes the shape continuously.
func line_position(origin: Vector3, forward_speed := 0.0) -> Vector3:
	var channels := absf(lane_x - origin.x) / WIDTH
	var first_depth := lerpf(0.75, DEPTH, smoothstep(0.0, 4.0, forward_speed))
	var link_depth := clampf(0.85 + maxf(0.0, forward_speed) * channel_pass_time(WIDTH) * 0.60, 0.85, 3.0)
	var depth := first_depth + maxf(0.0, channels - 1.0) * link_depth
	# Fit the whole side between the ball and the back line. Clamping each
	# target separately would put the two widest players at the same depth.
	var edge_x := channel_limits.y if lane_x >= origin.x else channel_limits.x
	var edge_channels := absf(edge_x - origin.x) / WIDTH
	var edge_depth := first_depth + maxf(0.0, edge_channels - 1.0) * link_depth
	var room := maxf(0.0, back_line - origin.z)
	return Vector3(lane_x, 0, minf(back_line, origin.z + depth * minf(1.0, room / edge_depth)))

func reset(carrier: Runner, channel := INF, grid_back := INF, channels := Vector2.ZERO) -> void:
	down_target = Vector3.INF
	back_line = grid_back
	channel_limits = channels
	side = -1 if carrier.position.x + WIDTH > TOUCH_LIMIT else 1
	lane_x = carrier.position.x + side * WIDTH
	runner.position = Pitch.constrain_carrier(carrier.position, Vector3(side * WIDTH, 0, DEPTH))
	if is_finite(channel):
		lane_x = channel
		runner.position = line_position(carrier.position)
	runner.rotation.y = carrier.rotation.y
	runner.catch_turn = 0.0
	runner.leap_time = -1.0
	runner.receive_clip = &""
	runner.stamina = 1.0
	runner.reset_pose()
	runner.reset_physics_interpolation()
	motion = Vector3.ZERO
	flight_left = 0.0
	pickup_dip = 0.0
	scoop_hand = 0

func advance(dt: float, origin: Vector3, carrier_motion: Vector3, pass_in_flight: bool, chase_point := Vector3.INF, hold_channel := false) -> void:
	var start := runner.position
	if runner.committed_to_jump():
		motion = runner.leap_motion
	elif chase_point.is_finite():
		var to_ball := (chase_point - start).slide(Vector3.UP)
		# Arrive with the ball in front of the feet, inside the pickup reach.
		var desired := to_ball.normalized() * clampf((to_ball.length() - 0.36) * 5.0, 0.0, runner.sprint_speed())
		motion = motion.move_toward(desired, 18.0 * dt)
	elif down_target.is_finite():
		motion = down_velocity(start, motion, down_age, dt)
		down_age += dt
		flight_left = maxf(0.0, flight_left - dt)
	elif pass_in_flight and flight_left > 0.0:
		# Run onto the pass along the line we offered at release.
		flight_left -= dt
		motion = run_on_velocity(motion, flight_pace, dt)
	else:
		flight_left = 0.0
		if not hold_channel:
			var width := (lane_x - origin.x) * side
			if width < 1.35:
				lane_x = clampf(lane_x - side * WIDTH, -TOUCH_LIMIT, TOUCH_LIMIT)
				side = -side
			elif width > WIDTH + 1.5:
				lane_x = origin.x + side * (WIDTH + 1.5)
		# Lead a moving formation by the same amount as the position controller's
		# response lag. Limit the predicted position at the back line as well.
		var lead := origin + Vector3.BACK * carrier_motion.z / FORMATION_RESPONSE
		var target := line_position(lead, -carrier_motion.z) if hold_channel else Vector3(lane_x, 0, lead.z + DEPTH)
		var desired := (target - start) * FORMATION_RESPONSE
		if hold_channel:
			# A receiver restoring depth can backpedal, while keeping the next pass playable.
			var retreat := lerpf(1.3, 3.2, smoothstep(0.0, 1.5, origin.z - start.z))
			desired.z = minf(desired.z, retreat + maxf(carrier_motion.z, 0.0) * 0.5)
		motion = motion.move_toward(desired.limit_length(runner.sprint_speed()), 18.0 * dt)
	var next := Pitch.constrain_carrier(start, motion * dt)
	var hit := runner.move_and_collide(next - start)
	if hit:
		runner.move_and_collide(hit.get_remainder().slide(hit.get_normal()).slide(Vector3.UP))
	motion = (runner.position - start) / dt
	var yaw := atan2(-motion.x, -motion.z) if motion.length() > 0.8 else 0.0
	if hold_channel and not chase_point.is_finite() and not down_target.is_finite():
		yaw = 0.0
	if chase_point.is_finite() and motion.length() <= 0.8:
		var facing := chase_point - runner.position
		yaw = atan2(-facing.x, -facing.z)
	if not runner.committed_to_jump(): runner.rotation.y = rotate_toward(runner.rotation.y, yaw, 5.0 * dt)
	runner.pose(dt, motion, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)

func field_loose_ball(ball: Runner.Ball, dt: float) -> bool:
	if ball.rolling_on_turf() or runner.to_local(ball.global_position).y < 0.55:
		return scoop(ball, dt)
	pickup_dip = 0.0
	scoop_hand = 0
	return catch_air(ball, dt)

func scoop(ball: Runner.Ball, dt: float) -> bool:
	var local := runner.to_local(ball.position)
	var distance := local.slide(Vector3.UP).length()
	var reach := (1.0 - smoothstep(0.7, 1.65, distance)) * (1.0 - smoothstep(0.05, 0.35, local.z))
	pickup_dip = move_toward(pickup_dip, reach, 6.0 * dt)
	if reach <= 0.0:
		scoop_hand = 0
		return false
	if scoop_hand == 0: scoop_hand = -1 if local.x < 0.0 else 1
	runner.lower_for_pickup(local, pickup_dip, scoop_hand)
	var touch := runner.scoop_with_hand(ball.position, ball.global_basis, scoop_hand, pickup_dip)
	return runner.gathering_contact(ball, true, scoop_hand) or touch

func catch_air(ball: Runner.Ball, dt: float) -> bool:
	var local := runner.to_local(ball.global_position)
	var distance := local.slide(Vector3.UP).length()
	if distance > 4.5 or local.y < 0.55: return false
	runner.prepare_air_catch(ball.global_position, ball.linear_velocity)
	runner.turn_to_receive(local, maxf(runner.gathering_interest(ball), 1.0 - smoothstep(0.9, 2.4, distance)), dt, runner.incoming_over_shoulder(ball, local))
	var reach := (1.0 - smoothstep(0.65, 1.2, distance)) * runner.air_reach_weight(local)
	if reach <= 0.0: return false
	var touch := runner.receive_with_hands(ball.global_position, ball.global_basis, reach, true)
	return runner.gathering_contact(ball, absf(local.x) > 0.25) or touch

static func on_pass_side(carrier: Runner, target: Runner, pass_side: int) -> bool:
	var offset := target.global_position - carrier.global_position
	return offset.x * pass_side >= 0.8 and offset.z >= -0.25

func pass_velocity(carrier: Runner, carrier_motion: Vector3, origin: Vector3, pass_side: int,
		reach: float, flight: float, gravity: float) -> Vector3:
	if not on_pass_side(carrier, runner, pass_side): return Vector3.ZERO
	var hands := runner.to_global(Vector3(-0.18 * pass_side, 1.30, -0.30))
	var intercept := catch_position(flight, -carrier_motion.z) + hands - runner.position
	var travel := intercept - origin
	# Allow the upfield momentum of a running pass. Width is the actual
	# distance to cover across the pitch, including the receiver's lead.
	var upfield_speed := maxf(0.0, carrier_motion.dot(Vector3.FORWARD))
	var from_hands := travel - Vector3.FORWARD * upfield_speed * flight
	if from_hands.z < -0.15 or from_hands.x * pass_side <= 0.0: return Vector3.ZERO
	if from_hands.slide(Vector3.UP).length() > reach + 0.45: return Vector3.ZERO
	return travel / flight + Vector3.UP * gravity * flight * 0.5

func offer_return(passer: Runner, carrier: Runner, passer_motion: Vector3) -> void:
	down_target = Vector3.INF
	runner = passer
	motion = passer_motion
	side = 1 if passer.position.x > carrier.position.x else -1
	lane_x = clampf(carrier.position.x + side * WIDTH, -TOUCH_LIMIT, TOUCH_LIMIT)
	flight_left = 0.0
	pickup_dip = 0.0
	scoop_hand = 0
