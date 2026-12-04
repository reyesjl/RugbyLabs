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

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	game.select_mode(game.tutorial.FREEPLAY)
	game.set_physics_process(false)
	for side: int in [-1, 1]:
		test_handoff(2, 2, side)
		test_handoff(6, 5, side)
	test_depth_and_pass()
	await test_skip()
	game.free()
	if not failed: print("Connected defense passed: mirrored channel handoffs, straightening, cover, depth and pass reads")
	quit(1 if failed else 0)
