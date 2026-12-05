extends Node3D

const Physics = preload("res://gameplay/field/training_physics.gd")
const HALF_LENGTH := 50.0
const HALF_WIDTH := 35.0
const IN_GOAL := 10.0
const DEAD_BALL := HALF_LENGTH + IN_GOAL
const TURF_RUNOFF := 120.0
const POST_RADIUS := 0.075
const POST_X := 2.8 + POST_RADIUS # 5.6 m clear between uprights.
const PAD_RADIUS := 0.23
const CARRIER_RADIUS := 0.28
const CROSSBAR_HEIGHT := 3.0
enum GoalFlight { IN_PLAY, OVER, WIDE_OR_LOW, SHORT }

func _ready() -> void:
	var turf := PlaneMesh.new()
	# Give long kicks beyond touch a surface to bounce and settle on.
	turf.size = Vector2(2.0 * (HALF_WIDTH + TURF_RUNOFF), 2.0 * (DEAD_BALL + TURF_RUNOFF))
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://assets/pitch.gdshader")
	paint.set_shader_parameter("half_width", HALF_WIDTH)
	paint.set_shader_parameter("half_length", HALF_LENGTH)
	paint.set_shader_parameter("dead_ball", DEAD_BALL)
	turf.material = paint
	place_mesh(turf, Vector3.ZERO)
	var floor_body := StaticBody3D.new()
	floor_body.add_to_group("turf")
	floor_body.collision_layer = Physics.Layer.GROUND
	floor_body.collision_mask = 0
	floor_body.physics_material_override = Physics.material(0.9, 0.06)
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(turf.size.x, 0.5, turf.size.y)
	Physics.collider(floor_body, floor_shape, Vector3.DOWN * 0.25)
	add_child(floor_body)

	var white := StandardMaterial3D.new()
	white.albedo_color = Color("#f6f6ed")
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color("#224e75")
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("#f4bb43")
	var upright := tube(POST_RADIUS, 10.0, white)
	var crossbar := tube(0.065, 2.0 * POST_X, white)
	var pad := tube(PAD_RADIUS, 1.65, blue)
	var pole := tube(0.025, 1.55, white)
	var flag := BoxMesh.new()
	flag.size = Vector3(0.36, 0.23, 0.025)
	flag.material = gold
	for end in [-1.0, 1.0]:
		var try_z: float = end * HALF_LENGTH
		for x in [-POST_X, POST_X]:
			place_goal_metal(upright, Vector3(x, 5.0, try_z), 0.0)
			var padding := place_mesh(pad, Vector3(x, 0.825, try_z))
			var body := StaticBody3D.new()
			body.collision_layer = Physics.Layer.GROUND | Physics.Layer.POST_PAD
			var shape := CylinderShape3D.new()
			shape.radius = PAD_RADIUS
			shape.height = pad.height
			Physics.collider(body, shape)
			padding.add_child(body)
		place_goal_metal(crossbar, Vector3(0.0, CROSSBAR_HEIGHT - crossbar.top_radius, try_z), PI / 2.0)
	for side in [-1.0, 1.0]:
		for z in [-DEAD_BALL, -HALF_LENGTH, -HALF_LENGTH + 22.0, 0.0, HALF_LENGTH - 22.0, HALF_LENGTH, DEAD_BALL]:
			var x: float = side * (HALF_WIDTH if absf(z) >= HALF_LENGTH else HALF_WIDTH + 2.0)
			place_mesh(pole, Vector3(x, 0.775, z))
			place_mesh(flag, Vector3(x + side * 0.18, 1.435, z))

func place_goal_metal(mesh: CylinderMesh, at: Vector3, tilt: float) -> void:
	var piece := place_mesh(mesh, at)
	piece.rotation.z = tilt
	var body := StaticBody3D.new()
	body.add_to_group("goal_frame")
	var shape := CylinderShape3D.new()
	shape.radius = mesh.top_radius
	shape.height = mesh.height
	Physics.collider(body, shape)
	piece.add_child(body)

func tube(radius: float, height: float, surface: Material) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 1
	mesh.material = surface
	return mesh

func place_mesh(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.position = at
	add_child(piece)
	return piece

# Test the ball where its path crossed the goal plane, even at high speed.
static func judge_goal(previous: Vector3, current: Vector3, landed: bool) -> GoalFlight:
	if previous.z > -HALF_LENGTH and current.z <= -HALF_LENGTH:
		var crossing := previous.lerp(current, (-HALF_LENGTH - previous.z) / (current.z - previous.z))
		if not landed and absf(crossing.x) < POST_X - POST_RADIUS and crossing.y > CROSSBAR_HEIGHT:
			return GoalFlight.OVER
		return GoalFlight.WIDE_OR_LOW
	return GoalFlight.SHORT if landed else GoalFlight.IN_PLAY

static func in_attacking_in_goal(at: Vector3) -> bool:
	return at.z <= -HALF_LENGTH and at.z > -DEAD_BALL and absf(at.x) < HALF_WIDTH

static func constrain_carrier(previous: Vector3, displacement: Vector3, free_roam := false) -> Vector3:
	var next := previous + displacement
	var runoff := TURF_RUNOFF if free_roam else 0.0
	var limit_x := HALF_WIDTH + runoff - CARRIER_RADIUS
	var limit_z := DEAD_BALL + runoff - CARRIER_RADIUS
	next.x = clampf(next.x, -limit_x, limit_x)
	next.z = clampf(next.z, -limit_z, limit_z)
	var post := Vector3(POST_X if next.x >= 0.0 else -POST_X, next.y,
			HALF_LENGTH if next.z >= 0.0 else -HALF_LENGTH)
	var offset := next - post
	var clearance := PAD_RADIUS + CARRIER_RADIUS
	if offset.length_squared() < clearance * clearance:
		var outward := offset.normalized() if not offset.is_zero_approx() else post.direction_to(previous)
		next = post + outward * clearance
	return next
