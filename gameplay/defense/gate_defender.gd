extends "res://practice/equipment/playground_dummy.gd"

signal counter_struck(at: Vector3, speed: float, fend: bool)

const Pitch = preload("res://gameplay/field/pitch.gd")
const FrontTackle = preload("res://gameplay/contact/front_tackle.gd")
const GroundRecovery = preload("res://gameplay/contact/ground_recovery.gd")
const DivePlant = preload("res://gameplay/contact/dive_plant.gd")
const HALF_WIDTH := 5.0
const SHUFFLE_SPEED := 4.2
const SHUFFLE_ACCELERATION := 14.0
const DIRECTION_THRESHOLD := 0.30
const CLOSE_DOWN_DEPTH := 10.0
const CLOSE_DOWN_SPEED := 3.6
const CONTAIN_SPEED := 6.3
const CONTAIN_LEAD := 0.24
const WRAP_SET_TIME := 0.14
const LAST_COVER_STEP := 0.38
# Approximate forward wrist reach (metres) at poses 2 through 6 of TA1016.
const DIVE_WRIST_REACH := [1.22, 1.26, 1.44, 1.58, 1.72]
const MISS_LANDING = preload("res://assets/dive_miss.tres")
const DiveContact = preload("res://gameplay/contact/dive_contact.gd")
const DIVE_REACH_END := DiveContact.END
const MISS_ENTRY := 2.0 / 15.0 # TA1002 already descending toward the hands.
const MISS_HAND_PLANT := 5.0 / 15.0
const CHASE_PUSH := 1.75 # Additional takeoff speed along the committed reach, m/s.
const CHASE_AIM_ASSIST := PI / 18.0
const CHASE_READ_RANGE := 3.4

var free_tracking := false
var recovery: GroundRecovery
var returning_to_gate := false
var waiting_for_clearance := false
var chasing := false
var lateral_bounds := Vector2(-Pitch.HALF_WIDTH, Pitch.HALF_WIDTH)
var speed_z := 0.0

var athlete := Runner.new()
var speed_x := 0.0
var shoulder := -1
var fielding := preload("res://gameplay/attack/support_run.gd").new()
enum PassContact { NONE, TIP, CATCH }
var pass_read_time := 0.0

var preparation: FrontTackle.Role
var in_tackle := false
var approach := false
var proximity := 0.0
var wrong_foot: FrontTackle.Role
var wrong_foot_time := -1.0
var fend_age := INF
var fend_failed := false
var dive_contact := DiveContact.new()
var dive_time := -1.0
var dive_line := Vector3.ZERO
var dive_entry_line := Vector3.ZERO
var dive_momentum := Vector3.ZERO
var slipping_hand := 0
var missed_dive: FrontTackle.Role
var observed_carrier: Runner
var previous_motion := Vector3.ZERO
var counter_carrier: Runner
var counter_elapsed := 0.0
var reaction_start := 0.0
var reacting_to_fend := false
var stumbling := false
var counter_velocity := Vector3.ZERO
var counter_reaction: FrontTackle.Role
var chest_patch := Vector3.ZERO

func _ready() -> void:
	super._ready()
	fielding.runner = athlete
	preparation = FrontTackle.Role.new(athlete)
	preparation.bind("LowDefender", false)
	athlete.bind_actions(MISS_LANDING)
	missed_dive = FrontTackle.Role.new(athlete)
	counter_reaction = FrontTackle.Role.new(athlete)
	wrong_foot = FrontTackle.Role.new(athlete)

func approaching_from_front(carrier_offset: Vector3, motion: Vector3) -> bool:
	var forward := -athlete.global_basis.z
	return carrier_offset.dot(forward) > 0.08 and -motion.dot(forward) > 0.25 and -motion.normalized().dot(forward) > 0.48

func counter_lands(age: float, earliest: float, latest: float) -> bool:
	return not fend_failed and age >= earliest and age <= latest

func build_model() -> Node3D:
	athlete.rotation.y = PI
	add_child(athlete)
	dress(athlete)
	return athlete.model

static func dress(runner: Runner, blue := true) -> void:
	for mesh: MeshInstance3D in runner.model.find_children("*", "MeshInstance3D", true, false):
		dress_mesh(mesh, blue)

static func dress_mesh(mesh: MeshInstance3D, blue := true) -> void:
	if not mesh.mesh: return
	for surface in mesh.mesh.get_surface_count():
		var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
		if not material: continue
		if material.resource_name.begins_with("Training jersey "):
			var bib := Runner.numbered_back(material, true)
			if blue: mesh.set_surface_override_material(surface, bib)
			elif mesh.get_surface_override_material(surface) == bib: mesh.set_surface_override_material(surface, null)
			continue
		if not material.resource_name.begins_with("Jersey"): continue
		const BIB := &"_rugby_defender_bib"
		if blue and not material.has_meta(BIB):
			var navy := material.duplicate() as StandardMaterial3D
			navy.albedo_color = Color("#255496")
			material.set_meta(BIB, navy)
		if blue: mesh.set_surface_override_material(surface, material.get_meta(BIB))
		elif material.has_meta(BIB) and mesh.get_surface_override_material(surface) == material.get_meta(BIB):
			mesh.set_surface_override_material(surface, null)

