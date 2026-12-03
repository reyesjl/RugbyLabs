extends "res://tests/field_locomotion.gd"

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.select_mode(game.tutorial.FREEPLAY)
	game.set_physics_process(false)
	var exchange := game.course.exchange
	var voice := game.course.sideline
	var kinds := [Drill.Runner.Kick.CHIP, Drill.Runner.Kick.GRUBBER, Drill.Runner.Kick.PUNT]
	var saw_scoop := false
	for exchange_number in range(1, 9):
		var kind: Drill.Runner.Kick = kinds[(exchange_number - 1) % kinds.size()]
		var distance := 14.3 if kind == Drill.Runner.Kick.PUNT else 5.8
		game.player.position = exchange.anchor + Vector3(0.7, 0, distance)
		game.hold_ball()
		game.kick_input(true, -1, kind)
		game.kick_input(false, -1, kind)
		var held_frames := 0
		var secured := false
		var hit_ground := false
		var incoming_bounced := false
		var checked_strike := false
		for tick in 345:
			await physics_frame
			if not game.ball.freeze and game.ball.landed:
				if held_frames > 0: hit_ground = true
				else: incoming_bounced = true
			game._physics_process(DT)
			if game.phase == game.Phase.COACH_PUNT:
				held_frames += 1
				if kind == Drill.Runner.Kick.GRUBBER and exchange.catch_clip == exchange.SCOOP: saw_scoop = true
			if exchange.stage == exchange.Stage.FOLLOW and not checked_strike:
				var expected := &"Punt" if kind == Drill.Runner.Kick.PUNT else &"Chip"
				if exchange.animator.assigned_animation != expected or ((game.kick_kind == Drill.Runner.Kick.CHIP) != (expected == &"Chip")):
					push_error("Return trajectory and boot animation must match the distance")
					quit(1)
					return
				checked_strike = true
			if game.phase == game.Phase.SECURE:
				secured = true
				if hit_ground:
					push_error("Return kick reached the ground before the catch")
					quit(1)
					return
			if secured and game.phase == game.Phase.CARRY: break
		if not checked_strike or not secured or exchange.exchanges != exchange_number or held_frames == 0:
			push_error("Exchange %d failed: count %d, phase %s, held %d ticks, landed %s" % [exchange_number, exchange.exchanges, game.phase, held_frames, game.ball.landed])
			quit(1)
			return
		if incoming_bounced != (kind == Drill.Runner.Kick.GRUBBER):
			push_error("Chips and punts should be caught in flight and grubbers after a bounce")
			quit(1)
			return
		if (exchange_number == 2 and held_frames >= 55) or (exchange_number == 3 and held_frames < 85):
			push_error("Expected a quick second exchange and a longer third hold")
			quit(1)
			return
	if not saw_scoop:
		push_error("Coach never bent down for the rolling ball")
		quit(1)
		return
	# A fresh visit gets a fresh shuffled deck. Hold the voice busy through
	# several returns: only one beat may be earned before playback starts.
	var stories := Drill.Course.Sideline.new()
	exchange.coach.add_child(stories)
	stories.panel = game.practice_coach
	game.practice_coach.show()
	stories.exchange_caught(1)
	stories.exchange_returned(2)
	stories.exchange_caught(3)
	for i in range(4, 9): stories.exchange_returned(i)
	if stories.narration != [stories.INVITE, stories.INTRO] or stories.beat != 0 or not stories.pending_beat or stories.unheard.size() != 8:
		push_error("Narration advanced before a clip started or queued extra beats")
		quit(1)
		return
	game.practice_coach.hide()
	for line: AudioStream in [stories.INVITE, stories.INTRO]:
		stories.pump_narration()
		if not stories.playing or stories.stream != line:
			push_error("The first and third catches must introduce the story")
			quit(1)
			return
		stories.stop()
	stories.pump_narration()
	seed(78334)
	var heard := {}
	var count := 8
	var silent_roll := false
	for story_number in 8:
		while stories.story < 0 and count < 500:
			count += 1
			stories.exchange_returned(count)
			if stories.story < 0: silent_roll = true
		var index := stories.story
		if index < 0 or heard.has(index) or stories.beat != 1 or stories.stream != stories.STORIES[index][0]:
			push_error("Expected a new three-return story starting at its opening")
			quit(1)
			return
		heard[index] = true
		for beat in [1, 2]:
			stories.stop()
			count += 1
			stories.exchange_returned(count)
			if not stories.playing or stories.stream != stories.STORIES[index][beat]:
				push_error("A follow-up or punchline was skipped or rerolled")
				quit(1)
				return
		stories.stop()
		for rest in 2:
			count += 1
			stories.exchange_returned(count)
			if stories.playing or stories.story >= 0:
				push_error("Expected two quiet returns following each punchline")
				quit(1)
				return
	for i in 20: stories.exchange_returned(count + i + 1)
	if stories.playing or not stories.unheard.is_empty() or not silent_roll:
		push_error("Expected silent rolls between stories and silence once the pool is exhausted")
		quit(1)
		return
	stories.reset_observations()
	if not stories.unheard.is_empty():
		push_error("Restarting a drill reset the visit's story deck")
		quit(1)
		return
	voice.stop()
	game.practice_coach.show()
	var eye := voice.global_position
	voice.kicked(Drill.Runner.Kick.CHIP, eye + Vector3(-2, 0.55, 0), 4, false, true)
	game.ball.release(Vector3.RIGHT, 0)
	game.ball.position = eye + Vector3(2, 0.55, 0)
	voice.observe_ball(DT, game.ball)
	if not voice.watching_miss or exchange.exchanges != 8 or voice.narration.back() != voice.YOURS:
		push_error("Flyby should preserve the streak and cue the retrieval line")
		quit(1)
		return
	game.practice_coach.hide()
	# A driven ball from close range hits the coach before he can bend for it.
	game.ball.position = exchange.coach.position + Vector3(0, 0.22, 1.6)
	game.ball.release(Vector3.FORWARD * 16 + Vector3.DOWN, 0, game.ball.TurfResponse.DRIVEN)
	game.kick_kind = Drill.Runner.Kick.GRUBBER
	game.assign_kick_chase(exchange.coach.position)
	game.phase = game.Phase.KICK_CHASE
	for tick in 24:
		await physics_frame
		game._physics_process(DT)
	if not voice.passed_coach or voice.watching_miss or exchange.exchanges != 8:
		push_error("Point-blank grubber should hit the coach and preserve the streak")
		quit(1)
		return
	game.reset_drill(game.mode_start())
	if exchange.exchanges != 8:
		push_error("A drill reset repeated the exchange introductions during a visit")
		quit(1)
		return
	game.select_mode(game.tutorial.FREEPLAY)
	if game.course.exchange.exchanges != 0 or game.course.sideline.unheard.size() != 8:
		push_error("A new practice visit must start with all eight stories available")
		quit(1)
		return
	for kind: Drill.Runner.Kick in [Drill.Runner.Kick.CHIP, Drill.Runner.Kick.GRUBBER]:
		for side: int in [-1, 1]:
			game.select_mode(game.tutorial.FREEPLAY)
			if not await field_wide_kick(game, kind, side):
				quit(1)
				return
	game.select_mode(game.tutorial.FREEPLAY)
	if not await field_wide_kick(game, Drill.Runner.Kick.CHIP, 1, true):
		quit(1)
		return
	game.free()
	print("Wide chips, rolling gathers, bounce recovery, return styles, one pending beat, eight complete stories, quiet returns, misses and visit resets passed.")
	quit()

