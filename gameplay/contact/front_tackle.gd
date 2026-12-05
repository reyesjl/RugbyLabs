extends RefCounted

const Runner = preload("res://gameplay/characters/player.gd")
const GroundRecovery = preload("res://gameplay/contact/ground_recovery.gd")
# Pose indices are shared by both roles of each EA take (15 samples/second).
const CONTACT_POSES := [5, 5, 3, 4, 4, 3, 2, 7, 4, 3, 3]
const GROUND_POSES := [20, 17, 24, 14, 14, 12, 11, 24, 13, 16, 14]
# Staging offsets measured between the carrier’s contact point and the tackler’s
# hands on the original tracks at their paired headings, in carrier model coordinates.
const PAIR_OFFSETS := [Vector3(-0.36, 0, 1.50), Vector3(-0.40, 0, 2.15), Vector3(-0.23, 0, 1.60), Vector3(-0.54, 0, 2.03), Vector3(-0.29, 0, 1.56), Vector3(1.13, 0, 0.26), Vector3(1.25, 0, -0.59), Vector3(-1.65, 0, 1.60), Vector3(1.12, 0, -0.82), Vector3(1.05, 0, 1.72), Vector3(1.07, 0, 1.56)]
# TA1031 reaches down at poses 34–40. Register that reach over TA1032's ball.
const ASSIST_OFFSET := Vector3(-0.85, 0, 4.35)
const ASSIST_HEADING := 135.0

enum Finish { LOW, CHEST_GAIN, CHEST_LOSS, FRONT_WRAP, DIVE, SIDE, CHASE, DOUBLE, REAR_QUARTER, LOW_DRIVE, LOW_DROP }
const CHEST_ALIGNMENT := 0.93 # Within about 22 degrees of straight upfield.
const GAIN_SPEED := 5.0
const REAR_ALIGNMENT := 0.60
const SLOTS := [&"Low", &"ChestGain", &"ChestLoss", &"FrontWrap", &"Dive", &"Side", &"Chase", &"Double", &"RearQuarter", &"LowDrive", &"LowDrop"]

static func defender_on_right(carrier: Runner, defender_position: Vector3) -> bool:
	return (defender_position - carrier.global_position).dot(carrier.global_basis.x) >= -0.04

static func rear_alignment(player: Runner, defender: Vector3) -> float:
	var offset := (defender - player.global_position).slide(Vector3.UP).normalized()
	return offset.dot(player.global_basis.z)

static func contact_finish(player: Runner, defender: Vector3, motion: Vector3, square_contacts: int) -> Finish:
	# Bearing starts directly behind the carrier and reaches 180° directly ahead.
	var behind := rear_alignment(player, defender)
	if behind >= cos(PI / 8.0): return Finish.CHASE
	if behind >= cos(3.0 * PI / 8.0): return Finish.REAR_QUARTER
	if behind > -cos(3.0 * PI / 8.0): return Finish.SIDE
	if behind > -cos(PI / 8.0):
		return Finish.LOW_DRIVE if square_contacts % 2 == 0 else Finish.LOW_DROP
	# Judge the drive along the carrier's facing, including across the pitch.
	return select_finish(player.global_basis.inverse() * motion, square_contacts)

static func advances_front_rotation(finish: Finish) -> bool:
	return finish in [Finish.LOW_DRIVE, Finish.LOW_DROP, Finish.FRONT_WRAP, Finish.CHEST_GAIN, Finish.CHEST_LOSS, Finish.DIVE]

static func select_finish(motion: Vector3, square_contacts: int) -> Finish:
	var forward_pace := -motion.z
	if forward_pace < motion.slide(Vector3.UP).length() * CHEST_ALIGNMENT: return Finish.LOW
	match square_contacts % 6:
		0: return Finish.LOW_DRIVE
		2: return Finish.FRONT_WRAP
		3: return Finish.LOW_DROP
		4: return Finish.DIVE if forward_pace >= GAIN_SPEED else Finish.CHEST_LOSS
	return Finish.CHEST_GAIN if forward_pace >= GAIN_SPEED else Finish.CHEST_LOSS