func reset_gate() -> void:
	recovery = null
	returning_to_gate = false
	waiting_for_clearance = false
	down_time = 0.0
	athlete.locomotion.active = true
	fielding.pickup_dip = 0.0
	fielding.scoop_hand = 0
	athlete.receive_clip = &""
	chasing = false
	if counter_carrier:
		counter_carrier.counter_weight = 0.0
		counter_carrier = null
	collision_layer = Physics.Layer.DUMMY
	position = home
	wrong_foot_time = -1.0
	athlete.position = Vector3.ZERO
	dive_time = -1.0
	dive_momentum = Vector3.ZERO
	slipping_hand = 0
	observed_carrier = null
	in_tackle = false
	approach = false
	proximity = 0.0
	fend_failed = false
	preparation.shift = Vector3.ZERO
	athlete.rotation.y = PI
	athlete.skeleton.reset_bone_poses()
	speed_x = 0.0
	speed_z = 0.0
	shoulder = -1
	athlete.reset_pose()
	reset_physics_interpolation()

func available_to_track() -> bool:
	return collision_layer != 0 and not in_tackle and not counter_carrier and dive_time < 0.0 and not simulator.is_simulating_physics()

# The point defender keeps the carrier when contact is close or imminent.
func fixed_on(carrier: Runner, motion: Vector3) -> bool:
	var gap := carrier.position - position
	var relative := motion - Vector3(speed_x, 0, speed_z)
	return gap.length() < 1.7 or (gap + relative * 0.20).length() < 1.2

func running_chase(gap: Vector3, motion: Vector3, travel: Vector3) -> bool:
	var direction := gap.normalized()
	return motion.dot(direction) > 2.0 and travel.dot(direction) > 2.0 and travel.dot(motion.normalized()) > 2.0

func chase_dive_line(gap: Vector3, motion: Vector3, travel: Vector3, aim: Vector3, manual: bool, acceleration := Vector3.ZERO) -> Vector3:
	var in_range := gap.length_squared() <= CHASE_READ_RANGE * CHASE_READ_RANGE
	if not manual and not in_range: return Vector3.ZERO
	if not running_chase(gap, motion, travel): return Vector3.ZERO
	if not in_range: return aim
	var relative := motion - travel
	# Beyond an ordinary reach the runner must actually be losing the gap.
	# A manual dive can still gamble on a cut or deceleration.
	if not manual:
		var closing_speed := -relative.dot(gap.normalized())
		if gap.length() > 1.8 and closing_speed * (6.0 / 15.0) < gap.length() - 1.8:
			return Vector3.ZERO
	# Predict in the moving tackler's frame. His running velocity is already
	# carrying him downfield, so the hands only need to cover the remaining gap.
	var relative_step := relative * LAST_COVER_STEP + acceleration * (0.12 * (LAST_COVER_STEP - 0.06))
	var closest := Geometry3D.get_closest_point_to_segment(Vector3.ZERO, gap, gap + relative_step) if relative_step.length_squared() > 0.000001 else gap
	var best_error := INF
	var lead := aim
	for i in DIVE_WRIST_REACH.size():
		var time := (i + 2.0) / 15.0
		var read_time := minf(0.12, time)
		var intercept := gap + relative * time + acceleration * read_time * (time - 0.5 * read_time)
		var error := absf(intercept.length() - (DIVE_WRIST_REACH[i] + CHASE_PUSH * time))
		if error < best_error:
			best_error = error
			lead = intercept.normalized()
	var angle := aim.signed_angle_to(lead, Vector3.UP)
	if not manual:
		# Stay upright if a normal wrap is about to become available.
		if best_error > 0.17 or absf(angle) > PI / 6.0 or closest.length() < 0.85:
			return Vector3.ZERO
		return lead
	if absf(angle) > PI / 5.0: return aim
	return aim.rotated(Vector3.UP, clampf(angle, -CHASE_AIM_ASSIST, CHASE_AIM_ASSIST))

func launch_dive(carrier: Runner, line: Vector3, momentum: Vector3, face_line: bool) -> void:
	slipping_hand = 0
	dive_line = line
	dive_entry_line = line
	dive_momentum = momentum
	if face_line: athlete.rotation.y = atan2(-line.x, -line.z)
	preparation.bind("DiveDefender", FrontTackle.defender_on_right(carrier, global_position))
	var behind := FrontTackle.rear_alignment(carrier, global_position)
	var rear_quarter := behind >= cos(3.0 * PI / 8.0) and behind < cos(PI / 8.0)
	var chase := running_chase((carrier.global_position - global_position).slide(Vector3.UP), carrier.last_motion, momentum)
	dive_contact.start(athlete, carrier, rear_quarter and chase)
	dive_time = 0.0
	collision_layer = 0
	speed_x = 0.0
	speed_z = 0.0

