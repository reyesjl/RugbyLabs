extends "res://tests/field_locomotion.gd"

var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	preload("res://tests/contact_course.gd").install(game, true)
	root.add_child(game)
	game.enter_pitch()
	game.pad = PAD
	game.set_physics_process(false)
	var defender := game.course.defender
	var right := defender.athlete.right_arm[0]
	var left := defender.athlete.left_arm[0]
	for side: int in [-1, 1]:
		axis(JOY_AXIS_LEFT_X, side * 0.40)
		var entered_cut_at_speed := defender.speed_x < -2.0
		for tick in 80:
			var before := defender.speed_x
			game._physics_process(DT)
			check(is_equal_approx(defender.position.z, defender.home.z), "Defender left gate depth")
			check(absf(defender.speed_x - before) < 0.25, "Defender snapped to a new speed")
			if side > 0 and tick == 0:
				check(entered_cut_at_speed and defender.speed_x < 0, "Defender snapped to the new direction on input")
		var shoulder := right if side < 0 else left
		var shoulder_at := defender.skeleton.to_global(defender.athlete.joint_position(shoulder))
		var chest_at := game.player.skeleton.to_global(game.player.joint_position(game.player.chest))
		check(defender.shoulder == shoulder and (shoulder_at.x - defender.position.x) * side > 0.10, "Wrong anatomical shoulder")
		check(absf(chest_at.x - shoulder_at.x) < 0.16, "Shoulder failed to track the carrier's chest")
		check(defender.athlete.step_weight > 0.8, "Defender is sliding without a shuffle")
	for side: int in [1, -1]:
		game.reset_drill(Vector3.ZERO)
		axis(JOY_AXIS_LEFT_X, side)
		for tick in 285:
			game._physics_process(DT)
		check(absf(defender.position.x - (defender.home.x + side * defender.HALF_WIDTH)) < 0.01, "Defender left or failed to cover the gate")
	axis(JOY_AXIS_LEFT_X, 0)
	game.reset_drill(Vector3.ZERO)
	check(defender.position == defender.home and defender.speed_x == 0, "Reset failed to restore gate")
	game.player.position.x += 3
	game.ball.release(Vector3.ZERO, 0.0)
	game.phase = Drill.Phase.FLIGHT
	for tick in 30: game.advance_course(DT)
	check(defender.position == defender.home, "Defender followed an off-ball runner")
	game.rearm()
	game.player.position.z = defender.home.z - 2.0
	for tick in 30: game.advance_course(DT)
	check(defender.position == defender.home, "Defender pursued a runner behind the gate")
	game.reset_drill(Vector3.ZERO)
	axis(JOY_AXIS_LEFT_Y, -1)
	for tick in 150:
		if game.player.position.z - defender.position.z < 1.8:
			axis(JOY_AXIS_RIGHT_Y, -1)
		await physics_frame
		game._physics_process(DT)
		if defender.chest.is_simulating_physics(): break
	check(defender.chest.is_simulating_physics(), "Timed truck failed to knock down the gate defender")
	var at_impact := defender.position
	axis(JOY_AXIS_LEFT_Y, 0)
	game.player.position = defender.home
	for tick in 210:
		await physics_frame
		game.advance_course(DT)
	check(game.course.defender == defender and defender.position == at_impact, "Downed defender tracked or respawned on the carrier")
	game.player.position = Vector3.ZERO
	var got_up := false
	for tick in 300:
		await physics_frame
		game.advance_course(DT)
		got_up = got_up or defender.recovery != null
		if got_up and defender.available_to_track(): break
	check(game.course.defender == defender and got_up and defender.available_to_track(), "Gate defender failed to get up and return after clearance")
	for side: int in [-1, 1]:
		for early in [false, true]:
			game.reset_drill(Vector3.ZERO)
			defender = game.course.defender
			axis(JOY_AXIS_LEFT_Y, -1)
			axis(JOY_AXIS_RIGHT_Y, 0)
			axis(JOY_AXIS_RIGHT_X, 0)
			var reacted := false
			for tick in 130:
				if game.player.position.z - defender.home.z < (3.8 if early else 1.7):
					axis(JOY_AXIS_RIGHT_X, side)
				await physics_frame
				game._physics_process(DT)
				if defender.wrong_foot_time >= 0:
					reacted = true
					check(defender.wrong_foot.mirrored == (side < 0), "Wrong-foot reaction chose the opposite plant")
				if game.phase == Drill.Phase.TACKLED or game.player.position.z < defender.home.z - 1.0: break
			check(reacted == early and (game.phase == Drill.Phase.CARRY) == early, "Sidestep timing did not decide the live contest")
	game.select_mode(game.tutorial.FIRST_LESSON)
	check(game.course.dummies.size() == 4 and game.course.defender != defender, "Tutorial retained the test defender")
	quit(1 if failed else 0)
