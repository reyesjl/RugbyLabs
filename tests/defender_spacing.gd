extends "res://tests/field_locomotion.gd"

var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func check_wide_cover_run(game: Drill) -> void:
	game.select_mode(game.tutorial.FREEPLAY)
	game.start_duel(false, 6, 5)
	game.player.position.z = game.course.DUEL_GATE.z - 0.7
	axis(JOY_AXIS_LEFT_X, 0.95)
	axis(JOY_AXIS_LEFT_Y, -0.30)
	var edge := game.course.dummies.back() as Drill.Course.GateDefender
	var sideways_ticks := 0
	var longest := 0
	var running_pace := 0.0
	for tick in 135:
		await physics_frame
		game._physics_process(DT)
		if game.phase != Drill.Phase.CARRY: break
		var travel := Vector3(edge.speed_x, 0, edge.speed_z)
		var alignment := (-edge.athlete.global_basis.z).dot(travel.normalized())
		if alignment > 0.85: running_pace = maxf(running_pace, travel.length())
		if travel.length() > 2.5 and alignment < cos(deg_to_rad(65.0)):
			sideways_ticks += 1
			longest = maxi(longest, sideways_ticks)
		else: sideways_ticks = 0
	check(running_pace > edge.SHUFFLE_SPEED + 0.8 and longest * DT < 0.45, "Wide cover should turn and run to close a long gap")

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.set_physics_process(false)
	game.select_mode(game.tutorial.FIRST_LESSON)
	game.pad = PAD
	var guards := game.course.dummies
	game.player.position.x = 2.5
	game.velocity = Vector3(0.8, 0, -4.0)
	var closest := INF
	for i in 180:
		game.player.position += game.velocity * DT
		game.advance_course(DT)
		closest = minf(closest, guards[0].position.distance_to(guards[1].position))
	check(closest >= 0.77, "Tracking allowed the tutorial defenders to overlap")

	var mirrors := {}
	# Put two tacklers on opposite shoulders at arrival. The full line now
	# keeps its spacing in open play until a runner actually enters contact.
	for lead_side: int in [-1, 1, 0]:
		game.restart_attempt()
		game.player.position = Vector3(2.5, 0, -36.4)
		game.velocity = Vector3.FORWARD * 4.0
		var side := 1 if lead_side == 0 else lead_side
		guards[0].position = game.player.position + Vector3(side * 0.42, 0, -0.82)
		guards[1].position = game.player.position + Vector3(2.0 if lead_side == 0 else -side * 0.55, 0, -0.95)
		game.tutorial.intro_left = 0
		axis(JOY_AXIS_LEFT_Y, -1.0)
		var audio := game.pitch_audio
		var first_voice := audio.next_voice
		for tick in 360:
			await physics_frame
			game._physics_process(DT)
			if game.tackle: break
		check(game.tackle != null, "Missed test tackle")
		if not game.tackle: break
		var hit := game.tackle
		check(audio.next_voice == (first_voice + 2) % audio.equipment.size(), "Expected one layered hit on tackle entry")
		check(audio.equipment[first_voice].stream == audio.TACKLE_IMPACT, "Tackle entry played the wrong cue")
		var landing_voice := audio.next_voice
		if lead_side == 0:
			check(hit.assist == null, "Recruited a defender from the same side")
			continue
		check(hit.finish == Drill.FrontTackle.Finish.DOUBLE, "Two shoulders in reach did not trigger the shared take")
		if not hit.assist: break
		mirrors[hit.carrier.mirrored] = true
		check(guards[0].in_tackle and guards[1].in_tackle, "A tackle participant still tracks independently")
		var saw_ground := false
		var recovered := false
		var reach_samples := 0
		var helper := hit.assist.actor
		for tick in 320:
			game._physics_process(DT)
			var landed := hit.time >= hit.grounded
			var expected_voice := (landing_voice + 2) % audio.equipment.size() if landed else landing_voice
			check(audio.next_voice == expected_voice, "Ground cue should fire once on the landing pose")
			if landed:
				check(audio.equipment[landing_voice].stream == audio.TACKLE_GROUND, "Landing played the wrong cue")
			var carrier_hip := hit.carrier.actor.skeleton.to_global(hit.carrier.actor.joint_position(hit.carrier.actor.pelvis))
			var lead_hip := hit.tackler.actor.skeleton.to_global(hit.tackler.actor.joint_position(hit.tackler.actor.pelvis))
			var helper_hip := hit.assist.actor.skeleton.to_global(hit.assist.actor.joint_position(hit.assist.actor.pelvis))
			if not hit.carrier_recovery and hit.time >= hit.grounded:
				saw_ground = saw_ground or (carrier_hip.y < 0.35 and lead_hip.y < 0.35 and helper_hip.y > 0.65)
				check(game.ball.global_position.distance_to(carrier_hip) < 0.85, "Ball detached in double contact")
				if hit.time * 15.0 >= 34.0:
					var wrists := helper.joint_position(helper.left_arm[2]).lerp(helper.joint_position(helper.right_arm[2]), 0.5)
					var reach := helper.skeleton.to_global(wrists) - game.ball.global_position
					check(reach.slide(Vector3.UP).length() < 0.25 and absf(reach.y) < 0.35, "Upright helper reached beside the grounded ball")
					reach_samples += 1
			if hit.carrier_recovery and hit.carrier_recovery.elapsed > 0.25:
				var toward_ball := (hit.ball_pose.origin - helper.global_position).slide(Vector3.UP).normalized()
				check(-helper.global_basis.z.dot(toward_ball) > 0.95, "Standing helper turned away from the tackle mark")
			if game.tutorial.retry_delay > 0.0:
				recovered = carrier_hip.y > 0.75 and lead_hip.y > 0.75 and helper_hip.y > 0.75
				break
		check(saw_ground and recovered, "Double tackle did not ground and recover all three roles correctly")
		check(reach_samples > 0, "Missed the upright helper's reach")
	check(mirrors.size() == 2, "Both double-tackle shoulders were not exercised")
	game.restart_attempt()
	game.tutorial.intro_left = 0.0
	var joined := 0
	for tick in 600:
		var wide := game.tutorial.time_left > game.tutorial.TIME_LIMIT - 2.25
		axis(JOY_AXIS_LEFT_X, 0.78 if wide else 0.0)
		var forward := -0.65 if wide else -1.0
		if game.player.position.z < -38.0: forward = -0.28
		axis(JOY_AXIS_LEFT_Y, forward)
		await physics_frame
		game._physics_process(DT)
		var chasing := 0
		for guard in guards:
			if guard.chasing: chasing += 1
		joined = maxi(joined, chasing)
		if game.tackle: break
	check(joined == 4 and game.tackle != null, "Inside cover should chase the break and catch a slowing runner")
	await check_wide_cover_run(game)
	game.free()
	await create_timer(0.3).timeout
	if not failed: print("Defender spacing %.3f m, both mirrored double tackles, single contact and recoveries passed." % closest)
	quit(1 if failed else 0)