func outside_dive_line(gap: Vector3, motion: Vector3, travel: Vector3, acceleration: Vector3) -> Vector3:
	if gap.z < -0.1 or gap.length_squared() > 4.9 * 4.9 or motion.length_squared() < 4.5 * 4.5:
		return Vector3.ZERO
	var relative := motion - travel
	if relative.length_squared() < 0.1: return Vector3.ZERO
	var closest_time := -gap.dot(relative) / relative.length_squared()
	# While there is still a cover step available, keep closing on foot.
	if closest_time <= 0.0 or closest_time > LAST_COVER_STEP: return Vector3.ZERO
	# Read the bend already visible in the run, for at most a fraction of a stride.
	# Beyond that point extrapolate the resulting velocity, not the acceleration.
	var bend_time := minf(0.16, closest_time)
	var bend := acceleration * bend_time * (closest_time - 0.5 * bend_time)
	var standing_gap := gap + relative * closest_time
	# A standing wrap needs time to set the feet. Project the carrier through
	# contact, but only count the shuffle up to the moment the defender sets.
	var shuffle_time := maxf(0.0, closest_time - WRAP_SET_TIME)
	var outside_width := signf(motion.x) * (gap.x + motion.x * closest_time + bend.x - travel.x * shuffle_time)
	var beating_shoulder := absf(motion.x) > 1.8 and outside_width > 0.65
	if not beating_shoulder:
		if standing_gap.length() <= 0.72 or absf((gap + relative * DIVE_REACH_END).x) < 0.60:
			return Vector3.ZERO
	for i in DIVE_WRIST_REACH.size():
		var time := (i + 2.0) / 15.0
		bend_time = minf(0.16, time)
		var intercept := gap + relative * time + acceleration * bend_time * (time - 0.5 * bend_time)
		var direction := intercept.normalized()
		if absf(intercept.length() - DIVE_WRIST_REACH[i]) < 0.20 and (-athlete.basis.z).dot(direction) > 0.72:
			return direction
	return Vector3.ZERO

