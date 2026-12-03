extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const DT := 1.0 / 60.0
const PAD := 4

func _initialize() -> void:
	replay.call_deferred()

func axis(which: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = PAD
	event.axis = which
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func replay() -> void:
	var drill := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(drill)
	drill.enter_pitch()
	drill.set_physics_process(false)
	drill.pad = PAD
	var actor := drill.player
	var mixer: AnimationPlayer = actor.model.get_node("AnimationPlayer")
	# Compare two identical moving rigs while only the first one passes.
	var reference := Drill.Runner.new()
	root.add_child(reference)
	actor.reset_pose()
	reference.global_transform = actor.global_transform
	for movement: Vector3 in [Vector3.RIGHT * 2.0, Vector3.FORWARD * 4.2, Vector3.FORWARD * 7.4]:
		for frame in 120:
			var stroke := clampf((frame - 65.0) / 12.0, 0.0, 2.0)
			for runner: Drill.Runner in [actor, reference]:
				runner.position += movement * DT
				runner.pose(DT, movement, -1 if runner == actor else 0, 1.0, minf(stroke, 1.0), 1.0, 1.0, Vector3.LEFT, 0.0, 1.0, 0.0, false, stroke, 2.0)
			for leg in actor.legs:
				for bone in leg:
					if actor.joint_position(bone).distance_to(reference.joint_position(bone)) > 0.001:
						push_error("Pass displaced the locomotion leg pose")
						quit(1)
						return
	reference.free()
	for side: int in [-1, 1]:
		drill.reset_drill(Vector3(-18, 0, 23))
		axis(JOY_AXIS_LEFT_X, 0)
		axis(JOY_AXIS_RIGHT_X, 0)
		axis(JOY_AXIS_LEFT_Y, -1)
		for tick in 120:
			var before := actor.position
			drill._physics_process(DT)
			if (actor.position - before).distance_to(drill.velocity * DT) > 0.001:
				push_error("Stride added horizontal travel to the controller")
				quit(1)
				return
		if absf(drill.velocity.length() - actor.MAX_SPEED) > 0.05 or absf(float(actor.locomotion.get("parameters/current_length")) - mixer.get_animation(&"ClassicSprint").length) > 0.01:
			push_error("Full stick did not reach the rugby run in the main drill")
			quit(1)
			return
		axis(JOY_AXIS_RIGHT_X, side)
		for tick in 7:
			drill._physics_process(DT)
		var expected := mixer.get_animation(&"ClassicStepRight" if side > 0 else &"ClassicStepLeft")
		if actor.field_step.classic_cut != expected or actor.field_step.weight < 0.8 or actor.plant_side != -side or absf(actor.lean) < 0.01:
			push_error("Authored cut, opposite plant, and acceleration lean must engage together")
			quit(1)
			return
		axis(JOY_AXIS_RIGHT_X, 0)
		for tick in 65:
			drill._physics_process(DT)
		axis(JOY_AXIS_LEFT_Y, 0)
		var braking_weight := 0.0
		for tick in 70:
			drill._physics_process(DT)
			if actor.field_step.motion.clip == actor.field_step.BRAKE:
				braking_weight = maxf(braking_weight, actor.field_step.weight)
		if braking_weight < 0.8 or actor.field_step.weight > 0.001 or not drill.velocity.is_zero_approx():
			push_error("Braking stride did not blend in and settle at rest")
			quit(1)
			return
	for warmup in [31, 46]:
		drill.reset_drill(Vector3(-18, 0, 23))
		axis(JOY_AXIS_LEFT_Y, -0.55)
		axis(JOY_AXIS_RIGHT_Y, 0)
		for tick in warmup:
			drill._physics_process(DT)
		axis(JOY_AXIS_RIGHT_Y, -1)
		for tick in 16:
			drill._physics_process(DT)
		var name := &"BumpCarrierMirrored" if drill.drive_catch_side < 0 else &"BumpCarrier"
		if actor.bump_clip != name or not is_equal_approx(actor.bump_time, 16 * DT):
			push_error("Right stick up missed the extracted carrier bump in open field")
			quit(1)
			return
		var clip := mixer.get_animation(name)
		for bone in [actor.pelvis, actor.chest, actor.right_arm[1], actor.legs[0][1]]:
			var path := NodePath("Armature/Skeleton3D:" + actor.skeleton.get_bone_name(bone))
			var track := clip.find_track(path, Animation.TYPE_ROTATION_3D)
			if track < 0 or actor.skeleton.get_bone_pose_rotation(bone).angle_to(clip.rotation_track_interpolate(track, actor.bump_time)) > 0.003:
				push_error("Carrier missed authored bump pose on " + str(path))
				quit(1)
				return
		axis(JOY_AXIS_RIGHT_Y, 0)
		for tick in 60: drill._physics_process(DT)
		if actor.bump_clip != &"":
			push_error("Open-field bump failed to return to locomotion")
			quit(1)
			return
	for action: int in [-1, 0, 1]:
		drill.reset_drill(Vector3(-30, 0, 22))
		axis(JOY_AXIS_RIGHT_X, 0)
		axis(JOY_AXIS_RIGHT_Y, 0)
		axis(JOY_AXIS_LEFT_Y, -1)
		for tick in 150: drill._physics_process(DT)
		var start := actor.position
		if action == 0: axis(JOY_AXIS_RIGHT_Y, -1)
		else: axis(JOY_AXIS_RIGHT_X, action)
		for tick in (56 if action == 0 else 44): drill._physics_process(DT)
		var distance := actor.position - start
		print("Action ", action, " travelled ", distance)
		if (action == 0 and absf(-distance.z - 3.116) > 0.18) or (action != 0 and absf(action * distance.x - 1.52) > 0.10):
			push_error("Carrier travel drifted away from the captured action")
			quit(1)
			return
	print("Main drill passed acceleration, sprint, cuts, braking, and shoulder-led drives.")
	for action: int in [-1, 0, 1]:
		drill.reset_drill(Vector3(-12, 0, -25))
		axis(JOY_AXIS_RIGHT_X, 0)
		axis(JOY_AXIS_RIGHT_Y, 0)
		axis(JOY_AXIS_LEFT_Y, 1)
		axis(JOY_AXIS_LEFT_X, 0.3)
		for tick in 150: drill._physics_process(DT)
		var heading := actor.rotation.y
		if absf(heading) < 2.0:
			push_error("Test runner did not face downfield")
			quit(1)
			return
		if action == 0: axis(JOY_AXIS_RIGHT_Y, -1)
		else: axis(JOY_AXIS_RIGHT_X, action)
		for tick in (56 if action == 0 else 44):
			if tick == 3:
				axis(JOY_AXIS_LEFT_Y, 0)
				axis(JOY_AXIS_LEFT_X, 0)
			if tick == 20: axis(JOY_AXIS_LEFT_Y, -1)
			drill._physics_process(DT)
			if absf(angle_difference(heading, actor.rotation.y)) > 0.001:
				push_error("Carrier squared up during a backward-facing action")
				quit(1)
				return
		for tick in 90: drill._physics_process(DT)
		if absf(actor.rotation.y) > 0.05:
			push_error("Facing stayed locked after the action ended")
			quit(1)
			return
	quit()
