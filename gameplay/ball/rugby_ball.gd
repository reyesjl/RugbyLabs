extends RigidBody3D

const GRAVITY := 9.81

const Physics = preload("res://gameplay/field/training_physics.gd")
const TrainingProp = preload("res://practice/equipment/training_prop.gd")
enum TurfResponse { NORMAL, LOFTED, DRIVEN, TOE_TOUCH }

const ROLL_DRAG := 1.4
# Effective slowdown for chase and rollout predictions includes contact friction.
const DRIVEN_ROLL_DRAG := 1.05
const DRIVEN_GRASS_DAMPING := 0.70
const MAX_SKIP_RISE_SPEED := 2.65
const MAX_NOSE_RISE_SPEED := 5.9
# A short dribbling touch may skip but has little energy to lift its nose.
const TOE_SKIP_RISE_SPEED := 1.8
const RADII := Vector3(0.095, 0.155, 0.095)
const ROLL_RADIUS := (RADII.x + RADII.y) * 0.5
signal frame_hit(at: Vector3, speed: float)
signal turf_hit(at: Vector3, speed: float)
var ordinary_surface := Physics.material(0.60, 0.74)
var driven_surface := Physics.material(0.36, 0.46)
var release_number := 0
var landed := false
var fall_speed := 0.0
var incoming_speed := 0.0
var turf_response := TurfResponse.NORMAL
var first_rebound_speed := 0.0
var skip_rise_limit := MAX_SKIP_RISE_SPEED
var driven_launch_pace := 0.0

# Sweep one physics step so a fast oval can cross a hand between samples.
func contact_near(hand: Vector3, dt: float) -> Vector3:
	var start := global_position
	var travel := linear_velocity * dt
	if travel.length_squared() < 0.000001: return start
	var fraction := clampf((hand - start).dot(travel) / travel.length_squared(), 0.0, 1.0)
	if travel.y < 0.0:
		fraction = minf(fraction, maxf(0.0, (RADII.x - start.y) / travel.y))
	return start + travel * fraction

func rolling_on_turf() -> bool:
	return landed and global_position.y < 0.29 and absf(linear_velocity.y) < 1.15

func roll_drag() -> float:
	return DRIVEN_ROLL_DRAG if uses_rolling_surface() else ROLL_DRAG

func uses_rolling_surface() -> bool:
	return turf_response in [TurfResponse.DRIVEN, TurfResponse.TOE_TOUCH]

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	incoming_speed = state.linear_velocity.length()
	if state.get_contact_count() == 0:
		fall_speed = maxf(0.0, -state.linear_velocity.y)
	if landed and (uses_rolling_surface() or state.transform.origin.y < RADII.y + 0.02):
		# Model the energy lost over a driven series of short skips as continuous drag.
		var damping := ROLL_DRAG
		if uses_rolling_surface():
			# Reduce the effective rollout drag on the taller hops.
			damping = DRIVEN_GRASS_DAMPING * (1.0 - 0.32 * smoothstep(0.55, 0.95, state.transform.origin.y))
		var rolling := exp(-damping * state.step)
		state.angular_velocity *= rolling
		var travel := state.linear_velocity
		# The solver can lift the nose on a later step of the same turf contact.
		if uses_rolling_surface() and state.transform.origin.y < RADII.y + 0.22:
			travel.y = minf(travel.y, skip_rise_limit)
		state.linear_velocity = Vector3(travel.x * rolling, travel.y, travel.z * rolling)

func _ready() -> void:
	mass = 0.44
	freeze = true
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	linear_damp_mode = DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = DAMP_MODE_REPLACE
	angular_damp = 0.22
	physics_material_override = ordinary_surface
	var mesh := SphereMesh.new()
	mesh.radius = RADII.x
	mesh.height = 2.0 * RADII.y
	mesh.radial_segments = 16
	mesh.rings = 8
	var panels := ShaderMaterial.new()
	panels.shader = preload("res://assets/rugby_ball.gdshader")
	mesh.material = panels
	Physics.mesh_piece(self, mesh)
	var shape := mesh.create_convex_shape()
	shape.margin = 0.003
	Physics.collider(self, shape)
	body_entered.connect(on_contact)
	carry()

