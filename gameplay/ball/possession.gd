extends RefCounted

const Runner = preload("res://gameplay/characters/player.gd")
const Ball = preload("res://gameplay/ball/rugby_ball.gd")
enum Phase { CARRY, GATHER, THROW, FLIGHT, KICK_CHARGE, KICK_DROP_BALL, KICK_CHASE, SECURE, DROP_BOUNCE, TRY_READY, GROUNDING, TRY_LOOSE, KICK_SET, RECALL, TACKLED, DEFENDER_GATHER, COACH_PUNT, LOOSE_DIVE }

const SECURE_TIME := 0.22
const QUICK_CATCH_TIME := 0.10

var ball: Ball
var kick_kind := Runner.Kick.CHIP
var loose_dive_from := Phase.FLIGHT
var phase := Phase.CARRY
var elapsed := 0.0
var released_by: Runner
var caught_at := Transform3D.IDENTITY
var scoop_side := 0
var pickup_dip := 0.0
var recall_start := Transform3D.IDENTITY
var recall_duration := 0.0

func _init(match_ball: Ball) -> void:
	ball = match_ball

func enter(next: Phase, start_time := 0.0) -> void:
	phase = next
	elapsed = start_time

func carrying_into_contact() -> bool:
	return phase in [Phase.CARRY, Phase.GATHER, Phase.THROW, Phase.KICK_CHARGE, Phase.KICK_SET, Phase.SECURE, Phase.TRY_READY]

func contestable_flight() -> bool:
	return phase in [Phase.FLIGHT, Phase.TRY_LOOSE] or (phase == Phase.KICK_CHASE and kick_kind != Runner.Kick.DROP_GOAL)

func accepts_preload(player: Runner, incoming: Runner, deadline: float) -> bool:
	if not incoming: return false
	if phase == Phase.FLIGHT: return not ball.landed and elapsed <= deadline
	return phase == Phase.SECURE and player == incoming

func chasing_open_kick() -> bool:
	return kick_kind != Runner.Kick.DROP_GOAL and (phase == Phase.KICK_CHASE or (phase == Phase.LOOSE_DIVE and loose_dive_from == Phase.KICK_CHASE))

func hold(player: Runner) -> void:
	ball.global_position = player.ball_socket.global_position
	ball.quaternion = player.ball_socket.global_basis.get_rotation_quaternion()

func begin_recall(player: Runner) -> void:
	recall_start = ball.global_transform
	var distance := recall_start.origin.distance_to(player.ball_socket.global_position)
	recall_duration = clampf(0.16 + distance / 45.0, 0.18, 0.85)
	ball.carry()
	enter(Phase.RECALL)

func advance_recall(player: Runner, dt: float, movement: Vector3) -> bool:
	var t := clampf(elapsed / recall_duration, 0.0, 1.0)
	var grip := smoothstep(0.45, 0.95, t)
	player.pose(dt, movement, 0, 0, 0, 0, 0, Vector3.ZERO, 0, grip, 1.0 - grip)
	var target := player.ball_socket.global_transform
	var progress := smoothstep(0.0, 1.0, t)
	var flight := recall_start.interpolate_with(target, progress)
	var lift := minf(1.2, recall_start.origin.distance_to(target.origin) * 0.14)
	flight.origin.y += 4.0 * progress * (1.0 - progress) * lift
	ball.global_transform = flight
	return t >= 1.0

func capture(runner: Runner, next: Phase) -> void:
	caught_at = runner.global_transform.affine_inverse() * ball.global_transform
	ball.carry()
	enter(next)

func reset_pickup() -> void:
	pickup_dip = 0.0
	scoop_side = 0

