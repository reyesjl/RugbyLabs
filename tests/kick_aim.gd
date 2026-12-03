extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const DT := 1.0 / 60.0
var game: Drill

func _initialize() -> void:
	run.call_deferred()

func direction(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	game.enter_pitch()
	game.set_physics_process(false)
	game.pad = -1
	if not check_analog_arc():
		push_error("Analog kick aim lost the runner-relative angle or crossed behind the runner")
		quit(1)
		return
	for kind in [Runner.Kick.CHIP, Runner.Kick.GRUBBER, Runner.Kick.PUNT]:
		for side in [-1, 1]:
			if not await aim_on_run(kind, side) or not await steer_late(kind, side):
				push_error("Kick steering failed for kick %s, side %s" % [kind, side])
				quit(1)
				return
	# Let the last boot or ball sound finish before closing the audio mixer.
	await create_timer(0.45).timeout
	quit(0)

func check_analog_arc() -> bool:
	game.reset_drill()
	game.player.rotation.y = deg_to_rad(170.0)
	game.kick_input(true, -1, Runner.Kick.CHIP)
	var across := Vector2(game.player.basis.x.x, game.player.basis.x.z)
	for amount: float in [0.5, 1.0, -1.0]:
		var target := -amount * PI * 0.5
		for tick in 30:
			game.update_kick_aim(DT, across * amount)
			if absf(angle_difference(game.kick_entry_yaw, game.kick_aim_yaw)) > PI * 0.5 + 0.001: return false
		if absf(angle_difference(game.kick_entry_yaw + target, game.kick_aim_yaw)) > 0.001: return false
	return true

func steer_late(kind: Runner.Kick, side: int) -> bool:
	game.reset_drill()
	game.player.position.x = -20
	var standing_at := game.player.position
	var key := KEY_D if side == 1 else KEY_A
	game.kick_input(true, -1, kind)
	game.charge_started_usec -= 400000
	game._physics_process(DT)
	game.kick_input(false, -1, kind)
	var power := game.power
	var preview := Vector3.ZERO
	for tick in 22:
		await physics_frame
		# Wait through most of the drop, steer for three frames, then centre.
		if tick == 13: direction(key, true)
		if tick == 16: direction(key, false)
		game._physics_process(DT)
		if game.phase == Drill.Phase.KICK_CHASE: break
		preview = game.kick_arc.landing.global_position
	direction(key, false)
	if game.phase != Drill.Phase.KICK_CHASE or game.power != power: return false
	if game.player.position.distance_to(standing_at) > 0.001 or absf(game.player.rotation.y) > 0.001: return false
	var travel := game.ball.linear_velocity
	var degrees := rad_to_deg(atan2(travel.x, -travel.z)) * side
	if kind == Runner.Kick.GRUBBER:
		var along := travel.slide(Vector3.UP).normalized()
		var distance := (preview - game.ball.position).dot(along)
		if distance < 5.0 or distance > 20.0: return false
	var marker_error := (preview - game.landing_marker.global_position).slide(Vector3.UP).length()
	print("Kick %d, signed late correction %.1f deg, preview error %.2f m" % [kind, degrees, marker_error])
	return degrees > 22.0 and degrees < 32.0 and marker_error < 0.1

func aim_on_run(kind: Runner.Kick, side: int) -> bool:
	game.reset_drill(Vector3(10, 0, 15))
	var start := game.player.position
	var heading := 0.0
	var line := Vector3.FORWARD.rotated(Vector3.UP, heading)
	game.player.rotation.y = heading
	game.velocity = line * 6.0
	game.running = true
	game.kick_input(true, -1, kind)
	var key := KEY_D if side == 1 else KEY_A
	direction(key, true)
	var stayed_on_line := true
	for tick in 60:
		await physics_frame
		if tick == 28:
			game.charge_started_usec -= 450000
			game.kick_input(false, -1, kind)
		game._physics_process(DT)
		var travel := game.player.position - start
		stayed_on_line = stayed_on_line and travel.slide(line).length() < 0.01 and absf(angle_difference(game.player.rotation.y, heading)) < 0.001
		if game.phase == Drill.Phase.KICK_CHASE: break
	direction(key, false)
	var angle := rad_to_deg(game.launch_velocity.slide(Vector3.UP).signed_angle_to(line, Vector3.UP)) * side
	return stayed_on_line and game.phase == Drill.Phase.KICK_CHASE and (game.player.position - start).dot(line) > 2.0 and absf(angle - 90.0) < 0.1
