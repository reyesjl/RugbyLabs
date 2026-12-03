extends RefCounted

const Runner = preload("res://gameplay/characters/player.gd")
const Pitch = preload("res://gameplay/field/pitch.gd")
enum Stage { IDLE, RESTART_SET, RESTART_DROP, RESTART_AIR, CONVERSION, CONVERSION_AIR }
const RESTART_HANG := 1.86
const CONVERSION_SECONDS := 30.0
var stage := Stage.IDLE
var elapsed := 0.0
var time_left := CONVERSION_SECONDS
var cpu := false
var kicker: Runner
var drop_time := 0.0
var cpu_error := 0.0
var last_ball := Vector3.ZERO

func start_restart(game) -> void:
	# Match formations already put the receiving side downfield and the kicking
	# side behind halfway. The centremost member of that line takes the kick.
	var nearest = game.course.dummies.front()
	for guard in game.course.dummies:
		if guard.position.length_squared() < nearest.position.length_squared(): nearest = guard
	nearest.position = Vector3.ZERO
	nearest.rotation.y = 0.0
	kicker = nearest.athlete
	kicker.position = Vector3.ZERO
	kicker.rotation.y = PI
	kicker.reset_pose()
	game.velocity = Vector3.ZERO
	game.rearm()
	stage = Stage.RESTART_SET
	elapsed = 0.0
	prepare_restart(game, 0.0)
	game.play_whistle(game.START_WHISTLE)
	game.update_camera(1.0)

func prepare_restart(game, dt: float) -> void:
	kicker.pose(dt, Vector3.ZERO, 0, 0, 0, 0, 0)
	kicker.prepare_kick(Runner.Kick.DROP_GOAL, smoothstep(0.0, 0.4, elapsed))
	game.ball.global_transform = kicker.ball_socket.global_transform

func start_conversion(game, is_cpu: bool, mark_x: float) -> void:
	kicker = game.player
	cpu = is_cpu
	elapsed = 0.0
	time_left = CONVERSION_SECONDS
	stage = Stage.CONVERSION
	var mark := Vector3(clampf(mark_x, -Pitch.HALF_WIDTH, Pitch.HALF_WIDTH), 0, -30)
	kicker.position = mark
	kicker.look_at(Vector3(0, 0, -Pitch.HALF_LENGTH))
	kicker.reset_pose()
	game.velocity = Vector3.ZERO
	game.rearm()
	game.kick_kind = Runner.Kick.DROP_GOAL
	# One aiming error for this CPU attempt. The same lateral error matters
	# more on a narrow touchline conversion than a kick in front of the posts.
	cpu_error = deg_to_rad(randf_range(-4.5, 4.5)) if cpu else 0.0
	game.update_camera(1.0)

func input_event(game, event: InputEvent) -> void:
	if stage != Stage.CONVERSION or cpu: return
	if event is InputEventKey and not event.echo and event.physical_keycode == KEY_F:
		game.kick_input(event.pressed, -1, Runner.Kick.DROP_GOAL)
	elif event is InputEventJoypadButton and event.device == game.pad and event.button_index == JOY_BUTTON_B:
		game.kick_input(event.pressed, game.pad, Runner.Kick.DROP_GOAL)

func conversion_hint(game) -> String:
	var control := "B" if game.pad >= 0 else "F"
	var instruction := "Opposition conversion" if cpu else "Conversion · Hold %s, release at centre" % control
	return "%s   ·   %ds" % [instruction, ceili(time_left)]

func tick(game, dt: float) -> StringName:
	if stage == Stage.IDLE: return &""
	elapsed += dt
	var outcome: StringName
	if stage in [Stage.RESTART_SET, Stage.RESTART_DROP, Stage.RESTART_AIR]:
		outcome = tick_restart(game, dt)
	else:
		outcome = tick_conversion(game, dt)
	if outcome != &"":
		stage = Stage.IDLE
		game.get_node("HUD/Sweep").hide()
		game.kick_arc.hide()
		game.landing_marker.hide()
	game.update_camera(1.0 - exp(-7.0 * dt))
	return outcome

