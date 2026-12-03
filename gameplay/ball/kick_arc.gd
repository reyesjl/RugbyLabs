extends MeshInstance3D

const Ball = preload("res://gameplay/ball/rugby_ball.gd")
const LandingMarker = preload("res://gameplay/ball/landing_marker.gd")

var landing := MeshInstance3D.new()

# Unit parabola in the XY plane. Its transform stretches the same curve to
# the range, height and direction of the physical kick each tick.
func _ready() -> void:
	var line := ImmediateMesh.new()
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.albedo_color = Color(1.0, 1.0, 0.98, 0.55)
	line.surface_begin(Mesh.PRIMITIVE_TRIANGLES, ink)
	for i in 48:
		if i % 4 == 3:
			continue
		var a := i / 48.0
		var b := (i + 1) / 48.0
		var p := Vector3(a, a * (1.0-a), 0.0)
		var q := Vector3(b, b * (1.0-b), 0.0)
		var w := Vector3.BACK * 0.027
		for vertex: Vector3 in [p-w, p+w, q+w, p-w, q+w, q-w]:
			line.surface_add_vertex(vertex)
	line.surface_end()
	mesh = line
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var arrow := ImmediateMesh.new()
	arrow.surface_begin(Mesh.PRIMITIVE_TRIANGLES, ink)
	for sign_x in [-1.0, 1.0]:
		var wing := Vector3(sign_x * 0.30, 0.0, 0.39)
		var edge := Vector3(sign_x * 0.08, 0.0, 0.0)
		for vertex: Vector3 in [Vector3.ZERO, wing, wing-edge, Vector3.ZERO, wing-edge, Vector3.BACK*0.11]:
			arrow.surface_add_vertex(vertex)
	arrow.surface_end()
	landing.mesh = arrow
	landing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(landing)
	hide()

func aim(origin: Vector3, travel: Vector3, gravity: float) -> void:
	var duration := LandingMarker.time_to_turf(origin, travel, gravity)
	var span := travel.slide(Vector3.UP) * duration
	var lateral := span.normalized().cross(Vector3.UP)
	var axes := Basis(span + Vector3.UP * (LandingMarker.CONTACT_HEIGHT-origin.y), Vector3.UP * (0.5*gravity*duration*duration), lateral)
	global_transform = Transform3D(axes, origin)
	var tip := Vector3(origin.x + span.x, 0.018, origin.z + span.z)
	landing.global_transform = Transform3D(Basis.looking_at(span.normalized()), tip)
	show()

func aim_grubber(origin: Vector3, travel: Vector3) -> void:
	var horizontal := travel.slide(Vector3.UP)
	var direction := horizontal.normalized()
	# Exponential rollout, less the metre typically lost to the first impact.
	var distance := maxf(0.0, horizontal.length() / Ball.DRIVEN_ROLL_DRAG - 1.0)
	var start := Vector3(origin.x, 0.027, origin.z)
	var span := direction * distance
	global_transform = Transform3D(Basis(span, Vector3.UP * 0.01, direction.cross(Vector3.UP)), start)
	landing.global_transform = Transform3D(Basis.looking_at(direction), start + span)
	show()
