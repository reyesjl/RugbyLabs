extends RefCounted

const HOOKER_MOTION := preload("res://assets/tutorial/lineout_motion.tres")
const RELEASE_TIME := 2.0 / 15.0
const Runner = preload("res://gameplay/characters/player.gd")
const Defender = preload("res://gameplay/defense/gate_defender.gd")
const Pitch = preload("res://gameplay/field/pitch.gd")

enum Phase { CHOOSE, HOLD, LIFT, DELIVERY, FLIGHT, CAUGHT, MISSED }
const LENGTHS := ["front", "middle", "back"]
const THROW_KEYS := [KEY_1, KEY_2, KEY_3]
const THROW_BUTTONS := [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_Y]
const CALL_KEYS := [KEY_DOWN, KEY_RIGHT, KEY_UP]
const CALL_BUTTONS := [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP]
# Two lifters surround each of the three possible targets in a seven-player line.
const MARKS := [5.2, 6.4, 7.7, 9.5, 11.3, 12.7, 14.1]
const RISE := 1.03
const ROW_GAP := 0.62
const HAND_HEIGHT := 1.96
const LIFT_END := 1.87
const THROWER := Vector3(-Pitch.HALF_WIDTH - 0.28, 0, 0)

var formation: Node3D
var attack: Array[Runner] = []
var defence: Array[Runner] = []
var phase := Phase.CHOOSE
var length := -1
var call := -1
var lift_age := 0.0
var flight_age := 0.0
var arrival := Vector3.ZERO
var previous_ball := Vector3.ZERO
var hold_device := -2
var load_age := 0.0
var delivery_age := 0.0

func time_limit(_chapter: int) -> float: return 15.0
func retry_limit(_chapter: int) -> int: return 5

func clock_running() -> bool:
	return phase not in [Phase.DELIVERY, Phase.FLIGHT, Phase.CAUGHT, Phase.MISSED]

func setup(game) -> void:
	phase = Phase.CHOOSE
	length = -1
	call = -1
	lift_age = 0.0
	flight_age = 0.0
	load_age = 0.0
	delivery_age = 0.0
	hold_device = -2
	if not is_instance_valid(formation):
		formation = Node3D.new()
		formation.name = "Lineout"
		game.course.add_child(formation)
		for i in MARKS.size():
			for ranks in [attack, defence]:
				var runner := Runner.new()
				formation.add_child(runner)
				ranks.append(runner)
			Defender.dress(defence[i])
	for i in MARKS.size():
		var x := field_x(i)
		attack[i].position = Vector3(x, 0, ROW_GAP)
		defence[i].position = Vector3(x, 0, -ROW_GAP)
		for runner: Runner in [attack[i], defence[i]]:
			runner.rotation.y = PI * 0.5
			runner.reset_pose()
			stand(runner, 0.0)
	game.player.bind_actions(HOOKER_MOTION)
	game.player.position = THROWER
	game.player.rotation.y = -PI * 0.5
	game.player.reset_pose()
	game.ball.carry()
	pose_thrower(game, 0.0)
	frame_lineout(game)

func field_x(index: int) -> float:
	return -Pitch.HALF_WIDTH + float(MARKS[index])

func frame_lineout(game) -> void:
	# An oblique angle keeps the thrower, both ranks and the lifted hands in view.
	var focus := Vector3(-Pitch.HALF_WIDTH + 7.0, 1.2, 0)
	var camera: Camera3D = game.get_node("Camera")
	camera.fov = game.camera_settings.camera_fov()
	var aspect := camera.get_viewport().get_visible_rect().size.aspect()
	var distance := maxf(11.2, 9.8 / (maxf(0.3, aspect) * tan(deg_to_rad(camera.fov) * 0.5)))
	camera.position = focus + Vector3(-0.3, 0.40, 0.86).normalized() * distance
	camera.look_at(focus, Vector3.UP)

func selected_runner(thrower: Runner) -> Runner:
	return thrower if length < 0 else attack[1 + 2 * length]

