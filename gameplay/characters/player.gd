extends CharacterBody3D

const CharacterMotion = preload("res://gameplay/characters/character_motion.gd")
const SkeletalLook = preload("res://gameplay/characters/skeletal_look.gd")
const Ball = preload("res://gameplay/ball/rugby_ball.gd")
const PlayerAppearance = preload("res://gameplay/characters/player_appearance.gd")
const PracticeLineup = preload("res://gameplay/characters/practice_lineup.gd")
const NUMBERED_BACK := preload("res://assets/kit/numbered_back.gdshader")
const ATHLETE_PATH := "res://assets/rugby08_player.glb"
const PRACTICE_KIT := preload("res://assets/kit/practice.tres")
# Surfaces of the Rugby 08 Carrier mesh, in the body exporter's primitive order.
enum KitSurface { SHIRT = 2, SHORTS, BACK, COLLAR, SOCKS }
static var practice_back: ShaderMaterial
const MAX_SPEED := 7.4
const SUSTAINABLE_SPEED := 5.7
const TIRED_RUN_SPEED := 5.9
const LOW_STAMINA := 0.30
const SPRINT_SECONDS := 8.0
const REST_SECONDS := 10.0
const SPRINT_TUCK_ENTER := MAX_SPEED * 0.88
const SPRINT_TUCK_EXIT := MAX_SPEED * 0.80
const FieldStep = preload("res://gameplay/characters/field_step.gd")
const CLASSIC_GAITS := [&"ClassicStand", &"ClassicWalk", &"ClassicJog", &"ClassicSprint"]

var stamina := 1.0
var field_step := FieldStep.new()
var running_pass := false
var action_clips: Dictionary[StringName, Animation] = {}
var action_bones: Dictionary[StringName, PackedInt32Array] = {}
@export var athlete_scene: PackedScene
var model: Node3D
var skeleton: Skeleton3D
var locomotion := AnimationTree.new()
var ball_socket := Node3D.new()
var try_plant_grip := Transform3D.IDENTITY
var sprint_arm := 0
var sprint_tuck := 0.0
var shuffle_half_width := 0.18
var shuffle_ankle_height := 0.085
# Signed fend travels through zero (two hands on the ball) on each arm change.
const FEND_PLANT_TIME := 5.0 / 15.0
var fend := 0.0
var fend_windup_time := 0.0
var fend_target := Vector3.ZERO
var fend_target_side := 0
var fend_support := Vector3.ZERO
var counter_clip: StringName
# Keep each move's reaction rotation across defenders and practice retries.
var successful_fends := 0
var successful_bumps := 0
var counter_time := 0.0
var counter_weight := 0.0
var counter_released := false
var counter_right := Vector3.RIGHT
var counter_hand := 0
var counter_patch := Vector3.ZERO
var brush_side := 0
var brush_elapsed := 0.0
const BRUSH_STEP := 0.38
var bump_clip: StringName
var bump_time := 0.0
var cut_feint := 0.0
var cut_unload := 0.0
var cut_square := 0.0
var plant_weight := 0.0
var plant_side := 1
var plant_position := Vector3.ZERO
var finger_sides: Dictionary[int, int] = {}
var stride_speed := 0.0
var last_motion := Vector3.ZERO
var last_yaw := 0.0
var lean := 0.0
var pitch_lean := 0.0
var step_phase := 0.0
var step_weight := 0.0
var legs: Array[PackedInt32Array] = []
var forefeet := PackedInt32Array()
var sprint_plants: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var sprint_planted := [false, false]
var foot_plants: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var plant_yaws := [0.0, 0.0]
var swing_yaws := [0.0, 0.0]
var swing_feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var pelvis: int
var head: int
var head_rest_forward: Vector3
var head_rest_up: Vector3
var ball_look := Vector2.ZERO
var catch_turn := 0.0
var receive_clip: StringName
const CATCH_CONTACT := 8.0 / 15.0
var leap_time := -1.0
# Keep the caught oval on the reaching side as the original dive slides.
var dive_grip_offset := Vector3.ZERO
var dive_held_grip := Transform3D.IDENTITY
var leap_contact := Vector3.ZERO
var gather_reach := preload("res://gameplay/ball/gather_reach.gd").new()
var leap_motion := Vector3.ZERO
const HIGH_CATCH = preload("res://assets/jump_catch.tres")
# DCJHRA3: blend in at pose 9, leave the ground at 11, land at 22, release at 25.
const LEAP_PLANT := 2.0 / 15.0
const LEAP_AIR := 11.0 / 15.0
const LEAP_END := 16.0 / 15.0
const HIGH_BALL := 1.95
const HIGH_GRIP_HEIGHT := 2.35
const CONTEST_RADIUS := 5.0
const JUMP_ASSIST_REACH := 1.05
const JUMP_ASSIST_SPEED := 1.8
var neck: int
var right_collar: int
var left_collar: int
var chest: int
var upper_spine: int
var lower_spine: int
var right_arm := PackedInt32Array()
var left_arm := PackedInt32Array()
enum HandShape { GRIP, RELEASE, RUN }
var run_rotations: Dictionary[int, Quaternion] = {}
var grip_rotations: Dictionary[int, Quaternion] = {}
var release_rotations: Dictionary[int, Quaternion] = {}

func sprint_speed() -> float:
	return lerpf(TIRED_RUN_SPEED, MAX_SPEED, smoothstep(0.0, LOW_STAMINA, stamina))

# Predicted time to meet a moving runner (or arrive at a fixed landing point).
func time_to_play(motion: Vector3, at: Vector3, travel: Vector3) -> float:
	var pace := sprint_speed()
	var gap := (at - global_position).slide(Vector3.UP)
	var lead := clampf(gap.length() / pace, 0.0, 1.2)
	var path := gap + travel.slide(Vector3.UP) * lead
	var direction := path.normalized()
	var facing := -global_basis.z
	return maxf(0.0, path.length() - motion.dot(direction) * 0.25) / pace + (1.0 - facing.dot(direction)) * 0.13

func advance_stamina(dt: float, pace: float) -> void:
	if pace > SUSTAINABLE_SPEED:
		# Relative effort keeps a tired runner at full stick from recharging by slowing down.
		var effort := clampf((pace - SUSTAINABLE_SPEED) / (sprint_speed() - SUSTAINABLE_SPEED), 0.0, 1.0)
		stamina = maxf(0.0, stamina - dt * effort / SPRINT_SECONDS)
	else:
		var recovery := 1.0 - smoothstep(1.8, SUSTAINABLE_SPEED, pace)
		stamina = minf(1.0, stamina + dt * recovery / REST_SECONDS)

func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	if not athlete_scene: athlete_scene = load(ATHLETE_PATH)
	model = CharacterMotion.instantiate(athlete_scene)
	model.rotation.y = PI # The imported athlete faces +Z. Gameplay forward is -Z.
	add_child(model)
	skeleton = CharacterMotion.skeleton_of(model)
	pelvis = skeleton.find_bone("pelvis")
	head = skeleton.find_bone("Head")
	var runner_to_rig := skeleton.global_basis.inverse() * global_basis
	head_rest_forward = skeleton.get_bone_global_rest(head).basis.inverse() * runner_to_rig * Vector3.FORWARD
	head_rest_up = skeleton.get_bone_global_rest(head).basis.inverse() * runner_to_rig * Vector3.UP
	neck = skeleton.find_bone("neck_01")
	right_collar = skeleton.find_bone("clavicle_r")
	left_collar = skeleton.find_bone("clavicle_l")
	chest = skeleton.find_bone("spine_03")
	upper_spine = skeleton.find_bone("spine_02")
	lower_spine = skeleton.find_bone("spine_01")
	for side in ["r", "l"]:
		var leg := PackedInt32Array()
		for joint in ["thigh_", "calf_", "foot_"]:
			leg.append(skeleton.find_bone(joint + side))
		legs.append(leg)
		forefeet.append(skeleton.find_bone("ball_" + side))
		var arm := PackedInt32Array()
		for joint in ["upperarm_", "lowerarm_", "hand_", "middle_01_"]:
			arm.append(skeleton.find_bone(joint + side))
		if side == "r":
			right_arm = arm
		else:
			left_arm = arm
	configure_body()
	var blends := AnimationNodeBlendSpace1D.new()
	# The clips lead with the same foot but have different stride durations.
	blends.sync_mode = AnimationNodeBlendSpace1D.SYNC_MODE_CYCLIC_MUTABLE
	blends.min_space = 0.0
	blends.max_space = MAX_SPEED
	var animator := model.get_node("AnimationPlayer") as AnimationPlayer
	for clip_name: StringName in animator.get_animation_list():
		var clip := animator.get_animation(clip_name)
		action_clips[clip_name] = clip
		var bones := PackedInt32Array()
		for t in clip.get_track_count():
			var bone := skeleton.find_bone(clip.track_get_path(t).get_concatenated_subnames())
			if clip_name.begins_with("RunPlant") and bone != pelvis and not (bone in legs[0] or bone in legs[1] or bone in forefeet):
				bone = -1
			if "Pass" in clip_name or clip_name.begins_with("FendCarrier") or clip_name.begins_with("Catch"):
				# Godot adds rest keys to the unanimated legs of upper-body clips.
				var ancestor := bone
				while ancestor >= 0 and ancestor != lower_spine:
					ancestor = skeleton.get_bone_parent(ancestor)
				if ancestor < 0: bone = -1
			bones.append(bone)
		action_bones[clip_name] = bones
	bind_actions(HIGH_CATCH)
	var speeds := [0.0, 1.6, 4.2, MAX_SPEED]
	for i in speeds.size():
		var node := AnimationNodeAnimation.new()
		node.animation = CLASSIC_GAITS[i]
		blends.add_blend_point(node, speeds[i], -1, CLASSIC_GAITS[i])
	model.add_child(locomotion)
	locomotion.anim_player = locomotion.get_path_to(animator)
	locomotion.root_node = animator.root_node
	locomotion.tree_root = blends
	locomotion.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	locomotion.active = true
	add_child(ball_socket)
	pose(0.0, Vector3.ZERO, 0, 0.0, 0.0, 0.0, 0.0)

func wear_practice_kit(enabled: bool) -> void:
	# The starter appearances share the original kit UVs and mesh surface order.
	var numbered := athlete_scene.resource_path in PracticeLineup.MODELS
	if not numbered and athlete_scene.resource_path != ATHLETE_PATH and athlete_scene.resource_path not in PlayerAppearance.MODELS.values(): return
	var carrier: MeshInstance3D = skeleton.get_node("Carrier")
	if enabled and not practice_back:
		practice_back = PRACTICE_KIT.duplicate()
		practice_back.set_shader_parameter("jersey_back", true)
	for surface: int in KitSurface.values():
		var material := practice_back if surface == KitSurface.BACK else PRACTICE_KIT
		if enabled and numbered and surface == KitSurface.BACK:
			material = numbered_back(carrier.mesh.surface_get_material(surface), false)
		carrier.set_surface_override_material(surface, material if enabled else null)

