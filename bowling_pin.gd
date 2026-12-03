extends RigidBody3D

const Physics = preload("res://training_physics.gd")
# Height and radius of each ring, from the flat sole to the crown.
const PROFILE := [Vector2(0, .050), Vector2(.10, .105), Vector2(.28, .175), Vector2(.43, .14), Vector2(.57, .075), Vector2(.64, .068), Vector2(.68, .068), Vector2(.72, .076), Vector2(.76, .095), Vector2(.83, .105), Vector2(.89, .075), Vector2(.92, .025)]
var rack := 0

func _ready() -> void:
	mass = 0.27
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.UP * 0.55
	collision_layer = Physics.Layer.PIN
	collision_mask = Physics.Layer.GROUND | Physics.Layer.BALL | Physics.Layer.PIN
	physics_material_override = Physics.material(0.65, 0.06)
	continuous_cd = true
	var white := StandardMaterial3D.new()
	white.albedo_color = Color.IVORY
	var red := StandardMaterial3D.new()
	red.albedo_color = Color.FIREBRICK
	var hull := PackedVector3Array()
	for i in PROFILE.size():
		var ring: Vector2 = PROFILE[i]
		for j in 12:
			var angle := TAU * j / 12.0
			hull.append(Vector3(cos(angle) * ring.y, ring.x, sin(angle) * ring.y))
		if i == 0: continue
		var prev: Vector2 = PROFILE[i - 1]
		var band := CylinderMesh.new()
		band.height = ring.x - prev.x
		band.bottom_radius = prev.y
		band.top_radius = ring.y
		band.radial_segments = 16
		band.rings = 0
		band.cap_top = i == PROFILE.size() - 1
		band.cap_bottom = i == 1
		band.material = red if i in [6, 8] else white
		Physics.mesh_piece(self, band, Vector3.UP * (ring.x + prev.x) * 0.5)
	var shape := ConvexPolygonShape3D.new()
	shape.points = hull
	shape.margin = 0.003
	Physics.collider(self, shape)