func on_contact(other: Node) -> void:
	if other.is_in_group("goal_frame"):
		frame_hit.emit(global_position, maxf(incoming_speed, linear_velocity.length()))
	elif other is TrainingProp:
		# A sleeping heavy bag can receive a ball strike before its own contact step.
		other.report_strike(global_position, maxf(incoming_speed, linear_velocity.length()))
	elif other.is_in_group("turf"):
		# A hard landing digs into grass and sheds some horizontal speed.
		var retention := lerpf(1.0, 0.66, smoothstep(1.0, 6.0, fall_speed))
		var outgoing := linear_velocity
		if first_rebound_speed > 0.0:
			# A nose-first impact can absorb the entire native rebound.
			outgoing.y = maxf(outgoing.y, first_rebound_speed)
			first_rebound_speed = 0.0
		elif turf_response == TurfResponse.DRIVEN:
			outgoing = grubber_turf_velocity(outgoing)
			retention = 1.0
		elif turf_response == TurfResponse.TOE_TOUCH:
			outgoing.y = minf(outgoing.y, TOE_SKIP_RISE_SPEED)
		landed = true
		linear_velocity = Vector3(outgoing.x * retention, outgoing.y, outgoing.z * retention)
		angular_velocity *= retention
		turf_hit.emit(global_position, fall_speed)
		fall_speed = 0.0

func grubber_turf_velocity(outgoing: Vector3) -> Vector3:
	var horizontal := outgoing.slide(Vector3.UP)
	var pace := horizontal.length()
	var nose := smoothstep(0.52, 0.97, absf(global_basis.y.y))
	var slowdown := smoothstep(0.10, 0.36, 1.0 - pace / maxf(driven_launch_pace, 0.01))
	var tumble := angular_velocity.cross(global_basis.y).length() * ROLL_RADIUS
	var bite := nose * slowdown * smoothstep(0.6, 2.4, tumble) if landed else 0.0
	skip_rise_limit = lerpf(MAX_SKIP_RISE_SPEED, MAX_NOSE_RISE_SPEED, bite)
	if bite > 0.0:
		# When an end catches the turf, redirect some forward energy into lift.
		# Leave the spin to the solver so the ball can roll on after landing.
		var up := clampf(maxf(outgoing.y, fall_speed * 0.65 * bite), 0.0, skip_rise_limit)
		# Glancing contacts skim. A square nose strike can spend enough
		# forward speed to lift the ball into a chasing player's hands.
		var fraction := bite * lerpf(0.23, 0.52, bite * bite)
		var transfer := minf(fraction * pace * pace, skip_rise_limit * skip_rise_limit - up * up)
		outgoing = horizontal.normalized() * sqrt(maxf(0.0, pace * pace - transfer))
		outgoing.y = sqrt(up * up + transfer)
	else:
		outgoing.y = minf(outgoing.y, skip_rise_limit)
	return outgoing

func carry() -> void:
	freeze = true
	collision_layer = 0
	collision_mask = 0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	landed = false
	fall_speed = 0.0
	incoming_speed = 0.0

func release(travel: Vector3, spin: float, response := TurfResponse.NORMAL) -> void:
	release_number += 1
	turf_response = response
	skip_rise_limit = TOE_SKIP_RISE_SPEED if response == TurfResponse.TOE_TOUCH else MAX_SKIP_RISE_SPEED
	driven_launch_pace = travel.slide(Vector3.UP).length() if response == TurfResponse.DRIVEN else 0.0
	physics_material_override = driven_surface if uses_rolling_surface() else ordinary_surface
	first_rebound_speed = clampf(travel.y * 0.38, 0.0, 5.8) if response == TurfResponse.LOFTED else 0.0
	freeze = false
	sleeping = false
	collision_layer = Physics.Layer.BALL
	collision_mask = Physics.Layer.GROUND | Physics.Layer.CONE | Physics.Layer.BAG | Physics.Layer.POLE
	linear_velocity = travel
	incoming_speed = travel.length()
	angular_velocity = global_basis.y * spin

func time_to_catch_height(height := 1.30) -> float:
	var vertical := linear_velocity.y
	var discriminant := vertical * vertical + 2.0 * GRAVITY * (position.y - height)
	return (vertical + sqrt(discriminant)) / GRAVITY if discriminant >= 0.0 else -1.0
