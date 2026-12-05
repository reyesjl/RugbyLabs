extends "res://tests/field_locomotion.gd"

const GridFixture = preload("res://tests/grid_fixture.gd")

var game: Drill
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func advance(frames: int) -> void:
	for tick in frames:
		await physics_frame
		game._physics_process(DT)

func pass_to(side: int, expected: Drill.Runner, charge := 0.375) -> bool:
	game.pass_input(side, true, -1)
	await advance(roundi(charge / DT))
	game.charge_started_usec = Time.get_ticks_usec() - roundi(charge * 1e6)
	game.pass_input(side, false, -1)
	for tick in 110:
		await advance(1)
		if game.phase == Drill.Phase.CARRY and game.player == expected:
			return true
	return false

# Hold a sideways or downfield stance through the throw, then let the
# normal flight, catch animation, and possession transfer run on the pitch.
func pass_at_heading(yaw: float) -> bool:
	game.restart_mode()
	var receiver := game.supports[0].runner
	game.player.rotation.y = yaw
	game.pass_input(1, true, -1)
	game.charge_started_usec -= 375000
	game.pass_input(1, false, -1)
	while game.phase == Drill.Phase.THROW:
		game.update_pass(DT, Vector3.ZERO)
	for tick in 85:
		await advance(1)
		if game.player == receiver and game.phase == Drill.Phase.CARRY: return true
	return false

func check_crossfield_pass() -> void:
	game.restart_mode()
	var passer := game.player
	axis(JOY_AXIS_LEFT_X, 1)
	await advance(65)
	game.pass_input(-1, true, -1)
	await advance(30)
	game.charge_started_usec = Time.get_ticks_usec() - 375000
	game.pass_input(-1, false, -1)
	while game.phase == Drill.Phase.THROW: await advance(1)
	var release_x := game.ball.position.x
	check(game.velocity.x > 4.0 and game.launch_velocity.x < 0.0, "LT must throw back across a rightward run")
	for tick in 80:
		await advance(1)
		if game.player != passer and game.phase == Drill.Phase.CARRY: break
	axis(JOY_AXIS_LEFT_X, 0)
	check(game.player != passer and game.player.position.x < release_x, "Left support missed the crossfield running pass")

func check_unassisted_pass() -> void:
	game.restart_mode()
	game.player.rotation.y = PI / 2.0
	game.pass_input(-1, true, -1)
	game.charge_started_usec -= 375000
	game.pass_input(-1, false, -1)
	while game.phase == Drill.Phase.THROW: game.update_pass(DT, Vector3.ZERO)
	check(game.launch_velocity.x < -1.0 and game.launch_velocity.z >= 0.0, "Empty pitch-left channel must receive a loose left pass")
	var member := game.supports[0]
	check(member.pass_velocity(game.player, Vector3.ZERO, game.ball.position, 1, 1.0, 0.46, game.GRAVITY).is_zero_approx(), "A tap should not reach the next channel")
	member.runner.position.z = game.player.position.z - 2.0
	check(member.pass_velocity(game.player, Vector3.ZERO, game.ball.position, 1, 6.5, 0.62, game.GRAVITY).is_zero_approx(), "A teammate ahead of the ball should not attract the pass")

func cross_exit() -> void:
	var rect := game.course.grid_rect(game.course.grid_number)
	game.player.position = Vector3(0, 0, rect.position.y + 0.15)
	axis(JOY_AXIS_LEFT_Y, -1)
	await advance(15)
	axis(JOY_AXIS_LEFT_Y, 0)

func finish_directional_tackle(expected: Drill.FrontTackle.Finish) -> void:
	check(game.phase == Drill.Phase.TACKLED, "Directional contact never entered tackle playback")
	if not game.tackle: return
	var guard := game.course.defender
	var clip := game.tackle
	check(clip.finish == expected and guard.in_tackle, "Wrong directional tackle pair")
	check(is_equal_approx(clip.carrier.clip.length, clip.tackler.clip.length), "Contact clips have different clocks")
	var grounded := false
	var recovered := false
	for tick in 260:
		await advance(1)
		if game.phase != Drill.Phase.TACKLED: break
		if clip.time < clip.contact + 0.15: continue
		var hips := game.player.skeleton.to_global(game.player.joint_position(game.player.pelvis))
		var other := guard.skeleton.to_global(guard.athlete.joint_position(guard.athlete.pelvis))
		if clip.carrier_recovery:
			recovered = recovered or (hips.y > 0.85 and other.y > 0.85)
			continue
		check(hips.distance_to(other) < 1.45 and game.ball.position.distance_to(hips) < 0.95, "Tackle pair separated or lost the ball")
		if clip.time >= clip.grounded: grounded = hips.y < 0.5 and other.y < 0.5
	check(grounded and recovered and game.phase == Drill.Phase.CARRY and guard.position == guard.home, "Tackle missed grounding, get-up or the rep reset")

