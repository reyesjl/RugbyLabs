extends RefCounted

const Runner = preload("res://gameplay/characters/player.gd")
const Pitch = preload("res://gameplay/field/pitch.gd")
enum Stage { IDLE, TRACK, HOLD, STRIKE, FOLLOW }
const READ_TIME := 0.22
const JOG_SPEED := 6.2
const ACCEL := 17.0
const HOME_WAIT := 8.0
const HOME_WALK_SPEED := 1.55
const HAND_REACH := 0.55
const CHIP_RANGE := 11.0
const STRIKE_TIME := 5.0 / 15.0
const SCOOP := &"TryStanding"

var stage := Stage.IDLE
var exchanges := 0
var coach: Node3D
var animator: AnimationPlayer
var rig: Skeleton3D
var left_palm: int
var right_palm: int
var boot: int
var clock := 0.0
var anchor: Vector3
var idle_seconds := 0.0
var walking_home := false
var catch_time := 0.0
var gathered: Vector3
var drop_from: Vector3
var catch_clip: StringName
var catch_side: StringName
var return_clip: StringName
var pursuit_deadline := 0.0
var travel_speed := 0.0
var stride_phase := 0.0
var gait: StringName = &"ClassicWalk"
var leg_tracks := {}
var roll_direction := Vector3.ZERO

func _init(model: Node3D) -> void:
	coach = model
	animator = coach.get_node("AnimationPlayer")
	rig = Runner.CharacterMotion.skeleton_of(coach)
	left_palm = rig.find_bone("index_01_l")
	right_palm = rig.find_bone("index_01_r")
	boot = rig.find_bone("ball_r")
	anchor = coach.position
	for clip: StringName in [&"ClassicWalk", &"ClassicJog"]:
		var anim := animator.get_animation(clip)
		var tracks := {}
		for joint in ["thigh_l", "calf_l", "foot_l", "ball_l", "thigh_r", "calf_r", "foot_r", "ball_r"]:
			var index := Runner.CharacterMotion.bone_track(anim, joint, Animation.TYPE_ROTATION_3D)
			if index >= 0: tracks[rig.find_bone(joint)] = index
		leg_tracks[clip] = tracks

func reset() -> void:
	# Keep discovery and story progress until this practice visit ends.
	idle_seconds = 0.0
	if stage != Stage.IDLE or walking_home: idle()

func idle() -> void:
	stage = Stage.IDLE
	idle_seconds = 0.0
	walking_home = false
	travel_speed = 0.0
	animator.play(&"Coach/Stand", 0.15)

func return_home_if_idle(dt: float, occupied: bool) -> void:
	if stage != Stage.IDLE: return
	if occupied:
		idle_seconds = 0.0
		if walking_home: idle()
		return
	if coach.position.is_equal_approx(anchor): return
	idle_seconds += dt
	if idle_seconds < HOME_WAIT: return
	walking_home = true
	approach(anchor, anchor, 0.0, dt, HOME_WALK_SPEED)
	if coach.position.distance_to(anchor) <= 0.02:
		coach.position = anchor
		idle()
	else: locomotion_pose()

func receive_kick(game, rollout: Vector3) -> void:
	if game.course.coach_move and game.course.coach_move.is_running(): return
	var start: Vector3 = game.ball.position.slide(Vector3.UP)
	var flat: Vector3 = game.ball.linear_velocity.slide(Vector3.UP)
	roll_direction = flat.normalized()
	if (coach.position - start).dot(roll_direction) <= 0.0: return
	# A wider miss still reads as a kick to him from further away. A genuine
	# running intercept can take him beyond this loose-ball recovery radius.
	var recovery_radius := clampf(3.0 + 0.20 * start.distance_to(coach.position), 3.0, 9.0)
	var spot: Vector3
	var arrival: float
	if game.kick_kind == Runner.Kick.GRUBBER:
		var travel := rollout.slide(Vector3.UP) - start
		if travel.length_squared() < 0.01: return
		spot = Geometry3D.get_closest_point_to_segment(coach.position, start, start + travel * 1.35)
		# Estimate time along the rolling path, including grass drag.
		var fraction := clampf(start.distance_to(spot) * game.ball.roll_drag() / maxf(flat.length(), 0.1), 0.0, 0.92)
		arrival = -log(1.0 - fraction) / game.ball.roll_drag()
	elif game.kick_kind in [Runner.Kick.PUNT, Runner.Kick.CHIP]:
		arrival = game.time_to_catch_height()
		if arrival < 0.0: arrival = game.LandingMarker.time_to_turf(game.ball.position, game.ball.linear_velocity, game.GRAVITY)
		spot = meeting_spot(game, arrival)
	else:
		return
	var distance := coach.position.distance_to(spot)
	if distance > maxf(recovery_radius, running_reach(arrival - READ_TIME) + HAND_REACH): return
	pursuit_deadline = arrival + 3.5
	walking_home = false
	stage = Stage.TRACK
	travel_speed = 0.0
	clock = 0.0
	catch_side = &"CatchLeft" if coach.to_local(spot).x < 0 else &"CatchRight"
	catch_clip = catch_side

