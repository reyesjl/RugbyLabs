extends "res://tests/field_locomotion.gd"

func replay() -> void:
	seed(30917)
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.select_mode(game.tutorial.FREEPLAY)
	game.set_physics_process(false)
	var passed := true
	for mates: int in [0, 1, 2, 6]:
		game.start_duel(false, mates, clampi(mates, 1, 5))
		var starter := game.player
		var slot := game.course.duel_carrier_slot
		var side := -1 if slot > 0 else 1
		var receiver := game.course.duel_attackers[slot + side] if mates else null
		game.pass_input(side, true, -1)
		game._physics_process(DT)
		if game.course.duel != game.Course.Duel.READY:
			push_error("Charging a pass started the drill before release")
			passed = false
		game.charge_started_usec -= 270000
		game.pass_input(side, false, -1)
		for tick in 100:
			await physics_frame
			game._physics_process(DT)
			if game.practice_coach.visible: break
			if mates and game.player == receiver and game.phase == Drill.Phase.CARRY: break
			if not mates and game.phase == Drill.Phase.FLIGHT and game.course.duel == game.Course.Duel.LIVE: break
		if game.practice_coach.visible or game.course.duel != game.Course.Duel.LIVE:
			push_error("Opening pass ended drill with %d support runners: %s" % [mates, game.practice_coach.result_text])
			passed = false
		elif mates and (game.player == starter or game.player != receiver or game.phase != Drill.Phase.CARRY):
			push_error("Opening receiver did not take possession with %d support runners" % mates)
			passed = false
	game.free()
	await create_timer(0.4).timeout
	if passed: print("Opening passes played on in all four coach drills.")
	quit(0 if passed else 1)