func hint(_game, pad: bool) -> String:
	var buttons := ["A", "B", "Y"] if pad else ["1", "2", "3"]
	var direction_names := ["D-pad Down", "D-pad Right", "D-pad Up"] if pad else ["Down arrow", "Right arrow", "Up arrow"]
	match phase:
		Phase.CHOOSE:
			return "Hold %s for front, %s for middle or %s for back" % buttons
		Phase.HOLD:
			return "Keep holding %s. Tap %s for the %s jumper" % [buttons[length], direction_names[length], LENGTHS[length]]
		Phase.LIFT:
			if lift_age < 0.24: return "Watch the %s lifters" % LENGTHS[call]
			return "Release %s as the %s jumper rises" % [buttons[length], LENGTHS[call]]
		Phase.DELIVERY, Phase.FLIGHT: return "Watch the throw"
		Phase.CAUGHT: return "Clean catch at the %s" % LENGTHS[length]
	return "Throw missed"

func input_event(game, event: InputEvent) -> void:
	var choice := -1
	var jumper := -1
	var device := -1
	if event is InputEventKey and not event.echo:
		choice = THROW_KEYS.find(event.physical_keycode)
		jumper = CALL_KEYS.find(event.physical_keycode)
	elif event is InputEventJoypadButton and event.device == game.pad:
		device = event.device
		choice = THROW_BUTTONS.find(event.button_index)
		jumper = CALL_BUTTONS.find(event.button_index)
	else:
		return
	if phase == Phase.CHOOSE and choice >= 0 and event.is_pressed():
		length = choice
		hold_device = device
		phase = Phase.HOLD
	elif phase == Phase.HOLD and jumper >= 0 and device == hold_device and event.is_pressed():
		call = jumper
		lift_age = 0.0
		phase = Phase.LIFT
	elif phase in [Phase.HOLD, Phase.LIFT] and choice == length and device == hold_device and not event.is_pressed():
		phase = Phase.DELIVERY
		delivery_age = 0.0

func launch(game) -> void:
	var target_index := 1 + 2 * length
	arrival = Vector3(field_x(target_index) - 0.13, HAND_HEIGHT + RISE, 0)
	var duration := 0.52 + 0.13 * length
	previous_ball = game.ball.position
	var gravity: float = game.GRAVITY
	var travel := (arrival - previous_ball) / duration + Vector3.UP * gravity * (duration + 1.0 / Engine.physics_ticks_per_second) * 0.5
	game.ball.release(travel, 5.0)
	phase = Phase.FLIGHT
	flight_age = 0.0

func tick(game, dt: float) -> void:
	frame_lineout(game)
	if (phase == Phase.HOLD or phase == Phase.LIFT) and hold_device >= 0 and hold_device != game.pad:
		game.tutorial.fail_attempt("Controller disconnected")
		return
	if phase in [Phase.HOLD, Phase.LIFT]: load_age += dt
	if phase == Phase.DELIVERY: delivery_age += dt
	if call >= 0: lift_age += dt
	if phase in [Phase.FLIGHT, Phase.CAUGHT]: flight_age += dt
	pose_thrower(game, dt)
	if call >= 0:
		update_pod(attack, false, game, dt)
		update_pod(defence, true, game, dt)
	match phase:
		Phase.LIFT:
			if lift_age >= LIFT_END:
				game.tutorial.fail_attempt("The jumper has landed. Release while they rise")
		Phase.DELIVERY:
			if delivery_age >= RELEASE_TIME: launch(game)
		Phase.FLIGHT:
			# The ball has to cross the selected jumper's hands at catching height.
			# A different pod or an early/late lift leaves a real loose throw.
			var ball_at: Vector3 = game.ball.position
			if previous_ball.x < arrival.x and ball_at.x >= arrival.x:
				var crossing := previous_ball.lerp(ball_at, (arrival.x - previous_ball.x) / (ball_at.x - previous_ball.x))
				var receiver := attack[1 + 2 * length]
				if call == length and crossing.distance_to(catch_position(receiver)) < 0.31:
					game.ball.carry()
					phase = Phase.CAUGHT
				else:
					miss(game)
			elif game.ball.landed or flight_age > 2.0:
				miss(game)
			previous_ball = ball_at
		Phase.CAUGHT:
			var receiver := attack[1 + 2 * call]
			game.ball.position = catch_position(receiver)
			receiver.receive_with_hands(game.ball.position, game.ball.basis, 1.0, true, true)
			if lift_age >= LIFT_END: game.tutorial.complete()