static func numbered_back(source: StandardMaterial3D, blue: bool) -> ShaderMaterial:
	var key := &"_rugby_blue_number" if blue else &"_rugby_training_number"
	if not source.has_meta(key):
		var back := ShaderMaterial.new()
		back.shader = NUMBERED_BACK
		back.set_shader_parameter(&"print_texture", source.albedo_texture)
		if blue: back.set_shader_parameter(&"shirt", Color("#255496"))
		source.set_meta(key, back)
	return source.get_meta(key)

func configure_body() -> void:
	for side in ["r", "l"]:
		build_finger_pose(side, HandShape.GRIP, grip_rotations)
		build_finger_pose(side, HandShape.RELEASE, release_rotations)
		build_finger_pose(side, HandShape.RUN, run_rotations)
	var ankle := skeleton.get_bone_global_rest(legs[0][2]).origin
	var hip := skeleton.get_bone_global_rest(legs[0][0]).origin
	shuffle_half_width = absf(hip.x) + 0.08
	shuffle_ankle_height = ankle.y

func reset_pose() -> void:
	brush_side = 0
	leap_time = -1.0
	receive_clip = &""
	fend_windup_time = 0.0
	bump_clip = &""
	counter_weight = 0.0
	counter_hand = 0
	sprint_arm = 0
	sprint_tuck = 0.0
	ball_look = Vector2.ZERO
	field_step.reset()
	sprint_planted.fill(false)
	model.basis = Basis(Vector3.UP, PI)
	stride_speed = 0.0
	last_motion = Vector3.ZERO
	last_yaw = rotation.y
	lean = 0.0
	pitch_lean = 0.0
	step_phase = 0.0
	step_weight = 0.0
	model.position = Vector3.ZERO
	pose(0.0, Vector3.ZERO, 0, 0.0, 0.0, 0.0, 0.0)

# Gather and extension are separate so a held trigger can stay prepared mid-stride.
func pose(dt: float, movement: Vector3, side: int, gather: float, extension: float,
		power: float, follow_weight: float, pass_aim := Vector3.ZERO, released := 0.0, carry_weight := 1.0, free_run := 0.0, sprint_carry := false, pass_stroke := 0.0, pass_style := 1.0) -> void:
	stride_speed = move_toward(stride_speed, movement.length(), dt * 17.0)
	locomotion.set("parameters/blend_position", stride_speed)
	# Some clips omit this constant track. Remove the previous procedural roll
	# before sampling so repeated cuts cannot accumulate a sideways bend.
	skeleton.reset_bone_pose(lower_spine)
	skeleton.reset_bone_pose(neck)
	skeleton.reset_bone_pose(head)
	skeleton.reset_bone_pose(right_collar)
	skeleton.reset_bone_pose(left_collar)
	# Shorten the 0.60 s running cycle gradually as the player opens their stride.
	locomotion.advance(dt * lerpf(1.0, 1.23, smoothstep(4.2, MAX_SPEED, stride_speed)))
	if counter_released:
		counter_weight = move_toward(counter_weight, 0.0, dt * 8.0)
	if counter_weight > 0.0:
		pose_fend_pivot()
	pose_footwork(dt, movement)
	field_step.apply(self)
	ground_sprint_feet(movement)
	if brush_side != 0:
		brush_elapsed += dt
		if brush_elapsed >= BRUSH_STEP: brush_side = 0
	pose_contact_stance()
	if leap_time >= 0.0:
		pose_catch_leap()
	# Bring the elbows in and lean over the ball as the runner comes up to pace.
	var forward_speed := movement.dot(-global_basis.z)
	var compact := smoothstep(1.6, 4.2, forward_speed) * (1.0 - step_weight)
	compact *= (1.0 - cut_square) * (1.0 - absf(fend))
	compact *= 1.0 - 0.45 * smoothstep(5.5, MAX_SPEED, forward_speed)
	var running_pitch := deg_to_rad(-8.0) * compact
	turn_spine(upper_spine, Quaternion(Vector3.RIGHT, running_pitch))
	turn_spine(neck, Quaternion(Vector3.RIGHT, -0.55 * running_pitch))
	if fend_target_side != 0:
		# Bring the reaching shoulder through the EA torso swing as the hand plants.
		turn_spine(chest, Quaternion(Vector3.UP, 0.30 * fend))
		turn_spine(upper_spine, Quaternion(Vector3.BACK, -0.18 * fend))
	# The hips keep the stride. Counterturn and tilt the ribcage over the loaded hip.
	var coil := gather * (1.0 - extension)
	var turn := side * deg_to_rad(lerpf(9.0, 29.0, power)*coil - lerpf(35.0, 69.0, power)*extension)
	var tilt := -side * deg_to_rad(lerpf(7.0, 20.0, power)*coil)
	var shoulder_line := joint_position(right_arm[0]) - joint_position(left_arm[0])
	shoulder_line = global_basis.inverse() * skeleton.global_basis * shoulder_line
	var stride_yaw := atan2(-shoulder_line.z, shoulder_line.x)
	var square_shoulders := maxf(0.35 * compact, 0.70 * cut_square)
	if square_shoulders > 0.0:
		var unwind := -stride_yaw * square_shoulders
		turn_spine(upper_spine, Quaternion(Vector3.UP, unwind * 0.5))
		turn_spine(chest, Quaternion(Vector3.UP, unwind * 0.5))
		stride_yaw += unwind
	var captured_pass := side != 0 and gather * follow_weight > 0.0
	if captured_pass:
		pose_classic_pass(side, gather, pass_stroke, follow_weight, pass_style)
	elif side != 0:
		var wind := Quaternion(Vector3.UP, turn*follow_weight) * Quaternion(Vector3.BACK, tilt*follow_weight)
		turn_spine(upper_spine, Quaternion.IDENTITY.slerp(wind, 0.45))
		turn_spine(chest, Quaternion.IDENTITY.slerp(wind, 0.55))
	var windup_weight := 0.30 * absf(fend) * (1.0 - counter_weight)
	if windup_weight > 0.0:
		var clip := &"FendCarrierMirrored" if fend < 0.0 else &"FendCarrier"
		apply_action(clip, fend_windup_time, windup_weight, true, 0.85)
	if counter_weight > 0.0:
		apply_action(counter_clip, FEND_PLANT_TIME + counter_time, counter_weight, true, 0.85)
	# Pose 9 is the end of the palm plant. Give the whole arm, including
	# wrist rotation, back to the capture as the hand sweeps off the chest.
	var fend_follow := counter_weight * smoothstep(0.08, 4.0 / 15.0, counter_time)
	var bump_weight := 0.0
	if bump_clip != &"":
		var end := action_clips[bump_clip].length
		bump_weight = smoothstep(0.0, 0.07, bump_time) * (1.0 - smoothstep(end - 0.18, end, bump_time))
		apply_action(bump_clip, bump_time, bump_weight)
	var chest_at := to_local(skeleton.to_global(joint_position(chest)))
	var stride_frame := Basis(Vector3.UP, stride_yaw)
	var shoulder_frame := Basis(Vector3.UP, stride_yaw + turn*follow_weight)
	var carry := Vector3(0.0, -0.085, -0.31)
	carry.z += 0.032 * compact
	var center := chest_at + stride_frame * carry
	if bump_weight > 0.0:
		var left_palm := joint_position(left_arm[2]).lerp(joint_position(left_arm[3]), 0.73)
		var right_palm := joint_position(right_arm[2]).lerp(joint_position(right_arm[3]), 0.73)
		var between := (left_palm + right_palm) * 0.5
		# As the outside arm swings free, keep the ball against the carrying palm.
		var carrying_palm := right_palm if bump_clip.ends_with("Mirrored") else left_palm
		var grip := carrying_palm + (between - carrying_palm).limit_length(Ball.RADII.x)
		center = center.lerp(to_local(skeleton.to_global(grip)), bump_weight)
	if side != 0:
		var hip := Vector3(-side*lerpf(0.14, 0.225, power), -lerpf(0.19, 0.275, power), -0.255)
		var loaded := chest_at + (stride_frame*carry).lerp(hip.rotated(Vector3.UP, 0.55*stride_yaw), gather)
		# Pick a line in the runner's facing frame. Rotating this path with the
		# chest would swing the hands in a circle and send the last push forwards.
		var aim := pass_aim.normalized()
		var finish := chest_at + stride_frame * Vector3(side*lerpf(0.30, 0.37, power), -0.085, -0.25)
		var lead := loaded + stride_frame * Vector3(side*0.11, 0.035, -0.10)
		center = loaded.bezier_interpolate(lead, finish-aim*0.18, finish, extension)
		if captured_pass:
			# Follow the captured hands across the body while retaining room
			# for the drill ball and the reach of the trailing arm.
			var hands := (joint_position(right_arm[2]) + joint_position(left_arm[2])) * 0.5
			var between := to_local(skeleton.to_global(hands))
			center = center.lerp(between, 0.50 * gather * follow_weight)
	# Keep the carrying side through small losses of pace while steering.
	var speed := movement.length()
	if sprint_carry and sprint_arm == 0 and speed >= SPRINT_TUCK_ENTER:
		sprint_arm = -1 if randi_range(0, 1) == 0 else 1
	var tucking := sprint_carry and sprint_arm != 0 and speed >= SPRINT_TUCK_EXIT
	sprint_tuck = move_toward(sprint_tuck, 1.0 if tucking else 0.0, dt * (6.0 if tucking else 10.0))
	if not tucking and (sprint_tuck == 0.0 or dt == 0.0):
		sprint_arm = 0
		sprint_tuck = 0.0
	var sprint_grip := smoothstep(0.0, 1.0, sprint_tuck) * (1.0 - maxf(gather, maxf(absf(fend), bump_weight))) * carry_weight * (1.0 - counter_weight)
	var arm_extension := lerpf(fend, float(counter_hand), counter_weight)
	if counter_hand != 0 and counter_weight > 0.0 and not counter_released:
		arm_extension = float(counter_hand)
	var fend_side := signf(arm_extension)
	var tuck := smoothstep(0.0, 0.64, absf(arm_extension))
	var reach := smoothstep(0.52, 1.0, absf(arm_extension))
	var tucked_ball := chest_at + stride_frame * Vector3(-fend_side * 0.18, -0.15, -0.215)
	# Let the ball and supporting forearm travel together a few centimetres
	# along the ribs, in phase with that shoulder's authored swing.
	var carry_swing := 0.0
	if sprint_grip > 0.0:
		var carry_arm := right_arm if sprint_arm > 0 else left_arm
		var elbow_direction := joint_position(carry_arm[0]).direction_to(joint_position(carry_arm[1]))
		carry_swing = (skeleton.global_basis * elbow_direction).normalized().dot(-global_basis.z)
	var sprint_ball := Vector3(sprint_arm * 0.19, -0.11 + carry_swing * 0.022, -0.16 - carry_swing * 0.050)
	center = center.lerp(chest_at + stride_frame * sprint_ball, sprint_grip)
	center = center.lerp(tucked_ball, tuck)
	ball_socket.position = center
	# The ball mesh's long axis is Y. Tip it from vertical into the hip load.
	var upright := stride_frame.get_rotation_quaternion()
	var pass_orientation := Quaternion.from_euler(Vector3(-0.2, lerp_angle(stride_yaw-side*0.35, -side*1.48, extension), side*0.15)) * Quaternion(Vector3.RIGHT, PI/2.0)
	ball_socket.quaternion = upright.slerp(pass_orientation, gather)
	ball_socket.quaternion = ball_socket.quaternion.slerp(upright * Quaternion(Vector3.RIGHT, -0.78), maxf(tuck, sprint_grip))
	var arm_swing := (1.0 - maxf(bump_weight, counter_weight)) * free_run * smoothstep(1.7, 3.2, forward_speed)
	if leap_time < 0.0 and maxf(arm_swing, sprint_grip) > 0.0:
		pose_running_arms(maxf(arm_swing, sprint_grip))
	var contact := follow_weight if side != 0 else carry_weight
	for arm_side: int in [1, -1]:
		var right := arm_side == 1
		var arm := right_arm if right else left_arm
		var weight := contact * (1.0 - sprint_grip) if arm_side == -sprint_arm else contact
		weight *= 1.0 - bump_weight
		if arm_side == counter_hand:
			weight *= 1.0 - fend_follow
		if weight <= 0.0:
			continue
		var carry_wrist := center + stride_frame * Vector3(arm_side*0.129, -0.015, 0.102)
		var target := carry_wrist
		var elbow_lift := 0.04*coil
		var pole := chest_at + shoulder_frame * Vector3(arm_side*(0.43+0.09*coil), -0.31+elbow_lift+0.13*extension, -0.09-0.23*extension-0.23*coil)
		pole += shoulder_frame * Vector3(-arm_side * 0.15, -0.045, 0.09) * compact * (1.0 - maxf(gather, extension))
		if arm_side == -side and coil > 0.0:
			var shoulder := to_local(skeleton.to_global(joint_position(arm[0])))
			var outward := shoulder_frame.x * arm_side
			var raised_pole := shoulder + outward*0.19 + Vector3.UP*0.26 + stride_frame.z*0.14
			pole = pole.lerp(raised_pole, coil)
		if captured_pass:
			pole = pole.lerp(to_local(skeleton.to_global(joint_position(arm[1]))), 0.75 * gather * follow_weight)
		var is_fending_arm := arm_side == fend_side
		var fend_direction := Vector3(arm_side * 0.62, 0.0, -0.785).normalized()
		var underarm_grip := maxf(tuck if not is_fending_arm else 0.0, sprint_grip if arm_side == sprint_arm else 0.0)
		if is_fending_arm and reach > 0.0:
			var shoulder := to_local(skeleton.to_global(joint_position(arm[0])))
			var length := joint_position(arm[0]).distance_to(joint_position(arm[1])) + joint_position(arm[1]).distance_to(joint_position(arm[2]))
			var endpoint := shoulder + fend_direction * (length * 0.98)
			var planted := counter_weight > 0.0 and counter_hand == arm_side and not counter_released
			if fend_target_side == arm_side or planted:
				var surface_point := to_local(counter_patch if planted else fend_target)
				fend_direction = shoulder.direction_to(surface_point)
				# Solve to the wrist, leaving room for the palm facing the surface.
				var normal := -arm_side * fend_direction
				var across_palm := normal.cross(Vector3.UP).normalized()
				var palm_frame := Basis(normal, across_palm.cross(normal), across_palm)
				endpoint = surface_point - palm_frame * (skeleton.get_bone_rest(arm[3]).origin * 0.73)
			target = target.lerp(endpoint, reach)
			pole = pole.lerp(shoulder + Vector3(arm_side * 0.34, -0.18, -0.12), reach)
		if counter_weight > 0.0:
			pole = pole.lerp(to_local(skeleton.to_global(joint_position(arm[1]))), counter_weight)
		if underarm_grip > 0.0:
			# Wrist under the near end, elbow by the ribs, palm around the outside panel.
			target = target.lerp(center + stride_frame * Vector3(arm_side * 0.078, -0.078, 0.072), underarm_grip)
			var support_elbow := Vector3(arm_side * 0.30, -0.39, 0.04 - carry_swing * sprint_grip * 0.08)
			pole = pole.lerp(chest_at + stride_frame * support_elbow, underarm_grip)
		var along := Vector3(-arm_side*0.21, 0.06, -0.976).normalized()
		var across := along.cross(Vector3.UP).normalized()
		var facing := (stride_frame * Basis(across, along, across.cross(along))).get_rotation_quaternion()
		if side != 0 and gather > 0.0:
			facing = pose_pass_arm(arm, arm_side, target, pole, facing, gather, pass_aim, released, weight)
		else:
			aim_limb(arm, target, pole, weight, is_fending_arm and reach > 0.0)
		align_wrist(arm[2], facing, weight)
		if reach > 0.0 and is_fending_arm:
			var palm_x := -arm_side * fend_direction
			var palm_z := palm_x.cross(Vector3.UP).normalized()
			var palm := Basis(palm_x, palm_z.cross(palm_x).normalized(), palm_z)
			align_wrist(arm[2], palm.get_rotation_quaternion(), reach * (1.0 - fend_follow))

	# Keep the locomotion clips' clenched hands out of the handling animation.
	var opening := maxf(released, 1.0 - carry_weight)
	for bone: int in grip_rotations:
		var finger_open := maxf(opening, reach) if finger_sides[bone] == fend_side else opening
		var fingers := grip_rotations[bone].slerp(release_rotations[bone], finger_open)
		var swing := maxf(arm_swing, sprint_grip if finger_sides[bone] == -sprint_arm else 0.0)
		skeleton.set_bone_pose_rotation(bone, fingers.slerp(run_rotations[bone], swing))

