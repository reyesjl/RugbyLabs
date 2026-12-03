extends "res://practice/equipment/training_prop.gd"

const Physics = preload("res://gameplay/field/training_physics.gd")

const HEIGHT := 1.38
const RADIUS := 0.225
const BAG_MASS := 23.0
const CARRIER_MASS := 90.0
const TORSO_CONTACT_HEIGHT := 1.10
const RESET_DELAY := 3.0
const RESET_CLEARANCE := 0.85
const FOAM_ATTACK := 0.055
const FOAM_RECOVERY := 0.32
const STRAP_CENTER := Vector3(0, 1.12, RADIUS + 0.037)
signal first_carrier_hit

var foam := Node3D.new()
var cover := ShaderMaterial.new()
var strap_loop := Node3D.new()
var dent_axis := Vector3.ZERO
var strap_weight := 0.0
var start := Transform3D.IDENTITY
var elapsed := -1.0
var strength := 0.0
var counted := false
var idle_time := 0.0
var settled_time := 0.0

func _ready() -> void:
	super()
	start = transform
	mass = BAG_MASS
	collision_layer = Physics.Layer.BAG
	collision_mask = Physics.Layer.GROUND | Physics.Layer.BAG | Physics.Layer.CONE | Physics.Layer.BALL
	continuous_cd = true
	angular_damp = 0.85
	physics_material_override = Physics.material(1.0, 0.01)
	physics_material_override.rough = true
	var shape := CylinderShape3D.new()
	shape.radius = RADIUS
	shape.height = HEIGHT
	Physics.collider(self, shape, Vector3.UP * HEIGHT / 2.0)
	add_child(foam)
	cover.shader = preload("res://assets/tackle_bag.gdshader")
	struck.connect(compress_foam)
	var bag := CylinderMesh.new()
	bag.rings = 32
	bag.height = HEIGHT
	bag.top_radius = RADIUS
	bag.bottom_radius = RADIUS
	bag.material = cover
	var body := MeshInstance3D.new()
	body.mesh = bag
	body.position.y = HEIGHT / 2.0
	foam.add_child(body)
	# A raised webbing loop on the back of the vinyl cover.
	var strap := StandardMaterial3D.new()
	foam.add_child(strap_loop)
	strap.albedo_color = Color("#263236")
	add_strap_piece(Vector3(0.043, 0.19, 0.018), Vector3(0, 1.12, RADIUS + 0.037), strap)
	for y in [1.032, 1.208]:
		add_strap_piece(Vector3(0.043, 0.025, 0.05), Vector3(0, y, RADIUS + 0.017), strap)

func add_strap_piece(size_m: Vector3, at: Vector3, strap: Material) -> void:
	var handle := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size_m
	mesh.material = strap
	handle.mesh = mesh
	handle.position = at
	strap_loop.add_child(handle)

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	super(state)
	# Flat foam loses energy as its contact patch rolls across the turf.
	var side_contact := 1.0 - smoothstep(0.25, 0.70, absf(state.transform.basis.y.y))
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i) as CollisionObject3D
		if not other or not (other.collision_layer & Physics.Layer.GROUND): continue
		if state.transform.basis.y.y > 0.70 and other.is_in_group("turf"):
			grip_base(state)
			break
		if side_contact > 0.0:
			var retain := exp(-2.6 * side_contact * state.step)
			state.linear_velocity -= state.linear_velocity.slide(Vector3.UP) * (1.0 - retain)
			state.angular_velocity *= retain
			break

func grip_base(state: PhysicsDirectBodyState3D) -> void:
	# Resist slip at the foot of the cylinder. Applying friction here also
	# produces the turning moment of a planted base when the top is pushed.
	var lever := -state.transform.basis.y * (HEIGHT * 0.5)
	var slip := (state.linear_velocity + state.angular_velocity.cross(lever)).slide(Vector3.UP)
	if slip.is_zero_approx(): return
	var direction := -slip.normalized()
	var axis := lever.cross(direction)
	var inverse_mass := state.inverse_mass + axis.dot(state.inverse_inertia_tensor * axis)
	var grip_limit := mass * state.total_gravity.length() * state.step
	state.apply_impulse(direction * minf(slip.length() / inverse_mass, grip_limit), Vector3.ZERO)