# Sample both roles on the same physics clock. Before impact the defender can
# use just the preparation pose over the lateral shuffle.
class Role:
	var actor: Runner
	var mirrored := false
	var clip: Animation
	var bones := PackedInt32Array()
	var upper_tracks := PackedByteArray()
	var hip_track := 0
	var hip_parent: Transform3D
	var shift := Vector3.ZERO
	var staging: Transform3D
	var entry_delta: Vector3

	func _init(runner: Runner) -> void:
		actor = runner
		hip_parent = actor.skeleton.get_bone_global_rest(actor.skeleton.get_bone_parent(actor.pelvis))

	func bind(animation: String, defender_on_right: bool) -> void:
		var mirror := defender_on_right
		var next := actor.action_clips[animation + ("Mirrored" if mirror else "")]
		if clip == next: return
		clip = next
		mirrored = mirror
		bones.clear()
		hip_track = Runner.CharacterMotion.bone_track(clip, "pelvis", Animation.TYPE_POSITION_3D)
		for t in clip.get_track_count():
			bones.append(actor.skeleton.find_bone(clip.track_get_path(t).get_subname(0)))

	func hip_at(time: float) -> Vector3:
		return hip_parent * clip.position_track_interpolate(hip_track, time)

	func apply(time: float, weight: float, upper_time := -1.0) -> void:
		var rig := actor.skeleton
		for t in bones.size():
			var bone := bones[t]
			if clip.track_get_type(t) == Animation.TYPE_POSITION_3D:
				var pos := clip.position_track_interpolate(t, time)
				if t == hip_track: pos += shift
				rig.set_bone_pose_position(bone, rig.get_bone_pose_position(bone).lerp(pos, weight))
			elif clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				var sample := upper_time if upper_time >= 0.0 and upper_tracks[t] != 0 else time
				var rotation := clip.rotation_track_interpolate(t, sample)
				rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone).slerp(rotation, weight))

	func align_origin(world_offset: Vector3) -> void:
		shift = (actor.skeleton.global_basis * hip_parent.basis).inverse() * world_offset

	func stage_from_live(origin: Vector3, target_yaw: float, clock: float) -> void:
		var actual := actor.skeleton.to_global(actor.joint_position(actor.pelvis))
		var turn := Basis(Vector3.UP, target_yaw - actor.rotation.y)
		staging = Transform3D(turn * actor.skeleton.global_basis, origin)
		entry_delta = (actual - staging * hip_at(clock)).slide(Vector3.UP)

	func align_staged_hip(clock: float, live_weight: float) -> void:
		var hip := hip_at(clock)
		var desired := staging * hip + entry_delta * live_weight
		align_origin((desired - actor.skeleton.to_global(hip)).slide(Vector3.UP))

var carrier: Role
var tackler: Role
var assist: Role
var joined_at := -1.0
var assist_entry_clock := 0.0
var assist_step := Vector3.ZERO
var assist_toes := PackedVector3Array()
var assist_target := Vector3.INF
var assist_entry_yaw := 0.0
var assist_yaw := 0.0
var assist_end_pelvis: Transform3D
var time: float
var contact: float
var grounded: float
var finish: Finish
var entry_ball: Transform3D
var entry_position: Vector3
var origin_shift: Vector3
var contact_hip: Vector3
var entry_defender_yaw: float
var wrap_yaw: float
var carrier_recovery: GroundRecovery
var defender_recovery: GroundRecovery
# The ball follows the hands into contact, then the slide, and remains on the
# pitch while both players use their arms to stand.
var ball_pose: Transform3D
var ball_on_turf := false
var ball_released := false
var turf_contact := Vector3.ZERO
var slide_origin := Vector3.ZERO
var slide_direction := Vector3.ZERO
var stage_tackler := false

