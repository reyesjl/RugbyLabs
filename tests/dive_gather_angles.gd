extends "res://tests/field_locomotion.gd"

var game: Drill
var failed := false

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.enter_pitch()
	game.set_physics_process(false)
	game.pad = PAD
	for side: float in [-1.0, 1.0]:
		await dive(Vector2.UP, side * 0.48, true, true)
		await dive(Vector2(side, -1).normalized(), -side * 0.55, false, true)
		await dive(Vector2.UP, side * 1.4, true, false)
	# The ball, held out on the try-line side, can ground while both hips
	# remain in the field of play.
	await dive(Vector2.RIGHT, -0.5, true, true, -49.7)
	# Take the same bouncing ball outside in-goal.
	await dive(Vector2.UP, 0.47, true, true, -30.0)
	axis(JOY_AXIS_LEFT_X, 0)
	axis(JOY_AXIS_LEFT_Y, 0)
	game.free()
	quit(1 if failed else 0)

func dive(heading: Vector2, offset: float, rising: bool, expected: bool, start_z := -50.2) -> void:
	game.reset_drill(Vector3(-12, 0, start_z))
	var forward := Vector3(heading.x, 0, heading.y)
	var across := forward.cross(Vector3.UP)
	game.velocity = forward * 3.3
	game.player.rotation.y = atan2(-heading.x, -heading.y)
	game.phase = Drill.Phase.KICK_CHASE
	game.phase_time = 1.0
	game.kick_kind = Drill.Runner.Kick.GRUBBER
	game.ball.position = game.player.position + forward * (1.1 if rising else 0.55) + across * offset + Vector3.UP * 0.14
	game.ball.release(forward * (0.85 if rising else 0.2) + Vector3.UP * (3.8 if rising else 0.0), 0, game.ball.TurfResponse.DRIVEN)
	game.ball.landed = true
	axis(JOY_AXIS_LEFT_X, heading.x)
	axis(JOY_AXIS_LEFT_Y, heading.y)
	var button := InputEventJoypadButton.new()
	button.device = PAD
	button.button_index = JOY_BUTTON_A
	button.pressed = true
	game._unhandled_input(button)
	button.pressed = false
	game._unhandled_input(button)
	var height := -1.0
	var score_height := -1.0
	var drift := 0.0
	var origin := game.player.position
	for tick in 100:
		await physics_frame
		game._physics_process(DT)
		drift = maxf(drift, absf((game.player.position - origin).dot(across)))
		if game.ball.freeze and height < 0: height = game.ball.position.y
		if game.try_scored:
			score_height = game.ball.position.y
			break
		if game.phase not in [Drill.Phase.LOOSE_DIVE, Drill.Phase.GROUNDING]: break
	var scored := expected and (start_z < -50 or heading == Vector2.RIGHT)
	if (height >= 0.0) != expected or scored != game.try_scored or (rising and expected and height < 0.35) or score_height > 0.18 or drift > 0.04:
		push_error("Dive %s offset %.2f rising %s start %.1f: catch height %.2f score height %.2f lateral movement %.2f" % [heading, offset, rising, start_z, height, score_height, drift])
		failed = true
