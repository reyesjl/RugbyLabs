extends RefCounted

# Each take has the same ordered tracks, measured in metres in the athlete's frame.
enum Track { HIP, UP, RIGHT, HIP_RIGHT, HEAD_FORWARD, R_KNEE, R_ANKLE, R_ELBOW, R_TOE, R_WRIST, L_KNEE, L_ANKLE, L_ELBOW, L_TOE, L_WRIST, R_SHOULDER, L_SHOULDER }

var clip: Animation
var mirror := 1.0
var yaw := 0.0
var origin := Vector3.ZERO
static func frame(right: Vector3, up: Vector3) -> Basis:
	var y := up.normalized()
	var z := right.cross(y).normalized()
	return Basis(y.cross(z), y, z)

func sample(track: Track, t: float) -> Vector3:
	var index := int(track)
	if mirror < 0 and index in [Track.R_SHOULDER, Track.L_SHOULDER]:
		index = Track.L_SHOULDER if index == Track.R_SHOULDER else Track.R_SHOULDER
	elif mirror < 0 and index >= Track.R_KNEE:
		index += 5 if index < Track.L_KNEE else -5
	var v := clip.position_track_interpolate(index, t)
	v.x *= mirror
	if mirror < 0 and track in [Track.RIGHT, Track.HIP_RIGHT]:
		v = -v
	return v.rotated(Vector3.UP, yaw)

func apply(actor, t: float, travel: bool) -> void:
	var rig: Skeleton3D = actor.skeleton
	actor.model.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	rig.reset_bone_poses()
	var up := sample(Track.UP, t)
	var right := sample(Track.RIGHT, t)
	var hips := frame(sample(Track.HIP_RIGHT,t), up)
	var ribs := frame(right, up)
	var rig_world := rig.global_basis.orthonormalized()
	var rig_rest := Basis(Vector3.UP, PI).inverse()
	for index: int in [actor.pelvis, actor.chest]:
		var desired := hips if index == actor.pelvis else ribs
		var rest := rig.get_bone_global_rest(index).basis.orthonormalized()
		var parent := rig.get_bone_parent(index)
		var parent_world := rig_world * rig.get_bone_global_pose(parent).basis.orthonormalized()
		rig.set_bone_pose_rotation(index, (parent_world.inverse() * desired * rig_rest * rest).get_rotation_quaternion())
	var hip := sample(Track.HIP,t)
	if travel:
		hip += origin
	else:
		hip = actor.global_position + Vector3.UP * hip.y
	var actual := rig.to_global(rig.get_bone_global_pose(actor.pelvis).origin)
	actor.model.global_position += hip - actual
	for i in 2:
		var k := Track.R_KNEE if i == 0 else Track.L_KNEE
		var leg: PackedInt32Array = actor.legs[i]
		var arm: PackedInt32Array = actor.right_arm if i == 0 else actor.left_arm
		var ankle := hip + sample(k+1,t)
		ankle.y = maxf(0.073, ankle.y)
		actor.aim_limb(leg, actor.to_local(ankle), actor.to_local(hip+sample(k,t)), 1.0)
		var toe: int = rig.find_bone("ball_r" if i == 0 else "ball_l")
		var boot: Vector3 = rig_world.inverse() * (hip + sample(k+3,t) - ankle)
		actor.rotate_bone(leg[2], actor.joint_position(toe) - actor.joint_position(leg[2]), boot, 1.0)
		var elbow := sample(k+2,t)
		var wrist := sample(k+4,t)
		if clip.get_track_count() > Track.L_SHOULDER:
			# Free arm swing follows the performer's segment directions on this rig.
			var shoulder := sample(Track.R_SHOULDER if i == 0 else Track.L_SHOULDER, t)
			actor.rotate_bone(arm[0], actor.joint_position(arm[1]) - actor.joint_position(arm[0]), rig_world.inverse() * (elbow - shoulder), 1.0)
			actor.rotate_bone(arm[1], actor.joint_position(arm[2]) - actor.joint_position(arm[1]), rig_world.inverse() * (wrist - elbow), 1.0)
		else:
			wrist += hip
			wrist.y = maxf(0.045, wrist.y)
			actor.aim_limb(arm, actor.to_local(wrist), actor.to_local(hip+elbow), 1.0)
	var head_basis := rig.get_bone_global_pose(actor.head).basis
	actor.rotate_bone(actor.head, head_basis * actor.head_rest_forward, rig_world.inverse() * sample(Track.HEAD_FORWARD,t), 0.85)
