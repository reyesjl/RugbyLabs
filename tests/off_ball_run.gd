extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const DT := 1.0 / 60.0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game: Drill = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	game.enter_pitch()
	game.set_physics_process(false)
	var runner := game.player
	var failed := false
	for phase in [Drill.Phase.FLIGHT, Drill.Phase.KICK_CHASE, Drill.Phase.TRY_LOOSE]:
		for speed in [4.2, 7.4]:
			game.reset_drill()
			if phase == Drill.Phase.FLIGHT:
				# Release through the controls so handedness and follow-through are set.
				game.begin_pass(1, -1)
				game.release_pass(0.20)
				for tick in 12:
					game.update_pass(DT, Vector3.FORWARD * speed)
					if game.phase == Drill.Phase.FLIGHT: break
				if game.phase != Drill.Phase.FLIGHT:
					push_error("Pass never left the hands")
					quit(1)
					return
			else:
				game.phase = phase
			game.phase_time = 1.0
			game.ball.position = Vector3(20, 0.14, -40)
			game.ball.release(Vector3.ZERO, 0)
			var widest := 0.0
			var min_z := INF
			var max_z := -INF
			var opposite := 0.0
			var wrist_energy := 0.0
			var knee_energy := 0.0
			for tick in 155:
				game.update_pass(DT, Vector3.FORWARD * speed)
				if tick < 65: continue
				var right := runner.right_arm
				var left := runner.left_arm
				var rig_to_runner := runner.global_basis.inverse() * runner.skeleton.global_basis
				for arm in [right, left]:
					var offset: Vector3 = rig_to_runner * (runner.joint_position(arm[1]) - runner.joint_position(arm[0]))
					widest = maxf(widest, absf(offset.x))
				var wrist: Vector3 = rig_to_runner * (runner.joint_position(right[2]) - runner.joint_position(left[2]))
				var knees: Vector3 = rig_to_runner * (runner.joint_position(runner.legs[0][1]) - runner.joint_position(runner.legs[1][1]))
				opposite -= wrist.z * knees.z
				wrist_energy += wrist.z * wrist.z
				knee_energy += knees.z * knees.z
				var hand: Vector3 = rig_to_runner * (runner.joint_position(right[2]) - runner.joint_position(right[0]))
				min_z = minf(min_z, hand.z)
				max_z = maxf(max_z, hand.z)
			var timing := opposite / sqrt(maxf(0.0001, wrist_energy * knee_energy))
			print("Phase %d · %.1f m/s · elbow width %.3f · wrist travel %.2f · opposite knee correlation %.2f" % [phase, speed, widest, max_z - min_z, timing])
			if widest > 0.065 or max_z - min_z < 0.28 or timing < 0.45:
				failed = true
				push_error("Off-ball arm swing lost its width, range or timing")
	quit(1 if failed else 0)
