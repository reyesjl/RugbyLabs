extends "res://tests/field_locomotion.gd"

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	preload("res://tests/contact_course.gd").install(game)
	root.add_child(game)
	game.enter_pitch()
	game.pad = PAD
	game.set_physics_process(false)
	var passed := true
	for post in [true, false]:
		for side: int in [-1, 1]:
			var obstacle := Vector3(game.Pitch.POST_X, 0, -50) if post else game.course.bags[0].start.origin
			game.reset_drill(obstacle + Vector3(-0.48 * side, 0, 2.5))
			axis(JOY_AXIS_LEFT_Y, -0.72)
			axis(JOY_AXIS_RIGHT_Y, 0.0)
			var contacted := false
			for tick in 70:
				await physics_frame
				if tick == 2:
					axis(JOY_AXIS_RIGHT_Y, 1.0)
				game._physics_process(DT)
				if game.fend_contact.pushed:
					var normal_recoil := -side * game.velocity.x
					contacted = game.player.fend_target_side == side and normal_recoil > (0.9 if post else 0.16)
					var arm := game.player.right_arm if side > 0 else game.player.left_arm
					for follow in 4:
						await physics_frame
						game._physics_process(DT)
					var upper := game.player.joint_position(arm[1]) - game.player.joint_position(arm[0])
					var forearm := game.player.joint_position(arm[2]) - game.player.joint_position(arm[1])
					contacted = contacted and upper.angle_to(forearm) < deg_to_rad(42.0)
					if not post:
						contacted = contacted and game.course.bags[0].counted and game.course.bags[0].angular_velocity.length() > 1.0
					break
			if not contacted:
				passed = false
				push_error("Missed palm contact or recoil, post %s side %s" % [post, side])
	for trial in 6:
		var side := -1 if trial % 2 == 0 else 1
		if not await fend_player(game, side, trial % 3 == 1):
			passed = false
			push_error("Missing player palm contact or knockback on side %d" % side)
	quit(0 if passed else 1)

func fend_player(game: Drill, side: int, expect_stumble: bool) -> bool:
	var slot := 0
	var spot := game.course.dummies[slot].home
	# Pass wide enough that only the outstretched hand can reach the player.
	var approach_width := 2.10 if game.course.dummies[slot] == game.course.defender else 0.73
	game.reset_drill(spot + Vector3(-approach_width * side, 0, 2.4))
	var dummy := game.course.dummies[slot]
	var tracked_before_contact := false
	axis(JOY_AXIS_RIGHT_Y, 0)
	axis(JOY_AXIS_LEFT_Y, -0.72)
	for tick in 75:
		await physics_frame
		if tick == 13: axis(JOY_AXIS_RIGHT_Y, 1)
		game._physics_process(DT)
		if game.fend_contact.pushed == dummy:
			var correct_arm := game.player.fend_target_side == side
			var recoil := game.velocity.x * side < -0.05
			var before := dummy.chest.global_position
			var approach_speed := game.course.defender.speed_x if dummy == game.course.defender else 0.0
			var follow_ticks := 20
			if dummy == game.course.defender:
				var suffix := "Mirrored" if side < 0 else ""
				var guard := game.course.defender
				var expected := "StumbleDefender" if expect_stumble else "FendDefenderSide"
				var mirrored := guard.skeleton.global_basis.x.dot(game.player.global_basis.x * side) > 0.0 if expect_stumble else side < 0
				if game.player.counter_clip != "FendCarrierSide" + suffix or guard.counter_reaction.clip != guard.athlete.action_clips[expected + ("Mirrored" if mirrored else "")]:
					push_error("Wrong carrier or defender take for wide palm contact")
					return false
				if not is_equal_approx(guard.counter_reaction.clip.length, 6.0 / 15.0):
					push_error("Side fend should release the defender at source pose 11")
					return false
				follow_ticks = roundi(game.course.defender.counter_reaction.clip.length / DT) + 4
			for follow in follow_ticks:
				await physics_frame
				game._physics_process(DT)
				if dummy == game.course.defender and game.course.defender.counter_carrier == game.player and game.player.counter_time >= 0.30:
					var actor := game.player
					var clip := actor.action_clips[actor.counter_clip]
					var arm := actor.right_arm if side > 0 else actor.left_arm
					for bone in arm.slice(0, 3):
						var path := NodePath("Armature/Skeleton3D:" + actor.skeleton.get_bone_name(bone))
						var track := clip.find_track(path, Animation.TYPE_ROTATION_3D)
						var rotation := clip.rotation_track_interpolate(track, actor.FEND_PLANT_TIME + actor.counter_time)
						if actor.skeleton.get_bone_pose_rotation(bone).angle_to(rotation) > deg_to_rad(1.0):
							push_error("Targeting overwrote the captured fend follow-through on " + str(path))
							return false
			# The gate defender carries momentum into contact. Measure the shove
			# relative to where the chest was already travelling.
			var undeflected_x := before.x + approach_speed * follow_ticks * DT
			var knocked_away := (dummy.chest.global_position.x - undeflected_x) * side > 0.07
			var stable := dummy.chest.global_position.y > 0.04 and before.distance_to(dummy.chest.global_position) < 2.5
			return (tracked_before_contact and correct_arm and recoil and knocked_away and stable
					and dummy.chest.is_simulating_physics() and game.fend_contact.target != dummy
					and game.phase == Drill.Phase.CARRY)
		if game.fend_contact.target == dummy and not dummy.simulator.is_simulating_physics():
			tracked_before_contact = true
	return false
