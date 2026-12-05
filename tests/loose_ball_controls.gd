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

func check_swept_hand() -> void:
	var reach := preload("res://gameplay/ball/gather_reach.gd").new()
	var ball := game.ball
	ball.position = Vector3(0, 2, 0)
	var arm := PackedVector3Array([Vector3(0.25, 2, 0), Vector3(0.4, 2, 0), Vector3(0.8, 2, 0), Vector3(1, 2, 0)])
	check(not reach.touches(ball, arm.duplicate(), true, -1), "A ball outside the palm should stay loose")
	await physics_frame
	ball.position.x += 0.50
	check(reach.touches(ball, arm.duplicate(), true, -1), "An oval crossing an open palm between ticks should be gathered")
	await physics_frame
	ball.position.x += 0.50
	for i in arm.size(): arm[i].x += 0.5
	check(not reach.touches(ball, arm, true, -1), "A ball and hand travelling together with a gap should miss")

func check_moving_foot_plays() -> void:
	for rising: bool in [false, true]:
		game.reset_drill(Vector3(-18, 0, 0))
		game.phase = Drill.Phase.KICK_CHASE
		game.phase_time = 1.0
		game.ball.position = game.player.position + Vector3(0.16, 0.15, -4.2)
		game.ball.release(Vector3.BACK * 5.0, 0.0, game.ball.TurfResponse.DRIVEN)
		y_button(true)
		check(game.player.leap_time < 0.0, "Holding Y ahead of a rolling ball must not initiate a jump")
		for tick in 12:
			await physics_frame
			game._physics_process(DT)
		# Feed the next short hop across the striking boot before the oval has landed.
		game.ball.position = game.player.position + Vector3(0.16, 0.46 if rising else 0.13, -0.78)
		game.ball.release(Vector3(0, 1.6 if rising else 0.0, 4.6), 0.0, game.ball.TurfResponse.DRIVEN)
		game.ball.landed = not rising
		game.update_jump_prompt()
		var hint := game.get_node("HUD/JumpPrompt") as PanelContainer
		check(hint.visible and hint.get_node("Row/Action").text == "Hold to grubber", "Low moving ball should show the foot-play hint")
		var release := game.ball.release_number
		var height := 0.0
		for tick in 10:
			await physics_frame
			game._physics_process(DT)
			if game.ball.release_number > release:
				height = game.ball.position.y
				break
		check(game.ball.release_number > release and not game.ball.freeze and game.ball.linear_velocity.z < -2.0, "Held Y must kick a moving %s" % ("short hop" if rising else "roller"))
		if rising: check(height >= 0.4, "Knee-high touch waited for the bounce")
		y_button(false)

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate() as Drill
	game.camera_settings.settings_path = "user://loose-ball-test-%d.cfg" % OS.get_process_id()
	root.add_child(game)
	game.enter_pitch()
	game.pad = PAD
	game.set_physics_process(false)
	await check_swept_hand()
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
		if scenario[0].y < 1.6:
			check(game.toe_runner == game.player and game.player.leap_time < 0.0, "Y below head height must reserve a boot touch")
		else:
			check(game.player.leap_time == 0.0 and not game.ball.freeze, "Above head height Y should jump even with no catch available")
		y_button(false)
		game.player.leap_time = -1.0
	game.ball.position = game.player.position + Vector3(0, 3.2, -6.5)
	game.ball.release(Vector3.UP * 5.0, 0)
	check(game.prompted_jumper() == game.player, "Show a chaseable rising high kick outside five metres")
	game.ball.position.y = 2.5
	check(game.prompted_jumper() == null, "A rising short chip should keep the high-kick hint quiet")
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
	# Run just inside the flight of a drifting high kick. Near misses on either
	# shoulder should be correctable at takeoff while the hands still have to meet it.
	for side: int in [-1, 1]:
		game.reset_drill(Vector3(-18, 0, 0))
		game.phase = Drill.Phase.KICK_CHASE
		game.phase_time = 1.0
		game.velocity = Vector3.FORWARD * 6.0
		game.ball.position = game.player.position + Vector3(0.63 * side, 3.92, -3.0)
		game.ball.release(Vector3(0.45 * side, -0.7, 0), 0.0)
		game.tutorial_uses_pad = side > 0
		game.update_jump_prompt()
		var hint := game.get_node("HUD/JumpPrompt") as PanelContainer
		check(hint.visible and hint.get_node("Row/Controller").visible == (side > 0) and hint.get_node("Row/Keyboard").visible == (side < 0), "Missing high catch input hint")
		y_button(true)
		y_button(false)
		check(game.player.leap_motion.x * side > 0.0 and game.player.leap_motion.z < -5.5, "Takeoff lost the running line")
		game.update_jump_prompt()
		check(not hint.visible, "Jump hint should clear after takeoff")
		var caught := false
		for tick in 50:
			await physics_frame
			game._physics_process(DT)
			if game.phase == Drill.Phase.SECURE:
				caught = game.ball.position.y > 2.0
				break
		check(caught, "Timed running jump missed a reachable drifting ball on side %d" % side)
	check(await chase_own_high_kick(), "A well-timed jump should regather the runner's own up-and-under before the bounce")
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
	await check_moving_foot_plays()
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
	for sideways: float in [0.0, 4.0]:
		game.reset_drill(Vector3(-18, 0, 0))
		game.phase = Drill.Phase.KICK_CHASE
		game.phase_time = 1.0
		var touch := Drill.Runner.try_contact_time(&"LooseDive")
		game.ball.position = game.player.position + Vector3(sideways, 0.24 + 0.5 * Drill.GRAVITY * touch * touch, -1.65)
		game.ball.release(Vector3.FORWARD, 0.0)
		axis(JOY_AXIS_LEFT_Y, -1)
		var dive := InputEventJoypadButton.new()
		dive.device = PAD
		dive.button_index = JOY_BUTTON_A
		dive.pressed = true
		game._unhandled_input(dive)
		check(game.phase == Drill.Phase.LOOSE_DIVE and not game.ball.freeze, "A should commit to the aimed dive before a bounce, even on a bad line")
		var took_on_full := false
		var bounced := false
		for tick in 65:
			await physics_frame
			bounced = bounced or game.ball.landed
			game._physics_process(DT)
			if game.ball.freeze:
				took_on_full = not bounced
				break
		if sideways == 0.0:
			check(took_on_full, "A diving runner should meet a low moving ball before the bounce")
		else:
			check(not game.ball.freeze, "An off-line dive should leave the ball live")
		axis(JOY_AXIS_LEFT_Y, 0)
	# Start from the outgoing velocity of a grubber's nose-first bounce.
	for offset: float in [0.0, 1.35]:
		game.reset_drill(Vector3(-18, 0, 0))
		game.phase = Drill.Phase.KICK_CHASE
		game.phase_time = 1.0
		game.kick_kind = Drill.Runner.Kick.GRUBBER
		game.ball.position = game.player.position + Vector3(offset, 0.16, -1.05)
		game.ball.release(Vector3(0, 3.85, -1.05), 0, game.ball.TurfResponse.DRIVEN)
		game.ball.landed = true
		axis(JOY_AXIS_LEFT_Y, -1)
		game.try_input(true, PAD)
		var caught_rising := false
		for tick in 60:
			await physics_frame
			var rising := game.ball.linear_velocity.y > 0.2
			game._physics_process(DT)
			if game.ball.freeze:
				caught_rising = rising and game.ball.position.y > 0.4
				break
		if offset == 0.0:
			check(caught_rising, "Diver should gather a rising grubber before its apex")
		else:
			check(not game.ball.freeze, "A grubber beyond the extended arm should stay live")
		axis(JOY_AXIS_LEFT_Y, 0)
	print("Jump height ", height, " m, catch ", caught_height, " m, ground kick touches ", touches)
	quit(1 if failed else 0)

