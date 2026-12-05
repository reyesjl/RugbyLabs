extends "res://tests/field_locomotion.gd"

const GridFixture = preload("res://tests/grid_fixture.gd")

var game: Drill
var failed := false
var blocked_by: Node3D

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func tick() -> void:
	await physics_frame
	game._physics_process(DT)

func kick(kind: Drill.Runner.Kick, charge_us: int) -> void:
	game.hold_ball()
	game.kick_input(true, -1, kind)
	game.charge_started_usec -= charge_us
	game.kick_input(false, -1, kind)
	for frame in 60:
		await tick()
		if game.phase == Drill.Phase.KICK_CHASE: break
	check(game.phase == Drill.Phase.KICK_CHASE, "Kick never left the boot")

func fielded(kind: Drill.Runner.Kick, depth: float) -> void:
	game.restart_mode()
	var guard := game.course.defender
	var kicker := game.player
	game.player.position = guard.position + Vector3.BACK * depth
	await kick(kind, 70000 if kind == Drill.Runner.Kick.CHIP else 450000)
	var turned := 0.0
	for frame in 240:
		await tick()
		turned = maxf(turned, absf(angle_difference(PI, guard.athlete.rotation.y)))
		if game.phase != Drill.Phase.KICK_CHASE: break
	check(game.phase == Drill.Phase.DEFENDER_GATHER and game.kick_winner == guard, "Defender failed to field kick %d" % kind)
	if not game.kick_winner: return
	check(game.player == kicker and game.ball.freeze, "Defensive possession changed attacking control")
	if kind == Drill.Runner.Kick.CHIP:
		check(turned > PI * 0.65 and game.ball.position.y > 0.65, "Defender did not turn and catch the chip in the air")
	else:
		check(guard.fielding.scoop_hand != 0 and game.ball.position.y < 0.55, "Grubber did not use a ground scoop")
	for frame in 25: await tick()
	check(game.ball.position.distance_to(guard.athlete.ball_socket.global_position) < 0.12, "Defender did not gather the ball to their hands")
	for frame in 45: await tick()
	check(game.phase == Drill.Phase.CARRY and game.player == kicker and game.last_play_result == "Defender recovered · retry", "Turnover failed to rearm the rep")

func attacking_regather(kind: Drill.Runner.Kick, speed: float) -> void:
	game.restart_mode()
	var guard := game.course.defender
	guard.position.x = -2.0
	game.player.position = guard.position + Vector3(4.0, 0, 1.3)
	game.velocity = Vector3.FORWARD * speed
	axis(JOY_AXIS_LEFT_Y, -1)
	await kick(kind, 70000 if kind == Drill.Runner.Kick.CHIP else 75000)
	var original := game.player
	var read := false
	for frame in 180:
		await tick()
		read = read or game.course.defense.kick_guard == guard
		if game.phase != Drill.Phase.KICK_CHASE: break
	check(read and game.phase == Drill.Phase.SECURE and game.player == original, "Attack lost a kick into open space at a running start, kind %d" % kind)
	axis(JOY_AXIS_LEFT_Y, 0)

func body_block() -> void:
	game.restart_mode()
	var guard := game.course.defender
	await kick(Drill.Runner.Kick.GRUBBER, 450000)
	# Put a blind defender directly in this newly struck kick. The capsule must
	# turn the ball away even before the fielding reaction time has elapsed.
	guard.position = game.ball.position + game.ball.linear_velocity.slide(Vector3.UP).normalized() * 0.95
	guard.position.y = 0.0
	guard.athlete.rotation.y = 0.0
	blocked_by = null
	for frame in 8:
		await tick()
		check(game.ball.position.z >= guard.position.z, "Grubber crossed through the blocking defender")
	# Continuous collision detection can report contact a tick before the ball rebounds.
	check(blocked_by == guard and not game.ball.freeze and game.ball.linear_velocity.z > -2.0, "A close grubber went through an unseen defender")
	game.ball.release(Vector3.FORWARD, 0.0)
	check((game.ball.collision_mask & Drill.Physics.Layer.DUMMY) == 0, "Ordinary pass inherited the kick collision mask")

func channel_read() -> void:
	GridFixture.start(game, 3)
	var guards := game.course.dummies
	var outside := guards.back() as Drill.Course.GateDefender
	game.player.position = outside.position + Vector3.BACK * 5.0
	await kick(Drill.Runner.Kick.GRUBBER, 400000)
	for frame in 15:
		await tick()
		if game.course.defense.kick_guard: break
	check(game.course.defense.kick_guard == outside, "Wrong defender was sent to a kick in the outside channel")

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	GridFixture.start(game, 0)
	game.set_physics_process(false)
	game.pad = PAD
	game.ball.body_entered.connect(func(body: Node3D): if body is Drill.Course.GateDefender: blocked_by = body)
	await fielded(Drill.Runner.Kick.CHIP, 3.4)
	await fielded(Drill.Runner.Kick.GRUBBER, 6.0)
	await attacking_regather(Drill.Runner.Kick.CHIP, Drill.Runner.MAX_SPEED)
	await attacking_regather(Drill.Runner.Kick.GRUBBER, 6.0)
	await body_block()
	await channel_read()
	var mate := game.supports[0]
	game.kick_chaser = null
	game.ball.position = mate.runner.to_global(Vector3(0.12, 0.12, -0.42))
	game.ball.release(Vector3.ZERO, 0.0)
	game.ball.landed = true
	game.phase = Drill.Phase.KICK_CHASE
	game.phase_time = 1.0
	# Another runner is free to gather even when no chase assignment exists.
	var receiver := mate.runner
	var gathered := false
	for frame in 36:
		mate.runner.pose(DT, Vector3.ZERO, 0, 0, 0, 0, 0)
		gathered = game.nearby_support_gather(DT)
		if gathered: break
	check(gathered and game.player == receiver and game.phase == Drill.Phase.SECURE, "Unassigned teammate could not scoop a nearby kick")

	game.free()
	await create_timer(0.5).timeout
	if not failed: print("Kick defence passed: chip, scoop, attacking regathers, body block, turnover and outside channel.")
	quit(1 if failed else 0)
