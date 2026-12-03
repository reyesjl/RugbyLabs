extends "res://tests/field_locomotion.gd"

const GridFixture = preload("res://tests/grid_fixture.gd")

var game: Drill
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func tick() -> void:
	await physics_frame
	game._physics_process(DT)

func trigger(side: int, pressed: bool) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = PAD
	event.axis = JOY_AXIS_TRIGGER_RIGHT if side > 0 else JOY_AXIS_TRIGGER_LEFT
	event.axis_value = 0.9 if pressed else 0.1
	game._unhandled_input(event)

func first_pass(side := 1) -> void:
	game.restart_mode()
	trigger(side, true)
	game.charge_started_usec = Time.get_ticks_usec() - 375000
	trigger(side, false)
	for i in 20:
		await tick()
		if game.phase == Drill.Phase.FLIGHT: break

func check_chain(held_through_catch: bool) -> void:
	await first_pass()
	var receiver := game.incoming_receiver
	var outside := game.supports[1].runner
	var caught_at := -1
	var released_at := -1
	trigger(1, true)
	for i in 160:
		if game.queued_side == 1 and game.queued_duration < 0.0:
			game.queued_start_usec = Time.get_ticks_usec() - roundi(i * DT * 1000000.0)
		if i == 30 and not held_through_catch: trigger(1, false)
		if held_through_catch and game.player == receiver and game.phase == Drill.Phase.GATHER:
			check(is_equal_approx(game.held_time, game.MAX_HOLD), "Full preload lost power at the catch")
			trigger(1, false)
		await tick()
		if game.player == receiver and game.phase == Drill.Phase.SECURE and caught_at < 0:
			caught_at = i
		if game.phase == Drill.Phase.FLIGHT and game.released_by == receiver and released_at < 0:
			released_at = i
			check(game.pass_side == 1 and is_equal_approx(game.held_time, game.MAX_HOLD), "Preload lost direction or charge")
		if game.player == outside and game.phase == Drill.Phase.CARRY: break
	if held_through_catch: trigger(1, false)
	check(caught_at >= 0 and released_at > caught_at and (released_at - caught_at) * DT <= 0.24, "Preload missed the catch-and-pass window")
	check(game.player == outside and game.phase == Drill.Phase.CARRY, "Preloaded pass failed to reach the outside channel")
	check(game.queued_side == 0, "Held input repeated into the next catch")

func check_late_charge(duration: float, expected: String) -> void:
	await first_pass()
	for i in 70:
		await tick()
		if game.phase == Drill.Phase.SECURE: break
	check(game.phase == Drill.Phase.SECURE, "Missing incoming catch for late preload")
	trigger(1, true)
	var pressed_at := game.queued_start_usec
	for i in 12:
		await tick()
		if game.phase != Drill.Phase.SECURE: break
	if game.phase != Drill.Phase.GATHER:
		check(false, "Receiver released a held preload before the selected power")
		trigger(1, false)
		return
	check(game.charge_started_usec == pressed_at, "Catch restarted the preload clock")
	while game.phase == Drill.Phase.GATHER and Time.get_ticks_usec() - pressed_at < roundi(duration * 1e6):
		await tick()
	if duration < game.MAX_HOLD:
		trigger(1, false)
	else:
		for i in 18: await tick()
		check(game.phase == Drill.Phase.GATHER and game.ball.freeze, "Held preload fired at full power")
		trigger(1, false)
	for i in 15:
		await tick()
		if game.phase == Drill.Phase.FLIGHT: break
	check(game.phase == Drill.Phase.FLIGHT and game.pass_name() == expected, "Expected a preloaded " + expected)
	check(absf(game.held_time - duration) < 0.035, "Launch lost selected preload duration")

func check_released_pop() -> void:
	await first_pass()
	trigger(-1, true)
	game.queued_start_usec = Time.get_ticks_usec() - 125000
	trigger(-1, false)
	var locked := game.queued_duration
	trigger(-1, true)
	trigger(-1, false)
	check(is_equal_approx(game.queued_duration, locked), "Second input overwrote the one buffered pass")
	var receiver := game.incoming_receiver
	for i in 100:
		await tick()
		if game.phase == Drill.Phase.FLIGHT and game.released_by == receiver:
			check(is_equal_approx(game.held_time, locked) and game.pass_name() == "Pop", "Catch changed the locked pop charge")
			check(is_equal_approx(absf(game.launch_velocity.x), game.pass_range() / 0.46), "Loose pop did not launch with its selected range")
			return
	check(false, "Pre-released pop did not leave the receiver")