func reach_for_ball(player: Runner, local: Vector3, dt: float) -> bool:
	var distance := local.slide(Vector3.UP).length()
	var in_front := 1.0 - smoothstep(0.13, 0.42, local.z)
	var approach := (1.0 - smoothstep(0.80, 1.46, distance)) * in_front
	var grounded := ball.rolling_on_turf()
	var turn_interest := smoothstep(0.40, 1.0, local.y) * (1.0 - smoothstep(0.85, 2.1, distance))
	var relative_travel := player.global_basis.inverse() * (ball.linear_velocity - player.last_motion)
	var lead := (relative_travel * 0.06).limit_length(0.18)
	var shoulder_read := player.incoming_over_shoulder(ball, local) if phase == Phase.KICK_CHASE else 0.0
	if grounded:
		player.receive_clip = &""
	else:
		player.prepare_air_catch(ball.global_position, ball.linear_velocity)
	var interest := 0.0 if grounded else player.gathering_interest(ball)
	turn_interest = maxf(turn_interest, interest)
	player.turn_to_receive(local + lead, turn_interest, dt, shoulder_read)
	if not grounded:
		approach = maxf(1.0 - smoothstep(0.80, 1.46, distance), interest) * player.air_reach_weight(local)
	if grounded and player.last_motion.length() > 0.8:
		# Start sinking one stride out, then stay on that hand through the lift.
		var reach_ahead := clampf(player.last_motion.length() * 0.25, 0.35, 1.4)
		approach = (1.0 - smoothstep(0.80, 1.46 + reach_ahead, distance)) * in_front
		if approach <= 0.0:
			scoop_side = 0
		elif scoop_side == 0 and approach > 0.01:
			scoop_side = int(signf(local.x)) if absf(local.x) > 0.055 else player.recovery_foot()
	else:
		scoop_side = 0
	var low := (1.0 - smoothstep(0.16, 1.03, local.y)) * approach
	if scoop_side != 0:
		var lead_in := 0.92 + clampf(player.last_motion.length()*0.19, 0.3, 1.35)
		low *= 1.0 - smoothstep(0.50, lead_in, distance)
	pickup_dip = move_toward(pickup_dip, low, (5.5 if scoop_side != 0 else 7.0)*dt)
	player.lower_for_pickup(local, pickup_dip, scoop_side)
	if approach <= 0.0:
		return false
	# Present the hands early and let the spinning ball come into the open grip.
	var reach_height := player.ball_socket.position.y + 0.48
	if not grounded and phase == Phase.KICK_CHASE and ball.linear_velocity.y < 0.0 and absf(player.catch_turn) > 0.15:
		var eye := player.to_local(player.skeleton.to_global(player.joint_position(player.head)))
		reach_height = lerpf(reach_height, maxf(reach_height, eye.y), smoothstep(0.15, 0.55, absf(player.catch_turn)))
	var target := local
	target.y = minf(local.y, reach_height)
	var gap := local.distance_to(target)
	var weight := approach * (1.0 - smoothstep(0.03, 0.88, gap))
	if weight <= 0.0:
		return false
	var touch: bool
	if scoop_side != 0:
		touch = player.scoop_with_hand(player.to_global(target), ball.global_basis, scoop_side, weight)
	else:
		touch = player.receive_with_hands(player.to_global(target), ball.global_basis, weight, not grounded, false, 0.015)
	var cradled := player.gathering_contact(ball, absf(local.x) > 0.25, scoop_side)
	return (touch and gap <= 0.04) or cradled

func advance_secure(player: Runner, dt: float, movement: Vector3, queued_action: bool) -> bool:
	var duration := 0.36 if scoop_side != 0 else SECURE_TIME
	if queued_action: duration = QUICK_CATCH_TIME
	var remaining := 1.0 - minf(elapsed / duration, 1.0)
	var tuck := 1.0 - remaining * remaining
	var transfer := smoothstep(0.44, 1.0, tuck) if scoop_side != 0 else tuck
	player.pose(dt, movement, 0, 0.0, 0.0, 0.0, 0.0, Vector3.ZERO, 0.0, transfer)
	if player.receive_clip != &"" and player.receive_clip != &"JumpCatch":
		player.apply_action(player.receive_clip, Runner.CATCH_CONTACT + elapsed, 1.0 - tuck, true)
	player.turn_to_receive(Vector3.FORWARD, 0.0, dt)
	var held := caught_at.interpolate_with(player.ball_socket.transform, tuck)
	held.origin.x += scoop_side * 0.16 * sin(PI * tuck)
	ball.global_transform = player.global_transform * held
	player.lower_for_pickup(held.origin, pickup_dip * (1.0 - tuck), scoop_side)
	if scoop_side != 0:
		player.scoop_with_hand(ball.global_position, ball.global_basis, scoop_side, 1.0 - transfer)
	else:
		player.receive_with_hands(ball.global_position, ball.global_basis, 1.0 - tuck, true)
	return elapsed >= duration