func track(dt: float, carrier: Runner, motion: Vector3, in_possession: bool, arm_age: float,
		cut_time := INF, cut_entry := Vector3.ZERO, cover := Vector3.INF, meet_in := INF, pursuit_target := Vector3.INF, pursuing_carrier := false, joining_wrap := false) -> void:
	if recovery or returning_to_gate or counter_carrier or simulator.is_simulating_physics(): return
	if waiting_for_clearance:
		if (carrier.global_position - global_position).slide(Vector3.UP).length_squared() < 0.80 * 0.80: return
		waiting_for_clearance = false
		collision_layer = Physics.Layer.DUMMY
	if dive_time >= 0.0:
		fend_age = arm_age
		if missed_dive_finished():
			begin_recovery()
		return
	var offset_to_runner := (carrier.global_position - global_position).slide(Vector3.UP)
	var distance := offset_to_runner.length()
	var on_ball := in_possession and not cover.is_finite()
	var counter_active := is_finite(arm_age) or carrier.bump_clip != &""
	var reading_carrier := on_ball or (in_possession and pursuing_carrier)
	var acceleration := Vector3.ZERO
	if reading_carrier and observed_carrier == carrier and dt > 0.0:
		acceleration = ((motion - previous_motion) / dt).limit_length(18.0)
	observed_carrier = carrier if reading_carrier else null
	previous_motion = motion
	if free_tracking:
		var closing_on_carrier := in_possession and pursuing_carrier if pursuit_target.is_finite() else on_ball
		if closing_on_carrier and wrong_foot_time < 0.0 and not counter_active:
			var travel := Vector3(speed_x, 0, speed_z)
			var reach := chase_dive_line(offset_to_runner, motion, travel, -athlete.basis.z, false, acceleration)
			if not reach.is_zero_approx():
				launch_dive(carrier, reach, travel + reach * CHASE_PUSH, false)
				return
		if pursuit_target.is_finite() and wrong_foot_time < 0.0:
			chasing = true
			pursue(dt, pursuit_target - position, Vector3.ZERO)
			return
		if not in_possession or cover.is_finite() or offset_to_runner.z > 1.0:
			chasing = false
		elif offset_to_runner.z < -0.45 and wrong_foot_time < 0.0:
			chasing = true
		if chasing:
			pursue(dt, offset_to_runner, motion)
			return
	var facing := PI
	if (on_ball or joining_wrap) and offset_to_runner.z >= -0.45:
		var sightline := offset_to_runner + motion * minf(0.10, distance * 0.03)
		if sightline.length_squared() > 0.01:
			facing = atan2(-sightline.x, -sightline.z)
	# Run across the pitch to regain position. Short adjustments, and the
	# last strides before contact, leave the hips square for a cutback.
	var run_weight := 0.0
	var stride := Vector3(speed_x, 0, speed_z)
	if free_tracking and wrong_foot_time < 0.0 and stride.length_squared() > 0.25:
		if cover.is_finite():
			run_weight = smoothstep(0.75, 3.5, (cover - position).slide(Vector3.UP).length())
			if is_finite(meet_in): run_weight *= smoothstep(0.15, 0.45, meet_in)
		elif on_ball:
			run_weight = smoothstep(2.5, 6.0, distance) * smoothstep(1.8, 3.8, absf(speed_x))
		var stride_yaw := atan2(-stride.x, -stride.z)
		facing = lerp_angle(facing, stride_yaw, run_weight)
	if wrong_foot_time < 0.0:
		athlete.rotation.y = rotate_toward(athlete.rotation.y, facing, 5.0 * dt)
	approach = in_possession and not cover.is_finite() and approaching_from_front(offset_to_runner, motion)
	fend_age = arm_age
	if approach and wrong_foot_time < 0.0 and cut_time >= 0.08 and cut_time <= 0.40:
		var local_gap := athlete.global_basis.inverse() * offset_to_runner
		var local_motion := athlete.global_basis.inverse() * motion
		var arrival := -local_gap.z / local_motion.z
		if arrival > 0.07 and arrival < 0.48:
			var right := -athlete.global_basis.x
			var slide := Vector3(speed_x, 0, speed_z)
			var old_line := right.dot(offset_to_runner + (cut_entry - slide) * arrival)
			var new_line := right.dot(offset_to_runner + (motion - slide) * arrival)
			if absf(old_line) < 0.55 and absf(new_line) > 0.62 and absf(new_line) > absf(old_line) + 0.25:
				wrong_foot.bind("WrongFootDefender", new_line < 0.0)
				wrong_foot_time = 0.0
	# Commit to a runner passing just outside the standing shoulder. The lunge
	# keeps its launch line, so a late change of direction can beat the arms.
	if on_ball and wrong_foot_time < 0.0 and not counter_active:
		var line := Vector3.ZERO
		var momentum := Vector3.ZERO
		if free_tracking:
			momentum = Vector3(speed_x, 0, speed_z)
			line = outside_dive_line(offset_to_runner, motion, momentum, acceleration)
		elif approach and motion.length() >= 4.5 and offset_to_runner.z > 0.82 and offset_to_runner.z < 2.05:
			var intercept := offset_to_runner + motion * 0.18
			if absf(intercept.x) >= 0.62 and absf(intercept.x) <= 1.15:
				line = Vector3(intercept.x, 0, maxf(0.38, intercept.z)).normalized()
		if not line.is_zero_approx():
			launch_dive(carrier, line, momentum, not free_tracking)
			return
	if distance > 2.2 or not in_possession or offset_to_runner.z < 0.0:
		fend_failed = false
	load_tackle_stance(dt, carrier, motion.length(), distance, approach)
	var outside_gap := absf(offset_to_runner.x + (motion.x - speed_x) * CONTAIN_LEAD)
	var pace := SHUFFLE_SPEED
	if free_tracking and on_ball:
		pace = lerpf(SHUFFLE_SPEED, minf(CONTAIN_SPEED, athlete.sprint_speed()), smoothstep(0.30, 1.50, outside_gap))
	var run_blend := run_weight * maxf(0.0, (-athlete.basis.z).dot(stride.normalized()))
	pace = lerpf(pace, athlete.sprint_speed(), run_blend)
	var carrier_speed_x := motion.x
	var wanted_speed := 0.0
	if in_possession and (free_tracking or carrier.global_position.z >= global_position.z):
		var chest_x := carrier.skeleton.to_global(carrier.joint_position(carrier.chest)).x
		var offset := chest_x - global_position.x
		# Facing the carrier, our anatomical right points toward negative field X.
		if absf(carrier_speed_x) > DIRECTION_THRESHOLD:
			shoulder = athlete.right_arm[0] if carrier_speed_x < 0.0 else athlete.left_arm[0]
		elif shoulder < 0 and absf(offset) > 0.22:
			shoulder = athlete.right_arm[0] if offset < 0.0 else athlete.left_arm[0]
		if shoulder >= 0:
			var shoulder_x := skeleton.to_global(athlete.joint_position(shoulder)).x
			var error := chest_x - shoulder_x
			# Ignore breathing and small changes in the standing pose.
			var correction := move_toward(error, 0.0, 0.035) * 5.0
			wanted_speed = clampf(carrier_speed_x + correction, -pace, pace)
	var response := maxf(3.0, 1.0 / maxf(0.06, meet_in - 0.08))
	if cover.is_finite():
		wanted_speed = clampf((cover.x - position.x) * response, -pace, pace)
	if wrong_foot_time >= 0.0:
		var hip_delta := wrong_foot.hip_at(minf(wrong_foot_time + dt, wrong_foot.clip.length)) - wrong_foot.hip_at(wrong_foot_time)
		var planted_speed := (skeleton.global_basis * hip_delta).x / dt
		wanted_speed = lerpf(planted_speed, wanted_speed, smoothstep(0.30, wrong_foot.clip.length, wrong_foot_time))
	speed_x = move_toward(speed_x, wanted_speed, SHUFFLE_ACCELERATION * dt)
	var bounds := lateral_bounds if free_tracking else Vector2(home.x - HALF_WIDTH, home.x + HALF_WIDTH)
	# A cover chase can end outside the gate. Re-enter it at tracking speed.
	var next_x := clampf(position.x + speed_x * dt, minf(bounds.x, position.x), maxf(bounds.y, position.x))
	# A lateral step must not push the standing capsule inside the runner.
	var next_z := position.z
	if free_tracking:
		var wanted_z := 0.0
		if (in_possession or cover.is_finite()) and wrong_foot_time < 0.0:
			var target_z := cover.z if cover.is_finite() else home.z
			if not cover.is_finite() and minf(carrier.position.z - home.z, offset_to_runner.z) < CLOSE_DOWN_DEPTH:
				# Keep enough depth to close the outside shoulder on a diagonal.
				target_z = carrier.position.z - 0.60 - clampf(outside_gap - 0.30, 0.0, 2.5)
			var closing_pace := lerpf(CLOSE_DOWN_SPEED, pace, run_blend)
			wanted_z = clampf((target_z - position.z) * response, -closing_pace, closing_pace)
		speed_z = move_toward(speed_z, wanted_z, SHUFFLE_ACCELERATION * dt)
		var step := Vector3(next_x - position.x, 0, speed_z * dt).limit_length(pace * dt)
		next_x = position.x + step.x
		next_z += step.z
	var next_position := Vector3(next_x, position.y, next_z)
	var to_carrier := get_parent_node_3d().to_local(carrier.global_position) - next_position
	if absf(to_carrier.z) < 0.65 and to_carrier.x * speed_x > 0.0 and to_carrier.slide(Vector3.UP).length() < 0.65:
		next_x = position.x
	if free_tracking and to_carrier.slide(Vector3.UP).length() < 0.60:
		next_z = position.z
	speed_z = (next_z - position.z) / dt
	speed_x = (next_x - position.x) / dt
	position = Vector3(next_x, position.y, next_z)

