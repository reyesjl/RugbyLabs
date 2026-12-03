extends "res://practice/training_course.gd"

# Fixed formations for pass, chase and tackle regression tests.
static func start(game, number: int, run_circuit := false) -> void:
	var grid = new()
	grid.line_practice = true
	grid.grid_number = number
	grid.circuit = run_circuit
	game.start_course(-1, grid)

func _ready() -> void:
	mark_grids()
	super()

func mark_grids() -> void:
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("#ffc447")
	for number in GRID_COUNT:
		var rect := grid_rect(number)
		var intervals := ceili(rect.size.y / 5.0)
		for i in range(intervals + 1):
			var z := lerpf(rect.position.y, rect.end.y, float(i) / intervals)
			cone_gate(Vector3(0, 0, z), rect.size.x * 0.5 + 0.22)
		var line := BoxMesh.new()
		line.size = Vector3(rect.size.x, 0.02, 0.16)
		line.material = gold
		Physics.mesh_piece(self, line, Vector3(0, 0.016, rect.position.y))
		var center := rect.get_center().y + randf_range(-1.4, 1.4)
		for i in 3:
			bag_spots.append(Vector3(-OUTER_HALF_WIDTH - 2.0 - randf_range(0, 0.6), 0, center + i * 1.0))
			pole_starts.append(Vector3(OUTER_HALF_WIDTH + 4.6, 0, center + i * 1.25))
	outer_cones_from = cone_starts.size()
	for number in GRID_COUNT:
		var rect := grid_rect(number)
		cone_gate(Vector3(0, 0, rect.end.y), OUTER_HALF_WIDTH)
		cone_gate(Vector3(0, 0, rect.position.y), OUTER_HALF_WIDTH)