func check_chase_lane() -> void:
	GridFixture.start(game, 0)
	check(game.supports.is_empty() and game.course.dummies.size() == 1, "Incorrect chase lane numbers")
	var guard := game.course.defender
	var start := guard.position
	# Start beyond the shoulder to isolate the recovery from the selected style move.
	game.player.position = start + Vector3(1.7, 0, -2.0)
	axis(JOY_AXIS_LEFT_Y, -1)
	await advance(55)
	check(guard.chasing and guard.athlete.basis.z.z > 0.75 and guard.speed_z < -4.5, "Beaten defender did not turn and run upfield")
	axis(JOY_AXIS_LEFT_Y, 0)
	for tick in 140:
		await advance(1)
		if game.phase == Drill.Phase.TACKLED: break
	await finish_directional_tackle(Drill.FrontTackle.Finish.CHASE)
	for side in [-1, 1]:
		game.restart_mode()
		var from_runner := Vector3(float(side), 0, 1).normalized()
		game.player.position = guard.position - from_runner * 0.74
		guard.athlete.rotation.y = atan2(from_runner.x, from_runner.z)
		for tick in 16:
			await advance(1)
			if game.tackle: break
		if game.tackle:
			check(game.tackle.tackler.mirrored == (side > 0) and game.tackle.carrier.mirrored == (side > 0), "Rear-quarter tackle used the far shoulder")
		await finish_directional_tackle(Drill.FrontTackle.Finish.REAR_QUARTER)
		game.restart_mode()
		game.player.position = guard.position + Vector3.RIGHT * side * 0.85
		axis(JOY_AXIS_LEFT_X, -side)
		for tick in 30:
			await advance(1)
			if game.phase == Drill.Phase.TACKLED: break
		axis(JOY_AXIS_LEFT_X, 0)
		if game.tackle: check(game.tackle.carrier.mirrored == (side < 0), "Side tackle used the far shoulder")
		await finish_directional_tackle(Drill.FrontTackle.Finish.SIDE)
	await cross_exit()
	check(game.course.chase_lane and game.last_play_result == "Line break complete", "Chase lane did not repeat on success")

