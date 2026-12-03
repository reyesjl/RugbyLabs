extends "res://tests/field_locomotion.gd"

var failed := false

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true

func replay() -> void:
	var drill := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(drill)
	drill.enter_pitch()
	drill.set_physics_process(false)
	drill.pad = PAD
	var runner := drill.player
	var footwork := runner.field_step
	for degrees: int in [35, 90, -90, 135, 180]:
		drill.reset_drill(Vector3(-18, 0, 23))
		axis(JOY_AXIS_LEFT_X, 0)
		axis(JOY_AXIS_LEFT_Y, -1)
		for tick in 120: drill._physics_process(DT)
		var start_speed := drill.velocity.length()
		axis(JOY_AXIS_LEFT_X, sin(deg_to_rad(degrees)))
		axis(JOY_AXIS_LEFT_Y, -cos(deg_to_rad(degrees)))
		var activations := 0
		var previous_clip: StringName
		var minimum_speed := start_speed
		var planted_boot := false
		for tick in 90:
			var before := runner.position
			var incoming := drill.velocity
			drill._physics_process(DT)
			check((runner.position - before).distance_to(drill.velocity * DT) < 0.001, "Plant displaced the runner off the controller path")
			check(incoming.distance_to(drill.velocity) <= Drill.RUN_ACCELERATION * DT + 0.001, "Plant exceeded ordinary running acceleration")
			minimum_speed = minf(minimum_speed, drill.velocity.length())
			if footwork.run_plant != &"":
				if previous_clip == &"": activations += 1
				if abs(degrees) == 90:
					var expected := &"RunPlantRight" if degrees > 0 else &"RunPlantLeft"
					check(footwork.run_plant == expected, "Cut loaded the inside leg")
				planted_boot = planted_boot or footwork.boot_at.is_finite()
			previous_clip = footwork.run_plant
		check(activations == (0 if degrees == 35 else 1), "Unexpected plant count on a %d degree turn" % degrees)
		if degrees != 35: check(planted_boot, "Hard cut never loaded a boot")
		if degrees == 180: check(minimum_speed < 0.4, "Full reversal skipped braking")
	# Rapid alternating requests must not restart the take as soon as it finishes.
	footwork.reset()
	for frame in 55:
		var away := Vector3.RIGHT if frame % 2 == 0 else Vector3.LEFT
		footwork.read_turn(runner, DT, Vector3.FORWARD * 7, away * 7, true)
		if frame > 26: check(footwork.run_plant == &"", "Stick flicks rearmed the plant without running out")
	footwork.read_turn(runner, DT, Vector3.RIGHT * 6, Vector3.RIGHT * 7, true)
	footwork.read_turn(runner, DT, Vector3.RIGHT * 6, Vector3.BACK * 7, true)
	check(footwork.run_plant != &"", "Settled running never rearmed the cut")
	footwork.read_turn(runner, DT, Vector3.RIGHT * 6, Vector3.BACK * 7, false)
	check(footwork.run_plant == &"", "Special move failed to take over the legs")
	for side: int in [-1, 1]:
		runner.reset_pose()
		var hips_before := runner.skeleton.to_global(runner.joint_position(runner.pelvis))
		var arm_before := runner.skeleton.get_bone_pose_rotation(runner.right_arm[0])
		footwork.read_turn(runner, DT, Vector3.FORWARD * 7, Vector3(side, 0, 1).normalized() * 7, true)
		footwork.run_plant_age = 0.52 * footwork.RUN_PLANT_DURATION
		footwork.apply(runner)
		var hips_after := runner.skeleton.to_global(runner.joint_position(runner.pelvis))
		check(hips_after.y < hips_before.y - 0.07, "Captured plant failed to lower the hips")
		check(arm_before.is_equal_approx(runner.skeleton.get_bone_pose_rotation(runner.right_arm[0])), "Plant overrode a carrying arm")
	drill.free()
	if not failed: print("Running plant replay passed")
	quit(int(failed))
