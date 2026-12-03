extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const DT := 1.0 / 60.0
var game: Drill
var turf_contacts := 0
var saw_pop_and_roll := false
var highest_grubber := 0.0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	preload("res://tests/contact_course.gd").install(game)
	root.add_child(game)
	game.ball.turf_hit.connect(func(_where: Vector3, _speed: float): turf_contacts += 1)
	game.enter_pitch()
	game.set_physics_process(false)
	game.pad = 8
	for key in [JOY_BUTTON_X, JOY_BUTTON_A, JOY_BUTTON_Y]:
		for power in [0.0, 0.5, 1.0]:
			if not await play_kick(key, power):
				quit(1)
				return
	if not await play_kick(JOY_BUTTON_Y, 1.0, 0.0, 0.0):
		quit(1)
		return
	for heading in [-0.12, 0.65, 1.45]:
		for key in [JOY_BUTTON_X, JOY_BUTTON_Y]:
			if not await play_kick(key, 1.0, heading, 4.2):
				quit(1)
				return
	if not await play_kick(JOY_BUTTON_Y, 0.75, 0.0, 5.0, PI * 0.4):
		quit(1)
		return
	if not saw_pop_and_roll:
		push_error("No grubber popped up during rollout and rolled on after landing")
		quit(1)
		return
	if highest_grubber < 1.7:
		push_error("No grubber reached head height on a later nose contact")
		quit(1)
		return
	if not check_pass_cancel():
		push_error("Opposite trigger failed to cancel the pass")
		quit(1)
		return
	if not check_kick_cancel():
		push_error("Pass-button kick cancel failed")
		quit(1)
		return
	if not await check_recall():
		push_error("Ball recall or player selection failed")
		quit(1)
		return
	quit(0)

