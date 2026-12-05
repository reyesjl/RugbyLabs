extends "res://tests/field_locomotion.gd"

const GridFixture = preload("res://tests/grid_fixture.gd")

const OpenPlay = preload("res://gameplay/sevens/sevens_open_play.gd")
var game: Drill
var play := OpenPlay.new()
var failed := false

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true

func button(code: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.pressed = true
	event.button_index = code
	play.input_event(game, event)

func check_dive_shoulders(guard: Drill.Course.GateDefender) -> void:
	for yaw: float in [0.0, PI * 0.5, PI]:
		for side: int in [-1, 1]:
			game.reset_drill(Vector3.ZERO)
			game.player.rotation.y = yaw
			var facing := game.player.global_basis
			guard.position = game.player.position + facing * Vector3(0.23 * side, 0, -1.80)
			var direction := guard.position.direction_to(game.player.position)
			guard.athlete.rotation.y = atan2(-direction.x, -direction.z)
			game.tutorial_defense.select_guard(guard)
			game.tutorial_defense.movement = direction * 3.5
			button(JOY_BUTTON_A)
			var mirror := side > 0
			check(guard.dive_time == 0.0 and guard.preparation.mirrored == mirror, "Dive selected the wrong takeoff shoulder")
			for frame in 25:
				guard.advance(DT)
				if guard.dive_reaches(game.player):
					game.begin_tackle(Vector3.ZERO, guard)
					break
			check(game.tackle != null and game.tackle.finish == game.FrontTackle.Finish.DIVE, "Front-on dive missed the carrier")
			if game.tackle:
				check(game.tackle.tackler.mirrored == mirror and game.tackle.carrier.mirrored == mirror, "Paired tackle changed shoulder at contact")

func check_running_dives(guard: Drill.Course.GateDefender) -> void:
	game.reset_drill(Vector3.ZERO)
	guard.position = Vector3.BACK * 8
	game.tutorial_defense.select_guard(guard)
	game.tutorial_defense.movement = Vector3.FORWARD * 5.0
	button(JOY_BUTTON_A)
	var takeoff := guard.dive_line
	for tick in 9: game.tutorial_defense.advance(DT, Vector2.RIGHT, game.player, null, false)
	var planted := guard.dive_line
	check(planted.x > takeoff.x and planted.angle_to(takeoff) <= deg_to_rad(12.1), "Manual tackle lost its bounded plant correction")
	for tick in 6: game.tutorial_defense.advance(DT, Vector2.LEFT, game.player, null, false)
	check(guard.dive_line.is_equal_approx(planted), "Manual tackle redirected after takeoff")
	for manual: bool in [true, false]:
		for trial in ["straight", "left", "right", "cut", "too_far", "wrong_way", "close", "matching", "losing"]:
			if manual and trial in ["close", "matching", "losing"]: continue
			game.reset_drill(Vector3.ZERO)
			var facing := Basis(Vector3.UP, PI / 2 if manual else 0.0)
			game.player.rotation.y = facing.get_euler().y
			var run := facing * Vector3.FORWARD * 6.4
			var gap := facing * Vector3(0, 0, -2.25)
			var travel := run
			if trial == "close": gap = facing * Vector3.FORWARD * 1.75
			if not manual and trial in ["straight", "cut"]: travel += facing * Vector3.FORWARD * 1.4
			if trial == "losing": travel *= 0.90
			if trial in ["left", "right"]:
				var side := 1 if trial == "right" else -1
				gap = facing * Vector3(1.86 * side, 0, -1.45)
				travel = facing * Vector3(3.0 * side, 0, -5.65)
			elif trial == "too_far": gap *= 2.0
			elif trial == "wrong_way": travel = facing * Vector3.RIGHT * 6.4
			guard.position = game.player.position - gap
			guard.athlete.rotation.y = atan2(-travel.x, -travel.z)
			guard.speed_x = travel.x
			guard.speed_z = travel.z
			game.player.last_motion = run
			game.tutorial_defense.select_guard(guard)
			if manual: button(JOY_BUTTON_A)
			elif trial == "right":
				var intercept := game.player.position + run * 0.75
				guard.track(DT, game.player, run, true, INF, INF, Vector3.ZERO, guard.home, INF, intercept, true)
			else: guard.track(DT, game.player, run, true, INF)
			var should_hit: bool = trial in ["straight", "close", "left", "right"]
			check((guard.dive_time >= 0.0) == (manual or should_hit or trial == "cut"), "Unexpected launch for %s (manual %s)" % [trial, manual])
			if guard.dive_time < 0.0: continue
			var contact := false
			var locked_line := guard.dive_line
			for frame in 29:
				if trial == "cut" and frame == 3: run = facing * Vector3.RIGHT * 6.4
				game.player.position += run * DT
				game.player.pose(DT, run, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
				if manual:
					contact = game.tutorial_defense.advance(DT, Vector2.ZERO, game.player, null, false)
				else:
					guard.advance(DT)
					contact = guard.dive_reaches(game.player)
				check(guard.dive_line == locked_line, "Dive turned in midair")
				if contact:
					game.begin_tackle(run, guard)
					var expected := game.FrontTackle.Finish.CHASE if trial in ["straight", "close"] else game.FrontTackle.Finish.REAR_QUARTER
					check(game.tackle.finish == expected, "Running dive used finish %d for %s (manual %s)" % [game.tackle.finish, trial, manual])
					break
			check(contact == should_hit, "Running dive contact for %s (manual %s) was %s" % [trial, manual, contact])
	game.reset_drill(Vector3.ZERO)
	guard.position = game.player.position + Vector3.BACK * 2.25
	guard.athlete.rotation.y = 0.0
	guard.speed_z = -6.4
	var cover := game.player.position + Vector3.RIGHT * 4.0
	guard.track(DT, game.player, Vector3.FORWARD * 6.4, true, INF, INF, Vector3.ZERO, cover, INF, cover)
	check(guard.dive_time < 0.0, "A defender assigned to cover abandoned his runner to dive")
	for side: int in [-1, 1]:
		game.reset_drill(Vector3.ZERO)
		guard.position = Vector3(0.2 * side, 0, 2.25)
		guard.athlete.rotation.y = 0.0
		guard.launch_dive(game.player, Vector3.FORWARD, Vector3.FORWARD * (6.4 + guard.CHASE_PUSH), true)
		var start := guard.position
		while not guard.missed_dive_finished():
			guard.advance(DT)
		var displacement := guard.position - start
		check(-displacement.z < 8.5 and -displacement.z > 4.0, "Running miss should lose forward speed when the hands plant")
		check(displacement.x * side < -0.3, "The mirrored miss should follow its recorded sideways roll")

func check_one_hand_brush() -> void:
	for side: int in [-1, 1]:
		for width: float in [2.50, 2.70, 2.86]:
			game.reset_drill(Vector3.ZERO)
			var carrier := game.player
			var guard := game.course.dummies[0]
			for other in game.course.dummies:
				other.position = Vector3(16, 0, 16)
			var run := Vector3.FORWARD * 6.4
			var travel := Vector3(-side * 3.0, 0, -5.65)
			guard.position = Vector3(side * width, 0, 2.13)
			carrier.last_motion = run
			game.velocity = run
			guard.speed_x = travel.x
			guard.speed_z = travel.z
			game.tutorial_defense.select_guard(guard)
			button(JOY_BUTTON_A)
			for frame in 30:
				carrier.position += run * DT
				carrier.pose(DT, run, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 1, 0, true)
				game.hold_ball()
				guard.advance(DT)
				if game.resolve_tackle_contact() or guard.slipping_hand != 0: break
			var brushed := guard.slipping_hand != 0
			if width == 2.50:
				check(game.tackle and is_finite(guard.dive_contact.fraction) and not brushed, "Nearer wrist failed to bind")
			elif width == 2.86:
				check(not game.tackle and not brushed and carrier.brush_side == 0, "Clear fingertips triggered a brush")
			else:
				check(brushed and carrier.brush_side == side and guard.dive_contact.touched_hands in [1, 2], "One-hand brush missed the sided reaction")
				if not brushed: continue
				var entry := guard.segment_pose(guard.chest).origin
				var landed := false
				var post_landing_peak := 0.0
				var steering_seen := false
				for frame in 60:
					await physics_frame
					game.move_carrier(DT, Vector2(-side * 0.35, -0.84))
					carrier.pose(DT, game.velocity, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 1, 0, true)
					game.hold_ball()
					guard.advance(DT)
					if guard.simulator.is_simulating_physics():
						landed = landed or guard.chest.global_position.y < 0.38
						if landed: post_landing_peak = maxf(post_landing_peak, guard.chest.global_position.y)
					if carrier.brush_side != 0 and -side * game.velocity.x > 0.4 and -game.velocity.z > 5.5: steering_seen = true
				check(landed and (guard.chest.global_position - entry).dot(travel.normalized()) > 1.0, "Glancing tackler lost the diving momentum or missed the grass")
				check(post_landing_peak < 0.56, "Glancing tackler rebounded off the grass")
				check(steering_seen and carrier.brush_side == 0 and game.ball.freeze and game.phase == Drill.Phase.CARRY, "Glancing carrier lost the ball, steering or running stride")
				for frame in 360:
					guard.advance(DT)
					if guard.ready_to_reset(carrier.position): guard.begin_recovery()
					if guard.waiting_for_clearance:
						guard.track(DT, carrier, run, false, INF)
						break
				check(guard.available_to_track(), "Glancing tackler failed to get up at the landing")

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	GridFixture.start(game, 3)
	game.pad = PAD
	# Isolate open play from stoppages for repeatable ball-in-hand reads.
	game.player.position = Vector3.ZERO
	game.player.rotation.y = 0
	game.velocity = Vector3.ZERO
	game.rearm()
	for i in 3:
		game.course.dummies[i].position = Vector3((i - 1) * 4.5, 0, -5)
		game.supports[i].runner.position = Vector3([-4.5, 4.5, 9.0][i], 0, 1.8)
		game.supports[i].runner.rotation.y = 0
		game.supports[i].motion = Vector3.ZERO
	play.reset(game)
	check(game.tutorial_defense.selected == game.course.dummies[1], "Initial guard did not cover the ball")
	var original := game.tutorial_defense.selected
	button(JOY_BUTTON_LEFT_SHOULDER)
	check(game.tutorial_defense.selected != original, "Switch did not transfer control")
	var guard := game.tutorial_defense.selected
	play.pass_cooldown = 0.0
	play.read_line(game)
	check(game.phase == Drill.Phase.GATHER and game.pass_side == 1 and play.pass_charge == game.MAX_HOLD, "CPU missed the uncovered skip receiver")
	for i in 35:
		play.tick(game, DT)
		if game.phase == Drill.Phase.THROW: break
	check(game.phase == Drill.Phase.THROW, "CPU gathered but never released")
	game.launch()
	check(game.incoming_receiver == game.supports[2].runner, "Pass release targeted the wrong receiver")
	game.rearm()
	play.pass_cooldown = 20.0
	guard.position = Vector3(6, 0, 6)
	axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	axis(JOY_AXIS_LEFT_X, 1.0)
	for i in 24: play.tick(game, DT)
	check(guard.speed_x > 3.0 and guard.speed_x <= guard.SHUFFLE_SPEED and (-guard.athlete.basis.z).dot(guard.position.direction_to(game.player.position)) > 0.98, "Jockeying did not face the opposition carrier")
	button(JOY_BUTTON_A)
	axis(JOY_AXIS_LEFT_X, 0.0)
	axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	var went_to_ground := false
	for i in 380:
		play.tick(game, DT)
		if guard.recovery: went_to_ground = true
	check(went_to_ground and guard.available_to_track() and game.tutorial.feedback.is_empty(), "Missed match dive did not recover on the pitch")
	guard.position = Vector3(0, 0, 0.65)
	guard.athlete.rotation.y = 0
	game.player.rotation.y = 0
	game.player.last_motion = Vector3.FORWARD
	game.tutorial_defense.movement = Vector3.FORWARD * 5
	axis(JOY_AXIS_LEFT_Y, -1)
	play.tick(game, DT)
	game.resolve_tackle_contact()
	axis(JOY_AXIS_LEFT_Y, 0)
	check(game.tackle and game.tackle.finish == game.FrontTackle.Finish.CHASE, "User chase tackle failed to use recorded rear tackle")
	for side: int in [-1, 1]:
		game.reset_drill(Vector3.ZERO)
		game.player.rotation.y = PI / 2
		var offset := game.player.basis * Vector3(side, 0, 1).normalized()
		guard.position = game.player.position + offset * 0.73
		guard.athlete.rotation.y = atan2(offset.x, offset.z)
		game.tutorial_defense.select_guard(guard)
		game.tutorial_defense.movement = -offset * 4.5
		axis(JOY_AXIS_LEFT_X, -offset.x)
		axis(JOY_AXIS_LEFT_Y, -offset.z)
		play.tick(game, DT)
		game.resolve_tackle_contact()
		check(game.tackle and game.tackle.finish == game.FrontTackle.Finish.REAR_QUARTER, "Manual pursuit missed the rear-quarter wrap")
		if game.tackle:
			check(game.tackle.carrier.mirrored == (side > 0), "Rear-quarter selection depended on pitch orientation")
	for side: int in [-1, 1]:
		game.reset_drill(Vector3.ZERO)
		game.player.rotation.y = PI / 2
		game.square_contacts = 0 if side < 0 else 1
		var offset := game.player.basis * Vector3(side, 0, -1).normalized()
		guard.position = game.player.position + offset * 0.74
		guard.athlete.rotation.y = atan2(offset.x, offset.z)
		game.tutorial_defense.select_guard(guard)
		game.tutorial_defense.movement = -offset * 4.5
		axis(JOY_AXIS_LEFT_X, -offset.x)
		axis(JOY_AXIS_LEFT_Y, -offset.z)
		play.tick(game, DT)
		game.resolve_tackle_contact()
		var expected := game.FrontTackle.Finish.LOW_DRIVE if side < 0 else game.FrontTackle.Finish.LOW_DROP
		check(game.tackle and game.tackle.finish == expected and game.tackle.carrier.mirrored == (side > 0), "Manual 135-degree wrap missed the near thigh")

	axis(JOY_AXIS_LEFT_X, 0)
	axis(JOY_AXIS_LEFT_Y, 0)
	check_dive_shoulders(guard)
	check_running_dives(guard)
	game.reset_drill(Vector3(0, 0, -52))
	for i in game.course.dummies.size(): game.course.dummies[i].position = Vector3(i * 3, 0, -30)
	play.reset(game)
	play.tick(game, DT)
	check(game.phase == Drill.Phase.GROUNDING, "CPU failed to initiate its grounding")
	for i in 65:
		if game.phase == Drill.Phase.GROUNDING: game.update_grounding(DT)
	check(game.try_scored, "CPU grounding never scored")
	await check_one_hand_brush()
	game.free()
	await create_timer(0.5).timeout
	if not failed: print("Sevens open play passed, including moving chase dives, rear-quarter wraps, cuts, misses and cover assignments")
	quit(1 if failed else 0)
