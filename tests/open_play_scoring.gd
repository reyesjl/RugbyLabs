extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const Pitch = preload("res://gameplay/field/pitch.gd")
const DT := 1.0 / 60.0
var game: Drill
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true

func run() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	game.enter_pitch()
	game.set_physics_process(false)
	game.set_process_input(false)
	game.set_process_unhandled_input(false)
	game.pad = 8
	check(Pitch.in_attacking_in_goal(Vector3(34.9, 0, -50)), "Try line belongs to in-goal")
	check(not Pitch.in_attacking_in_goal(Vector3(35, 0, -52)), "Touch-in-goal counted")
	check(not Pitch.in_attacking_in_goal(Vector3(0, 0, -60)), "Dead-ball line counted")
	check(not Pitch.in_attacking_in_goal(Vector3(0, 0, 52)), "Own end counted")
	check_plant_and_reach()
	for big in [false, true]:
		for side: int in [-1, 1]:
			await check_dive_aim(side, big)
			if not big: await check_dive_aim(side, false, true)
	for motion in [Vector3.RIGHT, Vector3.BACK, Vector3.ZERO]:
		for z in [-50.0, -54.0]:
			game.reset_drill()
			game.player.position = Vector3(-12, 0, z)
			game.velocity = motion * 3.5
			button(JOY_BUTTON_RIGHT_SHOULDER, true)
			check(game.can_start_try(true), "In-goal finish lost to steering or RB")
			button(JOY_BUTTON_A, true)
			check(game.phase == Drill.Phase.TRY_READY, "A selected a punt in-goal")
			button(JOY_BUTTON_A, false)
			button(JOY_BUTTON_RIGHT_SHOULDER, false)
			if z == -54.0:
				for tick in 44:
					if game.phase == Drill.Phase.GROUNDING: game.update_grounding(DT)
				check(game.try_scored and "+5" in game.last_play_result, "In-goal placement failed")
	check_drop_difficulty()
	for hold in [0.25, 0.02, 0.50, 0.75]:
		await drop_goal(hold)
	await drop_goal(0.25, 5.0)
	await drop_goal(0.25, 0.0, 12.0)
	for case in [[-50.3, 0.0, false, true], [-51.0, 0.0, true, true], [-48.9, 4.2, false, true],
			[-47.2, 6.7, true, true], [-44.1, 4.2, true, false]]:
		await finish(case[0], case[1], case[2], case[3])
	await finish(-46.5, 5.5, true, true, true)
	await finish(-44.5, 5.5, true, true, true)
	for case in [[-20.0, false], [-48.8, false], [-48.8, true]]:
		await loose_dive(case[0], case[1])
	game.reset_drill()
	game.player.position.z = -46.0
	game.velocity = Vector3.FORWARD * 6.0
	aim_stick(Vector2.RIGHT)
	button(JOY_BUTTON_A, true)
	check(game.phase == Drill.Phase.TRY_READY, "Corner aim selected a punt while the runner was closing on the line")
	button(JOY_BUTTON_A, false)
	aim_stick(Vector2.ZERO)
	for motion in [Vector3.RIGHT, Vector3.BACK, Vector3.FORWARD]:
		game.reset_drill()
		game.player.position.z = -46
		game.velocity = motion * 5.0
		if motion == Vector3.FORWARD:
			button(JOY_BUTTON_RIGHT_SHOULDER, true)
		button(JOY_BUTTON_A, true)
		check(game.phase == Drill.Phase.KICK_CHARGE and game.kick_kind == Runner.Kick.PUNT, "Lost near-line punt")
		button(JOY_BUTTON_RIGHT_SHOULDER, false)
		button(JOY_BUTTON_A, false)
	await create_timer(0.5).timeout
	quit(1 if failed else 0)