func _init(player: Runner, defender: Role, outcome: Finish, reached_at := -1.0, helper: Role = null) -> void:
	finish = outcome
	carrier = Role.new(player)
	tackler = defender
	var to_right := defender_on_right(player, tackler.actor.global_position)
	assist = helper
	# The unmirrored three-person take leads from the carrier's right.
	if finish == Finish.DOUBLE: to_right = not to_right
	if reached_at >= 0.0: to_right = tackler.mirrored
	entry_defender_yaw = tackler.actor.rotation.y
	var angle := PI
	if finish == Finish.CHASE: angle = 0.0
	# TA3050 already turns into the wrap. The roots need only 15 degrees.
	elif finish == Finish.REAR_QUARTER: angle = deg_to_rad(15 if to_right else -15)
	elif finish in [Finish.LOW_DRIVE, Finish.LOW_DROP]: angle = deg_to_rad(135 if to_right else -135)
	elif finish == Finish.SIDE: angle = PI * 0.5 if to_right else -PI * 0.5
	elif finish == Finish.DOUBLE: angle = deg_to_rad(-120 if to_right else 120)
	wrap_yaw = player.rotation.y + angle
	tackler.actor.rotation.y = wrap_yaw
	carrier.bind(SLOTS[finish] + "Carrier", to_right)
	tackler.bind(SLOTS[finish] + "Defender", to_right)
	contact = reached_at if reached_at >= 0.0 else CONTACT_POSES[finish] / 15.0
	grounded = GROUND_POSES[finish] / 15.0
	time = contact
	entry_ball = player.ball_socket.global_transform
	ball_pose = entry_ball
	var pelvis_at := player.skeleton.to_global(player.joint_position(player.pelvis))
	entry_position = player.global_position
	contact_hip = carrier.hip_at(contact)
	origin_shift = (pelvis_at - player.skeleton.to_global(contact_hip)).slide(Vector3.UP)
	carrier.align_origin(origin_shift)
	var staging: Vector3 = PAIR_OFFSETS[finish]
	if carrier.mirrored: staging.x *= -1.0
	var other_origin := player.skeleton.global_position + origin_shift + player.skeleton.global_basis * staging
	tackler.align_origin((other_origin - tackler.actor.skeleton.global_position).slide(Vector3.UP))

	tackler.actor.rotation.y = entry_defender_yaw
	stage_tackler = assist != null or finish in [Finish.CHASE, Finish.REAR_QUARTER, Finish.LOW_DRIVE, Finish.LOW_DROP]
	if stage_tackler:
		tackler.stage_from_live(other_origin, wrap_yaw, contact)
	if assist:
		assist.bind("DoubleAssist", to_right)
		assist_entry_yaw = assist.actor.rotation.y
		assist_yaw = player.rotation.y + deg_to_rad(-ASSIST_HEADING if to_right else ASSIST_HEADING)
		var offset := ASSIST_OFFSET
		if to_right: offset.x *= -1
		var assist_origin := player.skeleton.global_position + origin_shift + player.skeleton.global_basis * offset
		assist.stage_from_live(assist_origin, assist_yaw, contact)

# A neighbour arriving during the bind can play the third role without
# restarting either participant or moving the ball back to the entry frame.
func join_wrap(helper: Role) -> void:
	assist = helper
	joined_at = time
	var actor := carrier.actor
	var mirror := actor.to_local(helper.actor.global_position).x > 0.0
	helper.bind("DoubleAssist", mirror)
	assist_entry_yaw = helper.actor.rotation.y
	assist_yaw = actor.rotation.y + deg_to_rad(-ASSIST_HEADING if mirror else ASSIST_HEADING)
	# Enter the helper's recorded steps at their normal cadence. The carrier
	# may already be well into a shorter two-player take.
	assist_entry_clock = maxf(CONTACT_POSES[Finish.DOUBLE] / 15.0, helper.clip.length - (carrier.clip.length - time))
	helper.stage_from_live(helper.actor.skeleton.global_position, assist_yaw, assist_entry_clock)
	helper.upper_tracks.resize(helper.bones.size())
	for track in helper.bones.size():
		var bone := helper.bones[track]
		while bone >= 0 and bone != helper.actor.lower_spine:
			bone = helper.actor.skeleton.get_bone_parent(bone)
		helper.upper_tracks[track] = int(bone >= 0)
	for toe in helper.actor.forefeet:
		assist_toes.append(helper.actor.skeleton.to_global(helper.actor.joint_position(toe)))

func place_late_helper(dt: float) -> void:
	var helper := assist.actor
	var chest := carrier.actor.skeleton.to_global(carrier.actor.joint_position(carrier.actor.chest))
	var target := chest.lerp(ball_pose.origin, smoothstep(contact, grounded, time))
	# The two-hand bind turns into a reach down over the actual grounded ball.
	# Accelerate into the moving target to give the feet time to cover the gap.
	var left := helper.skeleton.to_global(helper.joint_position(helper.left_arm[2]))
	var right := helper.skeleton.to_global(helper.joint_position(helper.right_arm[2]))
	var near := left if left.distance_squared_to(target) < right.distance_squared_to(target) else right
	var wanted := (target - near).slide(Vector3.UP) * 5.0
	if assist_target.is_finite():
		wanted += ((target - assist_target).slide(Vector3.UP) / dt).limit_length(3.6)
	assist_target = target
	assist_step = assist_step.move_toward(wanted.limit_length(helper.sprint_speed()), 14.0 * dt)
	assist.staging.origin += assist_step * dt
	# Keep the inside arm on the carrier as the recording changes height.
	# The outside arm can brace, then the near hand reaches the grounded ball.
	var arm := helper.left_arm if near == left else helper.right_arm
	var elbow := helper.skeleton.to_global(helper.joint_position(arm[1]))
	var surface := lerpf(0.18, Runner.Ball.RADII.x, smoothstep(contact, grounded, time))
	var grip := target + (near - target).normalized() * surface
	helper.aim_limb(arm, helper.to_local(grip), helper.to_local(elbow), smoothstep(joined_at, joined_at + 0.13, time), true)
	# Preserve a loaded toe through the change from the live stride to the wrap.
	for i in helper.legs.size():
		var toe := helper.skeleton.to_global(helper.joint_position(helper.forefeet[i]))
		var pace := lerpf(2.6, 8.0, smoothstep(0.02, 0.12, toe.y - helper.global_position.y))
		var plant := assist_toes[i].move_toward(toe, pace * dt)
		plant.y = maxf(helper.global_position.y + 0.015, toe.y)
		helper.shift_boot(helper.legs[i], plant - toe)
		assist_toes[i] = helper.skeleton.to_global(helper.joint_position(helper.forefeet[i]))

