extends RefCounted

const Guard = preload("res://gameplay/defense/gate_defender.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const Pitch = preload("res://gameplay/field/pitch.gd")
const Lesson = preload("res://tutorials/tutorial.gd")

var selected: Guard
var movement := Vector3.ZERO
var jockey_credit_left := 0.0

func reset(guards: Array[Guard], round_id: Lesson.TackleRound) -> void:
	for guard in guards:
		guard.free_tracking = true
	selected = guards[0]
	if round_id == Lesson.TackleRound.SIDELINE:
		selected = guards[1]
		selected.position = Vector3(8, 0, 26)
		selected.athlete.rotation.y = -PI * 0.5
	elif round_id == Lesson.TackleRound.DIVE:
		guards[1].position.x = -2.2
	select_guard(selected)

func select_guard(guard: Guard) -> void:
	selected = guard
	movement = Vector3(selected.speed_x, 0, selected.speed_z)
	jockey_credit_left = 0.0

func switch_to_nearest(guards: Array[Guard], carrier: Runner, exclude_current := false) -> void:
	var best: Guard
	var best_gap := INF
	for guard in guards:
		if not guard.available_to_track() or (exclude_current and guard == selected): continue
		var gap := guard.position.distance_squared_to(carrier.position)
		if gap < best_gap:
			best_gap = gap
			best = guard
	if best: select_guard(best)

func start_dive(jockey: bool, carrier: Runner) -> void:
	if not is_instance_valid(selected) or not selected.available_to_track() or selected.athlete.committed_to_jump(): return
	if not jockey and movement.length() < 1.0: return
	var aim := -selected.athlete.basis.z if jockey else movement.normalized()
	var gap := (carrier.global_position - selected.global_position).slide(Vector3.UP)
	var momentum := movement.limit_length(4.0)
	var lead := selected.chase_dive_line(gap, carrier.last_motion, movement, aim, true)
	if not lead.is_zero_approx():
		aim = lead
		momentum = movement + aim * Guard.CHASE_PUSH
	selected.launch_dive(carrier, aim, momentum, true)

func advance(dt: float, steering: Vector2, carrier: Runner, lesson, jockey: bool, defer_contact := false) -> bool:
	jockey_credit_left = maxf(0.0, jockey_credit_left - dt)
	if selected.athlete.committed_to_jump():
		movement = selected.athlete.leap_motion
		selected.travel_with_jump(dt)
		selected.advance(dt)
		return false
	if selected.dive_time < 0.0 and not selected.available_to_track():
		# A user-controlled defender can miss, land and stand back up in place.
		selected.track(dt, carrier, carrier.last_motion, false, INF)
		selected.advance(dt)
		if lesson and selected.simulator.is_simulating_physics():
			var landing := selected.athlete.action_clips[&"DiveMiss"].length - Guard.MISS_ENTRY
			if selected.down_time >= landing:
				lesson.fail_attempt("Missed dive")
		return false
	if selected.dive_time < 0.0:
		var pace := selected.athlete.sprint_speed()
		if jockey: pace = minf(pace, Guard.SHUFFLE_SPEED)
		var target := Vector3(steering.x, 0, steering.y) * pace
		movement = movement.move_toward(target, 18.0 * dt)
		selected.position = Pitch.constrain_carrier(selected.position, movement * dt)
		var facing := carrier.position - selected.position if jockey else movement
		if facing.length() > 0.25:
			selected.athlete.rotation.y = rotate_toward(selected.athlete.rotation.y, atan2(-facing.x, -facing.z), 9.0 * dt)
		if jockey and lesson and lesson.tackle_round == Lesson.TackleRound.SIDELINE:
			if facing.length_squared() <= 4.5 * 4.5 and (-selected.athlete.basis.z).dot(facing.normalized()) >= 0.7:
				# Give credit through the final strides or the reach of a committed dive.
				jockey_credit_left = 1.0
		var to_carrier := carrier.global_position - selected.global_position
		var front := Guard.FrontTackle.rear_alignment(carrier, selected.global_position) < -cos(3.0 * PI / 8.0)
		var lined_up := (-selected.athlete.global_basis.z).dot(to_carrier.normalized()) > 0.7
		selected.load_tackle_stance(dt, carrier, carrier.last_motion.length(), to_carrier.length(), front and lined_up)
		selected.speed_x = movement.x
		selected.speed_z = movement.z
	if selected.dive_time >= 0.0: selected.steer_dive(steering, dt)
	selected.advance(dt)
	if lesson and not lesson.switched: return false
	if selected.dive_time >= 0.0:
		if not defer_contact:
			if selected.dive_reaches(carrier): return true
			selected.try_glancing_contact(carrier)
		if selected.missed_dive_finished():
			if lesson: lesson.fail_attempt("Missed dive")
			else:
				selected.begin_recovery()
				movement = Vector3.ZERO
		return false
	return not defer_contact and standing_reaches(carrier, jockey)

func standing_reaches(carrier: Runner, jockey: bool) -> bool:
	var gap := carrier.position - selected.position
	var toward := gap.normalized()
	selected.chasing = Guard.FrontTackle.rear_alignment(carrier, selected.global_position) >= Guard.FrontTackle.REAR_ALIGNMENT
	if selected.chasing:
		return movement.dot(toward) > 0.25 and selected.reached_in_pursuit(carrier)
	if gap.length() >= 0.90: return false
	var braced := jockey and (-selected.athlete.basis.z).dot(toward) > 0.7
	var closing := movement - carrier.last_motion if braced else movement
	return closing.dot(toward) > 0.25
