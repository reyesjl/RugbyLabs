extends "res://tests/field_locomotion.gd"

var game: Drill
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func tick() -> void:
	await physics_frame
	game._physics_process(DT)

func check_lane(offset: float, facing_passer: bool, expected: String) -> void:
	game.start_duel(false, 6, 5)
	# Stage this replay on the left touchline independently of the drill's opening formation.
	var width := game.SupportRun.WIDTH
	game.player.position.x = game.course.DUEL_GATE.x - 3.0 * width
	game.carrier_channel = game.player.position.x
	var limits := Vector2(game.carrier_channel, game.carrier_channel + 6.0 * width)
	for i in game.supports.size():
		game.supports[i].reset(game.player, limits.x + (i + 1) * width, game.course.DUEL_GATE.z + 2.0, limits)
	game.player.position.z = game.course.DUEL_GATE.z - 0.75
	await tick()
	game.begin_pass(1, -1)
	game.release_pass(0.34)
	for i in 16:
		await tick()
		if game.phase == Drill.Phase.FLIGHT: break
	var receiver := game.incoming_receiver
	var guard := game.course.dummies[0]
	var travel := game.ball.linear_velocity.slide(Vector3.UP)
	var lane := game.ball.position.slide(Vector3.UP) + travel * 0.19
	guard.position = lane + travel.normalized().cross(Vector3.UP) * offset
	var face := guard.position.direction_to(game.player.position)
	guard.athlete.rotation.y = atan2(-face.x, -face.z) + (0.0 if facing_passer else PI)
	game.pass_input(1, true, -1)
	for i in 75:
		await tick()
		if game.phase != Drill.Phase.FLIGHT or game.pass_tipper: break
	match expected:
		"catch":
			check(game.phase == Drill.Phase.DEFENDER_GATHER and game.kick_winner == guard and game.ball.freeze, "Defender in the passing lane missed the interception")
			check(game.intercepted_pass and game.queued_side == 0 and not game.incoming_receiver, "Intercepted pass retained an attacking preload")
			var mark := guard.position
			for i in 18: await tick()
			check(game.course.duel == game.course.Duel.LIVE and guard.position.distance_to(mark) > 0.1, "The interceptor did not run the ball back in the drill")
		"tip":
			check(game.pass_tipper == guard and not game.ball.freeze and game.phase == Drill.Phase.FLIGHT, "A fingertip contact should leave the ball live")
			check(game.queued_side == 0 and not game.incoming_receiver and game.ball.linear_velocity.length() < travel.length(), "A tipped pass kept its target, charge or full pace")
			for i in 5: await tick()
			check(game.kick_winner != guard, "The interceptor immediately secured his own tip")
		"through":
			check(not game.pass_tipper and game.player == receiver and game.phase == Drill.Phase.SECURE, "A defender outside the lane or facing away stole the pass")

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	game.select_mode(game.tutorial.FREEPLAY)
	game.set_physics_process(false)
	await check_lane(0.0, true, "catch")
	await check_lane(0.65, true, "tip")
	await check_lane(1.3, true, "through")
	await check_lane(0.0, false, "through")
	game.free()
	if not failed: print("Coach 7 v 5 interceptions passed: clean catch and return, tipped pass, open lane and blind defender")
	quit(1 if failed else 0)