func button(index: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = game.pad
	event.button_index = index
	event.pressed = down
	game._unhandled_input(event)

func aim_stick(direction: Vector2) -> void:
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var event := InputEventJoypadMotion.new()
		event.device = game.pad
		event.axis = axis
		event.axis_value = direction.x if axis == JOY_AXIS_LEFT_X else direction.y
		Input.parse_input_event(event)
	Input.flush_buffered_events()

func check_plant_and_reach() -> void:
	# Opposite reaches on the same takeoff must change the grounding hand, not the flight path.
	var finishes: Array[Vector3] = []
	var roots: Array[Vector3] = []
	for side: int in [-1, 1]:
		game.reset_drill(Vector3(0, 0, -46))
		game.velocity = Vector3.FORWARD * 4.0
		aim_stick(Vector2.ZERO)
		button(JOY_BUTTON_A, true)
		aim_stick(Vector2(0.25, 0.0))
		for tick in 12: game.update_grounding(DT)
		check(game.try_plant_sample > 0.0 and game.try_aim.x > 0.01 and game.try_aim.x < 0.20, "A small tilt should bend the moving stride only slightly")
		button(JOY_BUTTON_A, false)
		var locked := game.try_aim
		aim_stick(Vector2(side, 0))
		var grip := game.player.ball_socket.position
		game.update_grounding(DT)
		check(game.player.ball_socket.position.distance_to(grip) < 0.04, "Carried ball jumped hands on takeoff")
		for tick in 24: game.update_grounding(DT)
		check(game.try_aim.is_equal_approx(locked), "Late reach steered the airborne body")
		roots.append(game.player.position)
		finishes.append(game.ball.position - game.player.position)
	check(roots[0].distance_to(roots[1]) < 0.005 and finishes[1].x > finishes[0].x + 0.035, "Shoulder reach should move the carried ball toward the requested side")
	aim_stick(Vector2.ZERO)

func check_dive_aim(side: int, big: bool, shallow := false) -> void:
	game.reset_drill()
	game.player.position = Vector3(8, 0, -46.0 if shallow else -49.0)
	game.velocity = Vector3.FORWARD * 4.2
	aim_stick(Vector2.UP)
	button(JOY_BUTTON_A, true)
	var stick := Vector2(side * (0.38 if shallow else 1.0), -1).normalized()
	var initial_x := game.player.position.x
	aim_stick(stick)
	for tick in (ceili(Drill.BIG_DIVE_HOLD / DT) if big else 15):
		await physics_frame
		game._physics_process(DT)
	check((game.player.position.x - initial_x) * side > 0.03, "Runner did not bend the last grounded stride")
	if side < 0: aim_stick(Vector2.ZERO)
	button(JOY_BUTTON_A, false)
	var start := game.player.position
	check(game.try_clip == (&"TryBigDive" if big else &"TryDive" if shallow else &"TryReachDive"), "Aimed dive selected the wrong finish")
	aim_stick(Vector2(-side, 0))
	for tick in 14:
		game._physics_process(DT)
	var expected := Vector3(stick.x, 0, stick.y)
	var direction := start.direction_to(game.player.position)
	check(game.diving and direction.dot(expected) > 0.98, "Dive ignored the last grounded stick aim: actual %s wanted %s" % [direction, expected])
	var runner := game.player
	var body_line := runner.joint_position(runner.head) - runner.joint_position(runner.pelvis)
	var facing := (runner.skeleton.global_basis * body_line).slide(Vector3.UP).normalized()
	check(facing.dot(expected) > 0.90, "Diver faced away from the landing during the shoulder reach: %s, aim %s, clip %s" % [facing, expected, game.try_clip])
	if not shallow:
		for tick in 65: game._physics_process(DT)
		check(game.try_scored, "Aimed scoring dive did not ground the ball in-goal")
	aim_stick(Vector2.ZERO)

func loose_dive(z: float, miss: bool) -> void:
	game.reset_drill(Vector3(8, 0, z))
	game.phase = Drill.Phase.KICK_CHASE
	game.phase_time = 1.0
	game.kick_kind = Runner.Kick.GRUBBER
	game.ball.position = game.player.position + Vector3(0, 0.10, -2.1)
	game.ball.release(Vector3.ZERO, 0)
	game.ball.landed = true
	var fine_adjustment := z == -20.0 and not miss
	aim_stick(Vector2(0.23, 0) if fine_adjustment else Vector2.UP)
	button(JOY_BUTTON_A, true)
	button(JOY_BUTTON_A, false)
	if fine_adjustment:
		check(game.try_aim.dot(Vector3.FORWARD) > 0.96, "Small tilt replaced the loose-ball lead")
		aim_stick(Vector2.UP)
	check(game.phase == Drill.Phase.LOOSE_DIVE and not game.ball.freeze, "Loose dive claimed possession at takeoff")
	if miss: game.ball.linear_velocity = Vector3.RIGHT * 5.0
	var caught := false
	var recovered := false
	var slides := 0
	for tick in 330:
		await physics_frame
		var first_voice := game.pitch_audio.next_voice
		game._physics_process(DT)
		slides += new_slide_sounds(first_voice)
		caught = caught or game.ball.freeze
		if game.phase not in [Drill.Phase.LOOSE_DIVE, Drill.Phase.GROUNDING]:
			recovered = true
			break
	check(recovered and caught != miss and game.try_scored == (not miss and z < -45), "Incorrect loose-dive catch, miss or grounding")
	check(slides == 1, "Loose-ball dive should sound once whether caught or missed")
	check(game.phase == (Drill.Phase.KICK_CHASE if miss else Drill.Phase.TRY_LOOSE if game.try_scored else Drill.Phase.CARRY), "Loose dive did not return to the correct possession")
	aim_stick(Vector2.ZERO)

func new_slide_sounds(first_voice: int) -> int:
	var audio := game.pitch_audio
	var count := 0
	while first_voice != audio.next_voice:
		if audio.equipment[first_voice].stream == audio.TRY_SLIDE: count += 1
		first_voice = (first_voice + 1) % audio.equipment.size()
	return count

func check_drop_difficulty() -> void:
	var periods: Array[float] = []
	var bands: Array[float] = []
	for setup in [[0.0, 0.0], [0.0, 7.4], [PI/2, 0.0], [PI/2, 7.4]]:
		game.reset_drill()
		game.player.position = Vector3(0, 0, -20)
		game.player.rotation.y = setup[0]
		game.velocity = -game.player.basis.z * float(setup[1])
		button(JOY_BUTTON_B, true)
		periods.append(game.drop_sweep_period())
		var band: ColorRect = game.get_node("HUD/Sweep/Window")
		bands.append(band.anchor_right - band.anchor_left)
		game.charge_started_usec -= roundi(0.25 * game.drop_sweep_period() * 1e6)
		game.sample_kick()
		check(absf(game.sweep) < 0.03, "Centred release lost to setup error")
		game.velocity = Vector3.ZERO
		game.player.rotation.y = 0.0
		game.sample_kick()
		check(absf(game.sweep) < 0.04, "Changing stance teleported the cursor")
	print("Sweep periods ", periods, ", scoring bands ", bands)
	check(periods[0] > periods[1] and periods[0] > periods[2] and periods[2] > periods[3], "Speed or angle penalty missing")
	check(bands[0] > bands[1] and bands[0] > bands[2] and bands[2] > bands[3], "Accuracy window did not narrow")

func drop_goal(cycle: float, speed := 0.0, z := -20.0) -> void:
	game.reset_drill()
	game.player.position = Vector3(8, 0, z)
	game.velocity = Vector3.FORWARD * speed
	game.update_pass(DT, Vector3.ZERO)
	button(JOY_BUTTON_B, true)
	game.charge_started_usec -= roundi(cycle * game.drop_sweep_period() * 1e6)
	game.update_pass(DT, Vector3.ZERO)
	check(game.get_node("HUD/Sweep").visible, "Missing sweep")
	if game.held_time >= 0.15:
		var runner := game.player
		var shoulders := runner.global_basis.inverse() * runner.skeleton.global_basis * (runner.joint_position(runner.right_arm[0]) - runner.joint_position(runner.left_arm[0]))
		check(absf(rad_to_deg(atan2(-shoulders.z, shoulders.x)) + 45.0) < 4.0, "Drop setup did not open toward the right boot")
		for arm in [runner.right_arm, runner.left_arm]:
			var palm := runner.joint_position(arm[2]).lerp(runner.joint_position(arm[3]), 0.73)
			var radius := game.ball.to_local(runner.skeleton.to_global(palm)) / game.ball.RADII
			check(absf(radius.length() - 1.0) < 0.3, "Setup hand lost the ball")
	button(JOY_BUTTON_B, false)
	var bounced := false
	var struck := false
	var backswing := 0.0
	var follow_height := 0.0
	var instep_gap := INF
	var leg := game.player.legs[0]
	var toes := game.player.skeleton.get_bone_children(leg[2])[0]
	for tick in 240:
		await physics_frame
		game.move_on_pitch(game.velocity * DT)
		bounced = bounced or (game.phase == Drill.Phase.DROP_BOUNCE and game.ball.landed)
		var dropping := game.phase == Drill.Phase.DROP_BOUNCE
		game.update_pass(DT, game.velocity)
		var ankle := game.player.skeleton.to_global(game.player.joint_position(leg[2]))
		if dropping and game.phase == Drill.Phase.DROP_BOUNCE:
			backswing = maxf(backswing, game.player.to_local(ankle).z)
		elif dropping and game.phase == Drill.Phase.KICK_CHASE:
			var toe := game.player.skeleton.to_global(game.player.joint_position(toes))
			instep_gap = (ankle + ankle.direction_to(toe) * 0.13).distance_to(game.ball.position)
			var runner := game.player
			var gaze := runner.skeleton.global_basis * runner.skeleton.get_bone_global_pose(runner.head).basis * runner.head_rest_forward
			var eyes := runner.skeleton.to_global(runner.joint_position(runner.head))
			check(gaze.normalized().dot(eyes.direction_to(game.ball.position)) > 0.85, "Head lifted or turned away at contact")
		elif game.phase == Drill.Phase.KICK_CHASE and game.phase_time < 0.4:
			follow_height = maxf(follow_height, ankle.y)
		struck = struck or game.goal_pending
	check(backswing > 0.4 and follow_height > 0.52 and instep_gap < 0.14, "Swing missed its backswing, follow-through or instep contact: %s" % str([backswing, follow_height, instep_gap]))
	var result: String = game.last_play_result
	var centered := is_equal_approx(cycle, 0.25) or is_equal_approx(cycle, 0.75)
	print("Drop goal at cycle ", cycle, ": ", result, ", bounced ", bounced, " struck ", struck)
	check(bounced and struck and ("+3" in result) == (centered and z < 0.0) and result != "", "Drop goal timing or rebound failed")

func finish(z: float, speed: float, dive: bool, should_score: bool, big := false) -> void:
	game.reset_drill()
	game.player.position = Vector3(-13, 0, z)
	game.velocity = Vector3.FORWARD * speed
	game.update_pass(DT, game.velocity)
	var carry := game.player.ball_socket.position
	button(JOY_BUTTON_A, true)
	check(carry.distance_to(game.player.ball_socket.position) > 0.0005, "Button-down did not change the carry pose")
	check(game.phase == Drill.Phase.TRY_READY, "A did not select a finish")
	var load_start := game.try_load
	for tick in (ceili(Drill.BIG_DIVE_HOLD / DT) if big else 18 if dive else 3):
		await physics_frame
		game._physics_process(DT)
		if tick == 2:
			check(game.try_load > load_start and game.get_node("HUD/PowerBar").visible, "Finish had no visible preparation on button-down")
	if big:
		check(game.phase == Drill.Phase.GROUNDING and game.diving, "Full hold did not launch the big dive")
	elif dive:
		check(game.phase == Drill.Phase.TRY_READY, "Short dive should launch on release")
	button(JOY_BUTTON_A, false)
	check(game.phase == Drill.Phase.GROUNDING and game.diving == dive and not game.get_node("HUD/PowerBar").visible, "Wrong finish or charge bar stayed visible")
	var low := 20.0
	var peak_boot_clearance := 0.0
	var slide_ticks := 0
	var slides := 0
	var recovered := false
	for tick in 260:
		await physics_frame
		if game.phase != Drill.Phase.GROUNDING: break
		var first_voice := game.pitch_audio.next_voice
		game.update_grounding(DT)
		var sounds := new_slide_sounds(first_voice)
		if sounds > 0:
			check(absf(game.phase_time - Runner.try_contact_time(game.try_clip)) < 0.08, "Slide sound missed the turf-contact pose")
		slides += sounds
		low = minf(low, game.ball.position.y)
		recovered = recovered or game.try_recovery != null
		var expected := &"TryRunning" if speed >= 1.6 else &"TryStanding"
		if big: expected = &"TryLongDive" if z > -45 else &"TryBigDive"
		elif dive: expected = &"TryLeftDive" if z == -47.2 else &"TryDive"
		check(game.try_clip == expected, "Wrong Rugby 08 try finish for entry speed")
		var runner := game.player
		var clip := runner.action_clips[expected]
		if game.phase == Drill.Phase.GROUNDING and game.phase_time > 0.15 and game.phase_time < clip.length - 0.15:
			var leg := runner.legs[0]
			var knee_path := NodePath("Armature/Skeleton3D:" + str(runner.skeleton.get_bone_name(leg[1])))
			var track := clip.find_track(knee_path, Animation.TYPE_ROTATION_3D)
			var actual := runner.skeleton.get_bone_pose_rotation(leg[1])
			check(track >= 0 and actual.angle_to(clip.rotation_track_interpolate(track, game.phase_time)) < 0.01, "Finish lost the source knee pose")
		if dive and game.phase == Drill.Phase.GROUNDING and game.phase_time < clip.length:
			var sk := runner.skeleton
			var right := sk.to_global(runner.joint_position(runner.legs[0][2])).y
			var left := sk.to_global(runner.joint_position(runner.legs[1][2])).y
			peak_boot_clearance = maxf(peak_boot_clearance, minf(right, left))
			if game.phase_time >= Runner.try_contact_time(expected) and game.velocity.length() > 0.35:
				slide_ticks += 1
				check(sk.to_global(runner.joint_position(runner.head)).y > 0.23, "Head hit the pitch on landing")
	check(slides == int(dive), "A scoring dive should sound once and a placement should have no slide")
	if dive:
		check(recovered and game.player.skeleton.to_global(game.player.joint_position(game.player.pelvis)).y > 0.70, "Scoring dive did not recover to standing")
		check(peak_boot_clearance > 0.30 and slide_ticks >= 7, "Jump or moving slide was missing")
	print("Finish from ", z, " pace ", speed, " dive ", dive, " ball low ", low, " scored ", game.try_scored, " hips moved ", absf(game.player.position.z-z))
	check(game.try_scored == should_score, "Incorrect grounding result")
	check(low > 0.06 and low < 0.115, "Ball did not meet the turf in hand")

	if should_score:
		check(game.phase == Drill.Phase.TRY_LOOSE and not game.ball.freeze, "Scored ball was locked after recovery")
		# Approach the spot from upfield as a runner can after sliding past it.
		game.player.position = game.ball.position.slide(Vector3.UP) + Vector3.BACK * 0.42
		game.player.rotation.y = 0.0
		for tick in 95:
			await physics_frame
			game._physics_process(DT)
			if game.phase == Drill.Phase.CARRY: break
		check(game.phase == Drill.Phase.CARRY and game.ball.freeze, "Scored ball could not be regathered")
		check("+5" in game.last_play_result, "Regather cleared the try result")
