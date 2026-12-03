extends RigidBody3D

const Physics = preload("res://gameplay/field/training_physics.gd")
const HEIGHT := 1.65
const SPRING := 58.0
const DAMPING := 4.8

func _ready() -> void:
	mass = 0.7
	gravity_scale = 0.0
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	# The stake is fixed; move the shaft around its base on contact.
	axis_lock_linear_x = true
	axis_lock_linear_y = true
	axis_lock_linear_z = true
	axis_lock_angular_y = true
	collision_layer = Physics.Layer.POLE
	collision_mask = Physics.Layer.TORSO | Physics.Layer.BALL | Physics.Layer.CONE
	var shaft := CylinderMesh.new()
	shaft.height = HEIGHT
	shaft.top_radius = 0.026
	shaft.bottom_radius = 0.032
	var yellow := StandardMaterial3D.new()
	yellow.albedo_color = Color("#ffdf27")
	shaft.material = yellow
	Physics.mesh_piece(self, shaft, Vector3.UP * HEIGHT * 0.5)
	var collar := CylinderMesh.new()
	collar.height = 0.14
	collar.top_radius = 0.048
	collar.bottom_radius = 0.052
	var sleeve := StandardMaterial3D.new()
	sleeve.albedo_color = Color("#384647")
	collar.material = sleeve
	Physics.mesh_piece(self, collar, Vector3.UP * 0.07)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.032
	shape.height = HEIGHT
	Physics.collider(self, shape, Vector3.UP * HEIGHT * 0.5)

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var spring_axis := state.transform.basis.y.cross(Vector3.UP)
	state.angular_velocity += (spring_axis * SPRING - state.angular_velocity * DAMPING) * state.step
