extends RefCounted

const Course = preload("res://practice/training_course.gd")
const Possession = preload("res://gameplay/ball/possession.gd")
const Phase = Possession.Phase
const Runner = preload("res://gameplay/characters/player.gd")
const SupportRun = preload("res://gameplay/attack/support_run.gd")

var possession: Possession
var supports: Array[SupportRun]
var receiver: Runner
var catch_at := Vector3.ZERO
var arrival := -1.0

func _init(ball_play: Possession, support_runners: Array[SupportRun]) -> void:
	possession = ball_play
	supports = support_runners

func advance(dt: float, course: Course, player: Runner, velocity: Vector3, pass_live: bool, possessed: bool, manual_guard: Course.GateDefender, capsule_guard: Course.GateDefender,
		fend_age: float, step_age: float, step_entry_velocity: Vector3) -> void:
	var phase := possession.phase
	var ball := possession.ball
	var read_kick := possession.chasing_open_kick() and possession.elapsed >= course.defense.KICK_READ_TIME
	if read_kick and not course.dummies.is_empty(): course.defense.read_kick(ball, Runner.Ball.GRAVITY, course.dummies)
	var coordinate_line := course.line_practice or course.duel_supports > 0 or course.dummies.size() > 1
	if possessed and coordinate_line:
		course.defense.assign(player, velocity, course.dummies, supports)
		if course.cover_defense: course.defense.read_line_break(velocity, course.dummies)
	if not possessed and phase != Phase.TACKLED: course.defense.seam_helper = null
	var read_release := course.use_channels and pass_live and possession.elapsed >= 0.08
	if read_release: read_pass_flight(player, velocity)
	for guard in course.dummies:
		# A standing body already met the carrier during this step. Keep the impact bearing.
		if guard == manual_guard or guard == capsule_guard or guard.in_tackle: continue
		if possession.contestable_flight() and possession.elapsed >= course.defense.KICK_READ_TIME and guard.available_to_track() and guard.wrong_foot_time < 0.0:
			guard.athlete.read_high_ball(ball, Vector3(guard.speed_x, 0, guard.speed_z), Runner.Ball.GRAVITY)
		if guard.athlete.committed_to_jump():
			guard.travel_with_jump(dt)
			continue
		if course.duel == Course.Duel.READY: continue
		var before := guard.position
		if read_kick and guard.available_to_track() and guard.wrong_foot_time < 0.0:
			var target := course.defense.kick_point if guard == course.defense.kick_guard else Vector3.INF
			guard.follow_kick(dt, ball.global_position, target, player)
			course.defense.limit_standing_step(guard, before, course.dummies, dt)
			continue
		var cover := Vector3.INF
		var meet_in := INF
		if phase == Phase.TACKLED:
			cover = course.defense.tackle_cover(guard, player.position)
		elif read_release:
			cover = course.defense.press_on_pass(guard, ball.position.x)
			if course.defense.reads_receiver(guard, receiver):
				cover = course.defense.read_pass(guard, receiver, catch_at, arrival)
				meet_in = arrival
		elif (possessed or phase == Phase.FLIGHT) and coordinate_line:
			cover = course.defense.cover_point(guard, course.cover_defense)
		if possessed and guard == course.defense.pressure and course.defense.seam_helper:
			var helper_on_right := course.defense.seam_helper.home.x > guard.home.x
			guard.shoulder = guard.athlete.left_arm[0] if helper_on_right else guard.athlete.right_arm[0]
		var joining := guard == course.defense.seam_helper and (possessed or phase == Phase.TACKLED)
		if joining:
			var side := signf(guard.home.x - course.defense.pressure.home.x)
			cover = player.position + velocity * 0.12 + Vector3.RIGHT * side * 0.62
			if possessed:
				# The point is still closing; lead its feet to arrive half a step deeper.
				var point := course.defense.pressure
				cover.z = point.position.z + maxf(0.0, point.speed_z) * 0.28 - 0.20
		var chase_at := course.defense.pursuit_point(guard, velocity) if possessed else Vector3.INF
		var chasing_carrier := chase_at.is_finite() and (guard == course.defense.beaten or guard == course.defense.cover_chaser)
		guard.track(dt, player, velocity, possessed, fend_age, step_age, step_entry_velocity, cover, meet_in, chase_at, chasing_carrier, joining)
		course.defense.limit_standing_step(guard, before, course.dummies, dt, possessed or pass_live)

# Read the descending flight once for the whole line using the runners' current motion.
func read_pass_flight(player: Runner, velocity: Vector3) -> void:
	var ball := possession.ball
	receiver = null
	catch_at = Vector3.ZERO
	arrival = ball.time_to_catch_height()
	if arrival >= 0.0:
		var landing := (ball.position + ball.linear_velocity * arrival).slide(Vector3.UP)
		var candidates: Dictionary[Runner, Vector3] = {}
		candidates[player] = velocity
		for member in supports: candidates[member.runner] = member.motion
		var nearest := 1.0 # Allow for reach from the runner's centre to their hands.
		for runner in candidates:
			if runner == possession.released_by: continue
			var projected := (runner.position + candidates[runner] * arrival).slide(Vector3.UP)
			var gap := projected.distance_squared_to(landing)
			if gap < nearest:
				nearest = gap
				receiver = runner
				catch_at = projected