# Start square at the normal lane entry; bend the run only after drawing the defender.
func check_diagonal_approach() -> void:
	GridFixture.start(game, 0)
	for side: int in [-1, 1]:
		# Four ticks leaves room to clear the arms. At seven the shoulder wraps the runner.
		for cut_delay: int in [-1, 4, 7]:
			game.restart_mode()
			var guard := game.course.defender
			axis(JOY_AXIS_LEFT_X, 0)
			axis(JOY_AXIS_LEFT_Y, -1)
			var launch := Vector3.ZERO
			var commitment_tick := -1
			var turned := false
			var closed_width := 0.0
			for tick in 150:
				if game.player.position.z - guard.position.z < 6.0 and launch.is_zero_approx():
					axis(JOY_AXIS_LEFT_X, side * 0.95)
					axis(JOY_AXIS_LEFT_Y, -sqrt(1.0 - 0.95 * 0.95))
				if cut_delay >= 0 and commitment_tick >= 0 and tick > commitment_tick + cut_delay:
					axis(JOY_AXIS_LEFT_X, -side)
					axis(JOY_AXIS_LEFT_Y, 0.85)
				await advance(1)
				if guard.dive_time >= 0.0:
					if launch.is_zero_approx():
						launch = guard.dive_line
						commitment_tick = tick
					check(guard.dive_line.is_equal_approx(launch), "Defender redirected an airborne dive")
				if guard.dive_time <= 0.0: # The defender can still close on foot during the load.
					turned = turned or (-guard.athlete.basis.z.x * side > 0.15)
					closed_width = maxf(closed_width, (guard.position.x - guard.home.x) * side)
				if game.phase == Drill.Phase.TACKLED or guard.dive_time > guard.DIVE_REACH_END: break
			check(turned and closed_width > 0.20, "Defender stayed square or failed to close before takeoff (turn %s, travel %.2f)" % [turned, closed_width])
			check(not launch.is_zero_approx(), "Defender watched a reachable runner escape the shoulder")
			if cut_delay == 4:
				check(game.phase == Drill.Phase.CARRY and guard.dive_time > guard.DIVE_REACH_END, "A cut clear of the committed arms was caught on side %d" % side)
			else:
				check(game.phase == Drill.Phase.TACKLED, "Diving wrap missed on side %d with cut delay %d" % [side, cut_delay])
		for lateral: float in [0.0, 0.85]:
			game.restart_mode()
			axis(JOY_AXIS_LEFT_X, 0)
			axis(JOY_AXIS_LEFT_Y, -1)
			var guard := game.course.defender
			var committed := false
			for tick in 125:
				if game.player.position.z - guard.position.z < 5.5:
					axis(JOY_AXIS_LEFT_X, side * lateral)
					axis(JOY_AXIS_LEFT_Y, -sqrt(1.0 - lateral * lateral))
				await advance(1)
				committed = committed or guard.dive_time >= 0.0
				if game.tackle: break
			check(committed == (lateral > 0.0), "Defender failed to distinguish the outside line from a square carry")
			check(game.tackle != null, "An uninterrupted approach escaped the defender")
	axis(JOY_AXIS_LEFT_X, 0)
	axis(JOY_AXIS_LEFT_Y, 0)

func check_grounded_cutbacks() -> void:
	GridFixture.start(game, 0)
	for side: int in [-1, 1]:
		for repeat_cut: bool in [false, true]:
			game.restart_mode()
			var guard := game.course.defender
			axis(JOY_AXIS_LEFT_X, 0)
			axis(JOY_AXIS_LEFT_Y, -1)
			var cut_tick := -1
			var recovered := false
			var entry_speed := 0.0
			var braked := false
			var committed := false
			var cuts := 0
			for tick in 150:
				if cut_tick < 0 and game.player.position.z - guard.position.z <= 6.0:
					axis(JOY_AXIS_LEFT_X, side * 0.95)
					axis(JOY_AXIS_LEFT_Y, -sqrt(1.0 - 0.95 * 0.95))
					if guard.proximity >= 0.10:
						check(guard.available_to_track(), "Loading the tackle stance took the defender off their feet")
						cut_tick = tick
						entry_speed = guard.speed_x * side
				if tick == cut_tick and cut_tick >= 0:
					axis(JOY_AXIS_LEFT_X, -side)
					axis(JOY_AXIS_LEFT_Y, -0.55)
					cuts += 1
				elif repeat_cut and cut_tick >= 0 and tick == cut_tick + 12:
					axis(JOY_AXIS_LEFT_X, side)
					cuts += 1
				await advance(1)
				if cut_tick >= 0 and tick < cut_tick + 12:
					braked = braked or guard.speed_x * side < entry_speed - 0.30
				recovered = recovered or (cut_tick >= 0 and guard.speed_x * side < 0)
				committed = committed or guard.dive_time >= 0.0
				if game.tackle: break
			check(cuts == (2 if repeat_cut else 1), "Grounded cutback replay did not execute the requested inputs")
			check(not committed, "Defender dived down the abandoned line (side %d, cuts %d)" % [side, cuts])
			check(braked, "Defender kept shuffling outward after the carrier braked")
			if not repeat_cut: check(recovered, "Defender never turned back inside with the carrier")
			check(game.tackle != null, "Repeatedly baiting the grounded defender opened a free line break")

	axis(JOY_AXIS_LEFT_X, 0)
	axis(JOY_AXIS_LEFT_Y, 0)

