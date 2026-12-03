extends SceneTree

var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failed = true

func run() -> void:
	var app = load("res://game_flow.tscn").instantiate()
	root.add_child(app)
	app.menu.open_modes()
	check(app.menu.get_node_or_null("%Zoo") == null, "Gallery should stay outside Game Modes")
	ProjectSettings.set_setting("rugbylabs/development/show_animation_zoo", true)
	app.start_mode(app.Catalog.ZOO)
	while app.loading.visible: await process_frame
	var zoo = app.session
	var ids := {}
	var triples := 0
	for i in zoo.SECTIONS.size():
		zoo.open_section(i)
		for e in zoo.exhibits:
			check(e.stage.size() == e.clips.size(), "Missing placement for " + e.title)
			for id in e.clips:
				check(zoo.library.has_animation(id), "Missing clip " + id)
				ids[id] = true
			if "Double" in e.title and e.clips.size() == 3: triples += 1
		var pages := ceili(float(zoo.exhibits.size()) / zoo.PAGE_SIZE)
		for p in pages:
			for cell in zoo.get_node("%Grid").get_children():
				if cell is SubViewportContainer:
					check(cell.duration > 0 and cell.rigs.size() == cell.animators.size(), "Empty exhibit")
					cell.clock = cell.duration * 0.4
					cell.sample_pose()
					if cell.rigs.size() == 3 and cell.animators[0].current_animation == "Zoo/TA1032":
						cell.clock = 38.0 / 15.0
						cell.sample_pose()
						var helper: Skeleton3D = cell.rigs[2]
						var left := helper.get_bone_global_pose(helper.find_bone("index_01_l")).origin
						var right := helper.get_bone_global_pose(helper.find_bone("index_01_r")).origin
						var reach := helper.to_global((left + right) * 0.5) - Vector3(cell.grip())
						check(reach.slide(Vector3.UP).length() < 0.35, "Double-tackle exhibit reaches away from the carrier's hands")
			zoo.turn_page(1)
			await process_frame
	check(ids.size() >= 217 and triples > 0, "Missing extracted members or double tackle")
	zoo.get_node("%Back").pressed.emit()
	while app.loading.visible: await process_frame
	check(app.session == null and app.menu.visible, "Zoo did not return to title")
	ProjectSettings.set_setting("rugbylabs/development/show_animation_zoo", false)
	check(not app.Catalog.playable(app.Catalog.ZOO), "Mode flag did not prevent entry")
	app.free()
	print("The Zoo: %d distinct clips; galleries, staging, paging, exit and flag checked" % ids.size())
	quit(int(failed))
