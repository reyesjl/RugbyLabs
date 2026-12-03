extends RigidBody3D

signal struck(at: Vector3, speed: float)
var last_strike_frame := -1000

func _ready() -> void:
	max_contacts_reported = 8

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var strongest := 0.0
	var point := Vector3.ZERO
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i)
		var impact_mass := mass
		if other is RigidBody3D:
			impact_mass = minf(mass, other.mass)
		var speed := state.get_contact_impulse(i).length() / impact_mass
		if speed > strongest:
			strongest = speed
			point = state.get_contact_local_position(i)
	report_strike(point, strongest)

func report_strike(at: Vector3, speed: float) -> void:
	var frame := Engine.get_physics_frames()
	if speed < 0.75 or frame - last_strike_frame < ceili(0.14 * Engine.physics_ticks_per_second):
		return
	last_strike_frame = frame
	struck.emit(at, speed)
