extends "res://tests/field_locomotion.gd"

var game: Drill
var failed := false
var chaser: Drill.Course.GateDefender
var cover: Drill.Course.GateDefender

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	preload("res://tests/contact_course.gd").install(game, true)
	root.add_child(game)
	game.course.sevens = true
	game.course.spawn_defender(Vector3(2, 0, -47))
	game.enter_pitch()
	game.pad = PAD
	game.set_physics_process(false)
	chaser = game.course.dummies[0]
	cover = game.course.dummies[1]
	for side: int in [-1, 1]:
		for swap: bool in [false, true]:
			game.course.dummies.assign([cover, chaser] if swap else [chaser, cover])
			await check_chase(side)
			await check_chase(side, 1.91)
			await check_chase(side, 1.95)
			await check_diving_thigh_wrap(side)
			await check_placement(side, 4.270, false)
			await check_placement(side, 4.305, true)
	await check_lesson_glance()
	game.free()
	if not failed: print("Under-posts chase and within-tick placement contests passed on both sides and defender orders.")
	quit(1 if failed else 0)

func start(z: float, side: int) -> void:
	game.reset_drill(Vector3(0, 0, z))
	game.square_contacts = 0
	cover.home.x = 2.0 * side
	for member in game.supports:
		member.lane_x = 5.0 * side
		member.runner.position = game.player.position + Vector3(member.lane_x, 0, 2)
	# A new rep keeps the normal stride clock. Restart it for a true order comparison.
	for runner: Drill.Runner in [game.player, chaser.athlete, cover.athlete]:
		runner.locomotion.active = false
		runner.locomotion.active = true
		runner.reset_pose()
	game.velocity = Vector3.FORWARD * 6.4
	game.player.pose(DT, game.velocity, 0, 0, 0, 0, 0)
	game.hold_ball()
	for guard in game.course.dummies:
		guard.free_tracking = true
		guard.lateral_bounds = Vector2(-35, 35)
		guard.athlete.rotation.y = 0
	axis(JOY_AXIS_LEFT_X, 0)
	axis(JOY_AXIS_LEFT_Y, -1)

func check_chase(side: int, cover_ahead := 0.0) -> void:
	start(-48.25, side)
	chaser.position = game.player.position + Vector3(0.17 * side, 0, 2.0)
	chaser.speed_z = -8.4
	cover.position = game.player.position + Vector3(2.2 * side, 0, 3.0)
	cover.speed_z = -6.4
	var standing_first := cover_ahead == 1.91
	for tick in 85:
		await physics_frame
		game._physics_process(DT)
		if tick == 0:
			check(chaser.dive_time >= 0, "Closing chaser missed a reachable launch")
			if cover_ahead > 0.0:
				cover.position = game.player.position + Vector3(0.08 * side, 0, -cover_ahead)
				cover.speed_z = 0.0
				cover.athlete.rotation.y = PI
		if game.try_scored or (standing_first and game.tackle and game.tackle.ball_on_turf): break
	var expected := cover if standing_first else chaser
	check(game.tackle and game.tackle.tackler.actor == expected.athlete, "Wrong first tackle in under-posts pursuit")
	if standing_first:
		check(game.tackle and game.tackle.finish == Drill.FrontTackle.Finish.LOW_DRIVE and not game.try_scored,
				"Square wrap grounded short of the line")
	else:
		check(game.tackle and game.tackle.finish == Drill.FrontTackle.Finish.CHASE, "Two-defender pursuit lost the first rear wrap")
		check(game.try_scored and game.tackle and game.tackle.ball_on_turf and Drill.Pitch.in_attacking_in_goal(game.tackle.turf_contact),
				"Rear wrap should award five only after the carried ball reaches turf")

func check_placement(side: int, spacing: float, ground_first: bool) -> void:
	start(-51.75, side)
	chaser.position = game.player.position + Vector3(0.17 * side, 0, 7)
	chaser.speed_z = -8.4
	cover.position = game.player.position + Vector3(0.03 * side, 0, -spacing)
	cover.athlete.rotation.y = PI
	game.try_input(true, PAD)
	game.try_input(false, PAD)
	for tick in 25:
		await physics_frame
		game._physics_process(DT)
		if tick < 24:
			check(not game.tackle and not game.try_scored, "Placement resolved before either contact")
	check(game.try_scored == ground_first and (game.tackle == null) == ground_first,
			"Wrong first contact on tick 24 for side %d, standing defender %.3f m ahead" % [side, spacing])
	if not ground_first:
		for tick in 65:
			await physics_frame
			game._physics_process(DT)
			if game.try_scored: break
		check(game.try_scored and game.tackle and game.tackle.ball_on_turf, "Controlled tackle grounding in-goal lost its five points")

func check_lesson_glance() -> void:
	start(-42.0, 1)
	# Use the lesson controller all the way from A to the missed-dive feedback.
	var lesson := game.tutorial
	lesson.switched = true
	chaser.position = game.player.position + Vector3(2.70, 0, 2.13)
	chaser.speed_x = -3.0
	chaser.speed_z = -5.65
	var motion := game.velocity
	game.player.last_motion = motion
	game.tutorial_defense.select_guard(chaser)
	game.tutorial_defense.start_dive(false, game.player)
	var brushed := false
	var slipped := false
	var landed := false
	for tick in 200:
		await physics_frame
		game.player.position += motion * DT
		game.player.pose(DT, motion, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 1, 0, true)
		game.hold_ball()
		var caught := game.tutorial_defense.advance(DT, Vector2.ZERO, game.player, lesson, false)
		check(not caught, "Tutorial counted a fingertip brush as a successful tackle")
		if game.player.brush_side == 1 and not brushed:
			check(lesson.retry_delay == 0.0, "Tutorial interrupted the brush before landing")
			brushed = true
		if chaser.simulator.is_simulating_physics():
			slipped = true
			landed = landed or chaser.chest.global_position.y < 0.45
		if lesson.retry_delay > 0.0: break
	check(brushed and slipped and landed and "Missed dive" in lesson.feedback and game.ball.freeze,
			"Tutorial brush must land before the missed-dive retry while the ball stays held")

func check_diving_thigh_wrap(side: int) -> void:
	start(-48.25, side)
	game.try_input(true, PAD)
	game.begin_grounding(game.BIG_DIVE_HOLD)
	cover.position = game.player.position + Vector3(14, 0, 3)
	chaser.position = game.player.position + Vector3(0.85 * side, 0, 0.85)
	chaser.speed_x = -1.7 * side
	chaser.speed_z = -7.4
	chaser.athlete.rotation.y = atan2(-chaser.speed_x, -chaser.speed_z)
	game.tutorial_defense.select_guard(chaser)
	game.tutorial_defense.start_dive(false, game.player)
	for tick in 10:
		await physics_frame
		game._physics_process(DT)
		if game.tackle: break
	check(game.tackle and game.tackle.finish == Drill.FrontTackle.Finish.REAR_QUARTER and game.player.brush_side == 0,
			"Scoring take's rig correction changed the mirrored thigh wrap")
	if game.tackle:
		check((-game.player.global_basis.z).dot(game.try_aim) > 0.999, "Paired finish lost the locked takeoff heading")
