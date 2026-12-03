extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const DT := 1.0/60.0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.enter_pitch()
	game.set_physics_process(false)
	for side in [-1, 1]:
		for speed in [2.5, 4.2, 7.4]:
			for roll in [0.0, 0.8]:
				if not check_run(game, side, speed, roll):
					quit(1)
					return
	quit(0)

func check_run(game: Drill, side: int, speed: float, roll: float) -> bool:
	game.reset_drill()
	game.phase = Drill.Phase.KICK_CHASE
	game.phase_time = 1.0
	game.ball.landed = true
	game.ball.position = Vector3(0.35*side, 0.11, -3.4)
	game.ball.linear_velocity = Vector3.FORWARD * roll
	var lifted := false
	for tick in 190:
		var moving := Vector3.FORWARD * speed
		game.player.position += moving * DT
		if not lifted:
			game.ball.position += Vector3.FORWARD * roll * DT
		game.update_pass(DT, moving)
		if not lifted and game.phase == Drill.Phase.SECURE:
			var p := game.player
			var near := p.right_arm if side > 0 else p.left_arm
			var far := p.left_arm if side > 0 else p.right_arm
			var near_gap := palm_gap(game, near)
			var far_gap := palm_gap(game, far)
			if game.scoop_side != side or near_gap > 0.19 or far_gap < near_gap + 0.13 or game.landing_marker.visible:
				push_error("Scoop did not start with just the near hand: %.2f / %.2f m" % [near_gap, far_gap])
				return false
			lifted = true
		if lifted and game.phase == Drill.Phase.CARRY:
			return true
	push_error("Missed running scoop at %.1f m/s, side %d, roll %.1f" % [speed, side, roll])
	return false

func palm_gap(game: Drill, arm: PackedInt32Array) -> float:
	var p := game.player
	var palm := p.joint_position(arm[2]).lerp(p.joint_position(arm[3]), 0.73)
	return p.skeleton.to_global(palm).distance_to(game.ball.global_position)
