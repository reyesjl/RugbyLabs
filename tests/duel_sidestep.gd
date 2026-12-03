extends "res://tests/field_locomotion.gd"

enum Outcome { WRONG_FOOT, DIVE_CONTACT, DIVE_MISS }

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.select_mode(game.tutorial.FREEPLAY)
	game.set_physics_process(false)
	game.pad = PAD
	var passed := true
	for side: int in [-1, 1]:
		for expected: Outcome in [Outcome.WRONG_FOOT, Outcome.DIVE_CONTACT, Outcome.DIVE_MISS]:
			game.start_duel()
			var guard := game.course.defender
			if expected == Outcome.DIVE_MISS: game.player.position.x = -2.0 * side
			var cut_distance := 4.4 if expected == Outcome.WRONG_FOOT else 5.6
			axis(JOY_AXIS_RIGHT_X, 0)
			axis(JOY_AXIS_LEFT_Y, -1)
			var dived := false
			var wrong_footed := false
			var last_hip := guard.skeleton.to_global(guard.athlete.joint_position(guard.athlete.pelvis))
			var landed := false
			var smooth_landing := true
			var last_travel := Vector3.ZERO
			var recovered := false
			for tick in 400:
				if expected == Outcome.DIVE_MISS and guard.dive_time > guard.DIVE_REACH_END:
					axis(JOY_AXIS_LEFT_Y, 0)
				elif game.player.position.z - guard.position.z < cut_distance:
					axis(JOY_AXIS_RIGHT_X, side)
				await physics_frame
				game._physics_process(DT)
				dived = dived or guard.dive_time >= 0
				wrong_footed = wrong_footed or (guard.wrong_foot_time >= 0 and guard.wrong_foot.mirrored == (side < 0))
				var hip := guard.skeleton.to_global(guard.athlete.joint_position(guard.athlete.pelvis))
				if expected == Outcome.DIVE_MISS and dived:
					var travel := (hip - last_hip).slide(Vector3.UP)
					if guard.dive_time > guard.DIVE_REACH_END and guard.dive_time - DT <= guard.DIVE_REACH_END:
						smooth_landing = travel.length() >= last_travel.length() * 0.70
					last_travel = travel
					if hip.y < 0.30: landed = true
					if hip.distance_to(last_hip) > 0.32 or hip.y < -0.06: smooth_landing = false
					if guard.recovery: recovered = true
					if recovered and guard.available_to_track(): break
				last_hip = hip
				if game.tackle or game.in_menu(): break
				if expected != Outcome.DIVE_MISS and (guard.dive_time > guard.DIVE_REACH_END or game.player.position.z < guard.home.z - 4): break
			var ok := false
			match expected:
				Outcome.WRONG_FOOT: ok = wrong_footed and not dived and not game.tackle
				Outcome.DIVE_CONTACT: ok = dived and game.tackle != null
				Outcome.DIVE_MISS: ok = dived and not game.tackle and landed and recovered and guard.available_to_track() and smooth_landing
			if expected in [Outcome.WRONG_FOOT, Outcome.DIVE_MISS]:
				ok = ok and game.duel_try_reaction == game.PracticeCoach.Reaction.STEP_TRY
			if not ok:
				push_error("Sidestep %d expected %s (dive %s, plant %s, tackle %s)" % [side, Outcome.keys()[expected], dived, wrong_footed, game.tackle != null])
				passed = false
	game.free()
	if passed: print("Left and right sidesteps: beaten plant, diving contact and clean miss passed.")
	quit(0 if passed else 1)