# Layer the recorded change in pelvic yaw on the running pelvis. The legs
# retain their gait; solve the low boot back onto its pre-turn footprint.
func pose_fend_pivot() -> void:
	var clip := action_clips[counter_clip]
	var hip_track := CharacterMotion.bone_track(clip, "pelvis", Animation.TYPE_ROTATION_3D)
	var plant := clip.rotation_track_interpolate(hip_track, FEND_PLANT_TIME)
	var sample := clip.rotation_track_interpolate(hip_track, FEND_PLANT_TIME + counter_time)
	var parent := skeleton.get_bone_parent(pelvis)
	var axes := (global_basis.inverse() * skeleton.global_basis * skeleton.get_bone_global_pose(parent).basis).orthonormalized()
	var change := axes * Basis(sample * plant.inverse()) * axes.inverse()
	var yaw := atan2(change.z.x, change.z.z)
	var support := legs[0] if joint_position(legs[0][2]).y < joint_position(legs[1][2]).y else legs[1]
	var ankle := to_local(skeleton.to_global(joint_position(support[2])))
	var boot := skeleton.get_bone_global_pose(support[2]).basis.orthonormalized()
	turn_spine(pelvis, Quaternion(Vector3.UP, yaw * 0.72 * counter_weight))
	var knee := to_local(skeleton.to_global(joint_position(support[1])))
	var planted := 1.0 - smoothstep(0.10, 0.20, ankle.y)
	aim_limb(support, ankle, knee, planted)
	var calf := skeleton.get_bone_global_pose(support[1]).basis.orthonormalized()
	var foot := skeleton.get_bone_pose_rotation(support[2])
	skeleton.set_bone_pose_rotation(support[2], foot.slerp((calf.inverse() * boot).get_rotation_quaternion(), planted))

# SH200B poses 8..19. Hold pose 11 at full gather, release at 14,
# then let the shoulders and elbows carry through to pose 19.
func pose_classic_pass(side: int, gather: float, stroke: float, follow: float, style: float) -> void:
	var suffix := "Left" if side < 0 else "Right"
	var names := ["ShortPass", "RunningPass" if running_pass else "ClassicPass", "LongPass" if running_pass else "StandingLongPass"]
	var lower := mini(floori(style), 1)
	var mix := style - lower
	var frame := 3.0 * gather + 3.0 * minf(stroke, 1.0) + 5.0 * maxf(stroke - 1.0, 0.0)
	var weight := gather * follow
	# Crossfade the windup while charging, including a release between two takes.
	if mix < 1.0:
		apply_action(names[lower] + suffix, frame / 15.0, weight * (1.0 - mix) / (1.0 - weight * mix), true)
	if mix > 0.0:
		apply_action(names[lower + 1] + suffix, frame / 15.0, weight * mix, true)

func bind_actions(library: AnimationLibrary) -> void:
	for name in library.get_animation_list():
		if action_clips.has(name): continue
		var clip := library.get_animation(name)
		var bones := PackedInt32Array()
		for track in clip.get_track_count():
			bones.append(skeleton.find_bone(clip.track_get_path(track).get_concatenated_subnames()))
		action_clips[name] = clip
		action_bones[name] = bones

func apply_action(clip_name: StringName, time: float, weight: float, upper_body := false, torso_weight := 0.65) -> void:
	var clip := action_clips[clip_name]
	var bones := action_bones[clip_name]
	for i in bones.size():
		var bone := bones[i]
		if bone < 0: continue
		match clip.track_get_type(i):
			Animation.TYPE_ROTATION_3D:
				var rotation := clip.rotation_track_interpolate(i, time)
				if upper_body and bone == lower_spine:
					var hips := skeleton.get_bone_global_pose(pelvis).basis.orthonormalized()
					var rest := skeleton.get_bone_global_rest(pelvis).basis.orthonormalized()
					rotation = (hips.inverse() * rest).get_rotation_quaternion() * rotation
				# Keep the runner upright through the low windup of the source take.
				var influence := weight * torso_weight if upper_body and bone in [lower_spine, upper_spine, chest] else weight
				skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(rotation, influence))
			Animation.TYPE_POSITION_3D:
				skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone).lerp(clip.position_track_interpolate(i, time), weight))

# Keep the authored swing and bring the elbows alongside the ribs.
func pose_running_arms(weight: float) -> void:
	var runner_to_rig := skeleton.global_basis.inverse() * global_basis
	var sprint := smoothstep(4.2, SPRINT_TUCK_ENTER, stride_speed)
	for i in 2:
		var arm := right_arm if i == 0 else left_arm
		var side := 1.0 if i == 0 else -1.0
		var upper := (runner_to_rig.inverse() * (joint_position(arm[1]) - joint_position(arm[0]))).normalized()
		var lower := (runner_to_rig.inverse() * (joint_position(arm[2]) - joint_position(arm[1]))).normalized()
		var width := clampf(side * upper.x, 0.035, lerpf(0.13, 0.20, sprint))
		upper = upper.slide(Vector3.RIGHT).normalized() * sqrt(1.0 - width * width) + Vector3.RIGHT * (side * width)
		# Amplify the clip's own elbow fold and release so the forearm
		# trails the shoulder through the reversal on each side.
		var elbow_axis := upper.cross(lower).normalized()
		if elbow_axis.is_zero_approx():
			elbow_axis = Vector3.RIGHT
		var opening := (-upper).angle_to(lower)
		var swing := smoothstep(-0.31, 0.78, upper.z)
		var target := deg_to_rad(lerpf(67.0, 118.0, swing))
		var adjustment := (target - opening) * smoothstep(2.0, 4.2, stride_speed)
		lower = lower.rotated(elbow_axis, -adjustment)
		rotate_bone(arm[0], joint_position(arm[1]) - joint_position(arm[0]), runner_to_rig * upper, weight)
		rotate_bone(arm[1], joint_position(arm[2]) - joint_position(arm[1]), runner_to_rig * lower, weight)
		var along := (lower + Vector3.DOWN * 0.08).normalized()
		var across := Vector3.RIGHT.slerp(elbow_axis, 0.55 * sprint).slide(along).normalized()
		align_wrist(arm[2], Basis(across, along, across.cross(along)).get_rotation_quaternion(), weight)