func miss(game) -> void:
	phase = Phase.MISSED
	if call < 0:
		game.tutorial.fail_attempt("Call a jumper before releasing")
	elif call != length:
		game.tutorial.fail_attempt("Call the jumper at the same length as the throw")
	else:
		game.tutorial.fail_attempt("Release as the jumper rises")

func pose_thrower(game, dt: float) -> void:
	var player: Runner = game.player
	stand(player, dt)
	match phase:
		Phase.CHOOSE: player.apply_action(&"LineoutReady", 0.0, 1.0)
		Phase.HOLD, Phase.LIFT: player.apply_action(&"LineoutLoad", minf(load_age, 8.0 / 15.0), 1.0)
		Phase.DELIVERY: player.apply_action(&"LineoutThrow", delivery_age, 1.0)
		_:
			var follow := RELEASE_TIME + flight_age
			player.apply_action(&"LineoutThrow", minf(follow, 1.2), 1.0 - smoothstep(0.95, 1.2, follow))
	if phase in [Phase.CHOOSE, Phase.HOLD, Phase.LIFT, Phase.DELIVERY]:
		var palms := (player.try_palm(player.right_arm) + player.try_palm(player.left_arm)) * 0.5
		game.ball.position = player.to_global(palms)
		game.ball.rotation = Vector3(0, 0, PI * 0.5)
		player.receive_with_hands(game.ball.position, game.ball.basis, 0.45, true, true)

func stand(player: Runner, dt: float) -> void:
	player.pose(dt, Vector3.ZERO, 0, 0.0, 0.0, 0.0, 0.0, Vector3.ZERO, 0.0, 0.0)

func catch_position(runner: Runner) -> Vector3:
	return runner.to_global(Vector3(0, HAND_HEIGHT, -0.13))

func update_pod(rank: Array[Runner], opponent: bool, game, dt: float) -> void:
	var i := call * 2 + 1
	var jumper := rank[i]
	var age := maxf(0.0, lift_age - (0.15 if opponent else 0.0))
	var rise := smoothstep(0.14, 0.86, age) * (1.0 - smoothstep(1.29, LIFT_END, age))
	var close := smoothstep(0.0, 0.32, age) * (1.0 - smoothstep(LIFT_END - 0.18, LIFT_END + 0.12, age))
	var z := -ROW_GAP if opponent else ROW_GAP
	jumper.position.y = rise * (0.78 if opponent else RISE)
	jumper.position.z = lerpf(z, -0.38 if opponent else 0.0, close)
	stand(jumper, dt)
	jumper.apply_action(&"CatchHigh", 0.4, close, true)
	var hands := catch_position(jumper)
	if phase == Phase.FLIGHT and hands.distance_to(game.ball.position) < 0.40:
		hands = game.ball.position
	jumper.receive_with_hands(hands, Basis.IDENTITY, close, true, true)
	for side: int in [-1, 1]:
		var lifter := rank[i + side]
		lifter.position.x = lerpf(field_x(i + side), jumper.position.x + 0.50 * side, close)
		lifter.position.z = lerpf(z, jumper.position.z + z * 0.22, close)
		lifter.rotation.y = lerp_angle(PI * 0.5, PI * 0.5 * side, close)
		stand(lifter, dt)
		for arm_side: int in [-1, 1]:
			var arm := lifter.right_arm if arm_side > 0 else lifter.left_arm
			var thigh := jumper.position + Vector3(0, 0.72, 0) + lifter.basis.x * 0.15 * arm_side
			var target := lifter.to_local(thigh)
			lifter.aim_limb(arm, target, Vector3(0.32 * arm_side, 1.1, -0.05), close)
