extends SceneTree

func _initialize() -> void:
	verify.call_deferred()

func verify() -> void:
	var preview = preload("res://tools/previews/football_movement_preview.tscn").instantiate()
	root.add_child(preview)
	preview.set_physics_process(false)
	var athlete = preview.get_node("Athlete")
	var previous: Vector3 = athlete.skeleton.to_global(athlete.joint_position(athlete.pelvis))
	var dt := 1.0 / 120.0
	# Six consecutive sprint steps include mirrored transitions on both feet.
	for tick in 170:
		preview._physics_process(dt)
		var hip: Vector3 = athlete.skeleton.to_global(athlete.joint_position(athlete.pelvis))
		var speed := (hip - previous).slide(Vector3.UP).length() / dt
		if absf(speed - 7.0) > 0.05:
			push_error("Sprint speed at tick %d was %.2f m/s" % [tick, speed])
			quit(1)
			return
		previous = hip
	print("Forward travel stays continuous across alternating sprint steps.")
	quit()
