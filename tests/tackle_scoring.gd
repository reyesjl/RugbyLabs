extends "res://tests/field_locomotion.gd"

var failed := false

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.select_mode(game.tutorial.FREEPLAY)
	game.set_physics_process(false)
	for entry: Vector3 in [Vector3(0, 0, -45), Vector3(0, 0, -49.5), Vector3(0, 0, -52), Vector3(0, 0, -65), Vector3(35.1, 0, -52)]:
		game.start_duel(false, 2, 2)
		# Keep both passing options available for the no-pass coaching read.
		for i in game.supports.size():
			game.supports[i].runner.position = entry + Vector3(-4.0 if i == 0 else 4.0, 0, 1.5)
		game.course.duel = game.course.Duel.LIVE
		game.practice_coach.quiet_rep = false
		game.player.position = entry
		game.player.pose(DT, Vector3.FORWARD * 6, 0, 0, 0, 0, 0)
		game.hold_ball()
		var guard := game.course.defender
		guard.position = entry + Vector3.BACK * 0.6
		game.begin_tackle(Vector3.FORWARD * 6, guard)
		var expect_try := entry.z in [-49.5, -52.0] and entry.x == 0.0
		var min_z := game.ball.position.z
		var called_on_pitch := false
		var failure := game.practice_coach.Reaction.WORK_THE_OVERLAP_NO_PASS
		for tick in 400:
			game._physics_process(DT)
			min_z = minf(min_z, game.ball.position.z)
			if game.in_menu(): break
			var expected := game.practice_coach.Reaction.TRY if expect_try else failure
			if game.practice_coach.heard_events.has(expected): called_on_pitch = true
		if entry.x == 0 and entry.z >= -52 and not called_on_pitch:
			push_error("Coach waited for the result screen at %s" % entry)
			failed = true
		if expect_try and game.practice_coach.heard_events.has(failure):
			push_error("Coach called a failure during a scoring slide")
			failed = true
		if game.try_scored != expect_try or not game.in_menu() or (expect_try and game.practice_coach.line.text != "Try scored"):
			push_error("Tackle from %s ended as %s, minimum ball z %.2f" % [entry, game.practice_coach.line.text, min_z])
			failed = true
		if entry.z == -45:
			var coach := game.practice_coach
			coach.play_voice(coach.REPLIES[failure][0])
			var playback := coach.voice.get_stream_playback()
			coach.primary.pressed.emit()
			if game.in_menu() or game.course.duel != game.course.Duel.READY or not coach.voice.playing or coach.voice.get_stream_playback() != playback:
				push_error("Immediate retry interrupted or restarted the coach's reaction")
				failed = true
	game.free()
	if not failed: print("Tackle tries: slide, in-goal, short, touch and dead ball passed.")
	quit(1 if failed else 0)