# Swing the right instep through the dropped ball, then blend back into the stride.
const KICK_CONTACT := Vector3(0.15, 0.36, -0.48)
enum Kick { CHIP, PUNT, GRUBBER, DROP_GOAL, RESTART }

static func kick_contact(kind: Kick) -> Vector3:
	match kind:
		Kick.DROP_GOAL: return Vector3(0.14, 0.23, -0.49)
		Kick.PUNT: return Vector3(0.15, 0.43, -0.54)
		Kick.GRUBBER: return Vector3(0.15, 0.25, -0.44)
	return KICK_CONTACT

var kick_support := Vector3.ZERO

func look_at_ball(at: Vector3, attention: float, dt: float, tracking_kick := false) -> void:
	var eye := to_local(skeleton.to_global(joint_position(head)))
	var direction := to_local(at) - eye
	var flat := direction.slide(Vector3.UP)
	var bearing := atan2(-direction.x, -direction.z)
	var visible_weight := 1.0 - smoothstep(deg_to_rad(100.0), deg_to_rad(140.0), absf(bearing)) * smoothstep(0.10, 0.55, flat.length())
	var gaze := global_basis.inverse() * skeleton.global_basis * skeleton.get_bone_global_pose(head).basis * head_rest_forward
	if tracking_kick and direction.z > 0.0 and absf(catch_turn) > 0.08:
		visible_weight = maxf(visible_weight, smoothstep(0.08, 0.55, absf(catch_turn)))
		if absf(bearing) > PI * 0.75: bearing = signf(catch_turn) * absf(bearing)
	var yaw := angle_difference(atan2(-gaze.x, -gaze.z), bearing) * smoothstep(0.10, 0.55, flat.length())
	var pitch := atan2(direction.y, flat.length()) - atan2(gaze.y, gaze.slide(Vector3.UP).length())
	var target := Vector2(clampf(yaw, -1.0, 1.0), clampf(pitch, -0.65, 0.78)) * attention * visible_weight
	ball_look = ball_look.lerp(target, 1.0 - exp(-9.0 * dt)).move_toward(target, 0.03 * dt)
	if ball_look.is_zero_approx():
		return
	var rotation_to_ball := Quaternion(Vector3.UP, ball_look.x) * Quaternion(Vector3.RIGHT, ball_look.y)
	turn_spine(neck, Quaternion.IDENTITY.slerp(rotation_to_ball, 0.58))
	turn_spine(head, Quaternion.IDENTITY.slerp(rotation_to_ball, 0.42))

func turn_to_receive(local_ball: Vector3, interest: float, dt: float, shoulder_read := 0.0) -> void:
	var bearing := atan2(-local_ball.x, -local_ball.z)
	var visible := 1.0 - smoothstep(deg_to_rad(108.0), deg_to_rad(137.0), absf(bearing))
	var desired := clampf(bearing, -0.9, 0.9) * interest * visible * smoothstep(0.08, 0.40, absf(local_ball.x))
	if shoulder_read > 0.0:
		# Remember the chosen shoulder as a rear ball crosses the runner's centreline.
		var side := signf(bearing)
		if absf(local_ball.x) < 0.25:
			side = signf(catch_turn) if absf(catch_turn) > 0.05 else 1.0
		desired = lerpf(desired, side * 0.85, shoulder_read)
	catch_turn = lerpf(catch_turn, desired, 1.0 - exp(-13.0 * dt))
	turn_spine(lower_spine, Quaternion(Vector3.UP, catch_turn * 0.4))
	turn_spine(upper_spine, Quaternion(Vector3.UP, catch_turn * 0.6))

func air_reach_weight(local_ball: Vector3) -> float:
	var torso_at := to_local(skeleton.to_global(joint_position(chest)))
	var across := global_basis.inverse() * skeleton.global_basis * (joint_position(right_arm[0]) - joint_position(left_arm[0]))
	var relative := (local_ball - torso_at).rotated(Vector3.UP, -atan2(-across.z, across.x))
	# A side catch can come level with the shoulder. A central catch below
	# the face needs clearance in front of the ribs.
	var central := (1.0 - smoothstep(0.12, 0.36, absf(relative.x))) * (1.0 - smoothstep(0.17, 0.38, relative.y))
	var back_limit := 0.05 - 0.18 * central
	var face_at := to_local(skeleton.to_global(joint_position(head)))
	var overhead := smoothstep(face_at.y + 0.08, face_at.y + 0.23, local_ball.y) * (1.0 - smoothstep(0.0, 0.10, local_ball.z))
	var reach := 1.0 - smoothstep(back_limit - 0.075, back_limit, relative.z)
	if local_ball.z > 0.0:
		reach *= smoothstep(0.17, 0.38, -signf(local_ball.x) * catch_turn)
	return maxf(overhead, reach)

func prepare_air_catch(center: Vector3, ball_motion: Vector3) -> void:
	var offset := center - to_global(Vector3(0, 1.30, -0.30))
	var closing := -(ball_motion - last_motion).dot(offset.normalized())
	var arrival := maxf(0.0, offset.length() - 0.42) / maxf(closing, 0.1)
	if arrival >= CATCH_CONTACT: return
	if receive_clip == &"":
		receive_clip = &"CatchLeft" if to_local(center).x < 0.0 else &"CatchRight"
	var time := CATCH_CONTACT - arrival
	apply_action(receive_clip, time, smoothstep(0, 0.12, time), true)

func receive_with_hands(center: Vector3, oval: Basis, weight: float, airborne := false, overhead := false, margin := 0.0) -> bool:
	var local_center := to_local(center)
	var local_oval := global_basis.inverse() * oval
	var wide := 0.0 if overhead else smoothstep(0.21, 0.56, absf(local_center.x))
	var side := signf(local_center.x)
	turn_spine(lower_spine, Quaternion(Vector3.BACK, -side * 0.30 * wide * weight))
	turn_spine(upper_spine, Quaternion(Vector3.UP, side * 0.18 * wide * weight))
	# Cup a wide ball underneath with the hand on that side.
	var panel_axis := Vector3.RIGHT.rotated(Vector3.BACK, -side * wide * 1.13)
	var normal := local_oval.inverse() * panel_axis
	var radii := Ball.RADII
	var surface := local_oval * (radii*radii*normal / (radii*normal).length())
	var nearest := INF
	var farthest := 0.0
	for hand_side: int in [1, -1]:
		var arm := right_arm if hand_side == 1 else left_arm
		var panel := local_center + hand_side * surface
		var single_hand := airborne and not overhead and absf(local_center.x) > 0.25
		if single_hand:
			# Receive a wide ball on its inside/lower panel as it comes to hand.
			var inside := local_oval.inverse() * Vector3(-hand_side * 0.8, -0.55, 0.2).normalized()
			panel = local_center + local_oval * (radii * radii * inside / (radii * inside).length())
		var low := 1.0 - smoothstep(0.24, 1.16, local_center.y)
		var fingers := Vector3(-0.14 * hand_side + side*wide*0.70, lerpf(0.58, -1.35, low), -0.80).normalized()
		if overhead:
			fingers = Vector3(-0.18 * hand_side, 0.95, -0.28).normalized()
		var across := panel_axis.slide(fingers).normalized()
		var facing := Basis(across, fingers, across.cross(fingers)).get_rotation_quaternion()
		var palm_offset := skeleton.get_bone_rest(arm[3]).origin * 0.73
		var shoulder := to_local(skeleton.to_global(joint_position(arm[0])))
		if single_hand and hand_side * local_center.x < 0.0:
			# The near hand takes lateral catches. Keep the far elbow on its side.
			continue
		var elbow := Vector3(0.27 * hand_side, 0.12 if overhead else -0.34, 0.02)
		aim_limb(arm, panel - facing * palm_offset, shoulder + elbow, weight, airborne)
		align_wrist(arm[2], facing, weight)
		var palm := joint_position(arm[2]).lerp(joint_position(arm[3]), 0.73)
		var palm_at := to_local(skeleton.to_global(palm))
		var gap := palm_at.distance_to(panel)
		if overhead:
			# Fingers can close on different patches of the spinning oval.
			var on_ball := local_oval.inverse() * (palm_at - local_center)
			gap = on_ball.distance_to(on_ball / maxf(1.0, (on_ball / radii).length()))
			if hand_side * (palm_at.x - local_center.x) < 0.035:
				gap = INF
		nearest = minf(nearest, gap)
		farthest = maxf(farthest, gap)
	if overhead:
		return farthest < 0.035 + margin
	if absf(local_center.x) < 0.22 and local_center.y > 1.13:
		return farthest < 0.043 + margin
	return nearest < 0.065 + margin

# Lower over bent knees and turn toward a loose ball, keeping the stride's boot positions.
func lower_for_pickup(local_ball: Vector3, amount: float, scoop_side := 0, placing := false) -> void:
	if amount <= 0.0:
		return
	var shift := Vector3(clampf(local_ball.x, -0.20, 0.20), -0.61, -0.05) * amount
	if scoop_side != 0:
		# Drop over the adjacent foot. Keep the trailing leg's running swing.
		shift = Vector3(scoop_side * 0.035, -0.55 if placing else -0.45, -0.04) * amount
	model.position += shift
	for i in legs.size():
		var leg := legs[i]
		var ankle := to_local(skeleton.to_global(joint_position(leg[2]))) - shift
		if scoop_side != 0 and ankle.y > 0.16:
			ankle.z += 0.12 * amount
			ankle.y += 0.05 * amount
		aim_limb(leg, ankle, Vector3(0.21 if i == 0 else -0.21, 0.33, -0.61), 1.0)
	if scoop_side != 0:
		# A straight back tipped from the hips, with the reaching shoulder lower.
		var hinge := Quaternion(Vector3.RIGHT, -1.20 * amount)
		var side_bend := 0.36 if placing else 0.88
		turn_spine(lower_spine, Quaternion(Vector3.BACK, -scoop_side * side_bend * amount) * hinge)
		turn_spine(neck, Quaternion(Vector3.RIGHT, 0.44 * amount))
		var free_arm := left_arm if scoop_side == 1 else right_arm
		var shoulder := to_local(skeleton.to_global(joint_position(free_arm[0])))
		aim_limb(free_arm, shoulder + Vector3(-scoop_side * 0.19, -0.08, 0.34),
			shoulder + Vector3(-scoop_side * 0.26, 0.02, 0.18), amount * 0.80)
		return
	var yaw := clampf(atan2(-local_ball.x, maxf(-local_ball.z, 0.08)), -1.0, 1.0)
	turn_spine(lower_spine, Quaternion(Vector3.UP, yaw*amount) * Quaternion(Vector3.RIGHT, -0.81*amount))
	turn_spine(upper_spine, Quaternion(Vector3.RIGHT, -0.28*amount))

