extends "res://tests/field_locomotion.gd"

var failed := false
var game: Drill

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func test_handoff(count: int, defenders: int, side: int) -> void:
	game.start_duel(false, count, defenders)
	game.course.duel = game.course.Duel.LIVE
	var line := game.course.defense
	var guards := game.course.dummies
	var idx := 0 if defenders == 2 else 2
	if side < 0 and defenders == 2: idx = 1
	var first := guards[idx]
	var next := guards[idx + side]
	var carrier := game.player
	var seam := (first.home.x + next.home.x) * 0.5
	carrier.position.x = first.home.x
	for frame in 70:
		carrier.position.x += side * 0.11
		game.velocity = Vector3(side * 6.6, 0, 0)
		game.advance_course(DT)
		for i in range(1, guards.size()):
			check(guards[i].position.x > guards[i - 1].position.x, "Standing line crossed during drift")
		if absf(carrier.position.x - seam) < 0.45:
			check(line.pressure == first, "Early handoff at the channel boundary")
		if (carrier.position.x - seam) * side > 2.5: break
	check(line.pressure == next, "Neighbour did not take the lateral carry")
	# Keep ownership through a change of direction within the overlap.
	carrier.position.x = seam + 0.1 * side
	game.advance_course(DT)
	check(line.pressure == next, "Point flickered at the handoff")
	# Close enough to wrap: straightening pins this defender even across the seam.
	carrier.position = Vector3(seam - side * 1.5, 0, first.home.z + 1.0)
	next.position = carrier.position + Vector3.FORWARD
	game.velocity = Vector3.FORWARD * 5.0
	game.advance_course(DT)
	check(line.pressure == next, "Straight runner failed to hold the committed point")
	carrier.position = next.position + Vector3.FORWARD * 1.0
	game.advance_course(DT)
	check(line.beaten == next and line.cover_chaser == line.pressure and line.pressure != next, "Line break did not call adjacent cover")

func test_depth_and_pass() -> void:
	game.start_duel(false, 6, 5)
	var line := game.course.defense
	var guards := game.course.dummies
	var ball := game.player
	ball.position.x = guards[0].home.x
	line.assign(ball, Vector3.FORWARD * 6, guards, game.supports)
	var far_depth := line.cover_point(guards[1]).z - line.cover_point(guards[4]).z
	ball.position.z = guards[0].home.z + 2.5
	line.assign(ball, Vector3.FORWARD * 6, guards, game.supports)
	var near_depth := line.cover_point(guards[1]).z - line.cover_point(guards[4]).z
	check(near_depth > far_depth + 1.0 and line.cover_point(guards[4]).z > -Drill.Pitch.HALF_LENGTH, "Pressure depth did not taper across the line")
	var receiver := line.marks[guards[1]]
	check(line.reads_receiver(guards[1], receiver), "Connected outside cover did not permit a jam")
	var catch_at := guards[1].position + Vector3(-0.5, 0, 1.0)
	check(line.read_pass(guards[1], receiver, catch_at, 0.45).distance_to(catch_at) < 0.8, "Reachable inside catch did not draw a jam")
	check(line.read_pass(guards[1], receiver, catch_at, 0.02) == line.press_on_pass(guards[1], catch_at.x), "Poor timing should keep the defender connected")
	guards[2].wrong_foot_time = 0.1
	check(not line.reads_receiver(guards[1], receiver), "Defender jammed with the outside cover beaten")
	guards[2].wrong_foot_time = -1.0
	var edge := guards.back() as Drill.Course.GateDefender
	check(not line.reads_receiver(edge, line.marks[edge]), "Exposed edge abandoned an overload")
	var wide := game.supports.back().runner as Drill.Runner
	line.assign(wide, Vector3.FORWARD * 5, guards, game.supports)
	check(line.pressure == edge and line.cover_point(guards[0]).z < line.cover_point(guards[3]).z, "Wide catch failed to reverse the shape")