func load_tackle_stance(dt: float, carrier: Runner, carrier_pace: float, distance: float, closing: bool) -> void:
	var load_distance := 3.8 if free_tracking else 2.0
	var near := 1.0 - smoothstep(0.57, load_distance, distance) if closing else 0.0
	proximity = move_toward(proximity, near, dt * 10.0)
	if near > 0.0:
		var clip := "RunLow" if carrier_pace >= FrontTackle.GAIN_SPEED else "SetLow"
		preparation.bind(clip, FrontTackle.defender_on_right(carrier, global_position))

func pursue(dt: float, gap: Vector3, motion: Vector3) -> void:
	approach = false
	proximity = 0.0
	var lead := minf(0.45, gap.length() / athlete.sprint_speed())
	var intercept := gap + motion * lead
	var heading := atan2(-intercept.x, -intercept.z)
	athlete.rotation.y = rotate_toward(athlete.rotation.y, heading, 5.0 * dt)
	var forward := -athlete.basis.z
	var alignment := maxf(0.0, forward.dot(intercept.normalized()))
	var desired := forward * athlete.sprint_speed() * alignment
	var travel := Vector3(speed_x, 0, speed_z).move_toward(desired, SHUFFLE_ACCELERATION * dt)
	position += travel * dt
	speed_x = travel.x
	speed_z = travel.z

func follow_kick(dt: float, at: Vector3, target: Vector3, attacker: Runner) -> void:
	chasing = false
	approach = false
	proximity = 0.0
	var desired := Vector3.ZERO
	var look := (at - position).slide(Vector3.UP)
	if target.is_finite():
		var gap := (target - position).slide(Vector3.UP)
		if gap.length() > 1.15: look = gap
		desired = gap.normalized() * clampf((gap.length() - 0.43) * 5.0, 0.0, athlete.sprint_speed())
	if look.length_squared() > 0.01:
		athlete.rotation.y = rotate_toward(athlete.rotation.y, atan2(-look.x, -look.z), 5.0 * dt)
	if free_tracking:
		var facing := maxf(0.0, (-athlete.basis.z).dot(desired.normalized()))
		desired *= facing
	else:
		desired.z = 0.0
		desired = desired.limit_length(SHUFFLE_SPEED)
	var travel := Vector3(speed_x, 0, speed_z).move_toward(desired, SHUFFLE_ACCELERATION * dt)
	var next := position + travel * dt
	var limits := lateral_bounds if free_tracking else Vector2(home.x - HALF_WIDTH, home.x + HALF_WIDTH)
	next.x = clampf(next.x, limits.x, limits.y)
	if not free_tracking: next.z = home.z
	# A kick chase can run shoulder to shoulder without pushing through the attacker.
	var separation := (position - attacker.position).slide(Vector3.UP)
	if separation.length_squared() < 0.7 * 0.7 and travel.dot(separation) < 0.0:
		next = position + (next - position).slide(separation.normalized())
	travel = (next - position) / dt
	position = next
	speed_x = travel.x
	speed_z = travel.z

func travel_with_jump(dt: float) -> void:
	var step := athlete.leap_motion * dt
	position = Pitch.constrain_carrier(position, step)
	position.x = clampf(position.x, lateral_bounds.x, lateral_bounds.y)
	speed_x = athlete.leap_motion.x
	speed_z = athlete.leap_motion.z

func field_kick(ball: Runner.Ball, dt: float) -> bool:
	if athlete.leap_time >= 0.0 or not available_to_track() or wrong_foot_time >= 0.0: return false
	var local := athlete.to_local(ball.global_position)
	if local.z > 0.15 and athlete.incoming_over_shoulder(ball, local) <= 0.0: return false
	return fielding.field_loose_ball(ball, dt)

func reach_for_pass(at: Vector3, ball: Runner.Ball, dt: float) -> PassContact:
	if not available_to_track() or wrong_foot_time >= 0.0 or athlete.leap_time >= 0.0:
		pass_read_time = 0.0
		return PassContact.NONE
	var local := athlete.to_local(at)
	var gap := local.slide(Vector3.UP)
	var incoming := (ball.linear_velocity - Vector3(speed_x, 0, speed_z)).slide(Vector3.UP)
	# A defender must see the incoming pass for a few frames before reaching.
	var in_view := local.z <= 0.06 + gap.length() * 0.10 and incoming.normalized().dot(athlete.global_basis.z) >= -0.25
	if gap.length_squared() > 4.5 * 4.5 or not in_view or incoming.dot(at - athlete.global_position) >= 0.0:
		pass_read_time = 0.0
		return PassContact.NONE
	pass_read_time += dt
	if pass_read_time < 0.08 or local.y < 0.55 or local.y >= Runner.HIGH_BALL: return PassContact.NONE
	athlete.prepare_air_catch(at, ball.linear_velocity)
	athlete.turn_to_receive(local, 1.0 - smoothstep(0.9, 2.4, gap.length()), dt)
	var reach := (1.0 - smoothstep(0.65, 1.2, gap.length())) * athlete.air_reach_weight(local)
	if reach <= 0.0: return PassContact.NONE
	var grip := athlete.receive_with_hands(at, ball.global_basis, reach, true)
	var caught := athlete.gathering_contact(ball, absf(local.x) > 0.25) or grip
	# At the edge of a one-handed reach the defender can touch a panel,
	# but cannot draw the ball into the chest before it passes.
	if caught:
		return PassContact.TIP if absf(local.x) > 0.52 and gap.length() > 0.72 else PassContact.CATCH
	if absf(local.x) < 0.5: return PassContact.NONE
	var tip_bone := athlete.skeleton.find_bone("middle_03_r" if local.x > 0.0 else "middle_03_l")
	var fingertip := athlete.skeleton.to_global(athlete.joint_position(tip_bone))
	var offset := ball.global_basis.inverse() * (fingertip - at)
	if (offset / Runner.Ball.RADII).length_squared() <= 1.0: return PassContact.TIP
	return PassContact.NONE