func running_reach(seconds: float, speed := 0.0) -> float:
	var t := maxf(seconds, 0.0)
	var accelerating := minf(t, maxf(JOG_SPEED - speed, 0.0) / ACCEL)
	return speed * accelerating + 0.5 * ACCEL * accelerating * accelerating + JOG_SPEED * (t - accelerating)

func meeting_spot(game, t: float) -> Vector3:
	var flat: Vector3 = game.ball.linear_velocity.slide(Vector3.UP)
	return game.ball.position.slide(Vector3.UP) + flat * t + flat.normalized() * 0.45

func turn_toward(point: Vector3, dt: float) -> void:
	var offset := point - coach.position
	if offset.slide(Vector3.UP).length_squared() > 0.01:
		coach.rotation.y = rotate_toward(coach.rotation.y, atan2(offset.x, offset.z), 5.5 * dt)

func sample_pose(clip: StringName, time: float) -> void:
	if animator.assigned_animation != clip: animator.play(clip)
	animator.pause()
	animator.seek(time, true)

func hands() -> Vector3:
	return rig.to_global(rig.get_bone_global_pose(left_palm).origin.lerp(rig.get_bone_global_pose(right_palm).origin, 0.5))

func approach(spot: Vector3, ball_at: Vector3, time_left: float, dt: float, speed_limit := JOG_SPEED) -> void:
	var offset := spot - coach.position
	var distance := offset.length()
	var desired := minf(speed_limit, distance / maxf(time_left - 0.35, 0.12))
	desired = minf(desired, sqrt(2.0 * ACCEL * distance))
	travel_speed = move_toward(travel_speed, desired, ACCEL * dt)
	var before := coach.position
	coach.position = Pitch.constrain_carrier(before, offset.limit_length(travel_speed * dt))
	var step := coach.position.distance_to(before)
	travel_speed = step / dt
	var facing := (ball_at - coach.position).slide(Vector3.UP).normalized()
	var running := smoothstep(0.45, 2.5, distance) * smoothstep(0.3, 0.8, time_left)
	turn_toward(coach.position + facing.lerp(offset.normalized(), running), dt)
	if travel_speed > 3.0: gait = &"ClassicJog"
	elif travel_speed < 2.3: gait = &"ClassicWalk"
	var stride := 2.5 if gait == &"ClassicJog" else 1.45
	stride_phase = fposmod(stride_phase + step / stride, 1.0)

func locomotion_pose() -> void:
	if travel_speed > 0.10:
		sample_pose(gait, animator.get_animation(gait).length * stride_phase)
	elif animator.current_animation != &"Coach/Stand":
		animator.play(&"Coach/Stand", 0.12)

func reach_pose() -> void:
	sample_pose(catch_clip, catch_time)
	# The side catches only key the upper body. Keep the moving feet on the
	# same stride phase, fading into the authored crouch on a low gather.
	var weight := smoothstep(0.04, 0.85, travel_speed)
	if catch_clip == SCOOP: weight *= 0.65
	if weight <= 0.0: return
	var anim := animator.get_animation(gait)
	var tracks: Dictionary = leg_tracks[gait]
	for bone: int in tracks:
		var rotation := anim.rotation_track_interpolate(tracks[bone], anim.length * stride_phase)
		rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone).slerp(rotation, weight))

# Run before the player's pickup check so either participant can reach the live ball.
func track(game, dt: float) -> void:
	if stage != Stage.TRACK: return
	if game.phase != game.Phase.KICK_CHASE or game.released_by != game.player or game.ball.freeze or game.course.sideline.passed_coach:
		idle()
		return
	clock += dt
	if clock < READ_TIME: return
	var ball_at: Vector3 = game.ball.position
	if game.kick_kind == Runner.Kick.GRUBBER or game.ball.landed:
		if not track_grubber(game.ball, dt): return
	else:
		var t: float = game.time_to_catch_height()
		approach(meeting_spot(game, maxf(t, 0.0)), ball_at, maxf(t, 0.0), dt)
		if t > Runner.CATCH_CONTACT:
			locomotion_pose()
			return
		catch_time = clampf(Runner.CATCH_CONTACT - t, 0.0, Runner.CATCH_CONTACT)
		reach_pose()
		if game.ball.linear_velocity.y >= 0.0 or ball_at.distance_to(hands()) > HAND_REACH: return
	if coach.to_local(ball_at).z < 0.12: return
	stage = Stage.HOLD
	clock = 0.0
	exchanges += 1
	gathered = ball_at
	game.ball.carry()
	game.landing_marker.hide()
	game.clear_incoming_pass()
	game.released_by = null
	game.kick_chaser = null
	game.possession.enter(game.Phase.COACH_PUNT)
	game.course.sideline.exchange_caught(exchanges)