func field_wide_kick(game: Drill, kind: Drill.Runner.Kick, side: int, after_bounce := false) -> bool:
	var exchange := game.course.exchange
	var air := kind == Drill.Runner.Kick.CHIP
	var width := 6.8 if air else 5.0
	if after_bounce: width = 4.2
	var start := exchange.anchor + Vector3(width * side, 0.4, 6.0 if after_bounce else 12.0)
	game.player.position = start + Vector3(0, -0.4, 1.3)
	game.ball.position = start
	var velocity := Vector3(0, 10.0, -6.1) if air else Vector3(0, 1.1, -16.5)
	if after_bounce: velocity = Vector3(0, 4.5, -8.0)
	game.ball.release(velocity, 0.0, game.ball.TurfResponse.LOFTED if air else game.ball.TurfResponse.DRIVEN)
	game.kick_kind = kind
	game.assign_kick_chase(start + Vector3.FORWARD * 13)
	game.phase = game.Phase.KICK_CHASE
	var last_knee := Quaternion.IDENTITY
	var moving_reach := false
	var bounced := false
	var knee := exchange.rig.find_bone("calf_l")
	for tick in 360:
		await physics_frame
		game._physics_process(DT)
		if game.ball.landed: bounced = true
		if exchange.stage == exchange.Stage.TRACK and exchange.animator.assigned_animation == exchange.catch_clip and exchange.travel_speed > 0.8:
			var pose := exchange.rig.get_bone_pose_rotation(knee)
			if last_knee != Quaternion.IDENTITY and last_knee.angle_to(pose) > 0.008: moving_reach = true
			last_knee = pose
		if exchange.stage == exchange.Stage.HOLD:
			if absf(exchange.coach.position.x - exchange.anchor.x) < width - 1.0 or (air and bounced != after_bounce) or (air and not after_bounce and not moving_reach):
				push_error("Wide kick should produce a moving reach and real lateral travel: kind %s side %s" % [kind, side])
				return false
			return true
	push_error("Coach failed to field a wide kick: kind %s side %s coach %s ball %s" % [kind, side, exchange.coach.position, game.ball.position])
	return false
