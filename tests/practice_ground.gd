extends SceneTree

func _initialize() -> void:
	verify.call_deferred()

func verify() -> void:
	var venue := preload("res://practice/practice_ground.tscn").instantiate()
	root.add_child(venue)
	var errors := PackedStringArray()
	if not venue.find_children("*", "CollisionObject3D", true, false).is_empty():
		errors.append("Practice scenery must allow the live player and ball to pass")
	var names := PackedStringArray()
	var meshes := venue.find_children("*", "MeshInstance3D", true, false)
	for mesh: MeshInstance3D in meshes:
		if mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			errors.append("Baked scenery cast a shadow onto the pitch")
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if not mat or not mat.albedo_texture:
				errors.append("Missing stadium texture at %s, surface %d" % [mesh.name, i])
			else:
				names.append(mat.resource_name)
				if mat.resource_name in ["ads0", "ads1", "ads2"]:
					if mesh.get_surface_override_material(i) != venue.board:
						errors.append("Board face is missing its rotating sponsors")
				elif mesh.get_surface_override_material(i) != null:
					errors.append("Sponsor rotation replaced a scenery material")
				if mat.resource_name == "tp28" and not mat.albedo_texture.get_image().has_mipmaps():
					errors.append("Distant chain-link wire requires mipmaps")
	for tex in ["tp05", "tp16", "tp17", "tp18", "tp19", "tp28", "tp29", "ads0", "sunA", "sunB"]:
		if not names.has(tex):
			errors.append("Missing practice-ground surface %s" % tex)
	if meshes.size() != 6:
		errors.append("Incomplete source venue")
	var sheets: Array[CompressedTexture2DArray] = venue.sponsor_sheets
	if sheets.size() != 2:
		errors.append("Expected the two practice sponsor sheets")
	else:
		for sheet in sheets:
			if sheet.get_layers() != 3 or not sheet.has_mipmaps():
				errors.append("Each sheet needs three independent mipmapped adverts")
		venue._process(venue.HOLD_SECONDS)
		venue._process(venue.SLIDE_SECONDS * 0.5)
		if not is_equal_approx(venue.board.get_shader_parameter(&"slide"), 0.5):
			errors.append("Both sheets should share the board at mid-transition")
		venue._process(venue.SLIDE_SECONDS * 0.5)
		if venue.board.get_shader_parameter(&"current_sheet") != sheets[1] or venue.board.get_shader_parameter(&"slide") != 0.0:
			errors.append("Second sheet failed to settle")
		venue._process(venue.HOLD_SECONDS + venue.SLIDE_SECONDS)
		if venue.board.get_shader_parameter(&"current_sheet") != sheets[0]:
			errors.append("Sponsor playlist failed to loop")
	for e in errors: push_error(e)
	if errors.is_empty(): print("Training Ground passed 6 environment meshes, textured source surfaces and collision isolation")
	quit(0 if errors.is_empty() else 1)
