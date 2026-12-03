extends RefCounted

const Runner = preload("res://gameplay/characters/player.gd")
const Forward = preload("res://tutorials/set_piece_forward.gd")
const Guard = preload("res://gameplay/defense/gate_defender.gd")
const Tackle = preload("res://gameplay/contact/front_tackle.gd")
var deck_pass: AnimationLibrary = load("res://assets/tutorial/deck_pass.tres")
# Frames on PASS_NORMAL (SH200B), sampled at 15 Hz.
const WINDUP_TIME := 3.0 / 15.0
const PICKUP_TIME := 10.0 / 15.0
const RELEASE_TIME := 15.0 / 15.0
const RUCK := 3
const SCRUMS := 5
const RUCK_MARK := Vector3(12.5, 0, -22.0)
const BIND_SPOTS := [Vector3(-0.60, 0, 0.39), Vector3(0.57, 0, 0.45), Vector3(-0.07, 0, 1.1)]
const SCRUM_SPOTS := [
	Vector3(-0.67, 0, 0.59), Vector3(0, 0, 0.59), Vector3(0.67, 0, 0.59),
	Vector3(-0.34, 0, 1.48), Vector3(0.34, 0, 1.48),
	Vector3(-1.03, 0, 1.47), Vector3(1.03, 0, 1.47), Vector3(0, 0, 2.36),
]
const SCRUM_POSES := [
	&"ScrumPropLeft", &"ScrumHook", &"ScrumPropRight", &"ScrumLockLeft",
	&"ScrumLockRight", &"ScrumFlankLeft", &"ScrumFlankRight", &"ScrumEight"
]
enum Stage { BIND, RELEASE, FEED, HOOK, DRIVE, PASS, THROW, FLIGHT }

var stage: Stage
var elapsed := 0.0
var scenery: Node3D
var pack: Node3D
var helpers: Array[Forward] = []
var joined := 0
var called := 0
var holding := false
var held_seconds := 0.0
var drive_distance := 0.0
var hooker: Forward
var receivers: Dictionary[int, Runner] = {}
var receiver: Runner
var pass_down := 0
var contact: Tackle
var ground_at := Vector3.ZERO
var feed_origin := Vector3.ZERO
var pass_clip: StringName
var pass_start := Transform3D.IDENTITY
var pass_stance := Transform3D.IDENTITY
var pickup_offset := Vector3.ZERO
var ground_ball_basis := Basis.IDENTITY

func time_limit(chapter: int) -> float:
	return 5.0 if chapter == RUCK else 15.0

func retry_limit(chapter: int) -> int:
	return 3 if chapter == RUCK else 5

func setup(game) -> void:
	game.player.bind_actions(deck_pass)
	if is_instance_valid(scenery):
		scenery.get_parent().remove_child(scenery)
		scenery.queue_free()
	scenery = Node3D.new()
	game.course.add_child(scenery)
	pack = Node3D.new()
	scenery.add_child(pack)
	helpers.clear()
	receivers.clear()
	receiver = null
	contact = null
	hooker = null
	called = 0
	joined = 0
	holding = false
	held_seconds = 0.0
	drive_distance = 0.0
	pass_down = 0
	game.ball.carry()
	if game.tutorial.chapter == RUCK:
		arrange_ruck(game)
	else:
		arrange_scrum(game)
	game.update_camera(1.0)

func forward(at: Vector3, yaw: float, blue: bool, pose: StringName) -> Forward:
	var body := Forward.new()
	body.opponent = blue
	pack.add_child(body)
	body.position = at
	body.rotation.y = yaw
	body.play_pose(pose)
	return body