func scoop_with_hand(center: Vector3, oval: Basis, side: int, weight: float) -> bool:
	var arm := right_arm if side > 0 else left_arm
	var local_oval := global_basis.inverse() * oval
	# Slide the fingers under the rear quarter as the runner passes the ball.
	var outward := Vector3(side * 0.40, -0.24, 0.88).normalized()
	var normal := local_oval.inverse() * outward
	var radii := Ball.RADII
	var surface := local_oval * (radii*radii*normal / (radii*normal).length())
	var panel := to_local(center) + surface
	var across := side * outward
	var fingers := (Vector3.FORWARD + Vector3.DOWN*0.65).slide(across).normalized()
	var facing := Basis(across, fingers, across.cross(fingers)).get_rotation_quaternion()
	var offset := skeleton.get_bone_rest(arm[3]).origin * 0.73
	var shoulder := to_local(skeleton.to_global(joint_position(arm[0])))
	aim_limb(arm, panel - facing * offset, shoulder + Vector3(side*0.22, -0.16, 0.20), weight)
	align_wrist(arm[2], facing, weight)
	var palm := joint_position(arm[2]).lerp(joint_position(arm[3]), 0.73)
	return skeleton.to_global(palm).distance_to(to_global(panel)) < 0.065

# All fielders use the same posed anatomy to resolve a reachable loose ball.
func gathering_contact(ball: Ball, allow_single: bool, hand := 0) -> bool:
	var points := PackedVector3Array()
	for arm in [left_arm, right_arm]:
		var palm := to_global(try_palm(arm))
		var elbow := skeleton.to_global(joint_position(arm[1]))
		points.append(palm)
		points.append(palm.lerp(elbow, 0.62))
	return gather_reach.touches(ball, points, allow_single, hand)

func reach_in_dive(ball: Ball, dt: float, elapsed: float) -> bool:
	var grip := to_global(try_grip(&"LooseDive"))
	var center := ball.contact_near(grip, dt)
	var offset := center - grip
	if offset.length_squared() > 1.45 ** 2: return false
	var left := skeleton.to_global(joint_position(left_arm[0]))
	var right := skeleton.to_global(joint_position(right_arm[0]))
	var across := left.direction_to(right)
	var shoulders := left.lerp(right, 0.5)
	var side := offset.dot(across)
	# Read the hop while the arms are opening. Fade the lead as the ball
	# arrives so the wrist aims at the actual panel at contact.
	var read := smoothstep(0.035, 0.16, elapsed)
	var lead := ((ball.linear_velocity - last_motion) * 0.06).limit_length(0.22)
	var target := center + lead * smoothstep(0.18, 0.70, offset.length())
	var ahead := (grip - shoulders).slide(Vector3.UP)
	var toward := (target - shoulders).slide(Vector3.UP)
	var turn := clampf(ahead.signed_angle_to(toward, Vector3.UP), -0.34, 0.34) if toward.length_squared() > 0.0001 else 0.0
	var interest := read * (1.0 - smoothstep(0.8, 1.45, offset.length()))
	turn_spine(upper_spine, Quaternion(Vector3.UP, turn * interest))
	look_at_ball(target, interest, dt)
	for arm in [left_arm, right_arm]:
		var sign_side := -1.0 if arm == left_arm else 1.0
		var shoulder := skeleton.to_global(joint_position(arm[0]))
		var elbow := skeleton.to_global(joint_position(arm[1]))
		var wrist := skeleton.to_global(joint_position(arm[2]))
		var palm := to_global(try_palm(arm))
		var arm_length := shoulder.distance_to(elbow) + elbow.distance_to(wrist) + wrist.distance_to(palm)
		var weight := read * (1.0 - smoothstep(arm_length + 0.10, arm_length + 0.47, shoulder.distance_to(target)))
		# The near hand can wrap the inside panel on its own. The far arm
		# follows only as far as its shoulder allows.
		var wide := smoothstep(0.15, 0.45, absf(side))
		var normal := (across * sign_side).lerp(target.direction_to(shoulder), wide)
		var panel := target + normal.normalized() * Ball.RADII.x
		aim_limb(arm, to_local(wrist + panel - palm), to_local(elbow), weight, true)
	if not gathering_contact(ball, true): return false
	dive_grip_offset = to_local(ball.global_position) - to_local(grip)
	dive_grip_offset.y = 0.0
	dive_held_grip = global_transform.affine_inverse() * ball.global_transform
	return true

func carry_dive_gather(dt: float, elapsed: float) -> void:
	# Preserve the acquisition point, even when only the outside hand got
	# there, then lower the secured ball with the captured landing.
	var center := try_grip(&"LooseDive") + dive_grip_offset
	var touch := try_contact_time(&"LooseDive")
	center.y = lerpf(maxf(Ball.RADII.x, center.y), Ball.RADII.x, smoothstep(touch - 0.13, touch, elapsed))
	dive_held_grip.origin = dive_held_grip.origin.move_toward(center, 5.0 * dt)
	var flat := Quaternion(Vector3.RIGHT, -PI * 0.5)
	dive_held_grip.basis = Basis(dive_held_grip.basis.get_rotation_quaternion().slerp(flat, 1.0 - exp(-14.0 * dt)))
	ball_socket.transform = dive_held_grip
	receive_with_hands(ball_socket.global_position, ball_socket.global_basis, 1.0, true)

func incoming_over_shoulder(ball: Ball, local: Vector3) -> float:
	if ball.rolling_on_turf() or local.z <= 0.0 or ball.linear_velocity.y >= 0.0 or last_motion.length_squared() <= 1.0:
		return 0.0
	var arrival := ball.time_to_catch_height(global_position.y + 1.30)
	if arrival < 0.0 or arrival > 1.15: return 0.0
	var relative_travel := global_basis.inverse() * (ball.linear_velocity - last_motion)
	var intercept := (local + relative_travel * arrival).slide(Vector3.UP)
	var miss := intercept.distance_to(Vector3.FORWARD * 0.30)
	return (1.0 - smoothstep(0.75, 1.65, miss)) * smoothstep(0.06, 0.55, local.z)

func gathering_interest(ball: Ball) -> float:
	var offset := ball.global_position - to_global(Vector3(0, 1.18, -0.28))
	var travel := ball.linear_velocity - last_motion
	var t := clampf(-offset.dot(travel) / maxf(0.001, travel.length_squared()), 0.0, 0.16)
	return 1.0 - smoothstep(0.8, 1.65, (offset + travel * t).length())

func can_jump_for(ball: Ball) -> bool:
	var offset := ball.global_position - global_position
	return leap_time < 0.0 and not ball.freeze and offset.y >= HIGH_BALL and offset.slide(Vector3.UP).length_squared() <= CONTEST_RADIUS * CONTEST_RADIUS

func begin_catch_jump(motion: Vector3) -> void:
	leap_time = 0.0
	leap_motion = motion.slide(Vector3.UP)
	receive_clip = &"JumpCatch"

# Project both the ball and the runner to the descending catch height. Apply
# the adjustment once at takeoff so input and ball changes cannot steer a jumper in midair.
func jump_correction(ball: Ball, motion: Vector3) -> Vector3:
	if ball.linear_velocity.y > 0.0: return Vector3.INF
	var t := ball.time_to_catch_height(global_position.y + HIGH_GRIP_HEIGHT)
	if t < LEAP_PLANT + 0.18 * LEAP_AIR or t > LEAP_PLANT + 0.78 * LEAP_AIR:
		return Vector3.INF
	var hands := to_global(Vector3.FORWARD * 0.30)
	var miss := (ball.global_position - hands + (ball.linear_velocity - motion) * t).slide(Vector3.UP)
	if miss.length_squared() > JUMP_ASSIST_REACH * JUMP_ASSIST_REACH: return Vector3.INF
	var push := (miss / t).limit_length(JUMP_ASSIST_SPEED)
	var heading := motion.slide(Vector3.UP).normalized()
	# A lateral adjustment should never brake away more than 8% of the run-up.
	return push + heading * maxf(0.0, -0.08 * motion.length() - push.dot(heading))

func jump_for_ball(ball: Ball, motion: Vector3) -> void:
	var correction := jump_correction(ball, motion)
	begin_catch_jump(motion + correction if correction.is_finite() else motion)

func read_high_ball(ball: Ball, motion: Vector3, gravity: float) -> void:
	if not can_jump_for(ball) or ball.linear_velocity.y > 0.0: return
	var height := ball.global_position.y - global_position.y
	var vy := ball.linear_velocity.y
	var discriminant := vy * vy + 2.0 * gravity * (height - HIGH_GRIP_HEIGHT)
	if discriminant < 0.0: return
	var arrival := (vy + sqrt(discriminant)) / gravity
	if arrival < LEAP_PLANT + 0.25 * LEAP_AIR or arrival > LEAP_PLANT + 0.52 * LEAP_AIR: return
	var meet := ball.global_position + (ball.linear_velocity - motion) * arrival
	var local := to_local(meet).slide(Vector3.UP)
	if local.distance_squared_to(Vector3.FORWARD * 0.30) <= 0.64 * 0.64:
		begin_catch_jump(motion)

func committed_to_jump() -> bool:
	return leap_time >= 0.0 and leap_time < LEAP_PLANT + LEAP_AIR

# Every jumper uses the same two-palm grip. Rank simultaneous contacts by how
# centrally the ball meets the raised hands, then by timing around the apex.
func reaching_overhead() -> bool:
	var flight := (leap_time - LEAP_PLANT) / LEAP_AIR
	return flight >= 0.18 and flight <= 0.78

func high_catch_error(ball: Ball, dt: float) -> float:
	var flight := (leap_time - LEAP_PLANT) / LEAP_AIR
	var grip := (try_palm(right_arm) + try_palm(left_arm)) * 0.5
	if not reaching_overhead():
		# At takeoff or landing, an oval that reaches the waiting hands can
		# still be cradled. Only the high take gets the full overhead reach.
		if grip.distance_squared_to(to_local(ball.global_position)) > 0.50 ** 2 or not gathering_contact(ball, false): return INF
		leap_contact = ball.global_position
		return grip.distance_to(to_local(leap_contact)) + 0.12 * absf(flight - 0.5)
	var at := ball.contact_near(to_global(grip), dt)
	var local := to_local(at)
	var eye := to_local(skeleton.to_global(joint_position(head)))
	var overhead := local.y >= eye.y
	if local.distance_to(eye) > 0.85 or local.z > 0.15: return INF
	if not overhead and grip.distance_to(local) > 0.27: return INF
	turn_to_receive(local, 1.0, dt)
	var error := grip.distance_to(local) + 0.12 * absf(flight - 0.5)
	var grip_closed := receive_with_hands(at, ball.global_basis, 1.0, true, overhead, 0.015)
	var cradled := gathering_contact(ball, false)
	if not grip_closed and not cradled: return INF
	leap_contact = at if grip_closed else ball.global_position
	return error

