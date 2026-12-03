extends RefCounted

# Apply a look offset in the actor's coordinate system on top of the current
# animation. Each role decides where to look and how quickly to turn.
static func turn(rig: Skeleton3D, bone: int, actor_axes: Basis, rotation: Quaternion) -> void:
	var parent_basis := rig.global_basis * rig.get_bone_global_pose(rig.get_bone_parent(bone)).basis
	var axes := (parent_basis.inverse() * actor_axes).orthonormalized().get_rotation_quaternion()
	var base := rig.get_bone_pose_rotation(bone)
	rig.set_bone_pose_rotation(bone, (axes * rotation * axes.inverse() * base).normalized())