func pad_button(key: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = game.pad
	event.button_index = key
	event.pressed = down
	game._unhandled_input(event)

func play_kick(key: JoyButton, power: float, yaw := -0.35, pace := Runner.MAX_SPEED, aim_offset := 0.0) -> bool:
	game.reset_drill()
	game.player.position = Vector3(14, 0, 18)
	game.player.rotation.y = yaw
	var motion := -game.player.basis.z * pace
	pad_button(key, true)
	game.kick_aim_yaw += aim_offset
	var hold := 0.07 if power == 0.0 else lerpf(0.14, Drill.KICK_HOLD, power)
	game.charge_started_usec -= roundi(hold * 1e6)
	game.update_pass(DT, motion)
	var expected := Runner.Kick.CHIP if key == JOY_BUTTON_X else (Runner.Kick.PUNT if key == JOY_BUTTON_A else Runner.Kick.GRUBBER)
	if game.phase != Drill.Phase.KICK_CHARGE or game.kick_kind != expected:
		push_error("Kick binding failed")
		return false
	pad_button(JOY_BUTTON_Y if key != JOY_BUTTON_Y else JOY_BUTTON_A, false)
	if game.phase != Drill.Phase.KICK_CHARGE:
		push_error("Releasing another face button triggered a kick")
		return false
	pad_button(key, false)
	for tick in 30:
		await physics_frame
		game.player.position += motion * DT
		game.update_pass(DT, motion)
		if game.phase == Drill.Phase.KICK_CHASE: break
	var origin := game.ball.global_position
	var aimed_rollout := origin.slide(Vector3.UP).distance_to(game.kick_arc.landing.global_position.slide(Vector3.UP))
	var kick_line := game.launch_velocity.slide(Vector3.UP).normalized()
	var roll_axis := Vector3.UP.cross(kick_line)
	var forward_spin := 0.0
	var rolling_distance := 0.0
	var runner_at_strike := game.player.position
	var hand_lead := -INF
	var airtime := 0.0
	var carry := 0.0
	var rebound := 0.0
	var contact_y := 0.0
	var first_apex_reached := false
	var furthest := 0.0
	var crossing := Vector3.ZERO
	var bounced_infield := false
	turf_contacts = 0
	var pop_contact := 0
	var post_pop_distance := 0.0
	var post_pop_spin := 0.0
	for tick in 900:
		await physics_frame
		game.update_pass(DT, Vector3.ZERO)
		if expected == Runner.Kick.CHIP and hand_lead == -INF and game.ball.linear_velocity.y < 0.0 and game.ball.position.y <= 1.18:
			var runner := runner_at_strike + motion * (tick + 1) * DT
			hand_lead = (game.ball.position - runner).dot(kick_line)
		if expected == Runner.Kick.GRUBBER and game.ball.landed and tick <= 75:
			forward_spin += game.ball.angular_velocity.dot(roll_axis) * DT
			rolling_distance += game.ball.linear_velocity.dot(kick_line) * DT
			if absf(game.ball.global_basis.y.dot(roll_axis)) > 0.45:
				push_error("The oval tipped sideways across the kick line")
				return false
		if expected == Runner.Kick.GRUBBER and turf_contacts > 0:
			highest_grubber = maxf(highest_grubber, game.ball.position.y)
			if game.ball.position.y > (0.7 if turf_contacts == 1 else 2.15):
				push_error("Grubber rose too high on turf contact %d" % turf_contacts)
				return false
			if pop_contact == 0 and game.ball.position.y > 1.15:
				pop_contact = turf_contacts
			if pop_contact > 0 and turf_contacts > pop_contact:
				post_pop_distance += game.ball.linear_velocity.dot(kick_line) * DT
				post_pop_spin += game.ball.angular_velocity.dot(roll_axis) * DT
		var distance := origin.slide(Vector3.UP).distance_to(game.ball.position.slide(Vector3.UP))
		furthest = maxf(furthest, distance)
		if carry == 0.0 and game.ball.landed:
			bounced_infield = absf(game.ball.position.x) < 35.0
			contact_y = game.ball.position.y
			carry = distance
			airtime = (tick+1)*DT
		if carry > 0.0 and (expected == Runner.Kick.GRUBBER or not first_apex_reached):
			rebound = maxf(rebound, game.ball.position.y - contact_y)
			first_apex_reached = game.ball.linear_velocity.y <= 0.0
		if crossing == Vector3.ZERO and game.ball.position.x >= 35.0:
			crossing = game.ball.position
	print(game.kick_name()," power %.1f: carry %.1f m, hang %.2f s, maximum travel %.1f m, rebound %.2f m" % [power,carry,airtime,furthest,rebound])
	if game.phase != Drill.Phase.KICK_CHASE or carry <= 0.0 or game.ball.freeze:
		push_error("Loose kick did not persist")
		return false
	if expected == Runner.Kick.CHIP:
		if rebound < lerpf(0.18, 0.75, power):
			push_error("X kick stopped without a visible rebound on clear turf")
			return false
		if power > 0 and hand_lead < 3.5 * power:
			push_error("Charged chip fell behind the runner's intended receiving point")
			return false
		return power < 1.0 or (airtime >= 3.0 and airtime <= 4.0)
	if expected == Runner.Kick.GRUBBER:
		if post_pop_distance > 0.4 and post_pop_spin > PI:
			saw_pop_and_roll = true
		if game.ball.linear_velocity.length() > 0.15 or game.ball.angular_velocity.length() > 1.0:
			push_error("Grubber failed to settle after rolling out")
			return false
		if forward_spin < TAU or forward_spin * game.ball.ROLL_RADIUS < rolling_distance * 0.4:
			push_error("Grubber rolled %.2f rad over %.2f m" % [forward_spin, rolling_distance])
			return false
		# A kick that stands up into the hands spends some of its range on lift.
		var minimum_range := 18.0 if rebound > 1.0 else 19.0
		if power == 1.0 and (furthest < minimum_range or absf(furthest - aimed_rollout) > 2.5):
			push_error("Driven grubber stopped short or missed its rollout marker")
			return false
		return airtime < 0.35 and furthest > carry and furthest < 30.0
	if power < 1.0: return true
	print("Full punt crossed touch at ", crossing)
	return carry > 45.0 and origin.z > 0.0 and bounced_infield and crossing.z <= -28.0 and crossing.z > -50.0

func check_recall() -> bool:
	game.reset_drill()
	game.player.position.x = -17.0
	game.pass_input(-1, true, -1)
	game.charge_started_usec -= 550000
	game.pass_input(-1, false, -1)
	for tick in 800:
		await physics_frame
		game.update_pass(DT, Vector3.ZERO)
	if game.phase != Drill.Phase.FLIGHT or not game.ball.landed: return false
	for first in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		var second := JOY_BUTTON_RIGHT_SHOULDER if first == JOY_BUTTON_LEFT_SHOULDER else JOY_BUTTON_LEFT_SHOULDER
		var selected := game.support.runner
		var original := game.player
		var runner_at := selected.position
		var original_at := original.position
		pad_button(first, true)
		pad_button(second, true)
		if game.phase != Drill.Phase.FLIGHT or game.player != selected: return false
		if selected.position != runner_at or original.position != original_at: return false
		pad_button(first, false)
		pad_button(second, false)
	game.open_menu()
	pad_button(JOY_BUTTON_RIGHT_STICK, true)
	if game.phase != Drill.Phase.FLIGHT: return false
	game.enter_pitch()
	# Recover a stationary pass, then an airborne kick from beyond touch.
	for loose_phase in [Drill.Phase.FLIGHT, Drill.Phase.KICK_CHASE]:
		game.phase = loose_phase
		if loose_phase == Drill.Phase.KICK_CHASE:
			game.ball.position = Vector3(54, 8, -28)
			game.ball.release(Vector3.FORWARD * 10.0, 6.0)
		var start := game.ball.position
		var runner_at := game.player.position
		pad_button(JOY_BUTTON_RIGHT_STICK, true)
		if game.phase != Drill.Phase.RECALL or game.ball.position != start or game.player.position != runner_at: return false
		game.update_pass(DT, Vector3.ZERO)
		if game.ball.position == start or game.ball.position.distance_to(game.player.ball_socket.global_position) < 0.1: return false
		var elapsed := game.phase_time
		pad_button(JOY_BUTTON_RIGHT_STICK, false)
		pad_button(JOY_BUTTON_RIGHT_STICK, true)
		if game.phase_time != elapsed: return false
		for tick in 60:
			await physics_frame
			game.player.position.z -= 4.0 * DT
			game.update_pass(DT, Vector3.FORWARD * 4.0)
		if game.phase != Drill.Phase.CARRY or not game.ball.global_transform.is_equal_approx(game.player.ball_socket.global_transform): return false
	game.open_menu()
	return true

func pass_button(index: int, down: bool, device: int) -> void:
	if device == -1:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_Q if index == 0 else KEY_E
		key.pressed = down
		game._unhandled_input(key)
	else:
		var trigger := InputEventJoypadMotion.new()
		trigger.device = device
		trigger.axis = JOY_AXIS_TRIGGER_LEFT if index == 0 else JOY_AXIS_TRIGGER_RIGHT
		trigger.axis_value = 0.9 if down else 0.0
		game._unhandled_input(trigger)

func check_kick_cancel() -> bool:
	for device in [game.pad, -1]:
		for kind in [Runner.Kick.CHIP, Runner.Kick.PUNT, Runner.Kick.GRUBBER]:
			for first in [0, 1]:
				game.reset_drill()
				game.velocity = Vector3.FORWARD * 4.2
				game.kick_input(true, device, kind)
				game.charge_started_usec -= 900000
				game.update_pass(DT, game.velocity)
				pass_button(first, true, device)
				if game.phase != Drill.Phase.KICK_CHARGE or game.power != 1.0: return false
				pass_button(1-first, true, device)
				if game.phase != Drill.Phase.CARRY or game.velocity.length() < 4.1: return false
				if game.kick_arc.visible or game.get_node("HUD/PowerBar").visible: return false
				pass_button(first, true, device) # Another axis sample at the same pressure.
				game.kick_input(false, device, kind)
				pass_button(first, false, device)
				pass_button(1-first, false, device)
				if game.phase != Drill.Phase.CARRY or not game.ball.freeze: return false
				pass_button(first, true, device)
				pass_button(first, false, device)
				if game.phase != Drill.Phase.THROW: return false
		game.reset_drill()
		game.kick_input(true, device, Runner.Kick.PUNT)
		game.kick_input(false, device, Runner.Kick.PUNT)
		pass_button(0, true, device)
		pass_button(1, true, device)
		pass_button(0, false, device)
		pass_button(1, false, device)
		if game.phase != Drill.Phase.KICK_DROP_BALL: return false
	return true

func check_pass_cancel() -> bool:
	for device in [game.pad, -1]:
		for first in [0, 1]:
			for after_release in [false, true]:
				game.reset_drill()
				pass_button(first, true, device)
				game.charge_started_usec -= 300000
				game.update_pass(DT, Vector3.ZERO)
				if after_release:
					pass_button(first, false, device)
					if game.phase != Drill.Phase.THROW: return false
				pass_button(1-first, true, device)
				pass_button(1-first, true, device)
				pass_button(first, false, device)
				pass_button(1-first, false, device)
				for tick in 12: game.update_pass(DT, Vector3.ZERO)
				if game.phase != Drill.Phase.CARRY or not game.ball.freeze or game.get_node("HUD/PowerBar").visible:
					return false
				pass_button(1-first, true, device)
				pass_button(1-first, false, device)
				for tick in 16: game.update_pass(DT, Vector3.ZERO)
				pass_button(first, true, device)
				pass_button(first, false, device)
				if game.phase != Drill.Phase.FLIGHT or game.ball.freeze: return false
	return true
