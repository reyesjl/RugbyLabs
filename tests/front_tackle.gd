extends "res://tests/field_locomotion.gd"

var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	preload("res://tests/contact_course.gd").install(game, true)
	root.add_child(game)
	game.enter_pitch()
	game.pad = PAD
	game.set_physics_process(false)
	const Finish = Drill.FrontTackle.Finish
	# Real approaches through the gate, including both sides of each chest finish.
	var entries := {}
	for trial in [[0., -1., 0.35, 0., Finish.LOW_DRIVE], [0., -1., -0.35, -1., Finish.CHEST_GAIN],
			[0., -0.55, 0.35, 1., Finish.FRONT_WRAP], [0., -0.55, -0.35, 0., Finish.LOW_DROP],
			[0., -1., -0.35, 0., Finish.DIVE], [0., -0.55, 0.35, 0., Finish.CHEST_LOSS],
			[0.24, -0.50, 0.0, 0., Finish.LOW_DRIVE]]:
		var skill: float = trial[3]
		game.reset_drill(Vector3.RIGHT * float(trial[2]))
		axis(JOY_AXIS_LEFT_X, trial[0])
		axis(JOY_AXIS_RIGHT_Y, 0)
		axis(JOY_AXIS_LEFT_Y, trial[1])
		for tick in 230:
			await physics_frame
			if tick == 4: axis(JOY_AXIS_RIGHT_Y, skill)
			game._physics_process(DT)
			if game.phase == Drill.Phase.TACKLED: break
			var guard := game.course.defender
			if guard.proximity > 0.5:
				for name: String in ["SetLow", "RunLow"]:
					if guard.preparation.clip == guard.athlete.action_clips[name + ("Mirrored" if guard.preparation.mirrored else "")]:
						entries[name] = true
		check(game.phase == Drill.Phase.TACKLED, "Uncountered front contact missed tackle: " + str(trial))
		if game.phase != Drill.Phase.TACKLED: break
		var defender := game.course.defender
		check(not defender.simulator.is_simulating_physics(), "Animated tackler also ragdolled")
		check(game.tackle.finish == trial[4], "Wrong tackle outcome for approach " + str(trial))
		var initial_position := game.player.position
		var forward := -game.player.global_basis.z
		var expected_travel: float = (game.tackle.carrier.hip_at(game.tackle.carrier.clip.length) - game.tackle.contact_hip).z
		if trial[4] != Finish.LOW:
			check(game.tackle.carrier.mirrored == game.tackle.tackler.mirrored, "Mismatched shoulders")
			check(game.tackle.carrier.mirrored == (defender.position.x - game.player.position.x >= -0.04), "Chest tackle crossed the runner")
		var initial := game.tackle.time
		var expected_seconds := game.tackle.grounded - initial
		game.open_menu()
		game._physics_process(DT)
		check(game.tackle.time == initial, "Paused contact kept playing")
		game.enter_pitch()
		axis(JOY_AXIS_LEFT_Y, 0)
		axis(JOY_AXIS_LEFT_X, 0)
		game.course.bag_count = 2
		var wrapped := false
		var down := false
		var upright_after_contact := false
		var release_spot := Vector3.INF
		var ball_stayed_down := true
		var seconds_to_ground := 0.0
		for tick in 260:
			await physics_frame
			game._physics_process(DT)
			if game.phase != Drill.Phase.TACKLED: break
			var hip := game.player.skeleton.to_global(game.player.joint_position(game.player.pelvis))
			var other := defender.skeleton.to_global(defender.athlete.joint_position(defender.athlete.pelvis))
			if game.tackle.carrier_recovery:
				if not release_spot.is_finite(): release_spot = game.ball.position
				ball_stayed_down = ball_stayed_down and game.ball.position.is_equal_approx(release_spot) and release_spot.y <= game.ball.RADII.y + 0.005
				upright_after_contact = upright_after_contact or (hip.y > 0.85 and other.y > 0.85)
				continue
			if trial[4] in [Finish.LOW_DRIVE, Finish.LOW_DROP] and absf(game.tackle.time - 5.0 / 15.0) < DT:
				var athlete := defender.athlete
				var wrists := athlete.joint_position(athlete.left_arm[2]).lerp(athlete.joint_position(athlete.right_arm[2]), 0.5)
				var wrap := athlete.skeleton.to_global(wrists)
				check(wrap.y < hip.y and wrap.slide(Vector3.UP).distance_to(hip.slide(Vector3.UP)) < 0.5, "Low tackle missed the carrier's thighs")
			if absf(game.tackle.time - initial - 0.12) < DT:
				wrapped = hip.distance_to(other) < 1.10
			if game.tackle.time > game.tackle.grounded:
				if seconds_to_ground == 0.0: seconds_to_ground = (tick + 1) * DT
				down = hip.y < 0.50 and other.y < 0.52
				check(game.ball.global_position.distance_to(hip) < 0.8, "Lost ball during tackle")
			if game.tackle.time >= game.tackle.carrier.clip.length:
				var travel := forward.dot(game.player.position - initial_position)
				check(absf(travel - expected_travel) < 0.02, "Authored tackle travel lost at the player root")
		check(ball_stayed_down, "The ball followed the carrier up from the turf")
		check(game.course.bag_count == 2, "Tackle restarted unrelated Playground stations")
		check(wrapped and down and upright_after_contact, "Paired poses missed wrap, grounding, or rising at contact")
		check(absf(seconds_to_ground - expected_seconds) <= 0.025, "Tackle missed its contact-to-ground timing")
		check(game.phase == Drill.Phase.CARRY and game.player.position == Vector3.ZERO and defender.position == defender.home, "Tackle did not rearm the gate")

	check(entries.size() == 2, "Both tackle-pass approaches should play before contact")
	axis(JOY_AXIS_LEFT_X, 0)
	# At sprint pace both actions should win when initiated about two metres out.
	for trial in 4:
		var skill := -1.0 if trial % 2 == 0 else 1.0
		var expect_stumble := trial >= 2
		game.reset_drill(Vector3.ZERO)
		var defender := game.course.defender
		axis(JOY_AXIS_LEFT_Y, -1)
		axis(JOY_AXIS_RIGHT_Y, 0)
		var contact_ticks := 0
		var fend_start := Vector3.ZERO
		var action := "Bump" if skill < 0 else "Fend"
		var audio := game.pitch_audio
		var first_voice := audio.next_voice
		for tick in 145:
			if contact_ticks > 0:
				axis(JOY_AXIS_RIGHT_Y, 0)
			elif game.player.position.z - defender.position.z < 1.85:
				axis(JOY_AXIS_RIGHT_Y, skill)
			await physics_frame
			game._physics_process(DT)
			if defender.counter_carrier == game.player:
				check(audio.next_voice == (first_voice + 1) % audio.equipment.size(), "Expected one contact sound for " + action)
				check(audio.equipment[first_voice].stream == (audio.TACKLE_IMPACT if skill < 0 else audio.FEND_CONTACT), "Wrong contact sound for " + action)
				if skill < 0 and contact_ticks == 0:
					check(game.player.position.distance_to(defender.position) > 0.65, "Bump waited for the upright bodies to collide")
				if skill > 0:
					if contact_ticks == 0: fend_start = game.player.position
					var trunk := game.player.joint_position(game.player.pelvis).lerp(game.player.joint_position(game.player.chest), 0.6)
					var gap := game.player.skeleton.to_global(trunk) - defender.segment_pose(defender.chest).origin
					check(gap.slide(Vector3.UP).length() > 0.39, "Carrier ran through the recoiling defender")
				contact_ticks += 1
				var player_clip := game.player.bump_clip if skill < 0 else game.player.counter_clip
				check(player_clip.begins_with(action + "Carrier"), "Wrong carrier counter clip")
				var reaction := "StumbleDefender" if expect_stumble else action + "Defender"
				check(defender.counter_reaction.clip == defender.athlete.action_clips[reaction + ("Mirrored" if defender.counter_reaction.mirrored else "")], "Wrong defender reaction")
				var player_time := game.player.bump_time if skill < 0 else game.player.counter_time
				if expect_stumble and skill < 0:
					check(defender.reaction_start == 0 and player_time >= defender.counter_elapsed, "Truck skipped the first stumble poses")
				else:
					check(is_equal_approx(player_time, defender.reaction_start + defender.counter_elapsed), "Counter roles lost sync")
			if defender.simulator.is_simulating_physics() or game.phase == Drill.Phase.TACKLED: break
			if not defender.counter_carrier:
				check(audio.next_voice == first_voice, "Counter sound played before contact")
		check(game.phase == Drill.Phase.CARRY and defender.chest.is_simulating_physics(), "Clean counter lost a straight-on contest")
		if skill > 0:
			var across := (game.player.position - fend_start).dot(game.player.counter_right)
			check(across * game.player.counter_hand < -0.35, "Successful fend lost the lateral break")
		var expected := (8.0 if skill < 0 else 11.0) / 15.0 - defender.reaction_start
		if expect_stumble: expected = 6.0 / 15.0
		check(absf(contact_ticks * DT - expected) <= DT + 0.0001, "Wrong duration before " + action + " ragdoll")
		check((game.player.bump_clip != &"" if skill < 0 else game.player.counter_released) and defender.chest.linear_velocity.length() > 0.2, "Lost push-off velocity on " + action)
		var impact := defender.position
		for tick in 50:
			await physics_frame
			game._physics_process(DT)
			check(defender.chest.global_position.y > -0.10 and defender.chest.global_position.distance_to(impact) < 9.0, "Unstable ragdoll after counter")
	# Reset between palm contact and release, then let the old release time pass.
	game.reset_drill(Vector3.ZERO)
	axis(JOY_AXIS_RIGHT_Y, 0)
	for tick in 145:
		if game.player.position.z - game.course.defender.position.z < 1.85:
			axis(JOY_AXIS_RIGHT_Y, 1)
		await physics_frame
		game._physics_process(DT)
		if game.course.defender.counter_carrier: break
	check(game.course.defender.counter_carrier == game.player, "Reset trial missed the push")
	game.reset_drill(Vector3.RIGHT * 8)
	axis(JOY_AXIS_RIGHT_Y, 0)
	axis(JOY_AXIS_LEFT_Y, -1)
	for tick in 125:
		await physics_frame
		game._physics_process(DT)
	check(game.phase == Drill.Phase.CARRY and game.player.position.z < game.course.defender.home.z, "Defender grabbed a runner outside the gate")
	check(not game.course.defender.chest.is_simulating_physics() and game.course.defender.collision_layer != 0 and game.player.counter_weight == 0, "Old counter survived a drill reset")
	for evade in [false, true]:
		for side: int in [-1, 1]:
			var gate := game.course.defender
			game.reset_drill(gate.home + Vector3((1.14 if evade else 0.75) * side, 0, 2.12))
			game.velocity = Vector3.FORWARD * 5.5
			var committed := false
			axis(JOY_AXIS_LEFT_X, 0)
			axis(JOY_AXIS_LEFT_Y, -1)
			for tick in (275 if evade else 150):
				await physics_frame
				if evade and committed:
					axis(JOY_AXIS_LEFT_X, side)
					axis(JOY_AXIS_LEFT_Y, 0.65)
				game._physics_process(DT)
				committed = committed or gate.dive_time >= 0.0
				if game.phase == Drill.Phase.TACKLED: break
			check(committed, "Defender failed to launch at a reachable runner")
			if evade:
				check(game.phase == Drill.Phase.CARRY and gate.dive_time < 0 and gate.collision_layer != 0, "Missed dive caught the runner or failed to rearm")
			else:
				check(game.phase == Drill.Phase.TACKLED and game.tackle.finish == Finish.DIVE, "Defender missed the diving wrap")
	axis(JOY_AXIS_LEFT_Y, 0)
	quit(1 if failed else 0)