func test_skip() -> void:
	game.start_duel(false, 6, 5)
	game.player.position.z = game.course.DUEL_GATE.z - 0.75
	game._physics_process(DT)
	var first := game.course.defense.pressure
	var receiver := game.supports[game.course.duel_carrier_slot + 1].runner
	game.pass_input(1, true, -1)
	game.charge_started_usec -= 700000
	game.pass_input(1, false, -1)
	for frame in 100:
		await physics_frame
		game._physics_process(DT)
		if game.course.defense.carrier == receiver: break
	check(game.player == receiver and game.course.defense.pressure != first, "A real skip pass did not transfer pressure toward the new receiver")

func test_seam_join(side: int) -> void:
	game.start_duel(false, 2, 2)
	game.course.duel = game.course.Duel.LIVE
	var guards := game.course.dummies
	var first := guards[0 if side > 0 else 1]
	var helper := guards[1 if side > 0 else 0]
	var carrier := game.player
	carrier.rotation.y = 0.0
	carrier.position = (first.home + helper.home) * 0.5
	first.position = carrier.position + Vector3(-0.24 * side, 0, -0.85)
	helper.position = carrier.position + Vector3(1.2 * side, 0, -0.4)
	var line := game.course.defense
	line.assign(carrier, Vector3.FORWARD * 4.0, guards, game.supports)
	line.pressure = first
	line.assign(carrier, Vector3.FORWARD * 4.0, guards, game.supports)
	check(line.seam_helper == helper, "Straight seam carry should bring the adjacent shoulder into play")
	game.begin_tackle(Vector3.FORWARD * 4.0, first)
	var hit := game.tackle
	check(hit.assist == null, "Helper bound before physically arriving")
	helper.position = carrier.position + Vector3(0.8 * side, 0, -0.35)
	helper.athlete.look_at(carrier.global_position)
	game._physics_process(DT)
	check(game.tackle == hit and hit.assist == helper.preparation and hit.time > hit.contact, "Arriving helper restarted or missed the existing wrap")

# Start from the coach's normal spacing and let both defenders reach contact
# on their feet. A hand-placed helper would miss regressions in the seam read.
func test_live_seam() -> void:
	game.start_duel(false, 2, 2)
	game.course.duel_carrier_slot = 1
	game.reset_drill(game.mode_start())
	game.square_contacts = 0
	game.pad = PAD
	axis(JOY_AXIS_LEFT_X, 0.0)
	axis(JOY_AXIS_LEFT_Y, -0.92)
	var last_toes := PackedVector3Array()
	var largest_step := 0.0
	var wrist_gap := INF
	var joined := false
	for frame in 260:
		await physics_frame
		game._physics_process(DT)
		if not game.tackle: continue
		var hit := game.tackle
		if not hit.assist:
			if hit.time - hit.contact > game.course.defense.JOIN_WINDOW: break
			continue
		joined = hit.joined_at > hit.contact
		var helper := hit.assist.actor
		var toes := PackedVector3Array()
		for bone in helper.forefeet:
			toes.append(helper.skeleton.to_global(helper.joint_position(bone)))
		if not last_toes.is_empty():
			for i in toes.size():
				if maxf(toes[i].y, last_toes[i].y) < 0.16:
					largest_step = maxf(largest_step, toes[i].distance_to(last_toes[i]))
		last_toes = toes
		if hit.time >= hit.carrier.clip.length - DT:
			for arm in [helper.left_arm, helper.right_arm]:
				var wrist := helper.skeleton.to_global(helper.joint_position(arm[2]))
				wrist_gap = minf(wrist_gap, wrist.distance_to(game.ball.global_position))
			break
	check(joined, "Straight run from the coach's gate did not bring the second shoulder into the live wrap")
	check(wrist_gap < 0.32 and largest_step < 0.16, "Late helper lost the grounded ball or jumped across the turf")
	axis(JOY_AXIS_LEFT_Y, 0.0)

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	game.select_mode(game.tutorial.FREEPLAY)
	game.set_physics_process(false)
	for side: int in [-1, 1]:
		test_seam_join(side)
		test_handoff(2, 2, side)
		test_handoff(6, 5, side)
	test_depth_and_pass()
	await test_skip()
	await test_live_seam()
	game.free()
	if not failed: print("Connected defense passed: mirrored channel handoffs, straightening, cover, depth and pass reads")
	quit(1 if failed else 0)