func chase_own_high_kick() -> bool:
	game.reset_drill(Vector3(-18, 0, 20))
	game.kick_input(true, -1, Drill.Runner.Kick.CHIP)
	game.charge_started_usec -= roundi(game.KICK_HOLD * 1e6)
	game.kick_input(false, -1, Drill.Runner.Kick.CHIP)
	var jumped := false
	var peak := 0.0
	for tick in 360:
		await physics_frame
		if game.phase == Drill.Phase.KICK_CHASE:
			peak = maxf(peak, game.ball.position.y)
			if game.ball.landed: break
			var t := game.ball.time_to_catch_height(Drill.Runner.HIGH_GRIP_HEIGHT)
			if t > 0.0:
				var target := game.ball.position + game.ball.linear_velocity * t
				var hand := game.player.to_global(Vector3.FORWARD * 0.30)
				var run := ((target - hand).slide(Vector3.UP) / (t * Drill.Runner.MAX_SPEED)).limit_length(1.0)
				axis(JOY_AXIS_LEFT_X, run.x)
				axis(JOY_AXIS_LEFT_Y, run.z)
			if not jumped and t > 0.0 and t <= 0.48 and game.prompted_jumper() == game.player:
				y_button(true)
				y_button(false)
				jumped = game.player.leap_time >= 0.0
		game._physics_process(DT)
		if game.phase == Drill.Phase.SECURE: break
	axis(JOY_AXIS_LEFT_X, 0.0)
	axis(JOY_AXIS_LEFT_Y, 0.0)
	return peak > 15.0 and jumped and game.phase == Drill.Phase.SECURE and game.ball.position.y > 2.0
