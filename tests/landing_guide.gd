extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const DT := 1.0 / 60.0
var game: Drill

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	game.enter_pitch()
	game.set_physics_process(false)
	for kick in [true, false]:
		for hold in [0.07, 0.36, 0.85]:
			if not await flight(kick, hold):
				quit(1)
				return
	if not rebound_and_roll():
		push_error("Rebound, fixed-ring or rolling-ball display failed")
		quit(1)
		return
	await create_timer(0.3).timeout
	quit(0)

func flight(kick: bool, seconds: float) -> bool:
	game.reset_drill()
	game.player.position = Vector3(-18,0,15)
	game.player.rotation.y = 0.42
	var jog := -game.player.basis.z * 4.2
	if kick: game.kick_input(true, -1)
	else: game.pass_input(-1, true, -1)
	game.charge_started_usec -= roundi(seconds * 1e6)
	game.update_pass(DT, jog)
	var marker := game.landing_marker
	var aim := game.kick_arc.landing.global_position
	if kick: game.kick_input(false, -1)
	else: game.pass_input(-1, false, -1)
	for tick in 24:
		await physics_frame
		game.player.position += jog * DT
		game.update_pass(DT, jog)
		if marker.visible: break
	if not marker.visible or game.kick_arc.visible:
		push_error("Missing transition from aim to flight")
		return false
	var predicted := marker.global_position
	var before := game.ball.position
	var prev_radius := float(marker.display.get_shader_parameter("radius"))
	for tick in 300:
		await physics_frame
		var now := game.ball.position
		if now.y > before.y and before.y < 0.21 and tick > 10: break
		if game.ball.landed: break
		game.update_pass(DT, Vector3.ZERO)
		var radius := float(marker.display.get_shader_parameter("radius"))
		if radius > prev_radius + 0.015:
			push_error("Ring grew during uninterrupted flight")
			return false
		prev_radius = radius
		before = now
	var error := predicted.slide(Vector3.UP).distance_to(before.slide(Vector3.UP))
	var aim_error := aim.slide(Vector3.UP).distance_to(before.slide(Vector3.UP))
	print("kick ",kick," hold ",seconds," metres to first turf contact: live ",snappedf(error,.01)," aim ",snappedf(aim_error,.01) if kick else "n/a")
	if error > 0.27 or (kick and aim_error > 0.35) or before.y > 0.35:
		push_error("Landing prediction missed first contact")
		return false
	game.rearm()
	return not marker.visible

func rebound_and_roll() -> bool:
	var marker := game.landing_marker
	var ball := game.ball
	ball.landed = true
	ball.position = Vector3(3.0,0.16,2.0)
	ball.linear_velocity = Vector3(-3.2,2.8,0.3)
	marker.track(ball, Drill.GRAVITY)
	if not marker.visible or marker.position.x >= ball.position.x:
		return false
	game.camera_settings.ring_motion.button_pressed = false
	marker.track(ball, Drill.GRAVITY)
	var fixed := float(marker.display.get_shader_parameter("radius"))
	ball.linear_velocity.y = -1.2
	ball.position.y = 0.42
	marker.track(ball, Drill.GRAVITY)
	if not marker.visible or not is_equal_approx(fixed, marker.display.get_shader_parameter("radius")):
		return false
	ball.position.y = 0.12
	ball.linear_velocity = Vector3.RIGHT * 0.6
	marker.track(ball, Drill.GRAVITY)
	return not marker.visible
