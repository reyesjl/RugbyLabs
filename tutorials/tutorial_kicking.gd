extends RefCounted

const Pitch = preload("res://gameplay/field/pitch.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const Physics = preload("res://gameplay/field/training_physics.gd")
const Forward = preload("res://tutorials/set_piece_forward.gd")
const KICKING := 4
const GOAL_KICKING := 7
const SCRUM_HALF := Vector3(7.5, 0, 33.0)
const TEE := Vector3(-10.0, 0, -30.0)
const TOUCH_START := 23.0
const TOUCH_END := -Pitch.HALF_LENGTH
const TOUCH_WIDTH := 3.0
const POWER_TIME := 1.1
const ACCURACY_TIME := 1.2
const RUN_UP := 0.55
const SWING := 0.23
enum Stage { PASS, PUNT, AIM, POWER, ACCURACY, APPROACH, FLIGHT }

var stage := Stage.PASS
var fly_half: Runner
var scenery: Node3D
var arrow: Node3D
var last_ball := Vector3.ZERO
var yaw := 0.0
var elapsed := 0.0
var power := 0.0
var accuracy := 0.0
var punt_live := false

func time_limit(chapter: int) -> float:
	return 6.0 if chapter == KICKING else 999.0

func clock_running() -> bool:
	return not punt_live and stage not in [Stage.APPROACH, Stage.FLIGHT]

func retry_limit(_chapter: int) -> int:
	return 5

func setup(game) -> void:
	if is_instance_valid(scenery):
		scenery.get_parent().remove_child(scenery)
		scenery.queue_free()
	scenery = Node3D.new()
	game.course.add_child(scenery)
	elapsed = 0.0
	punt_live = false
	if game.tutorial.chapter == KICKING:
		stage = Stage.PASS
		game.player.position = SCRUM_HALF
		game.support.reset(game.player)
		fly_half = game.support.runner
		game.hold_ball()
		var strip := BoxMesh.new()
		strip.size = Vector3(TOUCH_WIDTH, 0.01, TOUCH_START - TOUCH_END)
		var red := StandardMaterial3D.new()
		red.albedo_color = Color("#d04838")
		strip.material = red
		Physics.mesh_piece(scenery, strip, Vector3(Pitch.HALF_WIDTH + TOUCH_WIDTH / 2, 0.012, (TOUCH_START + TOUCH_END) / 2))
		setup_ruck()
	else:
		stage = Stage.AIM
		yaw = 0.0
		power = 0.0
		accuracy = 0.0
		setup_tee()
		game.ball.position = TEE + Vector3.UP * 0.22
		game.ball.rotation = Vector3(deg_to_rad(-14), 0, 0)
		set_kicker_position(game, 0.0)
	game.player.reset_physics_interpolation()
	game.update_camera(1.0)

func setup_ruck() -> void:
	for at in [Vector3(0, 0, -1.7), Vector3(-0.42, 0, -0.95), Vector3(0.42, 0, -0.95), Vector3(0, 0, -2.45)]:
		var forward := Forward.new()
		forward.opponent = at.z < -2.0
		scenery.add_child(forward)
		forward.position = SCRUM_HALF + at
		forward.rotation.y = PI if forward.opponent else 0.0
		forward.play_pose(&"RuckBody" if at.z == -1.7 else &"RuckBind")

func setup_tee() -> void:
	var tee := CylinderMesh.new()
	tee.height = 0.08
	tee.top_radius = 0.085
	tee.bottom_radius = 0.13
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color("#e8a932")
	tee.material = rubber
	Physics.mesh_piece(scenery, tee, TEE + Vector3.UP * 0.04)
	arrow = Node3D.new()
	scenery.add_child(arrow)
	arrow.position = TEE
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color("#ffe17d")
	var line := BoxMesh.new()
	line.material = paint
	line.size = Vector3(0.10, 0.018, 3.0)
	Physics.mesh_piece(arrow, line, Vector3(0, 0.028, -2.0))
	var tip := BoxMesh.new()
	tip.size = Vector3(0.10, 0.018, 0.67)
	tip.material = paint
	for side in [-1, 1]:
		var wing := Physics.mesh_piece(arrow, tip, Vector3(side * 0.18, 0.028, -3.2))
		wing.rotation.y = side * 0.60

func set_kicker_position(game, approach: float) -> void:
	game.player.rotation.y = yaw
	var stance := Vector3(-0.18, 0, 0.34)
	var offset := (stance + Vector3(-0.6, 0, 1.8) * (1.0 - approach)).rotated(Vector3.UP, yaw)
	game.player.position = TEE + offset
	game.player.kick_support = game.player.to_global(Vector3(-0.15, 0.09, -0.10))

func input_event(game, event: InputEvent) -> void:
	if game.tutorial.chapter != GOAL_KICKING or not event.is_pressed(): return
	var press: bool = event is InputEventKey and not event.echo and event.physical_keycode == KEY_V
	if event is InputEventJoypadButton:
		press = event.device == game.pad and event.button_index == JOY_BUTTON_A
	if not press: return
	match stage:
		Stage.AIM:
			stage = Stage.POWER
			elapsed = 0.0
			game.show_power(0.01)
		Stage.POWER:
			power = clampf(elapsed / POWER_TIME, 0.0, 1.0)
			stage = Stage.ACCURACY
			elapsed = 0.0
			game.get_node("HUD/PowerBar").hide()
			var sweep: Control = game.get_node("HUD/Sweep")
			sweep.get_node("Window").anchor_left = 0.42
			sweep.get_node("Window").anchor_right = 0.58
			sweep.get_node("Cursor").position.x = sweep.size.x - 4.0
			sweep.show()
		Stage.ACCURACY:
			accuracy = 1.0 - 2.0 * clampf(elapsed / ACCURACY_TIME, 0.0, 1.0)
			stage = Stage.APPROACH
			elapsed = 0.0
			arrow.hide()
			game.get_node("HUD/Sweep").hide()

func tick(game, dt: float) -> void:
	if game.tutorial.chapter == KICKING:
		tick_punt(game)
		return
	elapsed += dt
	if stage in [Stage.AIM, Stage.POWER, Stage.ACCURACY]:
		game.player.pose(dt, Vector3.ZERO, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0)
	match stage:
		Stage.AIM:
			yaw = clampf(yaw - game.move_input().x * dt * 0.67, -1.0, 1.0)
			arrow.rotation.y = yaw
			set_kicker_position(game, 0.0)
		Stage.POWER:
			game.show_power(minf(1.0, elapsed / POWER_TIME))
			if elapsed > POWER_TIME + 0.16:
				game.tutorial.fail_attempt("Set power before the meter fills")
		Stage.ACCURACY:
			var sweep: Control = game.get_node("HUD/Sweep")
			sweep.get_node("Cursor").position.x = (sweep.size.x - 4.0) * maxf(0.0, 1.0 - elapsed / ACCURACY_TIME)
			if elapsed > ACCURACY_TIME:
				game.tutorial.fail_attempt("Stop the returning cursor at the centre")
		Stage.APPROACH:
			set_kicker_position(game, minf(elapsed / RUN_UP, 1.0))
			var speed := Vector3.FORWARD.rotated(Vector3.UP, yaw) * 3.4 if elapsed < RUN_UP else Vector3.ZERO
			game.player.pose(dt, speed, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0)
			if elapsed >= RUN_UP:
				var strike_at: Vector3 = game.player.to_local(game.ball.position)
				game.player.pose_drop_swing(minf((elapsed - RUN_UP) / SWING, 1.0) * Runner.SWING_CONTACT, strike_at, strike_at)
			if elapsed >= RUN_UP + SWING:
				var line := Vector3.FORWARD.rotated(Vector3.UP, yaw + accuracy * deg_to_rad(22))
				var travel := line * lerpf(8.0, 23.0, power) + Vector3.UP * lerpf(4.0, 12.0, power)
				last_ball = game.ball.position
				game.ball.release(travel, 0)
				game.ball.angular_velocity = -game.player.global_basis.x * 9.0
				game.pitch_audio.kick(last_ball, power)
				stage = Stage.FLIGHT
				elapsed = 0.0
				game.phase = game.Phase.KICK_CHASE
				game.kick_kind = Runner.Kick.DROP_GOAL
		Stage.FLIGHT:
			game.player.pose(dt, Vector3.ZERO, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0)
			if elapsed < Runner.SWING_RECOVERY:
				game.player.pose_drop_swing(Runner.SWING_CONTACT + elapsed, Vector3.ZERO, game.player.to_local(game.ball.position))
			judge_place_kick(game)
	game.update_camera(1.0 - exp(-7.0 * dt))

func tick_punt(game) -> void:
	var at: Vector3 = game.ball.position
	if stage == Stage.PASS:
		if game.player == fly_half and game.phase == game.Phase.SECURE and game.pass_side > 0:
			stage = Stage.PUNT
		elif game.phase == game.Phase.KICK_CHARGE or (game.phase == game.Phase.FLIGHT and game.pass_side < 0):
			game.tutorial.fail_attempt("Pass right to the fly-half first")
		elif game.phase == game.Phase.FLIGHT and game.ball.landed:
			game.tutorial.fail_attempt("The fly-half needs the pass to hand")
	elif stage == Stage.PUNT:
		if game.phase == game.Phase.KICK_CHASE and game.kick_kind == Runner.Kick.PUNT:
			punt_live = true
			if last_ball.x < Pitch.HALF_WIDTH and at.x >= Pitch.HALF_WIDTH:
				var crossing := last_ball.lerp(at, (Pitch.HALF_WIDTH - last_ball.x) / (at.x - last_ball.x))
				if crossing.z >= TOUCH_END and crossing.z <= TOUCH_START:
					game.tutorial.complete()
				else:
					game.tutorial.fail_attempt("Find the red section of touch farther upfield")
			elif at.z < TOUCH_END or at.x < -Pitch.HALF_WIDTH or (game.ball.landed and game.ball.linear_velocity.length() < 1.0):
				game.tutorial.fail_attempt("The punt missed the red touchline")
		elif punt_live:
			game.tutorial.fail_attempt("The punt must reach touch")
	last_ball = at

func judge_place_kick(game) -> void:
	var result := Pitch.judge_goal(last_ball, game.ball.position, game.ball.landed)
	last_ball = game.ball.position
	match result:
		Pitch.GoalFlight.OVER: game.tutorial.complete()
		Pitch.GoalFlight.WIDE_OR_LOW: game.tutorial.fail_attempt("The kick must clear the bar between the posts")
		Pitch.GoalFlight.SHORT: game.tutorial.fail_attempt("The kick fell short")

func hint(_game, pad: bool) -> String:
	var kick := "A" if pad else "V"
	match stage:
		Stage.PASS: return "Charge %s to yellow, then release to the fly-half on your right." % ("RT" if pad else "E")
		Stage.PUNT:
			if punt_live: return "Watch where the punt crosses the touchline."
			return "Hold %s, aim diagonally up and right, then release towards the red touchline." % kick
		Stage.AIM: return "Aim the arrow with %s. Press %s to start the gauge." % ["the left stick" if pad else "A/D or the arrows", kick]
		Stage.POWER: return "Press %s again near full power." % kick
		Stage.ACCURACY: return "Press %s as the returning cursor crosses the centre." % kick
		Stage.APPROACH: return "Watch the strike from the tee."
		Stage.FLIGHT: return "Watch the ball cross the goal line."
	return ""
