extends "res://tests/field_locomotion.gd"

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.select_mode(game.tutorial.FREEPLAY)
	game.set_physics_process(false)
	game.course.sideline.progress_path = ""
	game.pad = PAD
	var ok := true
	for side: int in [-1, 1]:
		for distance: float in [7.0, 14.0]:
			if not await chase_return(game, side, distance): ok = false
		if not await chase_return(game, side, 14.0, 0.40): ok = false
	if not await chase_return(game, 1, 14.0, 4.9): ok = false
	axis(JOY_AXIS_LEFT_Y, 0)
	game.free()
	if ok: print("Moving receivers tracked Tama's chip and punt over either shoulder, caught on the run, and missed the overrun.")
	quit(0 if ok else 1)

func chase_return(game: Drill, side: int, distance: float, extra_pace := 0.0) -> bool:
	game.reset_drill(Vector3(0, 0, 10))
	var exchange := game.course.exchange
	exchange.coach.position = game.player.position + Vector3(3.0 * side, 0, distance)
	exchange.stage = exchange.Stage.HOLD
	exchange.clock = 2.0
	exchange.catch_clip = &"CatchLeft"
	exchange.exchanges = 2
	exchange.gathered = exchange.hands()
	game.phase = game.Phase.COACH_PUNT
	var overrun := extra_pace > 4.0
	var pace := 2.5 if overrun else 4.2
	game.velocity = Vector3.FORWARD * pace
	axis(JOY_AXIS_LEFT_Y, -(0.15 + 0.85 * pace / Drill.Runner.MAX_SPEED))
	var glance := 0.0
	var shoulder := 0.0
	var caught := false
	var max_yaw := 0.0
	for tick in 240:
		await physics_frame
		if game.phase == game.Phase.KICK_CHASE:
			if game.ball.landed: break
			axis(JOY_AXIS_LEFT_Y, -(0.15 + 0.85 * (pace + extra_pace) / Drill.Runner.MAX_SPEED))
		game._physics_process(DT)
		max_yaw = maxf(max_yaw, absf(game.player.rotation.y))
		if game.phase == game.Phase.KICK_CHASE:
			if game.ball.landed: break
			if game.player.to_local(game.ball.position).z > 1.0 and game.ball.linear_velocity.y < 0.0:
				var head := game.player.skeleton.get_bone_global_pose(game.player.head)
				var gaze := game.player.global_basis.inverse() * game.player.skeleton.global_basis * head.basis * game.player.head_rest_forward
				glance = maxf(glance, side * gaze.normalized().x)
				shoulder = maxf(shoulder, -side * game.player.catch_turn)
		if game.phase == game.Phase.SECURE:
			caught = game.ball.position.y > 0.6
			break
	var ok := max_yaw < 0.12 and (game.ball.landed and not caught if overrun else caught and glance > 0.35 and shoulder > 0.18)
	if not ok: push_error("Tama return: side %d distance %.0f overrun %s caught %s glance %.2f shoulder %.2f hip turn %.2f" % [side, distance, overrun, caught, glance, shoulder, max_yaw])
	return ok