static func catch_leap_height(elapsed: float) -> float:
	var flight := clampf((elapsed - LEAP_PLANT) / LEAP_AIR, 0.0, 1.0)
	return 0.60 * 4.0 * flight * (1.0 - flight)

func advance_catch_leap(dt: float) -> void:
	if leap_time < 0.0:
		return
	leap_time += dt
	var height := catch_leap_height(leap_time)
	move_and_collide(Vector3.UP * maxf(height - position.y, -6.0 * dt))
	if leap_time >= LEAP_END and position.y <= 0.01:
		position.y = 0.0
		leap_time = -1.0
		if receive_clip == &"JumpCatch": receive_clip = &""

func pose_catch_leap() -> void:
	var weight := smoothstep(0.0, 0.10, leap_time) * (1.0 - smoothstep(LEAP_END - 0.16, LEAP_END, leap_time))
	apply_action(&"JumpCatch", 9.0 / 15.0 + leap_time, weight)
	# The source pelvis already rises during flight. The physics body supplies this height.
	model.position.y -= position.y * weight

func toe_loose_ball(local_ball: Vector3, leg_index: int, weight: float) -> float:
	var leg := legs[leg_index]
	var ankle := to_local(skeleton.to_global(joint_position(leg[2])))
	var toe := to_local(skeleton.to_global(joint_position(forefeet[leg_index])))
	var heel_target := local_ball + Vector3.BACK * Ball.RADII.x - (toe - ankle)
	var knee := to_local(skeleton.to_global(joint_position(leg[1])))
	aim_limb(leg, heel_target, knee + Vector3.FORWARD * 0.28, weight)
	return to_local(skeleton.to_global(joint_position(forefeet[leg_index]))).distance_to(local_ball)

# Source poses 14 in TR4001, 21 in TR4007 and 14 in GE3005 are the low
# point of the scoring hand. Clip time starts after their approach strides.
static func try_contact_time(clip: StringName) -> float:
	if clip == &"TryReachDive": return 5.0 / 15.0
	if clip in [&"TryLeftDive", &"LooseDive"]: return 7.0 / 15.0
	if clip == &"TryLongDive": return 13.0 / 15.0
	if clip == &"TryBigDive": return 14.0 / 15.0 # GE3008 reaches turf at source pose 18.
	return (10.0 if clip == &"TryDive" else 7.0) / 15.0

func try_palm(arm: PackedInt32Array) -> Vector3:
	return to_local(skeleton.to_global(joint_position(arm[2]).lerp(joint_position(arm[3]), 0.73)))

func try_grip(clip: StringName) -> Vector3:
	if clip in [&"TryLeftDive", &"TryLongDive"]: return try_palm(left_arm) - Vector3.UP * Ball.RADII.x
	if clip == &"TryRunning": return try_palm(right_arm) - Vector3.UP * Ball.RADII.x
	var center := (try_palm(right_arm) + try_palm(left_arm)) * 0.5
	# Standing placement cups the upper quarters of the oval with both hands.
	if clip == &"TryStanding": center.y -= Ball.RADII.x * 0.70
	return center

func pose_try(dt: float, motion: Vector3, clip: StringName, time: float, weight: float, holding: bool, reach_side := 0.0, windup: StringName = &"", plant_sample := 0.0) -> void:
	pose(dt, motion, 0, 0, 0, 0, 0)
	model.position *= 1.0 - weight
	model.quaternion = model.quaternion.slerp(Quaternion(Vector3.UP, PI), weight)
	var takeoff_blend := smoothstep(0.0, 0.12, time) if windup != &"" else 1.0
	if takeoff_blend < 1.0:
		# Carry the last loaded stride across the cut to the captured takeoff.
		apply_action(windup, plant_sample, weight)
		apply_action(clip, time, weight * takeoff_blend)
	else:
		apply_action(clip, time, weight)
	if not is_zero_approx(reach_side):
		turn_spine(upper_spine, Quaternion(Vector3.UP, -deg_to_rad(12.0) * reach_side * weight))
	if clip == &"TryLongDive":
		var head_at := to_local(skeleton.to_global(joint_position(head)))
		var spine_at := to_local(skeleton.to_global(joint_position(upper_spine)))
		var reach := (head_at - spine_at).slide(Vector3.UP)
		if head_at.y < 0.24 and reach.length() > 0.1:
			turn_spine(upper_spine, Quaternion(reach.cross(Vector3.UP).normalized(), atan2(0.24 - head_at.y, reach.length())))
	if not holding: return
	var touch := try_contact_time(clip)
	var lowering := smoothstep(touch - 0.13, touch, time)
	if clip in [&"TryStanding", &"TryRunning"]: lowering *= 1.0 - smoothstep(touch + 0.03, touch + 0.15, time)
	# The source held an EA ball. Fit its low hand to this oval's surface
	# while preserving the captured horizontal reach and elbow bend.
	var center := try_grip(clip)
	var fit_y := maxf(Ball.RADII.x, lerpf(center.y, Ball.RADII.x, lowering)) - center.y
	var reach_offset := global_basis.inverse() * motion.normalized().cross(Vector3.UP) * (0.09 * reach_side)
	for arm in [right_arm, left_arm]:
		if arm == left_arm and clip == &"TryRunning": continue
		if arm == right_arm and clip in [&"TryLeftDive", &"TryLongDive"]: continue
		var wrist := to_local(skeleton.to_global(joint_position(arm[2])))
		var elbow := to_local(skeleton.to_global(joint_position(arm[1])))
		aim_limb(arm, wrist + Vector3.UP * fit_y + reach_offset, elbow, weight)
	center = try_grip(clip)
	center.y = maxf(center.y, Ball.RADII.x)
	if clip in [&"TryLeftDive", &"TryLongDive", &"TryReachDive", &"LooseDive"]:
		# On the turf the oval sits beneath the scoring palm. Preserve its
		# captured reach when the fully extended arm runs out of IK travel.
		center.y = lerpf(center.y, Ball.RADII.x, lowering)
	ball_socket.position = ball_socket.position.lerp(center, weight)
	ball_socket.quaternion = ball_socket.quaternion.slerp(Quaternion(Vector3.RIGHT, -PI / 2.0), weight)
	if takeoff_blend < 1.0:
		ball_socket.transform = try_plant_grip.interpolate_with(ball_socket.transform, takeoff_blend)
	if clip in [&"TryReachDive", &"LooseDive"]:
		receive_with_hands(ball_socket.global_position, ball_socket.global_basis, weight)

const SWING_CONTACT := 0.35
const SWING_RECOVERY := 0.55
var drop_strike_point := Vector3.ZERO

func prepare_kick(kind: Kick, weight: float) -> void:
	var punt := kind == Kick.PUNT
	var outlet := Vector3(0.13, ball_socket.position.y - (0.05 if punt else 0.16), -0.41 if punt else -0.37)
	ball_socket.position = ball_socket.position.lerp(outlet, weight)
	pose_kick_body(ball_socket.position, -PI / 4.0, deg_to_rad(14.0 if punt else 30.0), deg_to_rad(4.0), weight)
	receive_with_hands(ball_socket.global_position, ball_socket.global_basis, weight)

# Load over the kicking lane. Share the turn through the hips and ribs while
# keeping the two legs in their original running or planted orientations.
func pose_kick_body(focus: Vector3, opening: float, hinge: float, bank: float, weight: float) -> void:
	var hip_turn := Quaternion(Vector3.BACK, bank * 0.28 * weight) * Quaternion(Vector3.RIGHT, -hinge * 0.22 * weight) * Quaternion(Vector3.UP, opening * 0.32 * weight)
	turn_spine(pelvis, hip_turn)
	for leg in legs:
		turn_spine(leg[0], hip_turn.inverse())
	var rig_to_runner := global_basis.inverse() * skeleton.global_basis
	turn_spine(lower_spine, Quaternion(Vector3.BACK, bank * 0.52 * weight) * Quaternion(Vector3.RIGHT, -hinge * 0.56 * weight))
	turn_spine(upper_spine, Quaternion(Vector3.RIGHT, -hinge * 0.22 * weight) * Quaternion(Vector3.BACK, bank * 0.20 * weight))
	var shoulder_line := rig_to_runner * (joint_position(right_arm[0]) - joint_position(left_arm[0]))
	var yaw := atan2(-shoulder_line.z, shoulder_line.x)
	var twist := angle_difference(yaw, opening) * weight
	turn_spine(lower_spine, Quaternion(Vector3.UP, twist * 0.58))
	turn_spine(upper_spine, Quaternion(Vector3.UP, twist * 0.42))

	var gaze := skeleton.get_bone_global_pose(head).basis * head_rest_forward
	var eyes := to_local(skeleton.to_global(joint_position(head)))
	var toward := focus - eyes
	var downward := clampf(atan2(toward.y, maxf(0.01, toward.slide(Vector3.UP).length())), -1.16, 0.0)
	var bearing := clampf(atan2(-toward.x, maxf(0.04, -toward.z)), -0.95, 0.95)
	var sightline := Vector3.FORWARD.rotated(Vector3.RIGHT, downward).rotated(Vector3.UP, bearing)
	rotate_bone(neck, gaze, rig_to_runner.inverse() * sightline, weight)

# Load the support hip before impact, then let the torso rise through the kick.
func support_bank(stroke: float, recovery: float) -> float:
	var load := smoothstep(0.10, 0.62, stroke)
	var unload := smoothstep(0.64, 1.38, stroke + recovery)
	return deg_to_rad(4.0 + 7.5 * load * (1.0 - unload))

# The left hand opens away from the drop, then leads the follow-through.
func pose_balance_arm(stroke: float, recovery: float, weight: float) -> void:
	var shoulder := to_local(skeleton.to_global(joint_position(left_arm[0])))
	var elbow := to_local(skeleton.to_global(joint_position(left_arm[1])))
	var wrist := to_local(skeleton.to_global(joint_position(left_arm[2])))
	var upper := shoulder.distance_to(elbow)
	var forearm := elbow.distance_to(wrist)
	var point := smoothstep(0.51, 1.33, stroke + recovery)
	var direction := Vector3(-0.99, -0.11, 0.04).normalized().slerp(Vector3(-0.20, -0.10, -0.97).normalized(), point)
	# Set shoulder-to-wrist reach from the desired elbow angle on this rig.
	var bend := lerpf(98.0, 170.0, smoothstep(0.10, 0.82, stroke))
	var reach := sqrt(upper*upper + forearm*forearm - 2.0*upper*forearm*cos(deg_to_rad(bend)))
	aim_limb(left_arm, shoulder + direction * reach, shoulder + Vector3(-0.24, -0.26, 0.12), weight)

