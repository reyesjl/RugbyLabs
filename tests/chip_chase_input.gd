extends "res://tests/field_locomotion.gd"

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	game.camera_settings.settings_path = "user://chip-chase-test-%d.cfg" % OS.get_process_id()
	root.add_child(game)
	game.enter_pitch()
	game.pad = PAD
	game.set_physics_process(false)
	var ok := true
	for direction: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2(-1, -1).normalized()]:
		for approach: float in [1.0, 0.75]:
			game.reset_drill(Vector3(-18, 0, 14))
			steer(direction * approach)
			for tick in 100:
				await physics_frame
				game._physics_process(DT)
			var x := InputEventJoypadButton.new()
			x.device = PAD
			x.button_index = JOY_BUTTON_X
			x.pressed = true
			game._unhandled_input(x)
			game.charge_started_usec -= 70000
			x.pressed = false
			game._unhandled_input(x)
			steer(direction)
			var caught := false
			var bounced := false
			var lead := INF
			for tick in 150:
				await physics_frame
				bounced = bounced or game.ball.landed
				if game.phase == Drill.Phase.KICK_CHASE and game.ball.linear_velocity.y < 0.0 and game.ball.position.y >= 1.2:
					lead = (game.ball.position - game.player.position).dot(Vector3(direction.x, 0, direction.y))
				game._physics_process(DT)
				if game.phase == Drill.Phase.SECURE:
					caught = not bounced
					break
				if bounced: break
			print("Tap chip ", direction, " stick ", approach, " to full: caught ", caught, ", lead at chest height ", lead)
			ok = ok and caught
	steer(Vector2.ZERO)
	game.free()
	quit(0 if ok else 1)

func steer(stick: Vector2) -> void:
	axis(JOY_AXIS_LEFT_X, stick.x)
	axis(JOY_AXIS_LEFT_Y, stick.y)
