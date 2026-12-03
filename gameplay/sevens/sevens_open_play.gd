extends RefCounted

const Guard = preload("res://gameplay/defense/gate_defender.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const Support = preload("res://gameplay/attack/support_run.gd")
const Pitch = preload("res://gameplay/field/pitch.gd")

const READ_INTERVAL := 0.18
const CPU_DEVICE := -3
var decision_left := 0.0
var pass_cooldown := 0.0
var gather_seconds := 0.0
var pass_charge := 0.0
var run_line := Vector2.UP
var last_carrier: Runner

func reset(game) -> void:
	decision_left = 0
	pass_cooldown = 0.30
	pass_charge = 0
	gather_seconds = 0
	run_line = Vector2.UP
	last_carrier = game.player
	game.tutorial_defense.switch_to_nearest(game.course.dummies, game.player)

func input_event(game, event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed() or game.phase == game.Phase.LOOSE_DIVE: return
	if event is InputEventJoypadButton and event.device != game.pad: return
	var switch: bool = event is InputEventKey and event.physical_keycode == KEY_TAB
	var dive: bool = event is InputEventKey and event.physical_keycode == KEY_T
	if event is InputEventJoypadButton:
		switch = event.button_index == JOY_BUTTON_LEFT_SHOULDER
		dive = event.button_index == JOY_BUTTON_A
	var jump: bool = (event is InputEventKey and event.physical_keycode == KEY_G) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_Y)
	if jump and game.contestable_flight():
		var guard: Guard = game.tutorial_defense.selected
		if guard and guard.available_to_track() and guard.athlete.can_jump_for(game.ball):
			guard.athlete.begin_catch_jump(Vector3(guard.speed_x, 0, guard.speed_z))
	elif switch:
		game.switch_player(true)
	elif dive and game.contestable_flight() and is_instance_valid(game.tutorial_defense.selected):
		game.begin_loose_dive(game.tutorial_defense.selected)
	elif dive and game.carrying_into_contact() and not game.player.committed_to_jump():
		game.tutorial_defense.start_dive(game.jockey_held(), game.player)

func tick(game, dt: float) -> void:
	if game.phase == game.Phase.LOOSE_DIVE: return
	var defense = game.tutorial_defense
	var guard: Guard = defense.selected
	if not is_instance_valid(guard) or guard not in game.course.dummies:
		defense.switch_to_nearest(game.course.dummies, game.player)
		guard = defense.selected
	if is_instance_valid(guard) and not guard.in_tackle:
		var start := guard.position
		var contact: bool = defense.advance(dt, game.move_input(), game.player, null, game.jockey_held())
		game.course.defense.limit_standing_step(guard, start, game.course.dummies, dt)
		if contact and game.carrying_into_contact() and not game.player.committed_to_jump():
			game.begin_tackle(game.velocity, guard)
			return
	if game.phase == game.Phase.GATHER and game.charge_device == CPU_DEVICE:
		gather_seconds += dt
		if gather_seconds >= pass_charge:
			game.release_pass(pass_charge)
			pass_cooldown = 0.80
		return
	pass_cooldown = maxf(0.0, pass_cooldown - dt)
	if game.phase != game.Phase.CARRY: return
	if Pitch.in_attacking_in_goal(game.player.position):
		game.try_input(true, CPU_DEVICE)
		game.try_input(false, CPU_DEVICE)
		return
	decision_left -= dt
	if last_carrier != game.player:
		last_carrier = game.player
		decision_left = 0.0
	if decision_left <= 0.0:
		decision_left = READ_INTERVAL
		read_line(game)

func steering(game) -> Vector2:
	if not game.ball.freeze and (game.ball.landed or not game.incoming_receiver):
		var to_ball: Vector3 = game.ball.position - game.player.position
		return Vector2(to_ball.x, to_ball.z).limit_length(1.0)
	return run_line

# Estimate the carrier's room across the next few strides. A beaten defender
# cannot close the same lane from behind, and touch takes away usable width.
func space_at(at: Vector3, guards: Array[Guard]) -> float:
	var room := 10.0
	for guard in guards:
		if not guard.available_to_track(): continue
		var predicted := guard.position + Vector3(guard.speed_x, 0, guard.speed_z) * 0.25
		var ahead := at.z - predicted.z
		if ahead < -1.1: continue
		var gap := Vector2((predicted.x - at.x) * 1.40, maxf(0.0, ahead))
		room = minf(room, gap.length())
	return room - maxf(0.0, absf(at.x) - (Pitch.HALF_WIDTH - 4.0))

func read_line(game) -> void:
	var at: Vector3 = game.player.position
	var guards: Array[Guard] = game.course.dummies
	var straight := at + Vector3.FORWARD * 2.4
	var straight_room := space_at(straight, guards)
	var best := straight_room + 0.60
	run_line = Vector2.UP
	for side in [-1, 1]:
		var option := straight + Vector3.RIGHT * float(side) * 1.65
		var room := space_at(option, guards)
		if room > best:
			run_line = Vector2(side * 0.55, -1.0).normalized()
			best = room
	if pass_cooldown > 0.0 or straight_room > 7.5: return
	var best_offer := maxf(straight_room, best - 0.6) + 0.85
	var chosen_side := 0
	var charge := 0.0
	for side in [-1, 1]:
		var options: Array[Support] = []
		for member: Support in game.supports:
			if Support.on_pass_side(game.player, member.runner, side): options.append(member)
		options.sort_custom(func(a: Support, b: Support) -> bool:
			return (a.runner.position.x - b.runner.position.x) * side < 0)
		for slot in mini(2, options.size()):
			var option := options[slot]
			var width := absf(option.runner.position.x - at.x)
			var flight: float = game.SKIP_FLIGHT if slot == 1 else Support.channel_pass_time(width)
			var reach: float = Support.WIDTH * 2.5 if slot == 1 else 7.15
			if option.pass_velocity(game.player, game.velocity, game.player.ball_socket.global_position, side, reach, flight, game.GRAVITY).is_zero_approx():
				continue
			# Read the defender in the receiver's lane at the gain line. Simply
			# standing deeper does not make a player a better attacking option.
			var receive_at := option.catch_position(flight, -game.velocity.z)
			receive_at.z = minf(receive_at.z, straight.z)
			var room := space_at(receive_at, guards) - slot * 0.65
			if room > best_offer:
				best_offer = room
				chosen_side = side
				charge = game.MAX_HOLD if slot == 1 else lerpf(game.CHANNEL_HOLD, game.SKIP_HOLD, 0.72)
	if chosen_side:
		pass_charge = charge
		gather_seconds = 0.0
		game.begin_pass(chosen_side, CPU_DEVICE)