func pose_drop_swing(time: float, contact: Vector3, focus: Vector3, setup_weight := 1.0) -> void:
	var stroke := minf(time / SWING_CONTACT, 1.0)
	var recovery := maxf(0.0, time - SWING_CONTACT) / SWING_RECOVERY
	pose_kick_take(&"DropGoal", 5, stroke, recovery)
	var body := setup_weight * (1.0 - smoothstep(0.10, 0.70, recovery))
	pose_kick_body(focus, lerpf(-PI / 4.0, 0.06, stroke), deg_to_rad(28.0), support_bank(stroke, recovery), body)
	if time < 0.085:
		receive_with_hands(to_global(focus), global_basis, setup_weight * (1.0 - smoothstep(0.0, 0.085, time)))
	pose_balance_arm(stroke, recovery, body)
	if time <= SWING_CONTACT: drop_strike_point = contact
	place_kicking_feet(stroke, recovery, drop_strike_point, Kick.DROP_GOAL)

func pose_punt(stroke: float, recovery: float, strength: float, kind := Kick.CHIP, drop := Vector3.ZERO, setup_weight := 1.0) -> void:
	var clip: StringName = &"Chip"
	match kind:
		Kick.PUNT:
			clip = &"Punt"
		Kick.GRUBBER:
			clip = &"Grubber"
		Kick.CHIP:
			if strength > 0.0: clip = &"HighKick"
	pose_kick_take(clip, 5, stroke, recovery)
	if kind == Kick.PUNT:
		var weight := setup_weight * (1.0 - smoothstep(0.14, 1.0, recovery))
		var focus := drop if recovery == 0.0 else kick_contact(kind)
		pose_kick_body(focus, lerpf(-PI/4.0, 0.06, smoothstep(0.48, 1.42, stroke + recovery)), deg_to_rad(14.0), support_bank(stroke, recovery), weight)
		if stroke < 0.55:
			receive_with_hands(to_global(focus), global_basis, weight * (1.0 - smoothstep(0.05, 0.55, stroke)))
		pose_balance_arm(stroke, recovery, weight * smoothstep(0.02, 0.62, stroke))
	place_kicking_feet(stroke, recovery, kick_contact(kind), kind)

func pose_kick_take(clip: StringName, strike_frame: int, stroke: float, recovery: float) -> void:
	var strike := strike_frame / 15.0
	var time := lerpf(strike * stroke, action_clips[clip].length, clampf(recovery, 0.0, 1.0))
	var weight := smoothstep(0.0, 0.30, stroke) * (1.0 - smoothstep(0.42, 1.0, recovery))
	apply_action(clip, time, weight)

# Keep the actual ball and pitch as the two contact targets of the EA kick.
func place_kicking_feet(stroke: float, recovery: float, contact: Vector3, kind: Kick) -> void:
	var leg := legs[0]
	var meet := smoothstep(0.54, 1.0, stroke) * (1.0 - smoothstep(0.0, 0.40, recovery))
	var boot := Vector3(0, -0.22 if kind == Kick.GRUBBER else 0.10, -1).normalized()
	var knee := to_local(skeleton.to_global(joint_position(leg[1])))
	if meet > 0.0:
		var ankle := contact - 0.13 * boot + Vector3.DOWN * 0.055
		aim_limb(leg, ankle, knee, meet)
		var to_rig := skeleton.global_basis.inverse() * global_basis
		rotate_bone(leg[2], joint_position(forefeet[0]) - joint_position(leg[2]), to_rig * boot, meet)
	var plant := smoothstep(0.36, 0.64, stroke) * (1.0 - smoothstep(0.12, 0.52, recovery))
	if plant > 0.0:
		var support := legs[1]
		aim_limb(support, to_local(kick_support), Vector3(-0.15, 0.48, -0.54), plant)
		var flat := skeleton.global_basis.inverse() * global_basis * Vector3(0, -0.18, -1)
		rotate_bone(support[2], joint_position(forefeet[1]) - joint_position(support[2]), flat, plant)

# Keep the stance foot fixed on the pitch while its partner swings to the next plant.
# Forward running still uses the authored gait. The blend also covers moving pivots.
func pose_footwork(dt: float, movement: Vector3) -> void:
	var speed := movement.length()
	var local_motion := global_basis.inverse() * movement
	var deviation_from_forward := local_motion.normalized().distance_to(Vector3.FORWARD)
	var cut_transfer := cut_square * (1.0 - plant_weight)
	var yaw_rate := 0.0
	if dt > 0.0:
		yaw_rate = absf(angle_difference(last_yaw, rotation.y)) / dt
		var acceleration := global_basis.inverse() * (movement - last_motion) / dt
		var bank_limit := lerpf(17.5, 14.0, cut_square)
		var bank := -deg_to_rad(bank_limit) * clampf(acceleration.x / 18.0, -1.0, 1.0)
		bank *= smoothstep(0.15, 2.8, maxf(speed, last_motion.length()))
		# Carry the bank through push-off. A little anticipation lets it unwind
		# onto the receiving foot before lateral velocity crosses zero.
		var lateral_pace := local_motion.x + clampf(acceleration.x * 0.045, -1.4, 1.4)
		var travel_bank := -deg_to_rad(10.0) * clampf(lateral_pace / 6.0, -1.0, 1.0)
		bank = lerpf(bank, travel_bank, cut_transfer)
		var response := 1.0 - exp(-10.0 * dt)
		lean = lerpf(lean, bank, response)
		var pitch := deg_to_rad(7.0) * clampf(acceleration.z / 18.0, -1.0, 1.0)
		pitch_lean = lerpf(pitch_lean, pitch, response)
		last_motion = movement
		last_yaw = rotation.y
	var directional := smoothstep(0.08, 0.70, deviation_from_forward) * smoothstep(0.06, 0.8, speed)
	# An aligned runner banks through a curve on the normal running stride.
	var pivot := smoothstep(0.1, 3.0, yaw_rate) * (1.0 - smoothstep(2.5, 4.4, speed))
	var desired := maxf(directional, pivot)
	var previous_weight := step_weight
	step_weight = move_toward(step_weight, desired, 7.0 * dt)
	model.position = Vector3(-sin(lean) * lerpf(0.32, 0.42, cut_transfer), -0.085 * step_weight, 0.0)
	var lower_roll := lean * 0.45 * cut_transfer
	if cut_transfer > 0.0:
		turn_spine(lower_spine, Quaternion(Vector3.BACK, lower_roll))
	var tilt := Quaternion(Vector3.BACK, lean - lower_roll - deg_to_rad(7.0) * cut_feint) * Quaternion(Vector3.RIGHT, pitch_lean)
	turn_spine(upper_spine, Quaternion.IDENTITY.slerp(tilt, 0.70))
	turn_spine(chest, Quaternion.IDENTITY.slerp(tilt, 0.30))
	if cut_transfer > 0.0:
		turn_spine(neck, Quaternion(Vector3.BACK, -0.20 * lean * cut_transfer))
	if step_weight <= 0.0:
		return
	var cycle := lerpf(0.64, 0.36, clampf((speed + 0.24 * yaw_rate) / 4.2, 0.0, 1.0))
	if previous_weight <= 0.0:
		step_phase = 0.5 if local_motion.x >= 0.0 else 0.0
		for i in legs.size():
			foot_plants[i] = skeleton.to_global(joint_position(legs[i][2]))
			foot_plants[i].y = global_position.y + shuffle_ankle_height
			swing_feet[i] = foot_plants[i]
			plant_yaws[i] = rotation.y
			swing_yaws[i] = rotation.y
	var old_phase := step_phase
	step_phase = fposmod(step_phase + dt / cycle, 1.0)
	for i in legs.size():
		var side := 1.0 if i == 0 else -1.0
		var phase := fposmod(step_phase + 0.5 * i, 1.0)
		var previous_phase := fposmod(old_phase + 0.5 * i, 1.0)
		var ankle := foot_plants[i]
		var ankle_yaw: float = plant_yaws[i]
		if phase < previous_phase:
			foot_plants[i] = swing_feet[i]
			foot_plants[i].y = global_position.y + shuffle_ankle_height
			ankle = foot_plants[i]
			plant_yaws[i] = swing_yaws[i]
			ankle_yaw = plant_yaws[i]
		if phase >= 0.5:
			var t := (phase - 0.5) * 2.0
			# Stagger the feet fore/aft as they pass each other during a shuffle.
			var stagger := -side * clampf(local_motion.x / 3.0, -1.0, 1.0) * 0.09
			var home := to_global(Vector3(side * shuffle_half_width, shuffle_ankle_height, stagger))
			var landing := home + movement * cycle * (1.25 - phase)
			ankle = foot_plants[i].lerp(landing, smoothstep(0.0, 1.0, t))
			ankle_yaw = lerp_angle(plant_yaws[i], rotation.y, smoothstep(0.0, 1.0, t))
			swing_yaws[i] = ankle_yaw
			swing_feet[i] = ankle
			ankle.y += sin(PI * t) * lerpf(0.06, 0.14, clampf(speed / 4.0, 0.0, 1.0))
		var leg := legs[i]
		var target := to_local(ankle)
		if cut_square > 0.0:
			# Keep the receiving boot within a running stance as the hips pass the plant.
			var cut_target := target
			cut_target.x = side * clampf(side * target.x, 0.08, 0.42)
			cut_target.z = clampf(target.z, -0.48, 0.48)
			target = target.lerp(cut_target, cut_square)
		aim_limb(leg, target, Vector3(side * 0.23, 0.47, -0.6), step_weight)
		var calf := skeleton.get_bone_global_pose(leg[1]).basis.orthonormalized()
		var flat := skeleton.get_bone_global_rest(leg[2]).basis.orthonormalized()
		var rig_up := (skeleton.global_basis.inverse() * Vector3.UP).normalized()
		flat = flat.rotated(rig_up, angle_difference(rotation.y, ankle_yaw))
		var foot := skeleton.get_bone_pose_rotation(leg[2])
		skeleton.set_bone_pose_rotation(leg[2], foot.slerp((calf.inverse() * flat).get_rotation_quaternion(), step_weight))

# Keep a briefly loaded forefoot on the pitch while a sprint stride passes over
# it. Release as the foot rolls up. Dedicated shuffle, kick and cut plants take
# precedence; limit reach so an interruption or teleport cannot pull a leg back.
func ground_sprint_feet(movement: Vector3) -> void:
	if field_step.run_plant != &"":
		sprint_planted.fill(false)
		return
	var forward := movement.dot(-global_basis.z)
	var strength := smoothstep(4.2, 6.7, forward) * (1.0 - step_weight)
	strength *= 1.0 - maxf(field_step.weight, plant_weight)
	if strength <= 0.01:
		sprint_planted.fill(false)
		return
	for i in legs.size():
		var leg := legs[i]
		var toe := skeleton.to_global(joint_position(forefeet[i]))
		var height := toe.y - global_position.y
		if height >= 0.115:
			sprint_planted[i] = false
		elif height < 0.072 and not sprint_planted[i]:
			sprint_plants[i] = toe
			sprint_planted[i] = true
		if not sprint_planted[i]:
			continue
		var shift := (sprint_plants[i] - toe).slide(Vector3.UP).limit_length(0.085)
		shift.y = maxf(0.0, 0.025 - height)
		shift *= strength * (1.0 - smoothstep(0.065, 0.115, height))
		shift_boot(leg, shift)

