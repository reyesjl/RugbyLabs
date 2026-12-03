extends "res://tests/field_locomotion.gd"

var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	preload("res://tests/contact_course.gd").install(game)
	root.add_child(game)
	game.enter_pitch()
	game.pad = PAD
	var target := game.course.dummies[0]
	check(game.course.dummies.size() == 1 and target == game.course.defender, "Expected one Rugby 08 defender")
	var chest := target.chest
	for bone: PhysicalBone3D in target.simulator.get_children():
		check(bone.get_bone_id() >= 0, "Unbound physical bone: " + bone.name)
	var start := target.position
	game.reset_drill(start + Vector3.BACK * 7.0)
	target.knock_over(start + Vector3.UP, Vector3.FORWARD * 7.4)
	check(chest.is_simulating_physics(), "Defender did not activate its physical skeleton")
	var hit_height := chest.global_position.y
	var rise := 0.0
	var first_quarter_travel := 0.0
	var hit_z := chest.global_position.z
	axis(JOY_AXIS_LEFT_Y, 0)
	# Start the return run before the three-second reset, even for a long hit.
	for tick in 110:
		await physics_frame
		rise = maxf(rise, chest.global_position.y - hit_height)
		if tick == 14:
			first_quarter_travel = hit_z - chest.global_position.z
	var landed := chest.global_position
	print("Sprint hit: chest rise ", rise, " m, first quarter-second ", first_quarter_travel, " m")
	check(first_quarter_travel > 0.8 and rise > 0.1 and start.z - landed.z > 2.8, "Sprint hit lacked lift or knockback")
	check((chest.collision_mask & Drill.Physics.Layer.TORSO) == 0, "Fallen chest still collides with carrier")
	print("Ragdoll chest after landing ", landed, " from ", start)
	check(landed.is_finite() and landed.y > 0.04 and landed.y < 0.65 and landed.distance_to(start) < 8, "Ragdoll failed to land on the turf")
	check(landed.z < start.z - 0.12, "Impact did not carry into the run")
	for bone: PhysicalBone3D in target.simulator.get_children():
		check(bone.global_position.distance_to(landed) < 1.9 and bone.global_position.y > -0.1, "Detached or submerged limb: " + bone.name)
	game.player.position = landed.slide(Vector3.UP) + Vector3.BACK * 2.0
	var approach := (landed - game.player.position).slide(Vector3.UP).normalized()
	axis(JOY_AXIS_LEFT_X, approach.x)
	axis(JOY_AXIS_LEFT_Y, approach.z)
	var nearest := INF
	var peak_rise := 0.0
	var maximum_shift := 0.0
	var crossed_fallen_body := false
	var rose_at_landing := false
	var limb_positions: Array[Vector3] = []
	for bone: PhysicalBone3D in target.simulator.get_children():
		limb_positions.append(bone.global_position)
	var limb_shift := 0.0
	for tick in 100:
		await physics_frame
		nearest = minf(nearest, (game.player.position - landed).slide(Vector3.UP).length())
		if target.recovery:
			rose_at_landing = target.recovery.anchor.slide(Vector3.UP).distance_to(landed.slide(Vector3.UP)) < 0.8
		if target.simulator.is_simulating_physics():
			crossed_fallen_body = crossed_fallen_body or nearest < 0.35
			peak_rise = maxf(peak_rise, chest.global_position.y - landed.y)
			maximum_shift = maxf(maximum_shift, chest.global_position.distance_to(landed))
			for i in limb_positions.size():
				var bone := target.simulator.get_child(i) as PhysicalBone3D
				limb_shift = maxf(limb_shift, bone.global_position.distance_to(limb_positions[i]))
	print("Run through grounded dummy: nearest ", nearest, " rise ", peak_rise, " travel ", maximum_shift)
	check(crossed_fallen_body and maximum_shift < 0.3 and peak_rise < 0.25 and limb_shift < 0.35, "Runner launched or stretched the grounded dummy")
	axis(JOY_AXIS_LEFT_X, 0)
	axis(JOY_AXIS_LEFT_Y, 0)
	for tick in 360:
		await physics_frame
		if target.recovery:
			rose_at_landing = target.recovery.anchor.slide(Vector3.UP).distance_to(landed.slide(Vector3.UP)) < 0.8
	var restored := game.course.dummies[0]
	check(restored == target and rose_at_landing and restored.available_to_track() and restored.position == start, "Defender failed to rise where the ragdoll settled and return to the gate")
	# Occupy the start spot throughout a second knockdown. The replacement
	# must wait until it can stand safely, even after the delay expires.
	game.player.position = start
	restored.knock_over(start + Vector3.UP, Vector3.FORWARD * 6)
	for tick in 250:
		await physics_frame
	check(game.course.dummies[0].simulator.is_simulating_physics(), "Dummy respawned on the runner")
	game.restart_mode()
	check(not game.course.dummies[0].simulator.is_simulating_physics(), "Reset failed to restore standing dummy")
	game.select_mode(game.tutorial.FIRST_LESSON)
	check(game.course.dummies.size() == 4 and game.course.defender != restored, "Tutorial retained the test dummy")
	quit(1 if failed else 0)
