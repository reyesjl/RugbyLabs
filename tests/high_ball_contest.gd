extends "res://tests/field_locomotion.gd"

const GridFixture = preload("res://tests/grid_fixture.gd")
var game: Drill

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	GridFixture.start(game, 1)
	game.set_physics_process(false)
	# Two runners face each other across a falling ball. Moving the ball a
	# shoulder-width either way should change who fields it at full reach.
	for defender_closer: bool in [true, false]:
		game.reset_drill(Vector3(0, 0, 10))
		var member := game.support
		var guard := game.course.defender
		var receiver := member.runner
		game.player.position.x = -6.0
		receiver.position = Vector3(0, 0, 10.52)
		receiver.rotation.y = 0.0
		guard.position = Vector3(0, 0, 9.48)
		guard.athlete.rotation.y = PI
		game.ball.position = Vector3(0, 3.67, 9.82 if defender_closer else 10.18)
		game.ball.release(Vector3.DOWN * 0.65, 0)
		game.phase = Drill.Phase.KICK_CHASE
		game.kick_kind = Drill.Runner.Kick.CHIP
		game.released_by = game.player
		game.kick_chaser = receiver
		game.phase_time = 1.0
		var both_jumped := false
		for tick in 70:
			await physics_frame
			game._physics_process(DT)
			both_jumped = both_jumped or (receiver.leap_time >= 0 and guard.athlete.leap_time >= 0)
			if game.ball.freeze: break
		var defender_won := game.phase == Drill.Phase.DEFENDER_GATHER and game.kick_winner == guard
		var support_won := game.phase == Drill.Phase.SECURE and game.player == receiver
		var expected_winner := defender_won if defender_closer else support_won
		if not both_jumped or game.ball.position.y < 2.0 or not expected_winner:
			push_error("High contest: defender closer %s, both jumped %s, defender won %s, support won %s, height %.2f" % [defender_closer, both_jumped, defender_won, support_won, game.ball.position.y])
			quit(1)
			return
		for tick in 42:
			await physics_frame
			game._physics_process(DT)
		if receiver.position.y > 0.01 or guard.athlete.position.y > 0.01:
			push_error("Both contestants must finish landing after the catch")
			quit(1)
			return
	# The defending controller uses the same jump and win path in live Sevens.
	game.select_mode(game.tutorial.SEVENS)
	var called := false
	var restart_height := 0.0
	for tick in 280:
		await physics_frame
		var arrival := game.time_to_catch_height(Drill.Runner.HIGH_GRIP_HEIGHT)
		if not called and game.sevens.kicks.stage == game.sevens.kicks.Stage.RESTART_AIR and game.ball.linear_velocity.y < 0 and arrival > 0 and arrival <= 0.46:
			# Stand at the high intercept, a stride in front of the chest-height receiver.
			var intercept := game.ball.position + game.ball.linear_velocity * arrival
			game.player.position = intercept.slide(Vector3.UP) + Vector3.BACK * 0.30
			var press := InputEventKey.new()
			press.physical_keycode = KEY_G
			press.pressed = true
			game._unhandled_input(press)
			press.pressed = false
			game._unhandled_input(press)
			called = game.player.leap_time == 0.0
		game._physics_process(DT)
		if game.sevens.stage == game.sevens.Stage.LIVE:
			restart_height = game.ball.position.y
			break
	if not called or restart_height < 2.0 or not game.ball.freeze:
		push_error("Timed restart jump: pressed %s, received at %.2f m" % [called, restart_height])
		quit(1)
		return
	game.sevens.form_teams(game, 1, Vector3(0, 0, 10))
	game.sevens.start_live(game)
	var selected := game.tutorial_defense.selected
	game.phase = Drill.Phase.KICK_CHASE
	game.phase_time = 1.0
	game.kick_kind = Drill.Runner.Kick.PUNT
	game.released_by = game.player
	game.ball.position = selected.athlete.to_global(Vector3(0, 3.6, -0.30))
	game.ball.release(Vector3.DOWN * 0.75, 0)
	var jump := InputEventJoypadButton.new()
	game.pad = PAD
	jump.device = PAD
	jump.button_index = JOY_BUTTON_Y
	jump.pressed = true
	game._unhandled_input(jump)
	if selected.athlete.leap_time != 0.0:
		push_error("Y must control the selected defending jumper")
		quit(1)
		return
	for tick in 50:
		await physics_frame
		game._physics_process(DT)
		if game.ball.freeze: break
	if game.kick_winner != selected or game.ball.position.y < 2.0:
		push_error("Selected defender did not field the high kick")
		quit(1)
		return
	print("Contested high kicks went to the better-positioned defender and support, and both landed.")
	game.free()
	quit()
