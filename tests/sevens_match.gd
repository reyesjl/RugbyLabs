extends "res://tests/field_locomotion.gd"

var game: Drill
var failed := false

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true

func ticks(frames: int) -> void:
	for i in frames:
		await physics_frame
		game._physics_process(DT)

func wait_for_stage(stage: int, frames := 420) -> bool:
	for i in frames:
		if game.sevens.stage == stage: return true
		await ticks(1)
	check(false, "Match did not reach stage %s, still at %s" % [stage, game.sevens.stage])
	return false

func key(code: Key, down := true) -> void:
	var input := InputEventKey.new()
	input.physical_keycode = code
	input.pressed = down
	game._unhandled_input(input)

func choose(caption: String) -> bool:
	for button: Button in game.menu.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.disabled and button.text == caption.to_upper():
			button.pressed.emit()
			return true
	check(false, "Unavailable match menu option " + caption)
	return false

func replay() -> void:
	game = preload("res://drill.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.pad = PAD
	if not choose("Play Now") or not choose("Kick Off"):
		quit(1)
		return
	var match_game = game.sevens
	if not match_game:
		push_error("Kick Off did not create a match")
		quit(1)
		return
	check(match_game.stage == match_game.Stage.RESTART and match_game.half == 1, "Missing opening kick-off")
	check(game.supports.size() == 6 and game.course.dummies.size() == 7, "Fixture is not seven per side")
	await pause_and_resume()
	if not await wait_for_stage(match_game.Stage.LIVE):
		quit(1)
		return
	var first_receiver: int = match_game.attack
	var remaining: float = match_game.remaining
	await ticks(40)
	check(match_game.remaining < remaining, "Playing clock is stopped")
	await pause_and_resume()
	if first_receiver == 0: await check_live_recall()

	# Each side fields the scoring side's restart. Move just the current
	# carrier into in-goal to exercise real groundings without scripting a
	# three-minute attack in a given lane.
	for try_index in 4:
		if not await score_try_and_conversion(try_index >= 2): break
		check(match_game.attack == 1 - ((first_receiver + try_index) % 2), "Scoring side received its own restart")

	if match_game.attack == 0:
		await check_drop_goal()
	await finish_final_play(match_game.Stage.INTERVAL)
	if not await wait_for_stage(match_game.Stage.RESTART, 600):
		quit(1)
		return
	check(match_game.half == 2 and match_game.attack == 1 - first_receiver, "Second-half kick-off went to the wrong side")
	if not await wait_for_stage(match_game.Stage.LIVE):
		quit(1)
		return
	await finish_final_play(match_game.Stage.FULL_TIME)
	check(match_game.stage == match_game.Stage.FULL_TIME and game.in_menu(), "Match did not open full time")
	if choose("Play Again"):
		check(game.sevens.stage == game.sevens.Stage.RESTART and game.sevens.score == [0, 0] and game.sevens.half == 1, "Replay did not start a fresh fixture")
	await check_defender_loose_dive(false)
	await check_defender_loose_dive(true)
	if not failed: print("PASS: Play Now, 7v7 kickoffs, controls, paused clock, both sides' tries and conversions, half time and full time")
	quit(1 if failed else 0)

func check_defender_loose_dive(in_goal: bool) -> void:
	var match_game = game.sevens
	match_game.form_teams(game, 1, Vector3(-18, 0, 0))
	match_game.start_live(game)
	key(KEY_TAB)
	var guard := game.tutorial_defense.selected
	game.update_camera(1.0)
	game._process(DT)
	check(game.marked_runner == guard.athlete and game.get_node("HUD/PlayerMarker").visible, "Sevens triangle missed the selected defender")
	guard.position = Vector3(12, 0, 49 if in_goal else 15)
	game.ball.position = guard.position + Vector3(0, 0.10, 2.1)
	game.ball.release(Vector3.ZERO, 0)
	game.ball.landed = true
	game.phase = Drill.Phase.KICK_CHASE
	game.kick_kind = Drill.Runner.Kick.GRUBBER
	var before: int = match_game.score[0]
	key(KEY_T)
	check(game.phase == Drill.Phase.LOOSE_DIVE and game.loose_diver == guard and not game.ball.freeze, "T did not send the controlled defender after the loose ball")
	var stage: int = match_game.Stage.CONVERSION if in_goal else match_game.Stage.STOPPAGE
	if await wait_for_stage(stage, 440):
		check(match_game.score[0] == before + (5 if in_goal else 0), "Defensive dive awarded the wrong side or awarded twice")
		check(match_game.attack == 0 if in_goal else match_game.next_team == 0, "Defensive dive failed to earn the conversion or turnover")

func check_live_recall() -> void:
	key(KEY_E)
	game.charge_started_usec -= 385000
	key(KEY_E, false)
	for i in 45:
		await ticks(1)
		if game.phase == Drill.Phase.FLIGHT: break
	check(game.phase == Drill.Phase.FLIGHT and not game.ball.freeze, "Match pass did not take flight")
	key(KEY_H)
	key(KEY_R)
	var recall := InputEventJoypadButton.new()
	recall.device = PAD
	recall.button_index = JOY_BUTTON_RIGHT_STICK
	recall.pressed = true
	game._unhandled_input(recall)
	check(game.phase == Drill.Phase.FLIGHT and not game.ball.freeze, "Practice buttons recalled a live match pass")
	for i in 90:
		await ticks(1)
		if game.phase == Drill.Phase.CARRY: break
	check(game.phase == Drill.Phase.CARRY, "Match pass failed to reach the support runner")

func finish_final_play(end_stage: int) -> void:
	var match_game = game.sevens
	match_game.remaining = DT
	await ticks(2)
	check(match_game.remaining == 0.0 and match_game.stage == match_game.Stage.LIVE, "Horn cut short an active possession")
	game.player.position.x = Drill.Pitch.HALF_WIDTH - Drill.Pitch.CARRIER_RADIUS
	await wait_for_stage(end_stage, 360)

func check_drop_goal() -> void:
	var match_game = game.sevens
	var original: int = match_game.score[0]
	game.player.position = Vector3(0, 0, -21)
	game.player.rotation.y = 0.0
	game.velocity = Vector3.ZERO
	game.rearm()
	take_conversion()
	if not await wait_for_stage(match_game.Stage.RESTART): return
	check(match_game.score[0] == original + 3 and match_game.attack == 1, "Open-play drop goal did not add three and restart to the other side")
	await wait_for_stage(match_game.Stage.LIVE)

func pause_and_resume() -> void:
	var match_game = game.sevens
	var remaining: float = match_game.remaining
	var original_phase := game.phase
	var score = match_game.score.duplicate()
	game.open_menu()
	for code in [KEY_F, KEY_T, KEY_R, KEY_H]:
		key(code)
		key(code, false)
	await ticks(35)
	check(game.in_menu() and match_game.remaining == remaining and game.phase == original_phase and match_game.score == score, "A paused match accepted gameplay inputs or ran its clock")
	game.enter_pitch()

func take_conversion() -> void:
	key(KEY_F)
	game.charge_started_usec -= roundi(0.25 * game.drop_sweep_period() * 1e6)
	key(KEY_F, false)

func score_try_and_conversion(tackle_finish: bool) -> bool:
	var match_game = game.sevens
	var scorer: int = match_game.attack
	var previous: int = match_game.score[scorer]
	var other_score: int = match_game.score[1 - scorer]
	for i in 35:
		if game.phase == Drill.Phase.CARRY: break
		await ticks(1)
	# Recall and drill restart are playground controls. In a match the
	# player also cannot take a pass or kick on behalf of the CPU carrier.
	var pos := game.player.position
	key(KEY_R)
	key(KEY_H)
	if scorer == 1:
		key(KEY_E)
		key(KEY_V)
		key(KEY_E, false)
		key(KEY_V, false)
	check(game.player.position.is_equal_approx(pos) and game.phase == Drill.Phase.CARRY, "Practice or opposing-carrier controls leaked into the match")
	game.player.position = Vector3(-1.0 if scorer == 0 else 1.0, 0, -54.0)
	game.velocity = Vector3.ZERO
	game.rearm()
	if tackle_finish:
		game.player.position.z = -49.5
		var guard := game.course.dummies[3]
		guard.position = game.player.position + Vector3.BACK * 0.65
		game.begin_tackle(Vector3.FORWARD * 6, guard)
	elif scorer == 0:
		key(KEY_T)
		key(KEY_T, false)
	if not await wait_for_stage(match_game.Stage.CONVERSION): return false
	check(match_game.score[scorer] == previous + 5, "Try grounding should score exactly five once")
	if scorer == 0: take_conversion()
	if not await wait_for_stage(match_game.Stage.RESTART): return false
	check(match_game.score[scorer] == previous + 7 and match_game.score[1 - scorer] == other_score, "Conversion did not add exactly two to the scorer")
	return await wait_for_stage(match_game.Stage.LIVE)