func push_from_torso(at: Vector3, direction: Vector3, pace: Vector3, effective_mass: float) -> float:
	# The capsule overlaps a vertical strip. Its solver point can jump from
	# the top rim to shin height on consecutive frames of the same body hit.
	var upright := smoothstep(0.65, 0.95, global_basis.y.y)
	var point := to_local(at)
	point.y = lerpf(point.y, TORSO_CONTACT_HEIGHT, upright)
	return push_from_carrier(to_global(point), direction, pace, effective_mass)

func push_from_carrier(at: Vector3, direction: Vector3, pace: Vector3, effective_mass: float) -> float:
	idle_time = 0.0
	var center := to_global(Vector3.UP * HEIGHT * 0.5)
	var lever := at - center
	var point_velocity := linear_velocity + angular_velocity.cross(lever)
	var closing := (pace - point_velocity).dot(direction)
	if closing <= 0.0 or freeze:
		return 0.0
	# The controller has no simulated mass. Transfer only the relative
	# velocity into the contact normal, leaving tangential travel alone.
	var torque_axis := lever.cross(direction)
	var inverse_mass := 1.0 / mass + 1.0 / effective_mass + torque_axis.dot(get_inverse_inertia_tensor() * torque_axis)
	var impulse := closing / inverse_mass
	apply_impulse(direction * impulse, at - global_position)
	carrier_impact(at, impulse / mass)
	return impulse

func carrier_impact(at: Vector3, speed: float) -> void:
	if speed < 0.05:
		return
	if not counted:
		counted = true
		first_carrier_hit.emit()
	compress_foam(at, speed)
	report_strike(at, speed)

func compress_foam(at: Vector3, speed: float) -> void:
	var depth := clampf(speed * 0.022, 0.004, 0.085)
	if elapsed >= 0.0 and elapsed < 0.19 and depth <= strength + 0.008:
		return
	var point := to_local(at) - Vector3.UP * HEIGHT * 0.5
	var radial := point.slide(Vector3.UP)
	var cap := HEIGHT * 0.5
	if cap - absf(point.y) < RADIUS - radial.length() or radial.is_zero_approx():
		dent_axis = Vector3.DOWN if point.y >= 0.0 else Vector3.UP
		point = radial.limit_length(RADIUS) - dent_axis * cap
	else:
		dent_axis = -radial.normalized()
		point = -dent_axis * RADIUS + Vector3.UP * clampf(point.y, -cap, cap)
	cover.set_shader_parameter("impact_point", point)
	cover.set_shader_parameter("inward", dent_axis)
	var strap_offset := (STRAP_CENTER - Vector3.UP * cap - point) * Vector3(1.0, 0.72, 1.0)
	strap_weight = exp(-strap_offset.length_squared() / 0.037)
	strength = depth
	elapsed = 0.0

func advance(dt: float, carrier: Vector3) -> void:
	if elapsed >= 0.0:
		elapsed += dt
		var depth := strength * smoothstep(0.0, FOAM_ATTACK, elapsed) * (1.0 - smoothstep(FOAM_ATTACK, FOAM_RECOVERY, elapsed))
		cover.set_shader_parameter("depth", depth)
		strap_loop.position = dent_axis * depth * strap_weight
		if elapsed >= FOAM_RECOVERY:
			elapsed = -1.0
	var moved := global_basis.y.dot(Vector3.UP) < 0.95 or position.distance_squared_to(start.origin) > 0.09
	var settled := linear_velocity.length_squared() < 0.015 and angular_velocity.length_squared() < 0.04
	var far_end := to_global(Vector3.UP * HEIGHT)
	var nearest := Geometry3D.get_closest_point_to_segment(carrier, global_position, far_end)
	var clear := carrier.distance_to(nearest) > RESET_CLEARANCE and carrier.distance_to(start.origin) > RESET_CLEARANCE
	idle_time = minf(idle_time + dt, RESET_DELAY) if moved else 0.0
	settled_time = settled_time + dt if moved and settled else 0.0
	if idle_time >= RESET_DELAY and settled_time >= 0.30 and clear:
		stand_up()

func stand_up() -> void:
	transform = start
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false
	reset_physics_interpolation()
	cover.set_shader_parameter("depth", 0.0)
	strap_loop.position = Vector3.ZERO
	elapsed = -1.0
	idle_time = 0.0
	settled_time = 0.0

func reset() -> void:
	counted = false
	stand_up()