func check_pass_bands() -> void:
	GridFixture.start(game, 1)
	check(await pass_to(1, game.supports[0].runner, 0.16), "Quick squeeze missed the 2 v 1 support runner")
	GridFixture.start(game, 2)
	for charge: float in [0.16, 0.25, 0.39]:
		game.restart_mode()
		check(await pass_to(1, game.supports[0].runner, charge), "Middle charge missed adjacent hands: %.0f%%" % (100.0 * charge / game.MAX_HOLD))
	game.restart_mode()
	axis(JOY_AXIS_LEFT_Y, -1)
	await advance(20)
	check(await pass_to(1, game.supports[0].runner), "Channel pass missed the running receiver")
	axis(JOY_AXIS_LEFT_Y, 0)
	game.restart_mode()
	var passer := game.player
	var inside := game.supports[0].runner
	var outside := game.supports[1].runner
	game.pass_input(1, true, -1)
	game.charge_started_usec -= 500000
	game.pass_input(1, false, -1)
	var cleared_inside := false
	for tick in 90:
		await advance(1)
		if game.phase == Drill.Phase.FLIGHT and absf(game.ball.position.x - inside.position.x) < 0.3:
			cleared_inside = game.ball.position.y > 1.8 and game.ball.position.y < 2.6
		if game.player == outside and game.phase == Drill.Phase.CARRY: break
	check(cleared_inside and game.player == outside, "Skip must carry over the inside channel and reach outside hands")
	await advance(55)
	check(await pass_to(-1, passer, 0.50), "Return skip failed to reach the original carrier")

func check_defensive_line() -> void:
	GridFixture.start(game, 2)
	await advance(1)
	var course := game.course
	var line := course.defense
	var first := course.dummies[0]
	var edge := course.dummies[1]
	var inside := game.supports[0].runner
	var spare := game.supports[1].runner
	check(line.pressure == first and line.marks.get(edge) == inside and line.outside.get(spare) == edge, "3 v 2 did not leave the widest attacker open")

	# Both receivers cross. With space the edge takes the new inside threat.
	spare.position.x = game.player.position.x + 1.5
	line.assign(game.player, Vector3.ZERO, course.dummies, game.supports)
	check(line.marks.get(edge) == spare, "Cover stayed in its starting channel")
	first.position = game.player.position + Vector3.FORWARD
	spare.position.x = inside.position.x + 2.0
	line.assign(game.player, Vector3.ZERO, course.dummies, game.supports)
	check(line.marks.get(edge) == spare, "Defenders exchanged marks immediately before contact")
	first.start_ragdoll()
	line.assign(game.player, Vector3.ZERO, course.dummies, game.supports)
	check(line.pressure == edge, "Ragdolled defender retained the ball carrier")

	game.restart_mode()
	await advance(100)
	check(edge.position.x < -0.10, "Edge defender could not cross the original sector boundary")
	game.pass_input(1, true, -1)
	game.charge_started_usec -= 500000
	game.pass_input(1, false, -1)
	while game.phase == Drill.Phase.THROW: await advance(1)
	var skip_start := edge.position
	for frame in 75:
		await advance(1)
		if game.player == spare and game.phase == Drill.Phase.SECURE: break
	check(game.player == spare and edge.position.x > skip_start.x + 1.0 and edge.position.z <= skip_start.z + 0.15, "Edge failed to drift on an unreachable skip")
	await advance(1)
	check(line.pressure == edge and line.marks.get(course.dummies[0]) == inside, "Defence failed to mirror after a skip")

	game.restart_mode()
	await advance(1)
	first = course.dummies[0]
	first.position = game.player.position + Vector3.FORWARD * 2.8
	game.pass_input(1, true, -1)
	game.charge_started_usec -= 375000
	game.pass_input(1, false, -1)
	while game.phase == Drill.Phase.THROW: await advance(1)
	# Isolate the edge read from the preceding drift. The marker has planted
	# just over a metre goal-side as the ball leaves the passer's hands.
	edge.position = inside.position + Vector3(-0.22, 0, -1.05)
	edge.speed_x = 0.0
	edge.speed_z = 0.0
	var at_release := edge.position.z
	var caught := false
	var catch_frame := -1
	var contact_frame := -1
	for frame in 85:
		await advance(1)
		if game.player == inside and game.phase == Drill.Phase.SECURE and not caught:
			caught = true
			catch_frame = frame
			check(edge.position.z > at_release + 0.10, "Edge failed to close during a reachable pass")
		if game.phase == Drill.Phase.TACKLED:
			contact_frame = frame
			break
	check(caught and edge.in_tackle and contact_frame > catch_frame and contact_frame - catch_frame <= 9, "Expected man-and-ball contact just after a real catch")

