extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const PAD := 9
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func press(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = PAD
		e.button_index = button
		e.pressed = down
		root.push_input(e, true)

func point(control: Control) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = control.get_global_rect().get_center()
	motion.global_position = motion.position
	root.push_input(motion, true)

func click(control: Control) -> void:
	point(control)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = control.get_global_rect().get_center()
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)

func arrow(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event, true)

func run() -> void:
	var game: Drill = preload("res://gameplay/drill.tscn").instantiate()
	var fixture := "user://camera-test-%d.cfg" % OS.get_process_id()
	var legacy := ConfigFile.new()
	legacy.set_value("camera", "preset", 3)
	legacy.set_value("Custom", "base", 2)
	legacy.set_value("Custom", "height_offset", -1.25)
	legacy.set_value("Custom", "pan", 1.75)
	legacy.set_value("Medium", "zoom", 1.05)
	legacy.save(fixture)
	game.camera_settings.settings_path = fixture
	root.add_child(game)
	game.select_mode(game.menu.Lessons.FREEPLAY)
	game.open_menu()
	game.open_camera_settings()
	await process_frame
	await process_frame
	game.pad = PAD
	var c := game.camera_settings
	check(c.preset == c.CUSTOM and is_equal_approx(c.camera_height(), 9.25), "Legacy Custom height should be interpreted relative to Wide")
	var camera: Camera3D = game.get_node("Camera")
	var wide_transform: Transform3D
	for start: int in [2, 1, 0]:
		c.select_view(start)
		check(c.height_slider.min_value == c.MIN_HEIGHT and c.height_slider.max_value == c.MAX_HEIGHT and is_equal_approx(c.height_slider.value, c.BASE_HEIGHTS[start]), "Preset must show its actual height on the same slider")
		c.height_slider.value = c.BASE_HEIGHTS[2]
		c.zoom_slider.value = 100.0
		game.update_camera(1.0)
		if start == 2:
			wide_transform = camera.transform
		check(camera.transform.is_equal_approx(wide_transform), "Moving the sliders to Wide must reproduce its follow camera")
		c.height_slider.value = c.MAX_HEIGHT
		c.zoom_slider.value = c.MAX_ZOOM * 100
		check(c.camera_height() == c.MAX_HEIGHT and c.zoom[c.CUSTOM] == c.MAX_ZOOM, "Upper limits depended on the starting preset")
		c.height_slider.value = c.MIN_HEIGHT
		c.zoom_slider.value = c.MIN_ZOOM * 100
		check(c.camera_height() == c.MIN_HEIGHT and c.zoom[c.CUSTOM] == c.MIN_ZOOM, "Lower limits depended on the starting preset")
	c.select_view(0)
	c.views[0].grab_focus()
	press(JOY_BUTTON_DPAD_RIGHT)
	check(c.views[1].has_focus(), "D-pad right should focus Medium from Close")
	press(JOY_BUTTON_A)
	check(c.preset == 1, "Confirm should apply the focused preset")
	check(is_equal_approx(c.zoom[1], 1.05), "Existing Medium zoom was lost")
	press(JOY_BUTTON_DPAD_DOWN)
	check(c.get_node("%Tune").has_focus(), "Can't reach Adjust on pitch")
	for target: Control in [c.zoom_slider, c.height_slider, c.motion]:
		press(JOY_BUTTON_DPAD_DOWN)
		check(target.has_focus(), "Can't reach " + str(target.name) + " from the row above")
	var motion_before := c.motion.button_pressed
	press(JOY_BUTTON_A)
	check(c.motion.button_pressed != motion_before, "Camera motion didn't toggle")
	press(JOY_BUTTON_DPAD_RIGHT)
	check(c.ring_motion.has_focus(), "Can't move from motion to the landing ring")
	var ring_before := c.ring_motion.button_pressed
	press(JOY_BUTTON_A)
	check(c.ring_motion.button_pressed != ring_before, "Landing ring didn't toggle")
	for target: Button in [c.views[0], c.views[2], c.motion, c.ring_motion]:
		point(target)
		check(target.has_focus(), "Pointer did not highlight " + str(target.name))
	click(c.views[2])
	check(c.preset == 2, "Clicking Wide didn't select the view")
	click(c.motion)
	check(c.motion.button_pressed == motion_before, "Clicking the camera motion label didn't toggle it")
	click(c.ring_motion)
	check(c.ring_motion.button_pressed == ring_before, "Clicking the landing ring label didn't toggle it")
	c.views[2].grab_focus()
	arrow(KEY_LEFT)
	check(c.views[1].has_focus(), "Left arrow should move Wide to Medium")
	arrow(KEY_ENTER)
	check(c.preset == 1, "Enter didn't select Medium")
	c.get_node("%Tune").grab_focus()
	press(JOY_BUTTON_A)
	check(c.editing and c.visible, "Confirm didn't enter live framing")
	c.adjust(1.19, 19.0)
	check(c.preset == c.CUSTOM and c.base_view() == 1 and is_equal_approx(c.zoom[1], 1.05), "Custom changed the named preset")
	press(JOY_BUTTON_RIGHT_STICK)
	check(is_equal_approx(c.camera_height(), c.BASE_HEIGHTS[1]) and is_equal_approx(c.zoom[c.CUSTOM], 1.19), "Recenter lost zoom or left an offset")
	c.adjust(1.8, 20.75)
	press(JOY_BUTTON_B)
	check(not c.editing and c.visible and c.get_node("%Tune").has_focus(), "Back from framing should return to Camera Settings")
	press(JOY_BUTTON_B)
	check(not c.visible and game.menu.get_node("%CameraButton").has_focus(), "Back didn't return to Pause")
	var saved = preload("res://ui/menus/camera_settings.tscn").instantiate()
	saved.settings_path = fixture
	root.add_child(saved)
	check(saved.preset == c.CUSTOM and saved.base_view() == 1 and is_equal_approx(saved.zoom[c.CUSTOM], 1.8) and is_equal_approx(saved.camera_height(), 20.75), "Saved custom framing did not round-trip")
	saved.free()
	game.open_camera_settings()
	press(JOY_BUTTON_Y)
	check(is_equal_approx(c.zoom[c.CUSTOM], 1.0) and is_equal_approx(c.camera_height(), c.BASE_HEIGHTS[1]), "Reset didn't restore default framing and zoom")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture))
	game.free()
	if not failed: print("Camera navigation, hover, toggles, custom persistence, recenter and reset passed.")
	quit(int(failed))
