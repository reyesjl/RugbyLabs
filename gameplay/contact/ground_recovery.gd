extends RefCounted

const Runner = preload("res://gameplay/characters/player.gd")
const CLIPS := [&"GetUpChest", &"GetUpChestMirrored", &"GetUpBack", &"GetUpBackMirrored", &"GetUpSide", &"GetUpSideMirrored"]

var actor: Runner
var clip_name: StringName
var elapsed := 0.0
var duration := 0.0
var anchor := Vector3.ZERO
var first_offset := Vector3.ZERO
var entry_pose: Array[Transform3D] = []

func _init(runner: Runner) -> void:
	actor = runner
	var rig := actor.skeleton
	var hip := rig.global_transform * rig.get_bone_global_pose(actor.pelvis)
	var markers := PackedInt32Array([actor.head, actor.left_collar, actor.right_collar, actor.legs[0][1], actor.legs[1][1], actor.legs[0][2], actor.legs[1][2]])
	var fallen := landmarks(markers)
	for bone in rig.get_bone_count(): entry_pose.append(rig.get_bone_pose(bone))
	var best := INF
	var heading := 0.0
	for name: StringName in CLIPS:
		actor.apply_action(name, 0.0, 1.0)
		var start := landmarks(markers)
		var cross_y := 0.0
		var dot := 0.0
		for i in start.size():
			cross_y += start[i].cross(fallen[i]).y
			dot += start[i].slide(Vector3.UP).dot(fallen[i].slide(Vector3.UP))
		var angle := atan2(cross_y, dot)
		var yaw := Basis(Vector3.UP, angle)
		var error := 0.0
		for i in start.size(): error += (yaw * start[i]).distance_squared_to(fallen[i])
		if error < best:
			best = error
			heading = angle
			clip_name = name
	duration = actor.action_clips[clip_name].length
	actor.global_rotate(Vector3.UP, heading)
	anchor = Vector3(hip.origin.x, actor.global_position.y, hip.origin.z)
	actor.global_position = anchor
	actor.apply_action(clip_name, 0.0, 1.0)
	first_offset = (rig.to_global(actor.joint_position(actor.pelvis)) - anchor).slide(Vector3.UP)
	for bone in entry_pose.size(): rig.set_bone_pose(bone, entry_pose[bone])
	# Keep the last fallen pose exactly in place across the change of root heading.
	rig.set_bone_global_pose(actor.pelvis, rig.global_transform.affine_inverse() * hip)
	entry_pose[actor.pelvis] = rig.get_bone_pose(actor.pelvis)

func landmarks(bones: PackedInt32Array) -> PackedVector3Array:
	var points := PackedVector3Array()
	var hip := actor.joint_position(actor.pelvis)
	for bone in bones: points.append(actor.skeleton.global_basis * (actor.joint_position(bone) - hip))
	return points

func advance(dt: float) -> bool:
	elapsed = minf(duration, elapsed + dt)
	actor.apply_action(clip_name, elapsed, 1.0)
	var rig := actor.skeleton
	var hip := rig.get_bone_global_pose(actor.pelvis)
	var offset := (rig.to_global(hip.origin) - actor.global_position).slide(Vector3.UP)
	actor.global_position = anchor + offset - first_offset
	hip.origin -= rig.global_basis.inverse() * offset
	rig.set_bone_global_pose(actor.pelvis, hip)
	var blend := smoothstep(0.0, 0.17, elapsed)
	if blend < 1.0:
		for bone in entry_pose.size():
			rig.set_bone_pose(bone, entry_pose[bone].interpolate_with(rig.get_bone_pose(bone), blend))
	return elapsed >= duration