func check_preloaded_skip() -> void:
	GridFixture.start(game, 3) # 4 v 3 gives the middle receiver two options to the right.
	await first_pass()
	var middle := game.incoming_receiver
	var outside := game.supports[2].runner
	trigger(1, true)
	game.queued_start_usec -= 600000
	for i in 80: await tick()
	check(game.player == middle and game.phase == Drill.Phase.GATHER and game.ball.freeze and game.pass_name() == "Skip", "Saturated preload must stay in the receiver's hands")
	trigger(1, false)
	for i in 100:
		await tick()
		if game.player == outside and game.phase == Drill.Phase.CARRY: break
	check(game.player == outside, "Releasing the stored full charge did not skip the inside runner")

# Run at the live defence, charge adjacent passes and relay with one preload per flight.
func check_running_four_hands() -> void:
	GridFixture.start(game, 3)
	var receivers: Array[Drill.Runner] = []
	for member in game.supports: receivers.append(member.runner)
	axis(JOY_AXIS_LEFT_Y, -0.7)
	for i in 8: await tick()
	for leg in receivers.size():
		if leg > 0:
			check(game.phase == Drill.Phase.FLIGHT, "Relay input missed its preload window")
		trigger(1, true)
		for frame in 22:
			var elapsed := roundi((frame + 1) * DT * 1e6)
			if game.queued_side != 0: game.queued_start_usec = Time.get_ticks_usec() - elapsed
			if game.phase == Drill.Phase.GATHER: game.charge_started_usec = Time.get_ticks_usec() - elapsed
			await tick()
		if leg == 0:
			var inside := receivers[0].position.z
			var middle := receivers[1].position.z
			check(middle - inside > 1.0 and receivers[2].position.z - middle > 1.0, "Wide runners flattened behind the first receiver")
		trigger(1, false)
		var passer := game.player if leg == 0 else receivers[leg - 1]
		for frame in 110:
			await tick()
			if game.released_by == passer and game.phase == Drill.Phase.FLIGHT: break
			if game.tackle: break
		check(game.phase == Drill.Phase.FLIGHT and game.incoming_receiver == receivers[leg], "Running pass missed adjacent receiver %d" % (leg + 1))
		if game.phase != Drill.Phase.FLIGHT: break
	for frame in 90:
		await tick()
		if game.player == receivers.back() or game.tackle: break
	check(game.phase == Drill.Phase.SECURE and game.player == receivers.back(), "Queued hands did not put the ball in the wing's hands")
	axis(JOY_AXIS_LEFT_Y, 0)

func check_running_return() -> void:
	GridFixture.start(game, 1)
	# Leave room in the 2 v 1 to exchange four passes on the run.
	var guard := game.course.defender
	guard.position.z = -35.0
	guard.home.z = guard.position.z
	axis(JOY_AXIS_LEFT_Y, -0.85)
	for i in 35: await tick()
	trigger(1, true)
	game.charge_started_usec -= 220000
	trigger(1, false)
	for leg in 4:
		var passer := game.player
		var mate := game.support.runner
		for i in 45:
			await tick()
			if game.phase == Drill.Phase.FLIGHT: break
		check(game.phase == Drill.Phase.FLIGHT and game.incoming_receiver == mate and game.support.flight_left > 0.0, "Running pass %d missed its target" % (leg + 1))
		if game.phase != Drill.Phase.FLIGHT: break
		var release_speed := -game.velocity.z
		if leg < 3:
			var return_side := -game.pass_side
			trigger(return_side, true)
			game.queued_start_usec -= 220000
			trigger(return_side, false)
		for i in 8: await tick()
		check(-game.velocity.z < release_speed - 1.0, "Passer kept driving upfield after release")
		for i in 60:
			await tick()
			if game.player == mate and game.phase == Drill.Phase.SECURE: break
		check(game.player == mate and game.phase == Drill.Phase.SECURE, "Lost running return %d" % (leg + 1))
		check(passer.position.z >= mate.position.z and game.velocity.z < -4.0, "Return lost its depth or the receiver's stride")
	axis(JOY_AXIS_LEFT_Y, 0)

