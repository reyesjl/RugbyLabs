extends "res://tests/field_locomotion.gd"

var failed := false

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.select_mode(game.tutorial.FREEPLAY)
	game.set_physics_process(false)
	for entry: Vector3 in [Vector3(0, 0, -45), Vector3(0, 0, -49.5), Vector3(0, 0, -52), Vector3(0, 0, -65), Vector3(35.1, 0, -52)]:
		game.start_duel()
		game.course.duel = game.course.Duel.LIVE
		game.player.position = entry
		game.player.pose(DT, Vector3.FORWARD * 6, 0, 0, 0, 0, 0)
		game.hold_ball()
		var guard := game.course.defender
		guard.position = entry + Vector3.BACK * 0.6
		game.begin_tackle(Vector3.FORWARD * 6, guard)
		var expect_try := entry.z in [-49.5, -52.0] and entry.x == 0.0
		var min_z := game.ball.position.z
		for tick in 400:
			game._physics_process(DT)
			min_z = minf(min_z, game.ball.position.z)
			if game.in_menu(): break
		if game.try_scored != expect_try or not game.in_menu() or (expect_try and game.practice_coach.line.text != "Try scored"):
			push_error("Tackle from %s ended as %s, minimum ball z %.2f" % [entry, game.practice_coach.line.text, min_z])
			failed = true
	game.free()
	if not failed: print("Tackle tries: slide, in-goal, short, touch and dead ball passed.")
	quit(1 if failed else 0)
