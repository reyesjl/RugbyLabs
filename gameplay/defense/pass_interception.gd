extends RefCounted

const Guard = preload("res://gameplay/defense/gate_defender.gd")
const Runner = preload("res://gameplay/characters/player.gd")

var previous_pass_ball := Vector3.INF
var tipper: Guard
var catcher: Guard
var tip_recovery_until := 0.0

func reset() -> void:
	previous_pass_ball = Vector3.INF
	tipper = null
	catcher = null

func begin(origin: Vector3, guards: Array[Guard]) -> void:
	reset()
	previous_pass_ball = origin
	for guard in guards:
		guard.pass_read_time = 0.0
		if guard.athlete.leap_time < 0.0: guard.athlete.receive_clip = &""

func sample(ball: Runner.Ball, guards: Array[Guard], incoming_receiver: Runner, elapsed: float, dt: float) -> Guard.PassContact:
	if not previous_pass_ball.is_finite(): return Guard.PassContact.NONE
	var from := previous_pass_ball
	var to := ball.global_position
	previous_pass_ball = to
	if ball.landed and not tipper: return Guard.PassContact.NONE
	var winner: Guard
	var first := INF
	var contact := Vector3.ZERO
	var result := Guard.PassContact.NONE
	var across := ball.linear_velocity.slide(Vector3.UP).normalized()
	for guard in guards:
		if tipper:
			if guard == tipper and elapsed < tip_recovery_until: continue
			if guard.field_kick(ball, dt):
				catcher = guard
				return Guard.PassContact.CATCH
			continue
		if incoming_receiver:
			var to_receiver := (incoming_receiver.global_position - guard.global_position).slide(Vector3.UP)
			# A marker already level with the receiver finishes the man-and-ball
			# tackle. Cutting inside the passing lane earns the interception.
			if to_receiver.length_squared() < 1.2 * 1.2 and to_receiver.dot(across) < 0.45:
				guard.pass_read_time = 0.0
				continue
		# A fast skip can cross the catching pocket between physics samples.
		var pocket := guard.athlete.to_global(Vector3(0, 1.35, -0.35))
		var at := to if from.is_equal_approx(to) else Geometry3D.get_closest_point_to_segment(pocket, from, to)
		var touch := guard.reach_for_pass(at, ball, dt)
		if touch == Guard.PassContact.NONE: continue
		var along := from.distance_squared_to(at)
		if along < first or (is_equal_approx(along, first) and touch > result):
			winner = guard
			first = along
			contact = at
			result = touch
	if not winner: return Guard.PassContact.NONE
	ball.global_position = contact
	if result == Guard.PassContact.CATCH:
		winner.fielding.scoop_hand = 0
		catcher = winner
	else:
		tipper = winner
		tip_recovery_until = elapsed + 0.18
		ball.linear_velocity = ball.linear_velocity * 0.42 + Vector3.DOWN * 1.2
		previous_pass_ball = contact
	return result
