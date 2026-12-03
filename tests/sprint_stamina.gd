extends "res://tests/field_locomotion.gd"

var failed := false

func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	preload("res://tests/contact_course.gd").install(game)
	root.add_child(game)
	game.enter_pitch()
	game.set_physics_process(false)
	game.reset_drill(Vector3(0, 0, 45))
	game.pad = PAD
	var runner := game.player
	var fill: ColorRect = game.get_node("HUD/Stamina/Fill")
	var track := fill.get_parent() as Control
	axis(JOY_AXIS_LEFT_Y, -1)
	var fade_at := -1.0
	var empty_at := -1.0
	for tick in 600:
		game._physics_process(DT)
		if tick == 150:
			check(absf(game.velocity.length() - runner.MAX_SPEED) < 0.03 and runner.stamina < 0.95, "Fresh sprint lost speed or failed to use reserve")
		if fade_at < 0.0 and runner.stamina <= runner.LOW_STAMINA: fade_at = tick * DT
		if empty_at < 0.0 and runner.stamina == 0.0: empty_at = tick * DT
	check(fade_at > 5.0 and empty_at > fade_at, "A sustained run never reached its fatigue thresholds")
	check(absf(game.velocity.length() - runner.TIRED_RUN_SPEED) < 0.04, "Empty reserve did not settle at the tired running speed")
	check(fill.size.x < 0.1, "Empty stamina meter still showed a filled bar")
	game.open_menu()
	for tick in 90: game._physics_process(DT)
	check(runner.stamina == 0, "Paused game refilled the runner")
	game.enter_pitch()
	axis(JOY_AXIS_LEFT_Y, -0.52)
	for tick in 120: game._physics_process(DT)
	check(runner.stamina > 0.025 and runner.stamina < 0.22, "Easing back into support failed to recover gradually")
	check(absf(fill.size.x / track.size.x - runner.stamina) < 0.001, "Meter width disagreed with the controlled athlete")
	var old_reserve := runner.stamina
	game.support.runner.stamina = 0.82
	game.change_control()
	check(is_equal_approx(fill.anchor_right, 0.82) and game.support.runner.stamina == old_reserve, "Control switch transferred stamina between players")
	game.change_control()
	axis(JOY_AXIS_LEFT_Y, 0.0)
	for tick in 660: game._physics_process(DT)
	check(runner.stamina == 1.0 and is_equal_approx(fill.size.x, track.size.x), "Rest failed to restore full stamina and meter")
	runner.stamina = 0.12
	game.support.runner.stamina = 0.23
	game.course.defender.athlete.stamina = 0.34
	game.reset_drill()
	check(game.course.defender.athlete.stamina == 1.0 and game.player.stamina == 1.0 and game.support.runner.stamina == 1.0, "Restart failed to restore the squad")
	print("Sprint replay: low reserve at %.2f s, empty at %.2f s" % [fade_at, empty_at])
	game.free()
	quit(int(failed))
