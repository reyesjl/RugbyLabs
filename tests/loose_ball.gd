extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const DT := 1.0 / 60.0
var drill: Drill

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	drill = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(drill)
	drill.enter_pitch()
	drill.set_physics_process(false)
	# Replay short paths in runner space. Include both sides, rising rebounds,
	# rolling and stationary pickups, plus a ball outside arm's reach.
	for side in [-1, 1]:
		for flight in [Drill.Phase.FLIGHT, Drill.Phase.KICK_CHASE]:
			if not attempt(Vector3(0.52*side, 0.28, -0.38), Vector3(0, 2.1, 0), true, flight, true):
				quit(1)
				return
			if not attempt(Vector3(0.42*side, 0.10, -0.34), Vector3.ZERO, true, flight, true):
				quit(1)
				return
			if not attempt(Vector3(0.45*side, 0.12, -0.47), Vector3(0, 0, 0.55), true, flight, true):
				quit(1)
				return
		if not attempt(Vector3(0.56*side, 1.42, -0.29), Vector3.DOWN, false, Drill.Phase.KICK_CHASE, true):
			quit(1)
			return
		if not attempt(Vector3(0.48*side, 1.40, 0.08), Vector3.FORWARD * 0.18, false, Drill.Phase.FLIGHT, true, 4.2):
			quit(1)
			return
		if absf(drill.player.catch_turn) < 0.22 or absf(drill.player.rotation.y - 0.4) > 0.001:
			push_error("Wide catch should open the torso while preserving the running direction")
			quit(1)
			return
		if not attempt(Vector3(0.12*side, 1.4, 0.27), Vector3.ZERO, false, Drill.Phase.KICK_CHASE, false, 4.2):
			quit(1)
			return
		if not attempt(Vector3(1.35*side, 0.6, -0.2), Vector3.ZERO, true, Drill.Phase.KICK_CHASE, false):
			quit(1)
			return
	quit(0 if check_gaze() else 1)

func check_gaze() -> bool:
	var actor := drill.player
	for side: int in [-1, 1]:
		drill.reset_drill()
		drill.phase = Drill.Phase.TRY_LOOSE
		drill.ball.landed = true
		drill.ball.global_position = actor.to_global(Vector3(side * 2.0, 0.15, -2.0))
		for tick in 45:
			drill.update_pass(DT, Vector3.ZERO)
		var gaze := actor.skeleton.global_basis * actor.skeleton.get_bone_global_pose(actor.head).basis * actor.head_rest_forward
		if gaze.x * side < 0.35 or gaze.y > -0.15:
			push_error("Runner did not look down toward the loose ball")
			return false
		for tick in 220:
			drill.update_pass(DT, Vector3.ZERO)
		if actor.ball_look.length() > 0.02:
			push_error("Standing runner failed to settle into idle")
			return false
	return true

func attempt(start: Vector3, travel: Vector3, landed: bool, flight: Drill.Phase, should_catch: bool, pace := 0.0) -> bool:
	drill.reset_drill()
	drill.player.rotation.y = 0.4
	drill.phase = flight
	drill.phase_time = 0.8
	drill.launch_velocity = drill.player.basis * Vector3.RIGHT * 2.0
	drill.ball.landed = landed
	var movement := -drill.player.basis.z * pace
	drill.ball.linear_velocity = drill.player.basis * travel + movement
	for tick in 24:
		drill.player.position += movement * DT
		drill.ball.global_position = drill.player.to_global(start + travel*DT*tick)
		drill.update_pass(DT, movement)
		if drill.phase == Drill.Phase.SECURE:
			break
	var secured := drill.phase == Drill.Phase.SECURE
	if secured != should_catch:
		push_error("Loose-ball reach failed at %s, travel %s, phase %d, secured %s" % [start, travel, flight, secured])
		return false
	return true
