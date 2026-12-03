extends RefCounted

const Capture = preload("res://gameplay/contact/contact_motion.gd")
const BRAKE = preload("res://assets/gameplay_football/brake.tres")

var motion := Capture.new()
var classic_cut: Animation
var cut_bones := PackedInt32Array()
var time := 0.0
var weight := 0.0
var brake_entry_speed := 0.0

const RUN_PLANT_DURATION := 0.40
var run_plant: StringName
var run_plant_age := 0.0
var run_plant_weight := 0.0
var plant_armed := true
var outside_leg := 0
var boot_at := Vector3.INF

func reset() -> void:
	run_plant = &""
	plant_armed = true
	classic_cut = null
	motion.clip = null
	weight = 0.0
	brake_entry_speed = 0.0
	time = 0.0

# Read the change against incoming travel, before the controller accelerates.
# This layer supplies poses only; a stick reversal cannot add an impulse.
func read_turn(actor, dt: float, travel: Vector3, request: Vector3, enabled: bool) -> void:
	if not enabled:
		run_plant = &""
		plant_armed = true
		return
	var alignment := travel.normalized().dot(request.normalized())
	if run_plant != &"":
		run_plant_age += dt
		if run_plant_age >= RUN_PLANT_DURATION: run_plant = &""
		return
	if alignment > 0.90 or travel.length_squared() < 1.0:
		plant_armed = true
	if not plant_armed or travel.length() < 4.4 or request.length() < 4.4 or alignment > 0.26: return
	var turn := travel.normalized().cross(request.normalized()).y
	var right: bool = turn < 0.0 if absf(turn) > 0.10 else actor.recovery_foot() == 1
	run_plant = &"RunPlantRight" if right else &"RunPlantLeft"
	outside_leg = 1 if right else 0
	run_plant_weight = lerpf(0.48, 0.85, smoothstep(-0.26, 1.0, -alignment))
	run_plant_age = 0.0
	boot_at = Vector3.INF
	plant_armed = false

func update(actor, dt: float, cut_time: float, cut_duration: float, plant_side: int,
		braking: bool, speed: float) -> void:
	if cut_time < cut_duration:
		var animator: AnimationPlayer = actor.model.get_node("AnimationPlayer")
		var clip := animator.get_animation(&"ClassicStepRight" if plant_side < 0 else &"ClassicStepLeft")
		if clip != classic_cut:
			classic_cut = clip
			cut_bones.resize(clip.get_track_count())
			for i in cut_bones.size():
				cut_bones[i] = actor.skeleton.find_bone(clip.track_get_path(i).get_concatenated_subnames())
		time = classic_cut.length * cut_time / cut_duration
		weight = smoothstep(0.0, 0.065, cut_time) * (1.0 - smoothstep(cut_duration - 0.12, cut_duration, cut_time))
		motion.clip = null
		brake_entry_speed = 0.0
		return
	if classic_cut != null:
		classic_cut = null
		weight = 0.0
	if braking and brake_entry_speed == 0.0 and speed >= 3.5:
		motion.clip = BRAKE
		brake_entry_speed = speed
		var right: Vector3 = actor.to_local(actor.skeleton.to_global(actor.joint_position(actor.legs[0][2])))
		var left: Vector3 = actor.to_local(actor.skeleton.to_global(actor.joint_position(actor.legs[1][2])))
		# The source starts with the left boot farther forward.
		motion.mirror = 1.0 if left.z <= right.z else -1.0
	if braking and brake_entry_speed > 0.0:
		# Under constant deceleration, remaining stopping distance scales with v².
		var fraction := 1.0 - clampf(pow(speed / brake_entry_speed, 2.0), 0.0, 1.0)
		var distance := -BRAKE.position_track_interpolate(0, BRAKE.length).z * fraction
		var low := 0.0
		var high := BRAKE.length
		for i in 9:
			var mid := 0.5 * (low + high)
			if -BRAKE.position_track_interpolate(0, mid).z < distance:
				low = mid
			else:
				high = mid
		time = (low + high) * 0.5
		weight = move_toward(weight, smoothstep(0.2, 1.4, speed), dt * 10.0)
	else:
		brake_entry_speed = 0.0
		weight = move_toward(weight, 0.0, dt * 9.0)

# Sample the lower body in runner space. The main controller owns horizontal
# travel, the stance solve owns the planted boot, and the arms can keep passing.
func apply(actor) -> void:
	if run_plant != &"":
		var progress := run_plant_age / RUN_PLANT_DURATION
		var blend := smoothstep(0.0, 0.26, progress) * (1.0 - smoothstep(0.64, 1.0, progress))
		actor.apply_action(run_plant, actor.action_clips[run_plant].length * progress, blend * run_plant_weight)
		if progress >= 0.30 and progress < 0.75:
			var leg: PackedInt32Array = actor.legs[outside_leg]
			var ankle: Vector3 = actor.skeleton.to_global(actor.joint_position(leg[2]))
			if not boot_at.is_finite(): boot_at = ankle
			var anchored := ankle + (boot_at - ankle).slide(Vector3.UP).limit_length(0.16)
			var knee: Vector3 = actor.to_local(actor.skeleton.to_global(actor.joint_position(leg[1])))
			actor.aim_limb(leg, actor.to_local(anchored), knee, blend * run_plant_weight)
		return
	if weight <= 0.0:
		return
	if classic_cut != null:
		var rig: Skeleton3D = actor.skeleton
		for i in cut_bones.size():
			var joint := cut_bones[i]
			if joint < 0:
				continue
			match classic_cut.track_get_type(i):
				Animation.TYPE_ROTATION_3D:
					rig.set_bone_pose_rotation(joint, rig.get_bone_pose_rotation(joint).slerp(classic_cut.rotation_track_interpolate(i, time), weight))
				Animation.TYPE_POSITION_3D:
					rig.set_bone_pose_position(joint, rig.get_bone_pose_position(joint).lerp(classic_cut.position_track_interpolate(i, time), weight))
		return
	var hip: Vector3 = actor.to_local(actor.skeleton.to_global(actor.joint_position(actor.pelvis)))
	var drop := (motion.sample(Capture.Track.HIP, time).y - hip.y) * weight
	actor.model.position.y += drop
	hip.y += drop
	var to_rig: Basis = actor.skeleton.global_basis.inverse() * actor.global_basis
	for i in 2:
		var k := Capture.Track.R_KNEE if i == 0 else Capture.Track.L_KNEE
		var leg: PackedInt32Array = actor.legs[i]
		var ankle := hip + motion.sample(k+1, time)
		ankle.y = maxf(0.073, ankle.y)
		actor.aim_limb(leg, ankle, hip + motion.sample(k, time), weight)
		var toe: int = actor.forefeet[i]
		var boot := motion.sample(k+3, time) - motion.sample(k+1, time)
		actor.rotate_bone(leg[2], actor.joint_position(toe) - actor.joint_position(leg[2]), to_rig * boot, weight)
