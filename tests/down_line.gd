extends "res://tests/pass_preload.gd"

func play_from_middle(drift: float, release_after: int) -> void:
	axis(JOY_AXIS_LEFT_X, 0)
	axis(JOY_AXIS_LEFT_Y, 0)
	await first_pass()
	for frame in 100:
		await tick()
		if game.phase == Drill.Phase.CARRY: break
	var cue := -1
	var showing: Drill.SupportRun
	var offered_runner: Drill.Runner
	var showed_straight := false
	var cut_in := false
	var caught := false
	axis(JOY_AXIS_LEFT_Y, -0.80)
	for frame in 140:
		if frame == 15: axis(JOY_AXIS_LEFT_X, drift)
		if cue >= 0 and frame == cue + release_after:
			game.charge_started_usec = Time.get_ticks_usec() - 330000
			trigger(1, false)
		await tick()
		if cue < 0 and game.down_line.offer:
			cue = frame
			showing = game.down_line.offer
			offered_runner = showing.runner
			check(showing.runner.position.x > game.player.position.x, "Runner came from the occupied side")
			trigger(1, true)
			axis(JOY_AXIS_LEFT_X, 0)
		if showing and game.down_line.offer == showing:
			if showing.down_age > 0.16 and showing.down_age < showing.SHOW_STRIDE:
				showed_straight = showed_straight or (absf(showing.motion.x) < 0.3 and showing.motion.z < -1.5)
			if showing.down_age > showing.SHOW_STRIDE and showing.motion.x < -0.6:
				cut_in = true
			for other in game.supports:
				if other != showing: check(not other.down_target.is_finite(), "Two support players attacked one opening")
		if showing and game.phase == Drill.Phase.SECURE and game.down_line.offer == null:
			caught = game.player == offered_runner
			break
		if game.tackle: break
	trigger(1, false)
	if drift < 0:
		check(showed_straight and cut_in and caught, "Down runner lost the stride, cut or legal catch at release frame %d" % release_after)
	else:
		check(cue < 0, "A square approach or covered seam drew a down run")

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	GridFixture.start(game, 2)
	game.set_physics_process(false)
	game.pad = PAD
	for release_after in [4, 24]: await play_from_middle(-0.55, release_after)
	for drift in [0.0, 0.85]: await play_from_middle(drift, 0)
	for number in [1, 2, 3]:
		GridFixture.start(game, number)
		var course := game.course
		var rect := course.grid_rect(number)
		check(course.cones.size() >= 8 and course.bags.size() == 3 * course.GRID_COUNT and course.poles.size() == 3 * course.GRID_COUNT, "Missing practice equipment")
		for cone in course.cone_starts:
			check(not rect.has_point(Vector2(cone.x, cone.z)), "Boundary cone obstructed the playing area")
		for bag in course.bag_spots: check(bag.x < rect.position.x - 2, "Pad inside the grid")
		for pole in course.pole_starts: check(pole.x > rect.end.x + 2, "Stick inside the grid")
	axis(JOY_AXIS_LEFT_Y, 0)
	game.free()
	if not failed: print("Down lines passed: forward stride, cut, early and late pass, covered seam, square carry and grid equipment.")
	quit(int(failed))
