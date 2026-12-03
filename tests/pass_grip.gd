extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const Ball = preload("res://gameplay/ball/rugby_ball.gd")
const DT := 1.0 / 120.0

class PoseErrors extends Logger:
	var reported := false
	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _notify: bool, _type: int, _traces: Array[ScriptBacktrace]) -> void:
		reported = true

func _initialize() -> void:
	replay.call_deferred()

func replay() -> void:
	var drill := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(drill)
	drill.enter_pitch()
	drill.set_physics_process(false)
	# Vector3.slide reports an engine error and returns zero on a singular
	# input. Later IK operations can recover to a finite pose and hide it.
	var pose_errors := PoseErrors.new()
	OS.add_logger(pose_errors)
	var valid := check_edge_grip(drill.player)
	OS.remove_logger(pose_errors)
	if not valid or pose_errors.reported:
		push_error("The oblique pass wrist solver produced an invalid frame")
		quit(1)
		return
	for speed in [0.0, 4.2, 7.4]:
		for side in [-1, 1]:
			for hold_ticks in [0, 7, 20, 28, 44, 65, 150]:
				if not check_pass(drill, speed, side, hold_ticks):
					quit(1)
					return
	quit(0)

func check_pass(drill: Drill, speed: float, side: int, hold_ticks: int) -> bool:
	drill.reset_drill()
	drill.velocity = Vector3.FORWARD * speed
	drill.pass_input(side, true, -1)
	var player := drill.player
	var previous := [Quaternion.IDENTITY, Quaternion.IDENTITY]
	for tick in range(hold_ticks + 30):
		if drill.phase == Drill.Phase.GATHER:
			drill.charge_started_usec = Time.get_ticks_usec() - roundi(tick * DT * 1e6)
		if tick == hold_ticks:
			drill.pass_input(side, false, -1)
		var throwing := drill.phase == Drill.Phase.THROW
		drill.update_pass(DT, Vector3.FORWARD * speed)
		if throwing and drill.phase == Drill.Phase.FLIGHT:
			var animator := player.model.get_node("AnimationPlayer") as AnimationPlayer
			var style := smoothstep(Drill.POP_HOLD - 0.06, Drill.POP_HOLD, drill.held_time) + smoothstep(Drill.LONG_HOLD - 0.06, Drill.LONG_HOLD, drill.held_time)
			var prefix: String = ["ShortPass", "RunningPass" if speed >= 2.4 else "ClassicPass", "LongPass" if speed >= 2.4 else "StandingLongPass"][roundi(style)]
			var clip := animator.get_animation(prefix + ("Left" if side < 0 else "Right"))
			var collar := player.right_collar if side < 0 else player.left_collar
			var path := NodePath("Armature/Skeleton3D:" + String(player.skeleton.get_bone_name(collar)))
			var track := clip.find_track(path, Animation.TYPE_ROTATION_3D)
			if track < 0 or (is_equal_approx(style, roundf(style)) and player.skeleton.get_bone_pose_rotation(collar).angle_to(clip.rotation_track_interpolate(track, 6.0 / 15.0)) > 0.01):
				push_error("The ball must leave on the selected pass's release pose")
				return false
			if drill.ball.global_position.distance_to(player.ball_socket.global_position) > 0.001:
				push_error("The ball must launch from the carried oval's position")
				return false
		for i in 2:
			var arm := player.right_arm if i == 0 else player.left_arm
			var hand_side := 1 if i == 0 else -1
			var sk := player.skeleton
			var elbow := sk.to_global(player.joint_position(arm[1]))
			var wrist := sk.to_global(player.joint_position(arm[2]))
			var knuckle := sk.to_global(player.joint_position(arm[3]))
			var frame := (sk.global_basis * sk.get_bone_global_pose(arm[2]).basis).orthonormalized()
			var rotation := frame.get_rotation_quaternion()
			if drill.phase == Drill.Phase.FLIGHT and drill.phase_time > 0.0:
				if drill.phase_time >= Drill.FOLLOW_THROUGH and drill.phase_time < Drill.FOLLOW_THROUGH + DT:
					var palm_normal := -hand_side * frame.x
					if palm_normal.dot(Vector3.DOWN) < 0.98 or frame.y.dot(drill.launch_velocity.slide(Vector3.UP).normalized()) < 0.98:
						push_error("Hands did not finish palms down toward the target")
						return false
				continue
			var palm := drill.ball.to_local(wrist.lerp(knuckle, 0.73))
			var surface_error := absf((palm / Ball.RADII).length() - 1.0) * Ball.RADII.x
			var bend := elbow.direction_to(wrist).angle_to(wrist.direction_to(knuckle))
			var jump := rotation.angle_to(previous[i]) if tick > 0 else 0.0
			previous[i] = rotation
			if palm.x * hand_side < 0.04 or surface_error > 0.035 or bend > deg_to_rad(75.0) or jump > deg_to_rad(45.0):
				push_error("Grip failed at %.1f m/s, side %d, hold %d, tick %d, arm %d: panel %.3f, error %.3f, bend %.1f, turn %.1f" % [
					speed, side, hold_ticks, tick, hand_side, palm.x * hand_side, surface_error, rad_to_deg(bend), rad_to_deg(jump)])
				return false
	return drill.phase == Drill.Phase.FLIGHT

# At oblique release angles the palm guide and ball panel can align to
# floating-point precision. The wrist solver still needs a transverse axis.
func check_edge_grip(player: Drill.Runner) -> bool:
	var guide := (Vector3.FORWARD + Vector3.DOWN * 0.60).normalized()
	for tilt in [0.00001, -0.000001, 0.0]:
		var panel := guide.rotated(Vector3.RIGHT, tilt)
		var across := Vector3.RIGHT
		player.ball_socket.basis = Basis(panel, across, panel.cross(across))
		for side in [-1, 1]:
			var arm := player.right_arm if side > 0 else player.left_arm
			var wrist := player.to_local(player.skeleton.to_global(player.joint_position(arm[2])))
			var pole := player.to_local(player.skeleton.to_global(player.joint_position(arm[1])))
			var facing := player.pose_pass_arm(arm, side, wrist, pole, Quaternion.IDENTITY, 1.0, Vector3.RIGHT, 0.0, 1.0)
			if not facing.is_normalized() or not player.joint_position(arm[2]).is_finite():
				push_error("Oblique pass produced a singular wrist frame")
				return false
	return true