func reached_in_pursuit(carrier: Runner) -> bool:
	if not chasing or not available_to_track() or wrong_foot_time >= 0.0: return false
	var gap := (carrier.position - position).slide(Vector3.UP)
	return gap.length_squared() <= 0.72 * 0.72 and (-athlete.basis.z).dot(gap.normalized()) > 0.55

func closed_on(carrier: Runner, at_catch := false) -> bool:
	if not free_tracking or chasing or wrong_foot_time >= 0.0 or not available_to_track():
		return false
	var gap := (carrier.global_position - global_position).slide(Vector3.UP)
	if gap.length_squared() > 0.71 * 0.71: return false
	if gap.z > 0.15 and (at_catch or speed_z > 0.03): return true
	return absf(gap.x) > absf(gap.z) and gap.x * speed_x > 0.05

func advance(dt: float) -> void:
	athlete.advance_catch_leap(dt)
	if in_tackle: return
	if recovery:
		if recovery.advance(dt):
			position += athlete.position.slide(Vector3.UP)
			athlete.position = Vector3.ZERO
			recovery = null
			returning_to_gate = not free_tracking
			athlete.locomotion.active = true
			waiting_for_clearance = free_tracking
	elif returning_to_gate:
		var step := (home - position).limit_length(SHUFFLE_SPEED * dt)
		if step.length_squared() > 0.0001:
			athlete.rotation.y = rotate_toward(athlete.rotation.y, atan2(-step.x, -step.z), 6.0 * dt)
		position += step
		athlete.pose(dt, step / dt, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
		if position.distance_squared_to(home) < 0.0001:
			reset_gate()
			collision_layer = 0
			waiting_for_clearance = true
	elif counter_carrier:
		advance_counter(dt)
	elif simulator.is_simulating_physics():
		super.advance(dt)
	elif dive_time >= 0.0:
		advance_dive(dt)
	else:
		athlete.pose(dt, Vector3(speed_x, 0, speed_z), 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
		if wrong_foot_time >= 0.0:
			wrong_foot_time = minf(wrong_foot_time + dt, wrong_foot.clip.length)
			var hip := wrong_foot.hip_at(wrong_foot_time)
			wrong_foot.shift = wrong_foot.hip_parent.basis.inverse() * -hip.slide(Vector3.UP)
			var blend := smoothstep(0.0, 0.07, wrong_foot_time) * (1.0 - smoothstep(0.34, wrong_foot.clip.length, wrong_foot_time))
			wrong_foot.apply(wrong_foot_time, blend)
			if wrong_foot_time >= wrong_foot.clip.length: wrong_foot_time = -1.0
		elif proximity > 0.0:
			var t := preparation.clip.length * proximity
			# Keep lateral tracking in charge of the feet until the wrap.
			var offset := preparation.hip_at(t)
			preparation.shift = preparation.hip_parent.basis.inverse() * -offset.slide(Vector3.UP)
			# Stay on the feet in a preparatory crouch. Commit the deep wrap on contact.
			preparation.apply(t, proximity * 0.75)

func steer_dive(steering: Vector2, dt: float) -> void:
	var grounded_dt := clampf(DivePlant.QUICK_PLANT - dive_time, 0.0, dt)
	var line := DivePlant.steer(dive_line, dive_entry_line, steering, deg_to_rad(12.0), grounded_dt)
	dive_momentum = dive_momentum.rotated(Vector3.UP, dive_line.signed_angle_to(line, Vector3.UP))
	dive_line = line

func advance_dive(dt: float) -> void:
	dive_contact.resume(athlete, dive_time)
	var previous_position := global_position
	if free_tracking:
		athlete.rotation.y = rotate_toward(athlete.rotation.y, atan2(-dive_line.x, -dive_line.z), 13.0 * dt)
	var previous := dive_time
	dive_time += dt
	var reach := minf(dive_time, DIVE_REACH_END)
	var hip := preparation.hip_at(reach)
	if previous < reach:
		global_position += dive_line * (hip.z - preparation.hip_at(previous).z) + dive_momentum * (reach - previous)
	var landing_weight := smoothstep(0.0, 3.0 / 15.0, dive_time - DIVE_REACH_END)
	if landing_weight < 1.0:
		# Let the reach pose descend during the crossfade into the miss.
		var pose_hip := preparation.hip_at(dive_time)
		preparation.shift = preparation.hip_parent.basis.inverse() * -pose_hip.slide(Vector3.UP)
		preparation.apply(dive_time, smoothstep(0.0, 0.08, reach))
	if dive_time <= DIVE_REACH_END: return

	missed_dive.bind("DiveMiss", preparation.mirrored)
	var start := clampf(MISS_ENTRY + previous - DIVE_REACH_END, MISS_ENTRY, missed_dive.clip.length)
	var end := minf(MISS_ENTRY + dive_time - DIVE_REACH_END, missed_dive.clip.length)
	var landing_hip := missed_dive.hip_at(end)
	# Transfer momentum to the signed, mirrored landing track as the hands
	# plant. Once the torso bears weight, friction shortens the remaining roll.
	var reach_speed := (hip.z - preparation.hip_at(reach - 1.0 / 15.0).z) * 15.0
	var airborne_travel := (dive_momentum + dive_line * reach_speed) * (end - start)
	var slide := (skeleton.global_basis * (landing_hip - missed_dive.hip_at(start))).slide(Vector3.UP)
	var sample_time := (start + end) * 0.5
	var ground_weight := smoothstep(MISS_ENTRY, MISS_HAND_PLANT, sample_time)
	var ground_travel := slide * lerpf(1.0, 0.55, smoothstep(MISS_HAND_PLANT, 9.0 / 15.0, sample_time))
	global_position += airborne_travel.lerp(ground_travel, ground_weight)
	missed_dive.shift = missed_dive.hip_parent.basis.inverse() * -landing_hip.slide(Vector3.UP)
	missed_dive.apply(end, landing_weight)
	if slipping_hand != 0 and dt > 0.0 and end >= MISS_HAND_PLANT:
		var arm := athlete.right_arm if slipping_hand == 2 else athlete.left_arm
		var shoulder_height := skeleton.to_global(athlete.joint_position(arm[0])).y - global_position.y
		if shoulder_height <= 0.40:
			land_glancing_dive((global_position - previous_position) / dt)

func missed_dive_finished() -> bool:
	return missed_dive.clip != null and dive_time >= DIVE_REACH_END + missed_dive.clip.length - MISS_ENTRY

func dive_reaches(carrier: Runner) -> bool:
	if dive_time < 0.0 or simulator.is_simulating_physics(): return false
	return is_finite(dive_contact.read(athlete, carrier, dive_time))

func glancing_fraction(carrier: Runner) -> float:
	if dive_time < 0.0 or dive_contact.target != carrier or not is_equal_approx(dive_contact.clock, dive_time): return INF
	return dive_contact.glance_fraction

func try_glancing_contact(carrier: Runner, before := INF, react_carrier := true) -> void:
	if glancing_fraction(carrier) >= before: return
	if react_carrier:
		carrier.brush_side = dive_contact.brush_side
		carrier.brush_elapsed = 0.0
	slipping_hand = dive_contact.touched_hands
	dive_contact.glance_fraction = INF

func land_glancing_dive(travel: Vector3) -> void:
	# The recorded plant takes the initial load. Hand the remaining slide and
	# shoulder roll to the linked body once the player is close to the grass.
	var roll := dive_line * (1.5 if slipping_hand == 2 else -1.5)
	roll += Vector3.UP.cross(dive_line)
	clear_counter_pose_from_turf()
	var pivot := segment_pose(chest).origin
	var release_poses: Array[Transform3D] = []
	for bone: PhysicalBone3D in simulator.get_children():
		release_poses.append(segment_pose(bone))
	start_ragdoll()
	for i in release_poses.size():
		var bone := simulator.get_child(i) as PhysicalBone3D
		var pose := release_poses[i]
		bone.global_transform = pose
		bone.linear_velocity = travel + roll.cross(pose.origin - pivot)
		bone.angular_velocity = roll
	slipping_hand = 0
	dive_time = -1.0

func begin_recovery() -> void:
	if simulator.is_simulating_physics():
		# Physical bones hold the final simulated world pose. Stop physics before
		# handing the same pose to the animation, preserving all limb lengths.
		var physical: Dictionary[int, Transform3D] = {}
		for bone: PhysicalBone3D in simulator.get_children():
			physical[bone.get_bone_id()] = bone.global_transform * bone.body_offset.affine_inverse()
		simulator.physical_bones_stop_simulation()
		athlete.position.y = 0.0
		for id in physical:
			var pose := skeleton.get_bone_global_pose(id)
			var landed := skeleton.global_transform.affine_inverse() * physical[id]
			pose.basis = landed.basis.orthonormalized()
			if id == athlete.pelvis: pose.origin = landed.origin
			skeleton.set_bone_global_pose(id, pose)
	down_time = 0.0
	chasing = false
	dive_time = -1.0
	slipping_hand = 0
	speed_x = 0.0
	speed_z = 0.0
	approach = false
	proximity = 0.0
	collision_layer = 0
	recovery = GroundRecovery.new(athlete)

func start_ragdoll() -> void:
	athlete.locomotion.active = false
	super.start_ragdoll()
	# Transfer the gate's actual travel into every segment at handoff.
	# The last animated shuffle can otherwise carry a stopped body sideways.
	for bone: PhysicalBone3D in simulator.get_children():
		bone.linear_velocity = Vector3(speed_x, 0, speed_z)

func fend_at(contact: Vector3, direction: Vector3, closing: float, braced_mass: float, carrier: Runner) -> float:
	# The braced hand meets a moving chest. Include its approach along the shove.
	if fend_failed or counter_carrier or simulator.is_simulating_physics(): return 0.0
	if approach and not counter_lands(fend_age, 0.065, 0.42):
		fend_failed = true
		return 0.0
	var impulse := (closing - Vector3(speed_x, 0, speed_z).dot(direction)) / (1.0 / braced_mass + 1.0 / chest.mass)
	if impulse <= 0.0: return 0.0
	var body_mass := 0.0
	for bone: PhysicalBone3D in simulator.get_children():
		body_mass += bone.mass
	begin_counter(carrier, "Fend", carrier.fend_target_side, direction * impulse / body_mass, contact)
	return impulse

func bump_at(carrier: Runner, impact: Vector3, contact: Vector3, side: int) -> void:
	begin_counter(carrier, "Bump", side, impact.limit_length(Runner.MAX_SPEED) * 0.72, contact)

func begin_counter(carrier: Runner, action: String, side: int, shove: Vector3, contact: Vector3) -> void:
	wrong_foot_time = -1.0
	dive_time = -1.0
	reacting_to_fend = action == "Fend"
	# Read the defender's body, not the striking palm (which is always off-centre).
	# Lock the pair on contact so running past the shoulder cannot switch takes.
	var variant := ""
	if reacting_to_fend:
		var offset := carrier.to_local(global_position)
		if offset.x * side > maxf(0.0, -offset.z):
			variant = "Side"
		carrier.successful_fends += 1
		stumbling = carrier.successful_fends % 3 == 2
	else:
		carrier.successful_bumps += 1
		stumbling = carrier.successful_bumps % 3 == 2
	if stumbling:
		# TA1031 steps toward model -X. Put the trailing step on the
		# struck side in world space even when the defender is turning.
		var struck_side := carrier.global_basis.x * side
		counter_reaction.bind("StumbleDefender", skeleton.global_basis.x.dot(struck_side) > 0.0)
	else:
		counter_reaction.bind(action + "Defender" + variant, side < 0)
	counter_carrier = carrier
	counter_elapsed = 0.0
	counter_velocity = Vector3(speed_x, 0, speed_z) + shove
	counter_struck.emit(contact, carrier.last_motion.length(), reacting_to_fend)
	reaction_start = 0.0 if reacting_to_fend or stumbling else carrier.bump_time
	if reacting_to_fend:
		carrier.counter_clip = "FendCarrier" + variant + ("Mirrored" if side < 0 else "")
		carrier.counter_time = 0.0
		carrier.counter_weight = 0.0
		carrier.counter_released = false
		carrier.counter_right = carrier.global_basis.x.slide(Vector3.UP).normalized()
		carrier.counter_hand = side
		var ribcage := skeleton.global_transform * skeleton.get_bone_global_pose(athlete.chest)
		chest_patch = ribcage.affine_inverse() * contact
		carrier.counter_patch = contact
	# The successful contact owns this pair until release. The standing capsule
	# must no longer block the running carrier or resolve another tackle.
	collision_layer = 0

func advance_counter(dt: float) -> void:
	var remaining := counter_reaction.clip.length - reaction_start - counter_elapsed
	var releasing := dt + 0.00001 >= remaining
	var step := remaining if releasing else dt
	if step <= 0.0: return
	var previous: Array[Transform3D] = []
	if releasing:
		for bone: PhysicalBone3D in simulator.get_children():
			previous.append(segment_pose(bone))
	counter_elapsed += step
	global_position += counter_velocity * step
	if stumbling:
		# The planted backstep supplies its own travel after the initial shove.
		counter_velocity *= exp(-5.0 * step)
	var blend := smoothstep(0.0, 0.075, counter_elapsed)
	counter_reaction.apply(minf(reaction_start + counter_elapsed, counter_reaction.clip.length), blend)
	clear_counter_pose_from_turf()
	if reacting_to_fend:
		counter_carrier.counter_time = counter_elapsed
		counter_carrier.counter_weight = blend
		counter_carrier.counter_patch = skeleton.global_transform * skeleton.get_bone_global_pose(athlete.chest) * chest_patch
	if releasing:
		var release_poses: Array[Transform3D] = []
		for bone: PhysicalBone3D in simulator.get_children():
			release_poses.append(segment_pose(bone))
		start_ragdoll()
		for i in release_poses.size():
			var bone := simulator.get_child(i) as PhysicalBone3D
			var pose := release_poses[i]
			bone.global_transform = pose
			bone.linear_velocity = ((pose.origin - previous[i].origin) / step).limit_length(10.0)
			var turn := (pose.basis * previous[i].basis.inverse()).orthonormalized().get_rotation_quaternion()
			if turn.w < 0.0: turn = -turn
			if turn.get_angle() > 0.0001:
				bone.angular_velocity = turn.get_axis() * minf(turn.get_angle() / step, 15.0)
		if reacting_to_fend:
			counter_carrier.counter_released = true
		counter_carrier = null

func segment_pose(bone: PhysicalBone3D) -> Transform3D:
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone.get_bone_id()) * bone.body_offset

func clear_counter_pose_from_turf() -> void:
	# The animation boots can touch the pitch while the wider physics capsules
	# already intersect it. Raise the whole pose together, including on release.
	athlete.position.y = 0.0
	var lowest := INF
	for bone: PhysicalBone3D in simulator.get_children():
		var collider := bone.get_child(0) as CollisionShape3D
		var capsule := collider.shape as CapsuleShape3D
		var pose := segment_pose(bone) * collider.transform
		var half_axis := capsule.height * 0.5 - capsule.radius
		lowest = minf(lowest, pose.origin.y - capsule.radius - absf(pose.basis.y.y) * half_axis)
	athlete.position.y = maxf(0.0, global_position.y + 0.005 - lowest)
