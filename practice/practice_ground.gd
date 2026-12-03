extends Node3D

const BOARD_SHADER := preload("res://assets/grounds/sponsor_board.gdshader")
const HOLD_SECONDS := 8.0
const SLIDE_SECONDS := 0.75

@export var sponsor_sheets: Array[CompressedTexture2DArray]
var board := ShaderMaterial.new()
var current_sheet := 0
var elapsed := 0.0

func _ready() -> void:
	board.shader = BOARD_SHADER
	if not sponsor_sheets.is_empty(): bind_sheets()
	set_process(sponsor_sheets.size() > 1)
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		# The venue already includes baked lighting and a sky dome.
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in mesh.mesh.get_surface_count():
			var original := mesh.mesh.surface_get_material(surface)
			if original and original.resource_name in ["ads0", "ads1", "ads2"] and not sponsor_sheets.is_empty():
				mesh.set_surface_override_material(surface, board)

func bind_sheets() -> void:
	board.set_shader_parameter(&"current_sheet", sponsor_sheets[current_sheet])
	board.set_shader_parameter(&"next_sheet", sponsor_sheets[(current_sheet + 1) % sponsor_sheets.size()])

func _process(delta: float) -> void:
	elapsed += delta
	const PERIOD := HOLD_SECONDS + SLIDE_SECONDS
	if elapsed >= PERIOD:
		current_sheet = (current_sheet + floori(elapsed / PERIOD)) % sponsor_sheets.size()
		elapsed = fmod(elapsed, PERIOD)
		bind_sheets()
		board.set_shader_parameter(&"slide", 0.0)
	if elapsed > HOLD_SECONDS:
		board.set_shader_parameter(&"slide", smoothstep(HOLD_SECONDS, PERIOD, elapsed))
