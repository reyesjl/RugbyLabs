extends SubViewportContainer

const CharacterMotion = preload("res://gameplay/characters/character_motion.gd")
const MODEL = preload("res://assets/rugby08_player.glb")
const BALL_SHADER = preload("res://assets/rugby_ball.gdshader")
const GROUND_SHADER = preload("res://assets/zoo/turf.gdshader")

var stage := Node3D.new()
var camera := Camera3D.new()
var animators: Array[AnimationPlayer] = []
var rigs: Array[Skeleton3D] = []
var hips := PackedInt32Array()
var lengths := PackedFloat32Array()
var starts := PackedFloat32Array()
var clock := 0.0
var duration := 0.0
var ball: MeshInstance3D
var scoring_hand := 0 # -1 left, +1 right, 0 both.
var grounding_time := 0.0
var grounding_spot := Vector3.ZERO
var loose_ball := false
var detail := ""
var detail_bone := -1

func _ready() -> void:
	stretch = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.handle_input_locally = false
	add_child(viewport)
	viewport.add_child(stage)
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#32443b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.70
	camera.environment = env
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -30, 0)
	sun.light_energy = 0.78
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 22
	stage.add_child(sun)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(160, 160)
	var turf := ShaderMaterial.new()
	turf.shader = GROUND_SHADER
	floor_mesh.material = turf
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = floor_mesh
	stage.add_child(floor_node)

func display(entry: Dictionary, library: AnimationLibrary) -> void:
	var ids: Array = entry.clips
	detail = entry.get("detail", "")
	for i in ids.size():
		var model := CharacterMotion.instantiate(MODEL)
		var placement: Array = entry.stage[i]
		model.position = Vector3(placement[0], 0, placement[1])
		model.rotation.y = deg_to_rad(placement[2])
		stage.add_child(model)
		var rig := model.get_node("Armature/Skeleton3D") as Skeleton3D
		var pack := ids.size() == 16
		var defender := i >= 8 if pack else (i == 0 and ids.size() == 2)
		if ids.size() == 3: defender = i > 0
		if defender:
			var mesh := rig.get_node("Carrier") as MeshInstance3D
			for surface in mesh.mesh.get_surface_count():
				var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
				if material and material.resource_name.begins_with("Jersey"):
					var bib := material.duplicate() as StandardMaterial3D
					bib.albedo_color = Color("#daa446") if ids.size() == 3 and i == 2 else Color("#4677aa")
					mesh.set_surface_override_material(surface, bib)
		var animator := model.get_node("AnimationPlayer") as AnimationPlayer
		CharacterMotion.add_library(animator, &"Zoo", library)
		animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if detail == "face":
			animator.play("ClassicStand")
			animator.seek(0.0, true)
		if not detail.is_empty():
			detail_bone = rig.find_bone("Head" if detail == "face" else "index_01_l")
		animator.play("Zoo/" + str(ids[i]))
		var start := 70.0 / 15.0 if pack and ids[i] != "SH3027" else 0.0
		animator.seek(start, true)
		if pack:
			model.position -= (rig.to_global(rig.get_bone_global_pose(rig.find_bone("pelvis")).origin) - model.position).slide(Vector3.UP)
		animators.append(animator)
		rigs.append(rig)
		hips.append(rig.find_bone("pelvis"))
		starts.append(start)
		lengths.append(animator.current_animation_length - start)
		duration = maxf(duration, lengths[-1])
	if entry.has("ground"):
		grounding_time = float(entry.ground) / 15.0
		scoring_hand = int(entry.hand)
		loose_ball = entry.title.begins_with("Loose ball")
		var oval := SphereMesh.new()
		oval.radius = 0.095
		oval.height = 0.31
		oval.radial_segments = 16
		oval.rings = 8
		var panels := ShaderMaterial.new()
		panels.shader = BALL_SHADER
		oval.material = panels
		ball = MeshInstance3D.new()
		ball.mesh = oval
		ball.rotation.x = PI / 2
		stage.add_child(ball)
		animators[0].seek(grounding_time, true)
		grounding_spot = grip()
		grounding_spot.y = 0.095
	var tag := Label.new()
	tag.text = entry.title + "\n" + ("Two packs · Eight roles" if ids.size() == 16 else "  ·  ".join(ids))
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tag.add_theme_font_size_override("font_size", 15)
	tag.add_theme_constant_override("outline_size", 5)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tag)
	tag.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	tag.offset_top = 5
	sample_pose()

func grip() -> Vector3:
	var rig := rigs[0]
	var left := rig.get_bone_global_pose(rig.find_bone("index_01_l")).origin
	var right := rig.get_bone_global_pose(rig.find_bone("index_01_r")).origin
	return rig.to_global(left if scoring_hand < 0 else right if scoring_hand > 0 else (left + right) * 0.5)

func _process(dt: float) -> void:
	if animators.is_empty(): return
	clock = fmod(clock + dt, duration + 0.35)
	sample_pose()

func sample_pose() -> void:
	var bounds := AABB()
	for i in animators.size():
		animators[i].seek(starts[i] + minf(clock, lengths[i]), true)
		var hip := rigs[i].to_global(rigs[i].get_bone_global_pose(hips[i]).origin).slide(Vector3.UP)
		bounds = AABB(hip, Vector3.ZERO) if i == 0 else bounds.expand(hip)
	if ball:
		ball.position = grounding_spot if loose_ball or clock >= grounding_time else grip()
	var center := bounds.get_center() + Vector3.UP * 0.90
	camera.size = maxf(3.65, bounds.size.length() * 0.9 + 2.3)
	camera.position = center + Vector3(5.8, 2.3, 4.0)
	if detail_bone >= 0:
		var rig := rigs[0]
		center = rig.to_global(rig.get_bone_global_pose(detail_bone).origin)
		center.y += 0.06
		camera.size = 0.64 if detail == "face" else 0.43
		camera.position = center + (Vector3(0.3, 0.12, 2) if detail == "face" else Vector3(1.3, 0.35, 0.65))
	camera.look_at(center)