func check_line_press() -> void:
	GridFixture.start(game, 3)
	await advance(2)
	var receiver := game.supports[0].runner
	game.pass_input(1, true, -1)
	game.charge_started_usec -= 375000
	game.pass_input(1, false, -1)
	while game.phase == Drill.Phase.THROW: await advance(1)
	var release_depth := PackedFloat32Array()
	for guard in game.course.dummies: release_depth.append(guard.position.z)
	for tick in 50:
		await advance(1)
		if game.player == receiver: break
	check(game.player == receiver, "Coordinated press interrupted a free catch")
	for i in release_depth.size():
		check(game.course.dummies[i].position.z > release_depth[i] + 0.15, "Defender %d stayed planted during the pass" % i)

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	game.pad = PAD
	game.set_physics_process(false)
	await check_line_press()
	await check_defensive_line()
	await check_chase_lane()
	await check_diagonal_approach()
	await check_grounded_cutbacks()
	await check_pass_bands()
	for count in range(1, 4):
		GridFixture.start(game, count)
		await cross_exit()
		check(game.course.grid_number == count and game.supports.size() == count and game.course.dummies.size() == count, "Standalone rep failed to repeat")
	GridFixture.start(game, 0, true)
	var course := game.course
	check(course.chase_lane, "Circuit must start with 1 v 1")
	game.player.position = course.grid_start() + Vector3.BACK * 8.0
	check(not game.check_grid_boundary(), "Backing up within the extended grid should keep the attempt live")
	game.player.position.z += 0.1
	check(game.check_grid_boundary() and game.player.position == course.grid_start(), "Crossing the new rear boundary should reset the attempt")
	await cross_exit()
	for stage in range(1, course.GRID_COUNT):
		check(course.grid_number == stage and course.dummies.size() == stage and game.supports.size() == stage, "Incorrect numbers for grid %d" % stage)
		check(course.grid_rect(stage).has_point(Vector2(game.player.position.x, game.player.position.z)), "Attack starts outside grid")
		if stage == 1:
			check_unassisted_pass()
			for yaw: float in [-PI / 2.0, PI / 2.0, PI]:
				check(await pass_at_heading(yaw), "Pitch-right pass missed support at heading %.0f" % rad_to_deg(yaw))
		if stage == 3: await check_crossfield_pass()
		game.restart_mode()
		var original := game.player
		check(await pass_to(1, game.supports[0].runner), "Pass in grid %d failed" % stage)
		check(await pass_to(-1, original), "Return in grid %d failed" % stage)
		game.restart_mode()

		# Defeat the rep from the outside defender's channel to exercise each
		# real tackler, including one beyond the old singleton.
		var outside := course.dummies.back() as Drill.Course.GateDefender
		game.player.position = outside.position + Vector3.BACK * 3.0
		var tackled := false
		for tick in 360:
			await advance(1)
			if game.phase == Drill.Phase.TACKLED:
				tackled = true
				check(outside.in_tackle, "Wrong defender played the tackle")
			if tackled and game.phase == Drill.Phase.CARRY: break
		check(tackled and course.grid_number == stage and game.player.position == course.grid_start(), "Tackle did not retry grid %d" % stage)
		game.player.position.x = course.grid_rect(stage).end.x + 1.0
		await advance(1)
		check(game.player.position == course.grid_start() and course.grid_number == stage, "Touch did not retry the grid")
		await cross_exit()
	check(course.chase_lane and game.supports.is_empty() and course.dummies.size() == 1, "Finishing 4 v 3 did not rearm the circuit")
	check(game.last_play_result == "Circuit complete", "Missing circuit completion feedback")
	game.select_mode(0)
	check(game.supports.is_empty() and game.course.dummies.size() == 4 and game.course.cover_defense and not game.course.line_practice, "Tutorial retained grid players")
	game.free()
	await create_timer(0.25).timeout
	if not failed: print("Overload grids passed: all three formations, passes, tackles, touch, progression and completion.")
	quit(1 if failed else 0)