func track_grubber(ball: Runner.Ball, dt: float) -> bool:
	# Re-read the roll after each bounce. A kicker can still beat the coach to it.
	var at := ball.position.slide(Vector3.UP)
	var flat := ball.linear_velocity.slide(Vector3.UP)
	var speed := flat.length()
	if speed > 0.4: roll_direction = flat / speed
	var drag := ball.roll_drag()
	var spot := at
	var until_reach := 0.0
	# Find the earliest point he can reach. Recompute from the live velocity
	# so a slowing roll, a pop-up, or a sideways bounce changes his route.
	var stand_off := roll_direction if speed > 0.8 else at.direction_to(coach.position)
	for sample in range(1, 25):
		until_reach = sample * 0.10
		var future := at + flat * ((1.0 - exp(-drag * until_reach)) / drag)
		spot = future + stand_off * 0.55
		var reach := running_reach(until_reach, travel_speed)
		if coach.position.distance_to(spot) <= reach + 0.20: break
	if clock > pursuit_deadline:
		idle()
		return false
	approach(spot, ball.position, until_reach, dt)
	if until_reach > Runner.CATCH_CONTACT:
		locomotion_pose()
		return false
	catch_clip = catch_side if ball.position.y >= 0.85 else SCOOP
	var contact := Runner.try_contact_time(SCOOP) if catch_clip == SCOOP else Runner.CATCH_CONTACT
	catch_time = clampf(contact - maxf(0.0, until_reach - 0.10), 0.0, contact)
	reach_pose()
	return ball.landed and ball.position.distance_to(hands()) <= 0.44

func hold_and_punt(game, dt: float) -> void:
	clock += dt
	turn_toward(game.player.position, dt)
	if stage == Stage.HOLD:
		var hold := 1.25 if exchanges == 3 else (0.67 if exchanges == 1 else 0.42)
		if catch_clip == SCOOP:
			# Reverse the two-handed grounding pose to lift the ball from the turf.
			sample_pose(SCOOP, lerpf(catch_time, 0.0, smoothstep(0.0, 0.38, clock)))
		else:
			sample_pose(catch_clip, lerpf(catch_time, Runner.CATCH_CONTACT + 0.10, smoothstep(0.0, 0.23, clock)))
		game.ball.position = gathered.lerp(hands(), smoothstep(0.0, 0.16, clock))
		if clock < hold: return
		return_clip = &"Chip" if coach.position.distance_to(game.player.position) <= CHIP_RANGE else &"Punt"
		drop_from = game.ball.position
		clock = 0.0
		stage = Stage.STRIKE
	# The forward step follows the kicking animation's plant.
	var stride := coach.basis.z * minf(dt, coach.position.distance_to(game.player.position) * 0.12)
	coach.position = Pitch.constrain_carrier(coach.position, stride)
	sample_pose(return_clip, minf(clock, STRIKE_TIME))
	var foot := rig.to_global(rig.get_bone_global_pose(boot).origin) + coach.basis.z * 0.10
	# The contact bone is on the sole. Keep the centre of the oval above the turf.
	foot.y = maxf(foot.y, coach.position.y + game.ball.RADII.y + 0.05)
	game.ball.position = drop_from.lerp(foot, pow(minf(clock / STRIKE_TIME, 1.0), 1.6))
	if clock < STRIKE_TIME: return
	var target: Vector3 = game.player.to_global(Vector3(0, 1.25, -0.38))
	var flight := clampf(0.8 + foot.distance_to(target) / 23.0, 0.9, 2.5)
	if return_clip == &"Chip": flight = clampf(0.95 + foot.distance_to(target) / 24.0, 1.0, 1.5)
	target = Pitch.constrain_carrier(target, game.velocity.slide(Vector3.UP) * flight, game.course.open_freeplay())
	var launch: Vector3 = (target - foot) / flight + Vector3.UP * game.GRAVITY * flight * 0.5
	var chip := return_clip == &"Chip"
	game.ball.release(launch, 0.0, game.ball.TurfResponse.LOFTED if chip else game.ball.TurfResponse.NORMAL)
	game.ball.angular_velocity = coach.basis.x * 10.0 if chip else game.ball.global_basis.y * 18.0
	game.pitch_audio.kick(foot, 0.45)
	game.course.sideline.exchange_returned(exchanges)
	game.landing_marker.track(game.ball, game.GRAVITY)
	game.possession.enter(game.Phase.KICK_CHASE)
	game.kick_kind = Runner.Kick.CHIP if chip else Runner.Kick.PUNT
	game.kick_chaser = game.player
	game.goal_pending = false
	stage = Stage.FOLLOW
	clock = 0.0
	animator.play(return_clip)
	animator.seek(STRIKE_TIME, true)

func finish_swing(dt: float) -> void:
	clock += dt
	if clock >= animator.get_animation(return_clip).length - STRIKE_TIME: idle()
