extends "res://tests/field_locomotion.gd"

var failed := false

func check(value: bool, message: String) -> void:
	if not value:
		failed = true
		push_error(message)

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	preload("res://tests/contact_course.gd").install(game)
	root.add_child(game)
	game.enter_pitch()
	game.pad = PAD
	game.set_physics_process(false)
	var passer := game.player
	var receiver := game.support.runner
	for side: int in [1, -1]:
		var expected := receiver if side > 0 else passer
		for tick in 90:
			await physics_frame
			game._physics_process(DT)
		game.pass_input(side, true, -1)
		game.charge_started_usec = Time.get_ticks_usec() - 500000
		game.pass_input(side, false, -1)
		var caught := false
		for tick in 100:
			await physics_frame
			var before := game.get_node("Camera").global_basis as Basis
			var was_selected := game.player
			game._physics_process(DT)
			if game.player != was_selected:
				var after := game.get_node("Camera").global_basis as Basis
				check(before.z.angle_to(after.z) < deg_to_rad(4.0), "Camera snapped on a completed pass")
			if game.phase == Drill.Phase.SECURE and game.player == expected:
				caught = game.player.receive_clip in [&"CatchLeft", &"CatchRight"]
			if caught and game.phase == Drill.Phase.CARRY: break
		check(caught and game.phase == Drill.Phase.CARRY, "Failed to catch and secure pass on side %d" % side)
		if not caught: break
	game.reset_drill(Vector3.ZERO)
	axis(JOY_AXIS_LEFT_X, 1)
	for tick in 55:
		await physics_frame
		game._physics_process(DT)
	axis(JOY_AXIS_LEFT_X, 0)
	for tick in 120:
		await physics_frame
		game._physics_process(DT)
	check(game.support.side == -1 and game.support.runner.position.x < game.player.position.x - 2.0, "Support failed to fill the vacated channel")
	check(game.support.runner.position.z > game.player.position.z + 1.0, "Support lost passing depth")
	game.reset_drill(Vector3(10, 0, 20))
	var moving_receiver := game.support.runner
	axis(JOY_AXIS_LEFT_Y, -1)
	for tick in 130:
		await physics_frame
		game._physics_process(DT)
	game.pass_input(1, true, -1)
	game.charge_started_usec = Time.get_ticks_usec() - 500000
	game.pass_input(1, false, -1)
	for tick in 65:
		await physics_frame
		game._physics_process(DT)
	check(game.player == moving_receiver and game.phase == Drill.Phase.CARRY and game.velocity.z < -5.0, "Receiver lost the running catch or its momentum")
	axis(JOY_AXIS_LEFT_Y, 0)
	game.reset_drill(Vector3.ZERO)
	game.pass_input(-1, true, -1)
	game.charge_started_usec = Time.get_ticks_usec() - 500000
	game.pass_input(-1, false, -1)
	var original := game.player
	for tick in 65:
		await physics_frame
		game._physics_process(DT)
	check(game.phase == Drill.Phase.FLIGHT and game.player == original, "Wrong-side pass reached support")
	for kick in [[Drill.Runner.Kick.CHIP, 80000], [Drill.Runner.Kick.CHIP, 480000], [Drill.Runner.Kick.GRUBBER, 480000]]:
		var kind: int = kick[0]
		game.reset_drill(Vector3(10, 0, 20))
		var kicker := game.player
		var chaser := game.support.runner
		var start := chaser.position
		var bumper := InputEventJoypadButton.new()
		bumper.device = PAD
		bumper.button_index = JOY_BUTTON_RIGHT_SHOULDER
		bumper.pressed = true
		game._unhandled_input(bumper)
		check(game.player == kicker and game.punt_modifier, "RB switched away from a held ball")
		bumper.pressed = false
		game._unhandled_input(bumper)
		game.player.rotation.y = -PI * 0.32
		game.kick_input(true, -1, kind)
		game.charge_started_usec -= int(kick[1])
		game.kick_input(false, -1, kind)
		bumper.button_index = JOY_BUTTON_LEFT_SHOULDER
		var underway := false
		var gathered := false
		for tick in 420:
			await physics_frame
			game._physics_process(DT)
			if game.phase == Drill.Phase.KICK_CHASE and not underway:
				underway = true
				check(game.kick_chaser == chaser, "Cross-field kick was assigned to the kicker")
				for expected: Drill.Runner in [chaser, kicker]:
					var ball_at := game.ball.position
					bumper.pressed = true
					game._unhandled_input(bumper)
					check(game.player == expected and game.phase == Drill.Phase.KICK_CHASE and game.ball.position == ball_at and not game.ball.freeze, "Manual switch changed kick or possession")
					bumper.pressed = false
					game._unhandled_input(bumper)
			if underway and game.phase == Drill.Phase.CARRY:
				gathered = game.player == chaser
				break
		check(gathered and start.distance_to(chaser.position) > 2.0, "Support missed its kick chase, kind %d" % kind)
	game.reset_drill(Vector3(10, 0, 20))
	var scooper := game.support.runner
	game.phase = Drill.Phase.KICK_CHASE
	game.kick_kind = Drill.Runner.Kick.GRUBBER
	game.ball.position = scooper.position + Vector3(0.2, 0.14, -5.4)
	game.ball.release(Vector3.FORWARD * 2.0, 1.5)
	game.ball.landed = true
	game.assign_kick_chase(game.ball.position)
	var scooped := false
	for tick in 180:
		await physics_frame
		game._physics_process(DT)
		if game.phase == Drill.Phase.SECURE:
			scooped = game.player == scooper and game.scoop_side != 0
			break
	check(scooped, "Support missed a low rolling pickup in its channel")
	game.reset_drill(Vector3(10, 0, 20))
	var selected := game.support.runner
	game.pass_input(1, true, -1)
	game.charge_started_usec -= 500000
	game.pass_input(1, false, -1)
	var switched := false
	for tick in 90:
		await physics_frame
		game._physics_process(DT)
		if not switched and game.phase == Drill.Phase.FLIGHT:
			var key := InputEventKey.new()
			key.physical_keycode = KEY_TAB
			key.pressed = true
			game._unhandled_input(key)
			switched = game.player == selected and not game.ball.freeze
		if switched and game.phase == Drill.Phase.CARRY: break
	check(switched and game.player == selected and game.phase == Drill.Phase.CARRY, "Selected receiver missed a playable pass")
	game.select_mode(0)
	check(game.support == null, "Support appeared in a tutorial")
	quit(1 if failed else 0)
