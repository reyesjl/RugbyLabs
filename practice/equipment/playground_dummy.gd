extends StaticBody3D

const Runner = preload("res://gameplay/characters/player.gd")
const Physics = preload("res://gameplay/field/training_physics.gd")
const RESET_DELAY := 3.0
const RESET_CLEARANCE := 1.5
const FOLLOW_THROUGH_TIME := 0.20

var skeleton: Skeleton3D
var idle: AnimationPlayer
var simulator := PhysicalBoneSimulator3D.new()
var chest: PhysicalBone3D
var down_time := 0.0
var home: Vector3

func _ready() -> void:
	home = position
	collision_layer = Physics.Layer.DUMMY
	collision_mask = 0
	var standing := CapsuleShape3D.new()
	standing.radius = 0.29
	standing.height = 1.72
	Physics.collider(self, standing, Vector3.UP * 0.86)

	var model := build_model()
	skeleton = Runner.CharacterMotion.skeleton_of(model)
	idle = model.get_node("AnimationPlayer")
	skeleton.add_child(simulator)
	add_segment("pelvis", rest_point("spine_02"), 0.145, 13.0, 0)
	chest = add_segment("spine_02", rest_point("neck_01"), 0.16, 22.0, 28)
	add_segment("Head", rest_point("Head") + Vector3.UP * 0.18, 0.105, 5.0, 35)
	for side in ["_l", "_r"]:
		add_segment("upperarm" + side, rest_point("lowerarm" + side), 0.064, 3.0, 80)
		var elbow_axis := Vector3.DOWN if side == "_l" else Vector3.UP
		add_segment("lowerarm" + side, rest_point("middle_01" + side), 0.051, 2.0, 0, elbow_axis)
		add_segment("thigh" + side, rest_point("calf" + side), 0.095, 9.0, 55)
		add_segment("calf" + side, rest_point("foot" + side), 0.072, 4.0, 0, Vector3.RIGHT)
		add_segment("foot" + side, rest_point("ball_leaf" + side), 0.056, 1.5, 28)

func build_model() -> Node3D:
	var model: Node3D = Runner.CharacterMotion.instantiate(load(Runner.ATHLETE_PATH))
	add_child(model)
	var animation: AnimationPlayer = model.get_node("AnimationPlayer")
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animation.play(&"ClassicStand")
	animation.seek(0.0, true)
	return model

func rest_point(bone: String) -> Vector3:
	return skeleton.get_bone_global_rest(skeleton.find_bone(bone)).origin

func add_segment(bone: String, tip: Vector3, radius: float, mass_kg: float, swing: float,
		hinge_axis := Vector3.ZERO) -> PhysicalBone3D:
	var rest := skeleton.get_bone_global_rest(skeleton.find_bone(bone))
	var axis := rest.origin.direction_to(tip)
	var body := PhysicalBone3D.new()
	body.name = bone
	body.set("bone_name", bone)
	# The body's frame follows the rig axes at rest. Its centre sits inside the limb.
	body.body_offset = rest.affine_inverse() * Transform3D(Basis.IDENTITY, rest.origin.lerp(tip, 0.5))
	body.mass = mass_kg
	body.angular_damp = 1.8
	body.friction = 0.85
	body.collision_layer = 0
	# Only the chest takes carrier contact during the initial follow-through.
	body.collision_mask = Physics.Layer.GROUND | Physics.Layer.BAG | Physics.Layer.POLE
	if hinge_axis != Vector3.ZERO:
		body.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
		body.joint_rotation = Basis(Quaternion(Vector3.BACK, hinge_axis)).get_euler()
		body.set("joint_constraints/angular_limit_enabled", true)
		body.set("joint_constraints/angular_limit_lower", -8.0)
		body.set("joint_constraints/angular_limit_upper", 120.0)
	elif swing > 0.0:
		body.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		body.joint_rotation = Basis(Quaternion(Vector3.RIGHT, axis)).get_euler()
		body.set("joint_constraints/swing_span", swing)
		body.set("joint_constraints/twist_span", swing * 0.55)
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = maxf(radius * 2.0, rest.origin.distance_to(tip))
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.basis = Basis(Quaternion(Vector3.UP, axis))
	body.add_child(collider)
	simulator.add_child(body)
	return body

func advance(dt: float) -> void:
	if idle.is_playing():
		idle.advance(dt)
	else:
		down_time += dt
		if chest.collision_mask & Physics.Layer.TORSO and (down_time >= FOLLOW_THROUGH_TIME or chest.global_position.y < global_position.y + 0.8):
			chest.collision_mask &= ~Physics.Layer.TORSO

func ready_to_reset(carrier: Vector3) -> bool:
	if down_time < RESET_DELAY: return false
	var from_start := (carrier - get_parent_node_3d().to_global(home)).slide(Vector3.UP)
	var from_body := (carrier - chest.global_position).slide(Vector3.UP)
	return from_start.length() > RESET_CLEARANCE and from_body.length() > RESET_CLEARANCE

func start_ragdoll() -> void:
	collision_layer = 0
	idle.pause()
	simulator.physical_bones_start_simulation()

func fend_at(contact: Vector3, direction: Vector3, closing: float, braced_mass: float, _carrier: Runner) -> float:
	if simulator.is_simulating_physics() or closing <= 0.0: return 0.0
	start_ragdoll()
	# The hand shoves the chest at the contact patch. Return the impulse
	# so the carrier feels the opposite reaction through the braced arm.
	var impulse := closing / (1.0 / braced_mass + 1.0 / chest.mass)
	chest.apply_impulse(direction * impulse, contact - chest.global_position)
	return impulse

func knock_over(contact: Vector3, approach: Vector3) -> void:
	if simulator.is_simulating_physics(): return
	start_ragdoll()
	chest.collision_mask |= Physics.Layer.TORSO
	var impact := approach.limit_length(Runner.MAX_SPEED)
	# Give the linked body a shared change in velocity. Loading one joint
	# with the whole hit spends most of the impulse pulling the limbs along.
	var launch := impact * 0.66
	var speed := impact.length()
	launch.y += speed * 0.32 * smoothstep(2.0, Runner.MAX_SPEED, speed)
	for bone: PhysicalBone3D in simulator.get_children():
		bone.apply_central_impulse(launch * bone.mass)
	chest.apply_impulse(impact * 8.0, (contact - chest.global_position).limit_length(0.32))