func check_infield_skip() -> void:
	game.restart_mode()
	var outside := game.supports.back().runner as Drill.Runner
	axis(JOY_AXIS_LEFT_X, 1)
	for frame in 80:
		await tick()
		if game.player.position.x >= -3.2: break
	axis(JOY_AXIS_LEFT_X, 0)
	check(game.carrier_channel > game.course.grid_start().x, "Carrier did not exchange channels on the infield run")
	trigger(1, true)
	for frame in 31: await tick()
	game.charge_started_usec -= 550000
	trigger(1, false)
	for frame in 110:
		await tick()
		if game.player == outside or game.tackle: break
	check(game.player == outside, "Moving infield took away the skip to the edge")

func kick_button(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = button
	event.pressed = pressed
	game._unhandled_input(event)

func await_reception(receiver: Drill.Runner) -> bool:
	for frame in 90:
		await tick()
		if game.player == receiver and game.phase not in [Drill.Phase.SECURE, Drill.Phase.FLIGHT]: return true
	check(false, "Receiver never finished securing the ball")
	return false

func send_kick_input(pressed: bool, button: JoyButton, key: Key) -> void:
	if key == KEY_NONE:
		kick_button(button, pressed)
		return
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	game._unhandled_input(event)

func check_queued_kick(kind: int, button: JoyButton, hold: bool, key := KEY_NONE) -> void:
	await first_pass()
	var receiver := game.incoming_receiver
	var send := send_kick_input.bind(button, key)
	send.call(true)
	game.pending_action.started_usec -= 430000
	var started_at := game.pending_action.started_usec
	if not hold:
		send.call(false)
	var duration := game.pending_action.released_duration
	var timing := game.sweep
	check(game.phase == Drill.Phase.FLIGHT and game.pending_action.kind == Drill.ReceivingAction.Kind.KICK, "Incoming kick interrupted the flight")
	if not await await_reception(receiver): return
	if hold:
		check(game.phase == Drill.Phase.KICK_CHARGE and game.charge_started_usec == started_at, "Catch released or restarted a held kick")
		send.call(false)
	else:
		check(is_equal_approx(game.held_time, duration), "Queued kick changed its charge after release")
	check(game.kick_kind == kind, "Queued kick used the wrong type")
	if kind == Drill.Runner.Kick.DROP_GOAL:
		check(game.phase == Drill.Phase.KICK_SET and is_equal_approx(game.sweep, timing), "Drop goal lost the selected accuracy")
	else:
		check(game.phase == Drill.Phase.KICK_DROP_BALL and game.power > 0.35, "Queued field kick missed its strike")

	for frame in 75:
		await tick()
		if game.phase == Drill.Phase.KICK_CHASE: break
	check(game.phase == Drill.Phase.KICK_CHASE and game.released_by == receiver and not game.ball.freeze, "Receiver did not put the kick into play")

func check_queued_skills() -> void:
	for gesture: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2(0.45, 0.88), Vector2(-0.45, 0.88)]:
		await first_pass()
		var receiver := game.incoming_receiver
		trigger(-1, true)
		kick_button(JOY_BUTTON_X, true)
		trigger(-1, false)
		axis(JOY_AXIS_RIGHT_X, gesture.x)
		axis(JOY_AXIS_RIGHT_Y, gesture.y)
		await tick()
		axis(JOY_AXIS_RIGHT_X, 0)
		axis(JOY_AXIS_RIGHT_Y, 0)
		kick_button(JOY_BUTTON_X, false)
		check(game.pending_action.kind == Drill.ReceivingAction.Kind.SKILL, "A stale release replaced the skill")
		if not await await_reception(receiver): return
		check(game.phase == Drill.Phase.CARRY and game.pending_action.kind == Drill.ReceivingAction.Kind.NONE, "Catch repeated the replaced action")
		if gesture.y == 0:
			check(game.step_side == int(gesture.x) and game.step_elapsed < game.STEP_TIME, "Wrong sidestep on receipt")
		elif gesture.y < 0:
			check(game.drive_elapsed < game.DRIVE_TIME and game.player.bump_clip != &"", "Missing bump on receipt")
		else:
			await tick()
			check(game.stick_move == Drill.StickMove.FEND and game.fend_side == signf(gesture.x) and absf(game.player.fend) > 0, "Released fend never extended on receipt")
			for frame in 30: await tick()
			check(game.stick_move != Drill.StickMove.FEND, "Queued fend stuck after release")

	await first_pass()
	for frame in 90:
		await tick()
		if game.phase == Drill.Phase.SECURE: break
	check(game.phase == Drill.Phase.SECURE, "Missing catch for late sidestep")
	axis(JOY_AXIS_RIGHT_X, -1)
	await tick()
	axis(JOY_AXIS_RIGHT_X, 0)
	check(game.pending_action.kind == Drill.ReceivingAction.Kind.SKILL, "Control handoff swallowed a fresh flick")

	await first_pass()
	kick_button(JOY_BUTTON_B, true)
	check(game.get_node("HUD/Sweep").visible, "Missing incoming drop goal meter")
	trigger(1, true)
	kick_button(JOY_BUTTON_B, false)
	check(game.queued_side == 1 and not game.get_node("HUD/Sweep").visible, "Pass did not replace the drop goal")
	trigger(1, false)
	kick_button(JOY_BUTTON_Y, true)
	game.ball.landed = true
	await tick()
	check(game.pending_action.kind == Drill.ReceivingAction.Kind.NONE, "A dropped pass retained a grubber")
	kick_button(JOY_BUTTON_Y, false)

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	GridFixture.start(game, 2) # Standalone 3 v 2
	game.set_physics_process(false)
	game.pad = PAD
	await check_queued_kick(Drill.Runner.Kick.CHIP, JOY_BUTTON_X, false)
	await check_queued_kick(Drill.Runner.Kick.PUNT, JOY_BUTTON_A, true)
	await check_queued_kick(Drill.Runner.Kick.GRUBBER, JOY_BUTTON_Y, false)
	await check_queued_kick(Drill.Runner.Kick.DROP_GOAL, JOY_BUTTON_B, false)
	await check_queued_kick(Drill.Runner.Kick.GRUBBER, JOY_BUTTON_Y, true, KEY_G)
	await check_queued_skills()
	game.restart_mode()
	game.begin_pass(1, -1)
	game.release_pass(0.01)
	for frame in 20:
		await tick()
		if game.phase == Drill.Phase.FLIGHT: break
	check(game.incoming_receiver != null and not game.receiving_input(), "An unassisted pip consumed loose-ball controls")
	kick_button(JOY_BUTTON_Y, true)
	check(game.pending_action.kind == Drill.ReceivingAction.Kind.NONE, "Loose-ball Y queued a grubber on an unassisted throw")
	kick_button(JOY_BUTTON_Y, false)
	for keep_held: bool in [false, true]: await check_chain(keep_held)
	await check_released_pop()
	await check_late_charge(0.125, "Pop")
	await check_late_charge(game.MAX_HOLD, "Pass")
	await first_pass()
	trigger(-1, true)
	check(game.queued_side == -1, "Return pass was not buffered")
	trigger(1, true)
	trigger(1, false)
	trigger(-1, false)
	var middle := game.incoming_receiver
	for i in 90: await tick()
	check(game.phase == Drill.Phase.CARRY and game.player == middle, "Cancelled preload fired")

	await first_pass()
	trigger(1, true)
	trigger(1, false)
	var tapped := game.queued_duration
	check(tapped >= 0 and tapped < game.POP_HOLD, "Tap duration was not frozen on release")
	var threw_tap := false
	for i in 85:
		await tick()
		if game.phase == Drill.Phase.THROW:
			threw_tap = true
			check(is_equal_approx(game.held_time, tapped), "Waiting for the catch charged a released tap")
			break
	check(threw_tap, "Released tap never fired")

	await first_pass()
	var manual := game.incoming_receiver
	game.switch_loose_ball_runner()
	game.pass_button_edge(0, true, -1)
	game.pass_button_edge(0, false, -1)
	var returned := false
	for i in 100:
		await tick()
		if game.phase == Drill.Phase.FLIGHT and game.released_by == manual:
			returned = game.pass_side == -1
			break
	check(returned, "Keyboard preload dropped the return pass after manual player switching")

	await first_pass()
	trigger(-1, true)
	game.ball.position.x += 8.0
	game.phase_time = game.incoming_deadline + DT
	await tick()
	check(game.queued_side == 0 and game.incoming_receiver == null, "A missed arrival retained the next pass")
	trigger(-1, false)

	await first_pass()
	trigger(1, true)
	game.ball.position.y = 0.12
	game.ball.landed = true
	await tick()
	check(game.queued_side == 0 and game.incoming_receiver == null, "A bounced ball retained the queued pass")
	trigger(1, false)
	await check_preloaded_skip()
	await check_running_return()
	await check_running_four_hands()
	await check_infield_skip()
	game.free()
	await create_timer(0.25).timeout
	if not failed: print("Receiving actions passed: four kicks, both steps, bump, fend, replacement, cancellation and chained passing.")
	quit(1 if failed else 0)