func advance(dt: float) -> bool:
	time += dt
	if carrier_recovery:
		var carrier_up := carrier_recovery.advance(dt)
		var defender_up := defender_recovery.advance(dt)
		if assist:
			assist.actor.pose(dt, Vector3.ZERO, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
			if carrier_recovery.elapsed < 0.25:
				var rig := assist.actor.skeleton
				var idle := rig.get_bone_pose(assist.actor.pelvis)
				var weight := 1.0 - smoothstep(0.0, 0.25, carrier_recovery.elapsed)
				assist.apply(assist.clip.length, weight)
				rig.set_bone_pose(assist.actor.pelvis, idle.interpolate_with(assist_end_pelvis, weight))
		return carrier_up and defender_up
	var sample_at := minf(time, carrier.clip.length)
	var blend := smoothstep(contact, contact + 0.12, time)
	tackler.actor.rotation.y = lerp_angle(entry_defender_yaw, wrap_yaw, blend)
	# Route the authored drive through the runner root, so the pitch
	# position and camera travel the same distance as the rendered hips.
	var drive := (carrier.actor.skeleton.global_basis * (carrier.hip_at(sample_at) - contact_hip)).slide(Vector3.UP)
	carrier.actor.global_position = entry_position + drive
	carrier.align_origin(origin_shift - drive)
	carrier.apply(sample_at, blend)
	var registration := smoothstep(contact, contact + 0.32, time) if finish == Finish.DOUBLE else blend
	if stage_tackler:
		tackler.align_staged_hip(sample_at, 1.0 - registration)
	if assist:
		var assist_clock := sample_at
		var upper_clock := -1.0
		var assist_blend := blend
		if joined_at >= 0.0:
			var progress := clampf(inverse_lerp(joined_at, carrier.clip.length, sample_at), 0.0, 1.0)
			assist_clock = lerpf(assist_entry_clock, assist.clip.length, progress)
			# Preserve the upper-body bind before reaching down to the ball.
			upper_clock = lerpf(CONTACT_POSES[Finish.DOUBLE] / 15.0, assist.clip.length, progress)
			assist_blend = smoothstep(joined_at, joined_at + 0.21, sample_at)
		assist.actor.rotation.y = lerp_angle(assist_entry_yaw, assist_yaw, assist_blend)
		# Let the helper take his recorded steps around the runner before
		# reaching the final mark; the primary tackler binds much sooner.
		assist.align_staged_hip(assist_clock, 1.0 if joined_at >= 0.0 else 1.0 - smoothstep(contact, grounded, time))
		assist.apply(assist_clock, assist_blend, upper_clock)
	tackler.apply(sample_at, blend)
	var actor := carrier.actor
	# Register the wrap against the moving carrier. Both actors keep their
	# sampled vertical arc and their separate elbow and shoulder poses.
	var defender := tackler.actor
	var hands := (defender.joint_position(defender.left_arm[2]) + defender.joint_position(defender.right_arm[2])) * 0.5
	var wrap := actor.joint_position(actor.pelvis).lerp(actor.joint_position(actor.chest), 0.45)
	if finish == Finish.CHASE:
		var leg := actor.legs[0 if carrier.mirrored else 1]
		wrap = actor.joint_position(leg[1])
	elif finish in [Finish.LOW_DRIVE, Finish.LOW_DROP]:
		var knee := actor.legs[1 if carrier.mirrored else 0][1]
		wrap = actor.joint_position(actor.pelvis).lerp(actor.joint_position(knee), 0.5)
	elif finish == Finish.DOUBLE:
		wrap = actor.joint_position(actor.legs[1 if carrier.mirrored else 0][0])
	elif finish == Finish.SIDE:
		var knees := (actor.joint_position(actor.legs[0][1]) + actor.joint_position(actor.legs[1][1])) * 0.5
		wrap = actor.joint_position(actor.pelvis).lerp(knees, 0.45)
	var correction := (actor.skeleton.to_global(wrap) - defender.skeleton.to_global(hands)).slide(Vector3.UP)
	var parent := defender.skeleton.global_basis * tackler.hip_parent.basis
	defender.skeleton.set_bone_pose_position(defender.pelvis, defender.skeleton.get_bone_pose_position(defender.pelvis) + parent.inverse() * correction.limit_length(0.65) * registration)
	var left := actor.left_arm
	var right := actor.right_arm
	var left_palm := actor.skeleton.to_global(actor.joint_position(left[2]).lerp(actor.joint_position(left[3]), 0.73))
	var right_palm := actor.skeleton.to_global(actor.joint_position(right[2]).lerp(actor.joint_position(right[3]), 0.73))
	var chest := actor.skeleton.get_bone_global_pose(actor.chest).basis
	var rest := actor.skeleton.get_bone_global_rest(actor.chest).basis
	var basis := (actor.skeleton.global_basis * chest * rest.inverse() * Basis(Vector3.UP, PI)).orthonormalized()
	var center := (left_palm + right_palm) * 0.5
	var held := entry_ball.interpolate_with(Transform3D(basis, center), blend)
	update_ball_placement(held, sample_at, dt)
	if joined_at >= 0.0: place_late_helper(dt)
	actor.ball_socket.global_transform = ball_pose
	# Set each palm on its own panel, preserving the authored elbow bend plane.
	for side: int in [-1, 1]:
		var arm := left if side < 0 else right
		var palm := left_palm if side < 0 else right_palm
		var panel := actor.ball_socket.to_global(Vector3.RIGHT * side * Runner.Ball.RADII.x)
		var wrist := actor.skeleton.to_global(actor.joint_position(arm[2]))
		var elbow := actor.skeleton.to_global(actor.joint_position(arm[1]))
		if not ball_released:
			actor.aim_limb(arm, actor.to_local(wrist + panel - palm), actor.to_local(elbow), blend)
	if time >= carrier.clip.length + 0.12:
		if assist:
			# The take ends turned across its own root. Preserve its last world
			# pose while giving the standing player a heading toward the ball.
			var helper := assist.actor
			var rig := helper.skeleton
			var hip := rig.global_transform * rig.get_bone_global_pose(helper.pelvis)
			helper.global_position += (hip.origin - helper.global_position).slide(Vector3.UP)
			var toward_ball := (ball_pose.origin - hip.origin).slide(Vector3.UP)
			if toward_ball.length_squared() > 0.0001:
				helper.look_at(helper.global_position + toward_ball)
			rig.set_bone_global_pose(helper.pelvis, rig.global_transform.affine_inverse() * hip)
			assist_end_pelvis = rig.get_bone_pose(helper.pelvis)
		ball_released = true
		carrier_recovery = GroundRecovery.new(actor)
		defender_recovery = GroundRecovery.new(defender)
	return false

func update_ball_placement(held: Transform3D, sample_at: float, dt: float) -> void:
	if ball_released: return
	var actor := carrier.actor
	if ball_on_turf:
		# Only continuous hip travel can advance the grounded ball. Release when
		# the slide stops or reverses, before any later gestures or get-up.
		var travel := actor.global_position - slide_origin
		if travel.dot(slide_direction) <= 0.0 or travel.length() < 0.18 * dt:
			ball_released = true
		else:
			ball_pose.origin += travel
			slide_origin = actor.global_position
			turf_contact += travel
		return
	ball_pose = held
	# Use the lowest point of the tilted oval for the turf and try-line checks.
	var up := held.basis.inverse() * Vector3.UP
	var radii := Runner.Ball.RADII
	var bottom := held.basis * (radii * radii * up / (radii * up).length())
	var place := smoothstep(grounded - 0.10, grounded + 0.12, time)
	ball_pose.origin.y = lerpf(maxf(held.origin.y, bottom.y), bottom.y, place)
	if time < grounded or ball_pose.origin.y > bottom.y + 0.001: return
	ball_pose.origin.y = bottom.y
	turf_contact = ball_pose.origin - bottom
	ball_on_turf = true
	slide_origin = actor.global_position
	var last_hip := carrier.hip_at(maxf(contact, sample_at - dt))
	slide_direction = (actor.skeleton.global_basis * (carrier.hip_at(sample_at) - last_hip)).slide(Vector3.UP).normalized()
