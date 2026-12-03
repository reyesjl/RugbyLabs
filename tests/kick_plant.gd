extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const DT := 1.0 / 60.0
var game: Drill
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failed = true

func run() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	game.enter_pitch()
	game.set_physics_process(false)
	for kind in [Runner.Kick.PUNT, Runner.Kick.DROP_GOAL]:
		await check_running_kick(kind)
		for approach in [-90.0, 0.0, 90.0, 175.0]:
			await check_plant(kind, approach)
	await create_timer(0.5).timeout
	quit(1 if failed else 0)

func check_plant(kind: Runner.Kick, approach: float) -> void:
	game.reset_drill()
	var runner := game.player
	runner.position = Vector3(4.0, 0.0, -22.0)
	var heading := deg_to_rad(approach)
	runner.rotation.y = heading
	game.velocity = -runner.basis.z * 3.5
	game.kick_input(true, -1, kind)
	game.charge_started_usec -= roundi((game.drop_sweep_period() * 0.25 if kind == Runner.Kick.DROP_GOAL else 0.5) * 1e6)
	if kind == Runner.Kick.PUNT:
		var across := runner.basis.x
		for tick in 12:
			game.update_kick_aim(DT, Vector2(across.x, across.z))
	game.update_pass(DT, game.velocity)
	game.kick_input(false, -1, kind)
	var line := game.kick_plant_line if kind == Runner.Kick.DROP_GOAL else Vector3.FORWARD.rotated(Vector3.UP, game.kick_aim_yaw)
	var arm_width := 0.0
	var arm_forward := 0.0
	var pointing_angle := 0.0
	for frame in 90:
		await physics_frame
		game._physics_process(DT)
		if game.phase in [Drill.Phase.KICK_SET, Drill.Phase.KICK_DROP_BALL, Drill.Phase.DROP_BOUNCE] or (game.phase == Drill.Phase.KICK_CHASE and game.phase_time == 0.0):
			check(absf(angle_difference(runner.rotation.y, heading)) < 0.001, "Kicker pivoted onto ball trajectory")
		var arm := runner.left_arm
		var hand := runner.to_local(runner.skeleton.to_global(runner.joint_position(arm[2])))
		var shoulder := runner.to_local(runner.skeleton.to_global(runner.joint_position(arm[0])))
		arm_width = maxf(arm_width, shoulder.x - hand.x)
		if game.phase == Drill.Phase.KICK_CHASE:
			arm_forward = maxf(arm_forward, shoulder.z - hand.z)
			var elbow := runner.to_local(runner.skeleton.to_global(runner.joint_position(arm[1])))
			if shoulder.z - hand.z > 0.32:
				pointing_angle = maxf(pointing_angle, rad_to_deg((shoulder-elbow).angle_to(hand-elbow)))
			if game.phase_time >= 0.16: break
	check(game.phase == Drill.Phase.KICK_CHASE and game.launch_velocity.y > 4.0, "Kick missed boot contact")
	check(game.launch_velocity.slide(Vector3.UP).angle_to(line) < deg_to_rad(0.1), "Strike missed the committed kick line")
	check(arm_width > 0.25 and arm_forward > 0.18, "Support arm failed to open and follow through")
	check(pointing_angle > 161.0, "Elbow stayed bent during pointing finish: %.1f" % pointing_angle)
	print("Pointing elbow %.1f degrees" % pointing_angle)
	print("Kick %s at %s degrees, arm lateral %.2f m and forward %.2f m" % [kind, approach, arm_width, arm_forward])

func check_running_kick(kind: Runner.Kick) -> void:
	var limit := Drill.PUNT_APPROACH_SPEED if kind == Runner.Kick.PUNT else Drill.DROP_GOAL_APPROACH_SPEED
	for charge_ticks in [1, 40]:
		game.reset_drill()
		game.player.position = Vector3(-18, 0, -22)
		game.velocity = Vector3.FORWARD * Runner.MAX_SPEED
		game.kick_input(true, -1, kind)
		for tick in charge_ticks:
			game.move_carrier(DT, Vector2.UP)
			game.update_pass(DT, game.velocity)
		if charge_ticks == 40:
			check(absf(game.velocity.length() - limit) < 0.01, "Full stick bypassed the kicking jog")
		else:
			check(game.velocity.length() < Runner.MAX_SPEED - 0.1, "Tap did not brake the sprint")
		game.kick_input(false, -1, kind)
		for tick in 100:
			await physics_frame
			game.move_carrier(DT, Vector2.UP)
			game.update_pass(DT, game.velocity)
			if game.phase == Drill.Phase.KICK_CHASE: break
		check(game.phase == Drill.Phase.KICK_CHASE and game.launch_velocity.y > 5.0, "Moving kick missed contact")
		check(game.velocity.length() < limit + 0.02, "Reached the boot at running speed")
		for tick in 180:
			game.move_carrier(DT, Vector2.UP)
			game.update_pass(DT, game.velocity)
		check(game.velocity.length() > Runner.MAX_SPEED - 0.04, "Failed to accelerate back into the chase")
