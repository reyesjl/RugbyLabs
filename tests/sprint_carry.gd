extends "res://tests/field_locomotion.gd"

var failed := false

func check(ok: bool, message: String) -> void:
	if not ok and not failed:
		push_error(message)
		failed = true

func palm_gap(game: Drill, side: int) -> float:
	var runner := game.player
	var arm := runner.left_arm if side < 0 else runner.right_arm
	var palm := runner.joint_position(arm[2]).lerp(runner.joint_position(arm[3]), 0.73)
	var local := game.ball.to_local(runner.skeleton.to_global(palm))
	return absf((local / runner.Ball.RADII).length() - 1.0) * runner.Ball.RADII.x

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.enter_pitch()
	game.set_physics_process(false)
	game.pad = PAD
	var runner := game.player
	var arms := {}
	seed(9251)
	for rep in 9:
		game.reset_drill()
		axis(JOY_AXIS_LEFT_Y, -1.0)
		var chosen := 0
		var min_bend := INF
		var max_bend := -INF
		for tick in 165:
			game._physics_process(DT)
			if chosen == 0 and game.velocity.length() < runner.SPRINT_TUCK_ENTER:
				check(runner.sprint_arm == 0 and palm_gap(game, -1) < 0.035 and palm_gap(game, 1) < 0.035, "Lost two-hand grip before sprint entry speed")
			elif chosen == 0:
				chosen = runner.sprint_arm
				arms[chosen] = true
			else:
				check(chosen == runner.sprint_arm, "The ball switched arms during a sprint")
			if tick > 115:
				check(absi(chosen) == 1 and runner.sprint_tuck == 1.0 and palm_gap(game, chosen) < 0.035, "Sprint palm lost the tucked ball")
				var chest := runner.to_local(runner.skeleton.to_global(runner.joint_position(runner.chest)))
				check((runner.ball_socket.position.x - chest.x) * chosen > 0.13, "Ball did not reach the chosen side")
				var free_arm := runner.left_arm if chosen > 0 else runner.right_arm
				var elbow := runner.joint_position(free_arm[1])
				var bend := rad_to_deg((runner.joint_position(free_arm[0]) - elbow).angle_to(runner.joint_position(free_arm[2]) - elbow))
				min_bend = minf(min_bend, bend)
				max_bend = maxf(max_bend, bend)
		check(min_bend > 50.0 and min_bend < 78.0 and max_bend > 109.0 and max_bend < 135.0 and max_bend - min_bend > 40.0, "Free elbow lost its sprint range")
		var turn := deg_to_rad(20.0)
		axis(JOY_AXIS_LEFT_X, sin(turn) * 0.87)
		axis(JOY_AXIS_LEFT_Y, -cos(turn) * 0.87)
		for tick in 30:
			game._physics_process(DT)
			check(runner.sprint_arm == chosen and runner.sprint_tuck == 1.0 and palm_gap(game, chosen) < 0.035, "Gentle turn interrupted the sprint carry")
		check(absf(game.velocity.x) > 1.0 and game.velocity.length() < runner.SPRINT_TUCK_ENTER and game.velocity.length() >= runner.SPRINT_TUCK_EXIT, "Turn did not exercise the sprint retention band")
		axis(JOY_AXIS_LEFT_X, 0.0)
		if rep % 2 == 0:
			axis(JOY_AXIS_LEFT_Y, -0.70)
		else:
			game.pass_input(-chosen, true, PAD)
		for tick in 20: game._physics_process(DT)
		check(runner.sprint_arm == 0 and palm_gap(game, -1) < 0.035 and palm_gap(game, 1) < 0.035, "Slowing or gathering did not restore both palms")
		if failed: break
	check(arms.has(-1) and arms.has(1), "Fresh sprints did not use both carrying arms")
	axis(JOY_AXIS_LEFT_Y, 0)
	game.queue_free()
	await process_frame
	quit(1 if failed else 0)