func position_receiver(lane: int, at: Vector3) -> void:
	var runner := Runner.new()
	scenery.add_child(runner)
	runner.global_position = at
	runner.rotation.y = signi(lane) * 0.57
	runner.pose(0, Vector3.ZERO, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
	receivers[lane] = runner

func arrange_ruck(game) -> void:
	pack.position = RUCK_MARK
	var carrier := Runner.new()
	var tackler := Runner.new()
	scenery.add_child(carrier)
	scenery.add_child(tackler)
	Guard.dress(tackler)
	carrier.position = RUCK_MARK
	tackler.position = RUCK_MARK + Vector3.FORWARD
	tackler.rotation.y = PI
	contact = Tackle.new(carrier, Tackle.Role.new(tackler), Tackle.Finish.FRONT_WRAP)
	ground_at = RUCK_MARK + Vector3(0.09, 0.15, 0.80)
	forward(Vector3(0.05, 0, 0.12), 0, false, &"RuckBind")
	for spot: Vector3 in [Vector3(-1.7, 0, 2.7), Vector3(1.6, 0, 3.1), Vector3(-2.3, 0, 4.8)]:
		helpers.append(forward(spot, 0, false, &"ClassicStand"))
	for side in [-1, 1]:
		forward(Vector3(side * 0.36, 0, -0.78), PI, true, &"RuckBind")
		position_receiver(side, RUCK_MARK + Vector3(side * 3.1, 0, 2.3))
		position_receiver(2 * side, RUCK_MARK + Vector3(side * 6.0, 0, 3.1))
	game.player.position = RUCK_MARK + Vector3(0.35, 0, 1.98)
	game.player.rotation.y = 0
	game.player.pose(0, Vector3.ZERO, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
	game.ball.global_transform = carrier.ball_socket.global_transform
	stage = Stage.BIND
	elapsed = 0.0

func arrange_scrum(game) -> void:
	for blue: bool in [false, true]:
		for i in SCRUM_SPOTS.size():
			var yaw := PI if blue else 0.0
			var spot: Vector3 = SCRUM_SPOTS[i].rotated(Vector3.UP, yaw)
			var body := forward(spot, yaw, blue, SCRUM_POSES[i])
			if not blue and i == 1: hooker = body
			if i == 1: body.animator.pause()
	game.player.position = Vector3(-2.15, 0, 0.08)
	game.player.rotation.y = -PI * 0.5
	position_receiver(2, Vector3(6.0, 0, 4.0))
	game.player.pose(0, Vector3.ZERO, 0, 0, 0, 0, 0)
	game.hold_ball()
	stage = Stage.FEED
	elapsed = 0.0

func intro_tick(game, dt: float) -> void:
	if game.tutorial.chapter == RUCK and contact:
		if contact.time < contact.grounded:
			contact.advance(minf(dt, contact.grounded - contact.time))
			game.ball.global_transform = contact.carrier.actor.ball_socket.global_transform
		else:
			game.ball.position = game.ball.position.lerp(ground_at, 1.0 - exp(-dt * 7.0))
	else:
		for body: Forward in pack.get_children(): body.advance(dt)

func hint(game, pad: bool) -> String:
	match stage:
		Stage.BIND:
			if called == helpers.size(): return "Support arriving  ·  %d / 3 bound" % joined
			return "Tap %s to bind support  ·  %d / 3 called" % ["A" if pad else "T", called]
		Stage.RELEASE:
			return "Let go of %s before the referee penalises you" % ("Y" if pad else "G") if holding else "Ball secured  ·  Hold %s briefly to delay release" % ("Y" if pad else "G")
		Stage.FEED: return "%s  ·  Feed the ball into the tunnel" % ("A" if pad else "T")
		Stage.HOOK: return "%s  ·  Hook as the ball reaches the middle" % ("B" if pad else "F")
		Stage.DRIVE: return "%s  ·  Drive upfield to win the ball" % ("Left stick ↑" if pad else "W / ↑")
		Stage.PASS:
			if game.tutorial.chapter == SCRUMS: return "Pass right to the backs  ·  Tap and release %s" % ("RT" if pad else "E")
			return "Pass out  ·  %s to backs or %s to forwards" % ["LT / RT" if pad else "Q / E", "LB / RB" if pad else "Z / V"]
	return "Ball away"

func input_event(game, event: InputEvent) -> void:
	if event is InputEventKey and event.echo: return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if event.device != game.pad: return
	var bind_or_feed := matches_button(event, KEY_T, JOY_BUTTON_A)
	if bind_or_feed and event.is_pressed():
		if stage == Stage.BIND and called < helpers.size():
			helpers[called].play_pose(&"ClassicJog")
			called += 1
		elif stage == Stage.FEED:
			feed_origin = game.ball.position
			begin(Stage.HOOK)
	elif matches_button(event, KEY_F, JOY_BUTTON_B) and stage == Stage.HOOK and event.is_pressed():
		if elapsed < 0.27:
			game.tutorial.fail_attempt("The ball hadn’t reached the hooker")
		else:
			hooker.play_pose(&"ScrumHook")
			hooker.animator.play(&"Breakdown/ScrumHook")
			feed_origin = game.ball.position
			begin(Stage.DRIVE)
	elif matches_button(event, KEY_G, JOY_BUTTON_Y) and stage in [Stage.BIND, Stage.RELEASE]:
		holding = event.is_pressed()
		if stage == Stage.RELEASE and not holding: open_pass(game)
	elif stage == Stage.PASS:
		disposal_input(game, event)

func matches_button(event: InputEvent, key: Key, button: JoyButton) -> bool:
	return (event is InputEventKey and event.physical_keycode == key) or (event is InputEventJoypadButton and event.button_index == button)

func disposal_input(game, event: InputEvent) -> void:
	var lane := 0
	var down := event.is_pressed()
	if event is InputEventJoypadMotion:
		if event.axis not in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]: return
		lane = -2 if event.axis == JOY_AXIS_TRIGGER_LEFT else 2
		if event.axis_value > 0.30 and event.axis_value < 0.55: return
		down = event.axis_value >= 0.55
	elif matches_button(event, KEY_Z, JOY_BUTTON_LEFT_SHOULDER): lane = -1
	elif matches_button(event, KEY_V, JOY_BUTTON_RIGHT_SHOULDER): lane = 1
	elif event is InputEventKey and event.physical_keycode == KEY_Q: lane = -2
	elif event is InputEventKey and event.physical_keycode == KEY_E: lane = 2
	if lane == 0: return
	if down:
		pass_down = lane
	elif pass_down == lane:
		pass_down = 0
		if game.tutorial.chapter == SCRUMS and lane != 2:
			game.tutorial.fail_attempt("Play the ball to the backs on the right")
			return
		receiver = receivers[lane]
		var player: Runner = game.player
		pass_clip = &"DeckLeft" if lane < 0 else &"DeckRight"
		pass_start = player.global_transform
		var outlet := (receiver.global_position - ground_at).slide(Vector3.UP).normalized()
		var yaw := (Vector3.RIGHT * signi(lane)).signed_angle_to(outlet, Vector3.UP)
		player.apply_action(pass_clip, PICKUP_TIME, 1.0)
		var grip := palm_center(player)
		pass_stance.basis = Basis(Vector3.UP, yaw)
		pass_stance.origin = ground_at - pass_stance.basis * grip
		pass_stance.origin.y = pass_start.origin.y
		pickup_offset = ground_at - pass_stance * grip
		ground_ball_basis = game.ball.global_basis
		player.pose(0, Vector3.ZERO, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
		begin(Stage.THROW)

func begin(next: Stage) -> void:
	stage = next
	elapsed = 0.0

func open_pass(game) -> void:
	begin(Stage.PASS)
	if game.tutorial.chapter == RUCK: game.tutorial.time_left = time_limit(RUCK)
	game.player.rotation.y = 0.0
	game.player.pose(0, Vector3.ZERO, 0, 0, 0, 0, 0)
	game.ball.position = ground_at

func clock_running() -> bool:
	return stage not in [Stage.THROW, Stage.FLIGHT]

func tick(game, dt: float) -> void:
	elapsed += dt
	for body: Forward in pack.get_children(): body.advance(dt)
	match stage:
		Stage.BIND: advance_binders(game, dt)
		Stage.RELEASE:
			game.ball.position = ground_at
			if holding: held_seconds += dt
			if held_seconds > 2.0: game.tutorial.fail_attempt("Holding on after the tackle")
			elif not holding and elapsed >= 0.9: open_pass(game)
		Stage.FEED:
			game.hold_ball()
		Stage.HOOK:
			var middle := pack.position + Vector3(0, 0.13, 0)
			game.ball.position = feed_origin.lerp(middle, smoothstep(0.0, 0.52, elapsed))
			game.ball.rotate_x(dt * 7.0)
			if elapsed > 2.0: game.tutorial.fail_attempt("The opposition hooked the ball")
		Stage.DRIVE: drive_scrum(game, dt)
		Stage.PASS:
			game.ball.position = ground_at
			game.player.pose(dt, Vector3.ZERO, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
		Stage.THROW, Stage.FLIGHT: play_pass(game, dt)
	game.update_camera(1.0 - exp(-8.0 * dt))

func advance_binders(game, dt: float) -> void:
	game.ball.position = ground_at
	joined = 0
	for i in called:
		var body := helpers[i]
		var destination: Vector3 = BIND_SPOTS[i]
		var travel := (destination - body.position).slide(Vector3.UP)
		if travel.length() > 0.015:
			body.rotation.y = lerp_angle(body.rotation.y, atan2(-travel.x, -travel.z), 1.0 - exp(-10.0 * dt))
			body.position = body.position.move_toward(destination, dt * 4.6)
		else:
			body.rotation.y = rotate_toward(body.rotation.y, 0.0, 7.0 * dt)
			if body.animator.current_animation != "Breakdown/RuckSupport":
				body.play_pose(&"RuckSupport", i * 0.14)
			joined += 1
	if joined == helpers.size():
		begin(Stage.RELEASE)
		game.tutorial.time_left = time_limit(RUCK)

func drive_scrum(game, dt: float) -> void:
	var steering: Vector2 = game.move_input()
	var forward_effort := clampf(-steering.y, -1.0, 1.0)
	var progress := clampf(drive_distance + forward_effort * 1.5 * dt, 0.0, 1.25)
	pack.position.z -= progress - drive_distance
	pack.position.x += steering.x * absf(forward_effort) * 0.65 * dt
	drive_distance = progress
	var base := pack.position + Vector3(0.10, 0.15, 2.80)
	game.ball.position = feed_origin.lerp(base, smoothstep(0.0, 0.6, elapsed))
	var scrum_half_spot := base + Vector3(0.55, -0.15, 0.60)
	# Follow round the outside while the ball travels between the forwards' boots.
	var waypoint := pack.position + Vector3(-1.90, 0, 3.25)
	var goal: Vector3 = waypoint if game.player.position.z < waypoint.z - 0.1 and game.player.position.x < -1.45 else scrum_half_spot
	var direction: Vector3 = game.player.position.direction_to(goal)
	var speed := minf(5.0, game.player.position.distance_to(goal) / dt)
	game.player.position += direction * speed * dt
	if speed > 0.05: game.player.rotation.y = atan2(-direction.x, -direction.z)
	game.player.pose(dt, direction * speed, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
	if drive_distance >= 1.25 and game.player.position.distance_to(scrum_half_spot) < 0.15:
		ground_at = base
		open_pass(game)

func palm_center(player: Runner) -> Vector3:
	return (player.try_palm(player.left_arm) + player.try_palm(player.right_arm)) * 0.5

func play_pass(game, dt: float) -> void:
	var player: Runner = game.player
	var target: Vector3 = receiver.to_global(Vector3(0, 1.25, -0.30))
	var throwing := stage == Stage.THROW
	var sample := elapsed + (WINDUP_TIME if throwing else RELEASE_TIME)
	player.pose(dt, Vector3.ZERO, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
	player.global_transform = pass_start.interpolate_with(pass_stance, smoothstep(WINDUP_TIME, PICKUP_TIME, sample))
	player.apply_action(pass_clip, sample, smoothstep(0.0, 0.12, elapsed) if throwing else 1.0)
	if throwing:
		if sample < PICKUP_TIME:
			game.ball.position = ground_at
			return
		var grip := player.to_global(palm_center(player))
		var swing := smoothstep(PICKUP_TIME, RELEASE_TIME, sample)
		game.ball.position = grip + pickup_offset * (1.0 - swing)
		var spiral := pass_stance.basis * Basis(Vector3.BACK, PI * 0.5)
		game.ball.global_basis = ground_ball_basis.slerp(spiral, swing)
		player.receive_with_hands(game.ball.position, game.ball.global_basis, 0.65 * (1.0 - swing))
		if sample < RELEASE_TIME: return
		var flight := clampf(game.ball.position.distance_to(target) / 10.0, 0.35, 0.65)
		var launch: Vector3 = (target - game.ball.position) / flight
		launch.y += 0.5 * game.GRAVITY * (flight + dt)
		game.ball.release(launch, 18)
		begin(Stage.FLIGHT)
		return
	receiver.pose(dt, Vector3.ZERO, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
	receiver.prepare_air_catch(game.ball.position, game.ball.linear_velocity)
	if target.distance_to(game.ball.position) < 0.55:
		if receiver.receive_with_hands(game.ball.position, game.ball.basis, 1, true):
			game.ball.carry()
			game.tutorial.complete()
			return
	if game.ball.landed or elapsed > 1.8: game.tutorial.fail_attempt("Pass didn’t reach the receiver")