func shift_boot(leg: PackedInt32Array, world_offset: Vector3) -> void:
	var ankle := skeleton.to_global(joint_position(leg[2]))
	var knee := skeleton.to_global(joint_position(leg[1]))
	var boot := skeleton.get_bone_global_pose(leg[2]).basis.orthonormalized()
	aim_limb(leg, to_local(ankle + world_offset), to_local(knee), 1.0)
	var calf := skeleton.get_bone_global_pose(leg[1]).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(leg[2], (calf.inverse() * boot).get_rotation_quaternion())

# Prefer the swinging boot; at rest the trailing boot can step through.
func recovery_foot() -> int:
	var right := to_local(skeleton.to_global(joint_position(legs[0][2])))
	var left := to_local(skeleton.to_global(joint_position(legs[1][2])))
	return 1 if right.y + right.z * 0.25 >= left.y + left.z * 0.25 else -1

# Lower the pelvis over bent knees while preserving the animated foot contacts.
func pose_contact_stance() -> void:
	var drop := 0.075 * plant_weight
	drop += 0.30 * fend_support.length()
	var brush := 0.0
	if brush_side != 0:
		brush = smoothstep(0.0, 0.075, brush_elapsed) * (1.0 - smoothstep(0.10, BRUSH_STEP, brush_elapsed))
		drop += 0.10 * brush
		turn_spine(lower_spine, Quaternion(Vector3.BACK, brush_side * 0.31 * brush))
		turn_spine(upper_spine, Quaternion(Vector3.UP, -brush_side * 0.18 * brush))
	if drop <= 0.0 and cut_unload <= 0.0:
		return
	var shift := Vector3(0.0, 0.032 * cut_unload - drop, 0.0) + fend_support
	shift.x -= brush_side * 0.085 * brush
	model.position += shift
	for i in legs.size():
		var leg := legs[i]
		var side := 1 if i == 0 else -1
		var ankle := to_local(skeleton.to_global(joint_position(leg[2])))
		ankle -= shift
		if brush > 0.0 and side == -brush_side:
			# Put the free boot wider for one step; the planted sole stays put.
			var free_boot := smoothstep(0.09, 0.19, ankle.y)
			ankle += Vector3(side * 0.13, 0.04, -0.10) * free_boot * brush
		if side == plant_side:
			ankle = ankle.lerp(to_local(plant_position), plant_weight)
		var foot := skeleton.get_bone_global_pose(leg[2]).basis.orthonormalized()
		var knee := to_local(skeleton.to_global(joint_position(leg[1])))
		var pole := knee.lerp(Vector3(side * 0.26, 0.44, -0.58), smoothstep(0.0, 0.12, drop))
		aim_limb(leg, ankle, pole, 1.0)
		var calf := skeleton.get_bone_global_pose(leg[1]).basis.orthonormalized()
		skeleton.set_bone_pose_rotation(leg[2], (calf.inverse() * foot).get_rotation_quaternion())

# Aim the middle of the palm at a panel. The wrist sits behind that contact
# along the forearm, so raising an elbow cannot lift a hand off the ball.
func pose_pass_arm(arm: PackedInt32Array, arm_side: int, carry_wrist: Vector3, pole: Vector3,
		carry_facing: Quaternion, gather: float, aim: Vector3, released: float, weight: float) -> Quaternion:
	var panel_axis := ball_socket.basis.x.normalized()
	var outward := panel_axis * arm_side
	var panel := ball_socket.position + outward * Ball.RADII.x
	var palm_offset := skeleton.get_bone_rest(arm[3]).origin * 0.73
	var elbow := to_local(skeleton.to_global(joint_position(arm[1])))
	var authored_wrist := to_local(skeleton.to_global(joint_position(arm[2])))
	# Cross twice to get an in-panel tangent even when the guide and
	# panel normal nearly align. At exact alignment use the oval's long axis.
	var guide := outward.cross(Vector3.FORWARD + Vector3.DOWN * 0.60).cross(outward)
	if guide.length_squared() < 0.000001: guide = ball_socket.basis.y
	guide = guide.normalized()
	var facing := carry_facing
	# Refine the wrist and elbow together because moving either changes the grip tangent.
	for iteration in 3:
		var approach := elbow.direction_to(panel)
		var tangent := (approach.slide(outward) + guide * 1.02).normalized()
		var slope := clampf(approach.dot(outward), -0.77, 0.68)
		var along := (tangent * sqrt(1.0 - slope*slope) + outward * slope).normalized()
		var across := panel_axis.slide(along).normalized()
		# Find the point on the oval whose surface faces this palm.
		var normal := ball_socket.basis.inverse() * (across * arm_side)
		var surface := Ball.RADII * Ball.RADII * normal / (Ball.RADII * normal).length()
		panel = ball_socket.position + ball_socket.basis * (surface + normal * 0.005)
		var grip := Basis(across, along, across.cross(along)).get_rotation_quaternion()
		# The EA knuckle sits off the wrist's local Y axis. Limit its actual
		# bend against the forearm while keeping the palm on the same panel.
		var knuckle := (grip * palm_offset).normalized()
		var bend := knuckle.angle_to(approach)
		if bend > deg_to_rad(53.0):
			var correction := Quaternion(knuckle, approach)
			grip = Quaternion.IDENTITY.slerp(correction, 1.0 - deg_to_rad(53.0) / bend) * grip
		facing = carry_facing.slerp(grip, gather)
		var wrist := carry_wrist.lerp(panel - grip * palm_offset, gather)
		if released > 0.0:
			var down := Vector3.UP * arm_side
			var forward := aim.slide(Vector3.UP).normalized()
			var finish := Basis(down, forward, down.cross(forward)).get_rotation_quaternion()
			facing = facing.slerp(finish, released)
			wrist += forward * 0.055 * released
			wrist = wrist.lerp(authored_wrist, released)
		aim_limb(arm, wrist, pole, weight)
		elbow = to_local(skeleton.to_global(joint_position(arm[1])))
	return facing

func align_wrist(bone: int, facing: Quaternion, weight: float) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_basis := skeleton.global_basis * skeleton.get_bone_global_pose(parent).basis
	var axes := (parent_basis.inverse() * global_basis).orthonormalized().get_rotation_quaternion()
	var current := skeleton.get_bone_pose_rotation(bone)
	skeleton.set_bone_pose_rotation(bone, current.slerp((axes * facing).normalized(), weight))

# The fingers cup the far panel, then unroll while the thumb stays opposed.
func build_finger_pose(suffix: String, shape: HandShape, rotations: Dictionary[int, Quaternion]) -> void:
	var side := 1.0 if suffix == "r" else -1.0
	for digit in ["index", "middle", "ring", "pinky", "thumb"]:
		var parent_basis := Basis.IDENTITY
		for segment in 3:
			var bone := skeleton.find_bone("%s_0%d_%s" % [digit,segment+1,suffix])
			finger_sides[bone] = int(side)
			var child := skeleton.get_bone_children(bone)[0]
			var rest := skeleton.get_bone_rest(bone).basis.orthonormalized()
			var basis := parent_basis * rest
			var toward_child := (basis * skeleton.get_bone_rest(child).origin).normalized()
			var curl_start := -6.0 if digit == "pinky" else 1.0
			var bend := deg_to_rad(curl_start + segment * (6.0 if shape == HandShape.RELEASE else 22.0))
			if shape == HandShape.RUN:
				bend = deg_to_rad(12.0 + segment * 21.0)
			var direction := Vector3(-side*sin(bend), cos(bend), -0.035).normalized()
			if digit == "thumb":
				direction = Vector3(-side*(0.59+0.16*segment), 0.235, 0.83-0.16*segment).normalized()
			if shape == HandShape.RELEASE and digit == "thumb":
				direction = Vector3(-side*0.40, 0.54, 0.77).normalized()
			elif shape == HandShape.RUN and digit == "thumb":
				direction = Vector3(-side * (0.38 - segment * 0.13), 0.84, 0.30).normalized()
			var posed := Basis(Quaternion(toward_child, direction)) * basis
			rotations[bone] = (parent_basis.inverse()*posed).orthonormalized().get_rotation_quaternion()
			parent_basis = posed

func turn_spine(bone: int, runner_rotation: Quaternion) -> void:
	SkeletalLook.turn(skeleton, bone, global_basis, runner_rotation)

func joint_position(index: int) -> Vector3:
	return skeleton.get_bone_global_pose(index).origin

func rotate_bone(index: int, from: Vector3, toward: Vector3, weight: float) -> void:
	if from.length_squared() < 0.000001 or toward.length_squared() < 0.000001:
		return
	var current := skeleton.get_bone_global_pose(index).basis.orthonormalized().get_rotation_quaternion()
	var delta := Quaternion(from.normalized(), toward.normalized())
	var parent := skeleton.get_bone_parent(index)
	var parent_rotation := skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var desired := parent_rotation.inverse() * delta * current
	skeleton.set_bone_pose_rotation(index, skeleton.get_bone_pose_rotation(index).slerp(desired.normalized(), weight))

# Two-link IK keeps bone lengths fixed. The pole selects the bend plane for the elbow or knee.
func aim_limb(chain: PackedInt32Array, target_local: Vector3, pole_local: Vector3, weight: float, limit_elbow := false) -> void:
	if weight <= 0.0:
		return
	var base := joint_position(chain[0])
	var middle := joint_position(chain[1])
	var end := joint_position(chain[2])
	var target := skeleton.to_local(to_global(target_local))
	var a := base.distance_to(middle)
	var b := middle.distance_to(end)
	var axis := base.direction_to(target)
	var d := clampf(base.distance_to(target), absf(a-b)+0.001, a+b-0.001)
	if limit_elbow:
		var folded := sqrt(a*a + b*b + 2.0*a*b*cos(deg_to_rad(145.0)))
		var extended := sqrt(a*a + b*b + 2.0*a*b*cos(deg_to_rad(10.0)))
		d = clampf(d, folded, extended)
		target = base + axis * d
	var pole := skeleton.to_local(to_global(pole_local)) - base
	pole = (pole - axis * pole.dot(axis)).normalized()
	var along := (a*a + d*d - b*b) / (2.0*d)
	var goal := base + axis*along + pole*sqrt(maxf(0.0, a*a-along*along))
	rotate_bone(chain[0], middle-base, goal-base, weight)
	middle = joint_position(chain[1])
	rotate_bone(chain[1], joint_position(chain[2])-middle, target-middle, weight)
