extends "res://tests/field_locomotion.gd"

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.select_mode(game.tutorial.FREEPLAY)
	game.set_physics_process(false)
	game.pad = PAD
	var passed := true
	for direction: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var edge := Drill.Pitch.HALF_WIDTH if direction.x != 0 else Drill.Pitch.DEAD_BALL
		game.reset_drill(direction * (edge - 1.0))
		axis(JOY_AXIS_LEFT_X, direction.x)
		axis(JOY_AXIS_LEFT_Y, direction.z)
		for tick in 100:
			await physics_frame
			game._physics_process(DT)
		if game.player.position.dot(direction) < edge + 2.0 or game.phase != Drill.Phase.CARRY:
			push_error("Freeplay runner stopped at boundary %s" % direction)
			passed = false
		axis(JOY_AXIS_LEFT_X, -direction.x)
		axis(JOY_AXIS_LEFT_Y, -direction.z)
		for tick in 180:
			await physics_frame
			game._physics_process(DT)
		if game.player.position.dot(direction) >= edge:
			push_error("Runner could not re-enter from %s" % direction)
			passed = false
	axis(JOY_AXIS_LEFT_X, 0)
	axis(JOY_AXIS_LEFT_Y, 0)
	game.reset_drill(Vector3(Drill.Pitch.HALF_WIDTH + 5.0, 0, 10))
	game.phase = Drill.Phase.KICK_CHASE
	game.ball.position = game.player.position + Vector3(0, 0.11, -2.1)
	game.ball.release(Vector3.ZERO, 0.0)
	game.ball.landed = true
	game.try_input(true, PAD)
	for tick in 75:
		await physics_frame
		game._physics_process(DT)
		if game.ball.freeze: break
	if not game.ball.freeze or game.try_scored:
		push_error("A loose ball outside touch should be retrievable in freeplay")
		passed = false
	game.player.position = Vector3(Drill.Pitch.HALF_WIDTH + Drill.Pitch.TURF_RUNOFF - 1.0, 0, 0)
	game.move_on_pitch(Vector3.RIGHT * 4.0)
	if absf(game.player.position.x - (Drill.Pitch.HALF_WIDTH + Drill.Pitch.TURF_RUNOFF - Drill.Pitch.CARRIER_RADIUS)) > 0.005:
		push_error("Free roam must end at the turf collider")
		passed = false
	game.start_duel(false)
	game.player.position = Vector3(Drill.Pitch.HALF_WIDTH - 1.0, 0, 0)
	game.move_on_pitch(Vector3.RIGHT * 4.0)
	if game.player.position.x >= Drill.Pitch.HALF_WIDTH:
		push_error("Active drill inherited the free roam boundary")
		passed = false
	game.free()
	if passed: print("Freeplay crossed and re-entered all four pitch boundaries, stayed on the turf, and restored the drill boundary.")
	quit(0 if passed else 1)
