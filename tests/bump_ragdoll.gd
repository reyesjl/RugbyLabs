extends "res://tests/field_locomotion.gd"

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	preload("res://tests/contact_course.gd").install(game, true)
	root.add_child(game)
	game.enter_pitch()
	game.set_physics_process(false)
	var failed := false
	for side: int in [-1, 1]:
		for entry_tick in [6, 12, 19]:
			game.reset_drill(Vector3.ZERO)
			var defender := game.course.defender
			game.player.bump_time = entry_tick * DT
			defender.speed_x = side * 3.0
			defender.bump_at(game.player, Vector3.FORWARD * 6.0, defender.position + Vector3.UP, side)
			var released := false
			var peak_speed := 0.0
			var peak_span := 0.0
			var furthest := 0.0
			var lowest := INF
			for tick in 130:
				await physics_frame
				defender.advance(DT)
				if not defender.simulator.is_simulating_physics(): continue
				for bone: PhysicalBone3D in defender.simulator.get_children():
					var shape_node := bone.get_child(0) as CollisionShape3D
					var capsule := shape_node.shape as CapsuleShape3D
					if not released:
						var bottom := shape_node.global_position.y - capsule.radius - absf(shape_node.global_basis.y.y) * (capsule.height * 0.5 - capsule.radius)
						lowest = minf(lowest, bottom)
					peak_speed = maxf(peak_speed, bone.linear_velocity.length())
					peak_span = maxf(peak_span, bone.global_position.distance_to(defender.chest.global_position))
					furthest = maxf(furthest, bone.global_position.distance_to(defender.home))
				released = true
			print("Bump side %d entry %d ground %.3f peak speed %.2f chest-to-limb %.2f" % [side, entry_tick, lowest, peak_speed, peak_span])
			if not released or peak_speed > 15 or peak_span > 1.65 or lowest < 0.0 or furthest > 9.0:
				failed = true
				push_error("Bump release overlapped the pitch or launched a limb")
	quit(1 if failed else 0)
