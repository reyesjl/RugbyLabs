extends SkeletonModifier3D

const SkeletalLook = preload("res://gameplay/characters/skeletal_look.gd")
const CharacterMotion = preload("res://gameplay/characters/character_motion.gd")
const NOTICE_RADIUS := 9.0
const TURN_START := deg_to_rad(25.0)
const TURN_SETTLE := deg_to_rad(4.0)
const TURN_SPEED := deg_to_rad(105.0)
const TURN_ACCEL := deg_to_rad(230.0)

var coach: Node3D
var target := Vector3.INF
var glance := Vector2.ZERO
var turning := false
var turn_speed := 0.0
var step_time := 0.0
var walk: Animation
var leg_tracks: Dictionary[int, int] = {}
var neck: int
var head: int

func _ready() -> void:
	var rig := get_skeleton()
	neck = rig.find_bone("neck_01")
	head = rig.find_bone("Head")
	var animator: AnimationPlayer = coach.get_node("AnimationPlayer")
	walk = animator.get_animation(&"ClassicWalk")
	for joint in ["thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]:
		var track := CharacterMotion.bone_track(walk, joint, Animation.TYPE_ROTATION_3D)
		if track >= 0: leg_tracks[rig.find_bone(joint)] = track

func face_player(at: Vector3, dt: float, owns_stance: bool) -> void:
	if not owns_stance:
		turning = false
		turn_speed = 0.0
		return
	var offset := (at - coach.global_position).slide(Vector3.UP)
	var error := angle_difference(coach.global_rotation.y, atan2(offset.x, offset.z))
	if offset.length_squared() < 0.25 or offset.length_squared() > NOTICE_RADIUS * NOTICE_RADIUS:
		turning = false
	elif absf(error) < TURN_SETTLE:
		turning = false
	elif absf(error) > TURN_START:
		turning = true
	# If the player crosses directly behind him, finish turning over the same shoulder.
	if absf(error) > deg_to_rad(160.0) and absf(turn_speed) > 0.1:
		error = absf(error) * signf(turn_speed)
	var desired := clampf(error * 2.8, -TURN_SPEED, TURN_SPEED) if turning else 0.0
	turn_speed = move_toward(turn_speed, desired, TURN_ACCEL * dt)
	if is_zero_approx(turn_speed): return
	coach.rotation.y += turn_speed * dt
	step_time = fmod(step_time + walk.length * absf(turn_speed) * dt / deg_to_rad(90.0), walk.length)

func _process_modification_with_delta(dt: float) -> void:
	if not coach or head < 0 or neck < 0: return
	var rig := get_skeleton()
	# Borrow just the walk cycle's leg rotations for small steps under the idle upper body.
	var weight := 0.44 * smoothstep(0.08, TURN_SPEED, absf(turn_speed))
	if weight > 0.0:
		for bone in leg_tracks:
			var step := walk.rotation_track_interpolate(leg_tracks[bone], step_time)
			rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone).slerp(step, weight))
	var desired := Vector2.ZERO
	if target.is_finite():
		var offset := coach.to_local(target) - Vector3.UP * 1.65
		var bearing := atan2(offset.x, offset.z)
		if turning and absf(bearing) > deg_to_rad(160.0) and absf(turn_speed) > 0.1:
			bearing = absf(bearing) * signf(turn_speed)
		if turning or absf(bearing) < deg_to_rad(110.0):
			desired.x = clampf(bearing, -0.80, 0.80)
			desired.y = clampf(atan2(offset.y, Vector2(offset.x, offset.z).length()), -0.35, 0.40)
	glance = glance.lerp(desired, 1.0 - exp(-6.0 * dt))
	if glance.length_squared() < 0.000001: return
	for bone: int in [neck, head]:
		var share := 0.40 if bone == neck else 0.60
		var turn := Quaternion(Vector3.UP, glance.x * share) * Quaternion(Vector3.RIGHT, -glance.y * share)
		SkeletalLook.turn(rig, bone, coach.global_basis, turn)