func tick_restart(game, dt: float) -> StringName:
	match stage:
		Stage.RESTART_SET:
			prepare_restart(game, dt)
			if elapsed >= 0.8:
				var foot := kicker.to_global(Runner.kick_contact(Runner.Kick.DROP_GOAL))
				var from: Vector3 = game.ball.position
				var height: float = maxf(0, from.y - game.ball.RADII.y)
				drop_time = (sqrt(2.2 * 2.2 + 2.0 * game.GRAVITY * height) - 2.2) / game.GRAVITY + 0.025
				kicker.kick_support = kicker.to_global(Vector3(-0.15, 0.09, -0.10))
				game.ball.release((foot - from).slide(Vector3.UP) / drop_time + Vector3.DOWN * 2.2, 0.0)
				stage = Stage.RESTART_DROP
				elapsed = 0.0
		Stage.RESTART_DROP:
			var local := kicker.to_local(game.ball.position)
			var rebounding: bool = game.ball.landed and game.ball.linear_velocity.y > 0.0 and local.distance_to(Runner.kick_contact(Runner.Kick.DROP_GOAL)) < 0.55
			var stroke := 1.0 if rebounding else minf(0.97, elapsed / drop_time)
			kicker.pose(dt, Vector3.ZERO, 0, 0, 0, 0, 0)
			kicker.pose_drop_swing(stroke * Runner.SWING_CONTACT, local, local)
			if rebounding:
				# Aim for the receiver's hands on descent. Godot integrates velocity
				# before position, hence the extra half physics step of vertical lift.
				var target: Vector3 = game.player.to_global(Vector3(0, 1.12, -0.35))
				var launch: Vector3 = (target - game.ball.position) / RESTART_HANG
				launch.y += game.GRAVITY * (RESTART_HANG + dt) * 0.5
				game.ball.landed = false
				game.ball.release(launch, 0.0)
				game.ball.angular_velocity = -kicker.global_basis.x * 9.0
				game.pitch_audio.kick(game.ball.position, 0.75)
				game.possession.enter(game.Phase.KICK_CHASE)
				game.kick_kind = Runner.Kick.RESTART
				game.released_by = kicker
				stage = Stage.RESTART_AIR
				elapsed = 0.0
			elif elapsed > 0.85:
				# A knocked drop is retaken at halfway.
				game.ball.carry()
				stage = Stage.RESTART_SET
				elapsed = 0.0
		Stage.RESTART_AIR:
			kicker.pose(dt, Vector3.ZERO, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
			if elapsed < Runner.SWING_RECOVERY:
				kicker.pose_drop_swing(Runner.SWING_CONTACT + elapsed, Vector3.ZERO, Runner.kick_contact(Runner.Kick.DROP_GOAL))
			game.phase_time += dt
			game.landing_marker.track(game.ball, game.GRAVITY)
			var motion := Vector3.ZERO
			var playable: bool = game.ball.position.z >= 10.0
			if playable and game.sevens and not game.ball.landed:
				if game.sevens.attack == 0:
					game.move_carrier(dt, game.move_input())
				else:
					game.player.read_high_ball(game.ball, game.velocity, game.GRAVITY)
					if game.player.committed_to_jump(): game.move_carrier(dt, Vector2.ZERO)
				motion = game.velocity
			game.player.advance_catch_leap(dt)
			if game.ball.landed:
				# Cover a long or bouncing restart and approach the ball from behind
				# so the usual scoop can close around it.
				var to_ball: Vector3 = (game.ball.position - game.player.position).slide(Vector3.UP)
				if to_ball.length() > 0.33:
					var goal: Vector3 = game.player.global_position + to_ball
					game.player.look_at(goal)
					motion = to_ball.normalized() * minf(5.5, to_ball.length() * 5.0)
					game.move_on_pitch(motion * dt)
			game.player.pose(dt, motion, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
			game.track_carrier_colliders(dt)
			if playable and (game.resolve_high_catch(dt) or game.try_receive(dt)):
				return &"received"
	return &""

func tick_conversion(game, dt: float) -> StringName:
	if stage == Stage.CONVERSION_AIR:
		kicker.pose(dt, Vector3.ZERO, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0)
		if elapsed < Runner.SWING_RECOVERY:
			kicker.pose_drop_swing(Runner.SWING_CONTACT + elapsed, Vector3.ZERO, Runner.kick_contact(Runner.Kick.DROP_GOAL))
		var result := Pitch.judge_goal(last_ball, game.ball.position, game.ball.landed)
		last_ball = game.ball.position
		if result == Pitch.GoalFlight.OVER:
			game.play_whistle(game.START_WHISTLE)
			return &"converted"
		if result != Pitch.GoalFlight.IN_PLAY: return &"missed"
		return &""

	# Time the actual kick. A strike before the limit can still clear the
	# posts after expiry, but waiting to release or drop the ball cannot.
	time_left = maxf(0.0, time_left - dt)
	if time_left <= 0.0:
		game.rearm()
		return &"missed"
	if cpu and game.phase == game.Phase.CARRY:
		kicker.pose(dt, Vector3.ZERO, 0, 0, 0, 0, 0)
		kicker.prepare_kick(Runner.Kick.DROP_GOAL, smoothstep(0, 0.55, elapsed))
		game.hold_ball()
		if elapsed >= 0.9:
			var foot := kicker.to_global(Runner.kick_contact(Runner.Kick.DROP_GOAL))
			game.kick_plant_line = (Vector3(0, 0, -Pitch.HALF_LENGTH) - foot).slide(Vector3.UP).normalized().rotated(Vector3.UP, cpu_error)
			game.begin_drop_goal()
	else:
		game.update_pass(dt, Vector3.ZERO)
	if game.phase == game.Phase.KICK_CHASE:
		if not game.goal_pending: return &"missed"
		game.goal_pending = false
		last_ball = game.ball.position
		stage = Stage.CONVERSION_AIR
		elapsed = 0.0
	return &""
