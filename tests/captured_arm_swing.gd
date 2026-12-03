extends SceneTree

func _initialize() -> void:
	verify.call_deferred()

func verify() -> void:
	var preview = preload("res://tools/previews/movement_preview.tscn").instantiate()
	root.add_child(preview)
	preview.set_process(false)
	var actor = preview.get_node("Athlete")
	for take in preview.TAKES.size():
		preview.take = take
		preview.show_take()
		var motion = preview.capture
		for frame in range(ceili(motion.clip.length * 60)):
			var t := frame / 60.0
			motion.apply(actor, t, true)
			for right in [true, false]:
				var arm: PackedInt32Array = actor.right_arm if right else actor.left_arm
				var shoulder: Vector3 = motion.sample(motion.Track.R_SHOULDER if right else motion.Track.L_SHOULDER, t)
				var elbow: Vector3 = motion.sample(motion.Track.R_ELBOW if right else motion.Track.L_ELBOW, t)
				var wrist: Vector3 = motion.sample(motion.Track.R_WRIST if right else motion.Track.L_WRIST, t)
				var expected := (shoulder - elbow).angle_to(wrist - elbow)
				var pivot: Vector3 = actor.joint_position(arm[1])
				var upper: Vector3 = actor.joint_position(arm[0]) - pivot
				var lower: Vector3 = actor.joint_position(arm[2]) - pivot
				if absf(upper.angle_to(lower) - expected) > deg_to_rad(1.0):
					push_error("Captured elbow bend lost on take %d, frame %d" % [take, frame])
					quit(1)
					return
	print("Both elbows follow the recorded bend across all four preview movements.")
	quit()
