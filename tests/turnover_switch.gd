extends "res://tests/field_locomotion.gd"

var game: Drill
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func tap_lb() -> void:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = JOY_BUTTON_LEFT_SHOULDER
	event.pressed = true
	game._unhandled_input(event)

func tick() -> void:
	await physics_frame
	game._physics_process(DT)

func check_return() -> void:
	game.start_duel(false, 6, 5)
	game.course.duel = game.course.Duel.LIVE
	var guard := game.course.dummies[2]
	var start := guard.position
	game.player.position = start + Vector3(-10, 0, 1)
	for i in game.supports.size():
		game.supports[i].runner.position = start + Vector3(i - 1, 0, 8)
	var outside := game.course.dummies[4]
	var other_start := outside.position
	var mate := game.supports[3].runner
	var mate_start := mate.position
	game.gather_defensive_ball(guard)
	for i in 12: await tick()
	check(mate.position.distance_to(mate_start) > 0.1 and outside.position.distance_to(other_start) > 0.1, "Grounded teammates froze on the turnover")
	var visited := [game.player]
	for i in 3:
		var highlighted := game.player_switch.next
		check(is_instance_valid(highlighted) and game.player_switch.visible, "Missing next-player preview")
		tap_lb()
		check(game.player == highlighted and game.player not in visited, "Rapid LB did not select successive highlighted runners")
		game._process(DT)
		check(game.marked_runner == game.player and game.marked_runner != game.player_switch.next, "Turnover triangle and LB preview lost their distinct owners")
		visited.append(game.player)
	check(game.kick_winner == guard and game.ball.freeze and not game.in_menu(), "Switching interrupted possession")
	# Move the controlled runner away. A teammate in the lane can finish the rep.
	game.player.position = start + Vector3(-12, 0, -3)
	var chaser := game.supports[0]
	chaser.runner.position = guard.position + Vector3.BACK * 1.1
	chaser.runner.rotation.y = 0
	chaser.motion = Vector3.FORWARD * 3.8
	for i in 180:
		await tick()
		if game.tackle or game.in_menu(): break
	check(game.tackle != null and game.tackle.tackler.actor != game.player, "Cover defender could not finish an AI tackle")
	if game.tackle:
		for i in 150:
			await tick()
			if game.in_menu(): break
		check(game.practice_coach.visible and game.practice_coach.line.text == "Defender tackled", "AI tackle did not resolve the drill")

func check_return_to_gate() -> void:
	game.start_duel(false, 6, 5)
	game.course.duel = game.course.Duel.LIVE
	var gate := game.course.DUEL_GATE
	var guard := game.course.dummies[0]
	guard.position = gate + Vector3(-17, 0, -20)
	game.player.position = gate + Vector3(17, 0, -23)
	for i in game.supports.size():
		game.supports[i].runner.position = gate + Vector3(16 - i * 0.4, 0, -24)
	game.gather_defensive_ball(guard)
	for i in 192: await tick()
	check(not game.in_menu() and not game.tackle, "Team turnover ended on the solo three-second timer")
	for i in 180:
		await tick()
		if game.in_menu(): break
	check(game.practice_coach.visible and game.practice_coach.line.text == "Defender returned the ball", "Uncontested team return did not finish at the gate")

func check_incoming_pass() -> void:
	game.start_duel(false, 6, 5)
	game.player.position = game.course.DUEL_GATE + Vector3(-15, 0, -0.5)
	game.course.duel = game.course.Duel.LIVE
	game.begin_pass(1, -1)
	game.release_pass(0.34)
	for i in 20:
		await tick()
		if game.phase == Drill.Phase.FLIGHT: break
	var intended := game.incoming_receiver
	tap_lb()
	check(intended != null and game.player == intended, "First LB missed the called receiver")
	tap_lb()
	check(game.player != intended and game.incoming_receiver == intended, "Changing control replaced the incoming receiver")
	for i in 80:
		await tick()
		if game.phase == Drill.Phase.SECURE: break
	check(game.phase == Drill.Phase.SECURE and game.player == intended, "Uncontrolled receiver lost the automatic handover")

func check_landing_switch() -> void:
	game.start_duel(false, 6, 5)
	var origin := game.player.position + Vector3.UP
	game.kick_kind = Drill.Runner.Kick.CHIP
	game.ball.position = origin
	game.ball.release(Vector3(8, 7, -4), 0.0)
	game.assign_kick_chase(origin + Vector3(12, 0, -6))
	game.possession.enter(Drill.Phase.KICK_CHASE)
	var landing := game.kick_intercept().slide(Vector3.UP)
	var nearest_ball := game.supports[0].runner
	var best_landing := game.supports[1].runner
	for i in game.supports.size():
		game.supports[i].runner.position = landing + Vector3(18 + i, 0, 0)
	nearest_ball.position = origin.slide(Vector3.UP)
	best_landing.position = landing
	game.refresh_switch_preview(DT)
	check(game.player_switch.next == best_landing, "Chip switch chose proximity to the kicker over the landing")
	tap_lb()
	check(game.player == best_landing and game.phase == Drill.Phase.KICK_CHASE, "Landing switch changed the kick")
	var new_option := game.supports[3].runner
	new_option.position = game.kick_intercept().slide(Vector3.UP)
	game.refresh_switch_preview(game.player_switch.REPEAT_WINDOW + DT)
	check(game.player_switch.next == new_option, "Switch shortlist survived a change of picture after the tap window")

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	game.select_mode(game.tutorial.FREEPLAY)
	game.pad = PAD
	game.set_physics_process(false)
	await check_return()
	await check_return_to_gate()
	await check_incoming_pass()
	check_landing_switch()
	game.free()
	if not failed: print("Turnover support, AI chase tackle, LB preview and cycling, and pass handover passed")
	quit(1 if failed else 0)
