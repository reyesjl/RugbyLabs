extends "res://tests/field_locomotion.gd"

var game: Drill
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func y_button(pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = JOY_BUTTON_Y
	event.pressed = pressed
	game._unhandled_input(event)

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.enter_pitch()
	game.pad = PAD
	game.set_physics_process(false)
	game.reset_drill(Vector3(-18, 0, 0))
	game.phase = Drill.Phase.KICK_CHASE
	game.phase_time = 1.0
	for scenario in [
		[Vector3(0.0, 1.5, -0.3), Vector3.UP * 0.8],
		[Vector3(5.2, 3.34, -0.3), Vector3.DOWN],
	]:
		game.ball.position = game.player.position + Vector3(scenario[0])
		game.ball.release(scenario[1], 0.0)
		y_button(true)
		check(game.player.leap_time < 0.0 and game.loose_y_device == -2, "Y accepted an unreachable ball at %s" % scenario[0])
		y_button(false)
	game.ball.position = game.player.position + Vector3(0.14, 3.34, -0.32)
	game.ball.release(Vector3.DOWN * 0.65, 0.0)
	y_button(true)
	y_button(false)
	var height := 0.0
	var caught_height := 0.0
	var above_head := false
	for tick in 80:
		await physics_frame
		game._physics_process(DT)
		height = maxf(height, game.player.position.y)
		if game.phase == Drill.Phase.SECURE and caught_height == 0.0:
			caught_height = game.ball.position.y
			check(game.player.receive_clip == &"JumpCatch", "Jump catch did not use the extracted high take")
			var head_y := game.player.skeleton.to_global(game.player.joint_position(game.player.head)).y
			above_head = game.fend_contact.previous_palms.all(func(palm: Vector3): return palm.y > head_y + 0.08)
	check(height > 0.48 and caught_height > 2.0 and game.phase == Drill.Phase.CARRY, "Timed Y leap failed to catch a descending high ball")
	check(above_head, "Both palms should meet the high ball above the head")
	check(absf(game.player.position.y) < 0.005 and game.player.leap_time < 0.0, "Jump failed to land after the catch")
	# Carry a sprint into a ball several metres ahead, even if the stick reverses.
	game.reset_drill(Vector3(-18, 0, 0))
	game.phase = Drill.Phase.KICK_CHASE
	game.phase_time = 1.0
	game.velocity = Vector3.FORWARD * 6.0
	game.ball.position = game.player.position + Vector3(0, 3.92, -3.0)
	game.ball.release(Vector3.DOWN * 0.7, 0.0)
	y_button(true)
	y_button(false)
	axis(JOY_AXIS_LEFT_Y, 1)
	var running_catch := false
	for tick in 45:
		await physics_frame
		game._physics_process(DT)
		running_catch = running_catch or (game.phase == Drill.Phase.SECURE and game.player.position.y > 0.25)
	axis(JOY_AXIS_LEFT_Y, 0)
	check(running_catch and game.player.position.z < -4.0, "Running takeoff should meet the ball and preserve forward momentum")
	# A premature jump commits even when the ball is too high to win.
	game.reset_drill(Vector3(-18, 0, 0))
	game.phase = Drill.Phase.KICK_CHASE
	game.phase_time = 1.0
	game.ball.position = game.player.position + Vector3(0, 9, -0.32)
	game.ball.release(Vector3.ZERO, 0)
	y_button(true)
	y_button(false)
	check(game.player.leap_time == 0.0, "A mistimed attempt should still leave the ground")
	for tick in 56:
		await physics_frame
		game._physics_process(DT)
	check(not game.ball.freeze and game.player.position.y < 0.01, "An early jump should land empty-handed")
	game.reset_drill(Vector3(-18, 0, 0))
	game.phase = Drill.Phase.KICK_CHASE
	game.phase_time = 1.0
	# The same drop, with Y pressed later as it descends through 2.62 m.
	game.ball.position = game.player.position + Vector3(0.14, 2.62, -0.32)
	var late_speed := sqrt(0.65 * 0.65 + 2.0 * Drill.GRAVITY * (3.34 - 2.62))
	game.ball.release(Vector3.DOWN * late_speed, 0.0)
	y_button(true)
	y_button(false)
	for tick in 75:
		await physics_frame
		game._physics_process(DT)
	check(game.leap_deflected and game.ball.landed and not game.ball.freeze, "A glancing contact should deflect and stay live through the bounce")
	game.reset_drill(Vector3(-18, 0, 0))
	game.phase = Drill.Phase.TRY_LOOSE
	game.ball.position = game.player.position + Vector3(0.15, 0.13, -0.43)
	game.ball.release(Vector3.ZERO, 0.0)
	game.ball.landed = true
	y_button(true)
	var touches := 0
	var travelled := 0.0
	var previous_cooldown := 0.0
	for tick in 300:
		await physics_frame
		var chase := (game.ball.position - game.player.position).slide(Vector3.UP)
		axis(JOY_AXIS_LEFT_X, clampf(chase.x * 0.9, -0.6, 0.6))
		axis(JOY_AXIS_LEFT_Y, -0.85)
		game._physics_process(DT)
		if game.toe_cooldown > previous_cooldown:
			touches += 1
		previous_cooldown = game.toe_cooldown
		travelled = maxf(travelled, -game.ball.position.z)
		if touches >= 2 or game.phase == Drill.Phase.SECURE:
			break
	check(touches >= 2 and travelled > 1.0 and game.phase == Drill.Phase.KICK_CHASE, "Holding Y failed to play the loose ball on twice")
	y_button(false)
	print("Jump height ", height, " m, catch ", caught_height, " m, ground kick touches ", touches)
	quit(1 if failed else 0)
