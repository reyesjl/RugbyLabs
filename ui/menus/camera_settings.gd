extends PanelContainer

signal back_requested

const Prompts = preload("res://ui/menus/menu_prompts.gd")
const PRESETS := ["Close", "Medium", "Wide", "Custom"]
const CUSTOM := 3
const BASE_HEIGHTS := [3.79, 7.145, 10.5]
const BASE_FOV := 46.0
const MIN_HEIGHT := 2.0
const MAX_HEIGHT := 22.0
const MIN_ZOOM := 0.50
const MAX_ZOOM := 2.0
const DEADZONE := 0.22

var settings_path := "user://camera.cfg"
var preset := 0
var custom_base := -1
var zoom := PackedFloat64Array([1.0, 1.0, 1.0, 1.0])
var heights := PackedFloat64Array()
var editing := false
var uses_pad := false
var neutral_required := true

@onready var motion: Button = %Motion
@onready var ring_motion: Button = %RingMotion
@onready var views: Array[Button] = [%Close, %Medium, %Wide, %Custom]
@onready var zoom_slider: HSlider = %Zoom
@onready var height_slider: HSlider = %Height

func _ready() -> void:
	var config := ConfigFile.new()
	config.load(settings_path)
	var selected: Variant = config.get_value("camera", "preset", 0)
	var base: Variant = config.get_value("Custom", "base", -1)
	if base is int and base >= 0 and base < CUSTOM:
		custom_base = base
	if selected is int and selected >= 0 and selected < PRESETS.size() and (selected != CUSTOM or custom_base >= 0):
		preset = selected
	for i in PRESETS.size():
		zoom[i] = read_number(config, i, "zoom", 1.0, MIN_ZOOM, MAX_ZOOM)
		var base_height: float = BASE_HEIGHTS[maxi(0, custom_base) if i == CUSTOM else i]
		# Older saves measured height relative to the selected preset.
		var old_offset := read_number(config, i, "height_offset", 0.0, -1.5, 2.5)
		heights.append(read_number(config, i, "height_metres", base_height + old_offset, MIN_HEIGHT, MAX_HEIGHT))
	var moving: Variant = config.get_value("camera", "motion", true)
	var shrinking: Variant = config.get_value("guides", "animate_landing", true)
	if moving is bool: motion.button_pressed = moving
	if shrinking is bool: ring_motion.button_pressed = shrinking
	height_slider.min_value = MIN_HEIGHT
	height_slider.max_value = MAX_HEIGHT
	zoom_slider.min_value = 100 * MIN_ZOOM
	zoom_slider.max_value = 100 * MAX_ZOOM
	for i in views.size():
		views[i].pressed.connect(select_view.bind(i))
	for slider: HSlider in [zoom_slider, height_slider]:
		slider.gui_input.connect(slider_direction.bind(slider))
		slider.focus_entered.connect(highlight_slider.bind(slider, true))
		slider.focus_exited.connect(highlight_slider.bind(slider, false))
	zoom_slider.value_changed.connect(func(value: float): adjust(value / 100.0, camera_height()))
	height_slider.value_changed.connect(func(value: float): adjust(zoom[preset], value))
	motion.toggled.connect(update_motion_text)
	ring_motion.toggled.connect(update_ring_text)
	update_motion_text(motion.button_pressed)
	update_ring_text(ring_motion.button_pressed)
	%Tune.pressed.connect(set_editing.bind(true))
	%Recenter.pressed.connect(recenter)
	%Restore.pressed.connect(restore_preset)
	%Back.pressed.connect(back)
	for control in find_children("*", "Control", true, false):
		if control is Button or control is HSlider:
			control.mouse_entered.connect(func():
				if control.is_visible_in_tree(): control.grab_focus())
	wire_focus()
	update_hint(false)
	refresh()

func wire_focus() -> void:
	var rows := [views, [%Tune], [zoom_slider], [height_slider], [motion, ring_motion], [%Back, %Recenter, %Restore]]
	for row_index in rows.size():
		var row: Array = rows[row_index]
		for i in row.size():
			var item: Control = row[i]
			var above: Array = rows[maxi(0, row_index - 1)]
			var below: Array = rows[mini(rows.size() - 1, row_index + 1)]
			item.focus_neighbor_left = item.get_path_to(row[maxi(0, i - 1)])
			item.focus_neighbor_right = item.get_path_to(row[mini(row.size() - 1, i + 1)])
			item.focus_neighbor_top = item.get_path_to(above[mini(i, above.size() - 1)])
			item.focus_neighbor_bottom = item.get_path_to(below[mini(i, below.size() - 1)])

func slider_direction(event: InputEvent, slider: HSlider) -> void:
	if event.is_action_pressed("ui_left", true) or event.is_action_pressed("ui_right", true):
		var increment := 5.0 if slider == zoom_slider else 0.25
		slider.value += increment * (-1 if event.is_action("ui_left") else 1)
		slider.accept_event()

func highlight_slider(slider: HSlider, focused: bool) -> void:
	var labels := slider.get_parent()
	for suffix in ["Label", "Value"]:
		var label: Label = labels.get_node(str(slider.name) + suffix)
		if focused:
			label.add_theme_color_override("font_color", get_theme_color("font_focus_color", "Button"))
		else:
			label.remove_theme_color_override("font_color")
	update_instructions(slider if focused else null)

func read_number(config: ConfigFile, i: int, key: String, fallback: float, low: float, high: float) -> float:
	var value: Variant = config.get_value(PRESETS[i], key, fallback)
	if (value is float or value is int) and is_finite(float(value)):
		return clampf(float(value), low, high)
	return fallback

func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("camera", "preset", preset)
	config.set_value("camera", "motion", motion.button_pressed)
	config.set_value("guides", "animate_landing", ring_motion.button_pressed)
	config.set_value("Custom", "base", custom_base)
	for i in PRESETS.size():
		config.set_value(PRESETS[i], "zoom", zoom[i])
		config.set_value(PRESETS[i], "height_metres", heights[i])
	if config.save(settings_path) != OK:
		push_warning("Couldn't save camera settings.")

func update_motion_text(enabled: bool) -> void:
	motion.text = "Camera motion: " + ("On" if enabled else "Off")

func update_ring_text(shrinking: bool) -> void:
	ring_motion.text = "Ball landing ring: " + ("Shrinking" if shrinking else "Fixed")

func start_custom() -> void:
	custom_base = preset
	zoom[CUSTOM] = zoom[preset]
	heights[CUSTOM] = heights[preset]
	preset = CUSTOM

func select_view(index: int) -> void:
	if index == CUSTOM and custom_base < 0:
		start_custom()
	preset = index
	refresh()

func cycle() -> void:
	var count := PRESETS.size() if custom_base >= 0 else CUSTOM
	select_view((preset + 1) % count)
	if not visible: save_settings()

func base_view() -> int:
	return custom_base if preset == CUSTOM else preset

func camera_height() -> float:
	return heights[preset]

func follow_framing() -> float:
	return clampf(inverse_lerp(BASE_HEIGHTS[0], BASE_HEIGHTS[2], camera_height()), 0.0, 1.0)

func camera_fov() -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(BASE_FOV * 0.5)) / zoom[preset]))

func adjust(z: float, height: float) -> void:
	z = clampf(z, MIN_ZOOM, MAX_ZOOM)
	height = clampf(height, MIN_HEIGHT, MAX_HEIGHT)
	if is_equal_approx(z, zoom[preset]) and is_equal_approx(height, camera_height()): return
	if preset != CUSTOM: start_custom()
	zoom[CUSTOM] = z
	heights[CUSTOM] = height
	refresh()

func recenter() -> void:
	adjust(zoom[preset], BASE_HEIGHTS[base_view()])
	neutral_required = true

func restore_preset() -> void:
	zoom[preset] = 1.0
	heights[preset] = BASE_HEIGHTS[base_view()]
	neutral_required = true
	refresh()

func refresh() -> void:
	for i in views.size():
		views[i].set_pressed_no_signal(i == preset)
	%Tune.focus_neighbor_top = %Tune.get_path_to(views[preset])
	zoom_slider.set_value_no_signal(zoom[preset] * 100.0)
	height_slider.set_value_no_signal(camera_height())
	%ZoomValue.text = "%d%%" % roundi(zoom[preset] * 100.0)
	%HeightValue.text = "%.2f m" % camera_height()
	if editing:
		$Rows/Title.text = "%s    %s zoom    %.1f m high" % [PRESETS[preset], %ZoomValue.text, camera_height()]

func update_hint(pad: bool) -> void:
	uses_pad = pad
	%Back.icon = Prompts.BACK if pad else Prompts.ESCAPE
	%Recenter.icon = Prompts.R3 if pad else null
	%Restore.icon = Prompts.XBOX["Y"] if pad else null
	%Recenter.tooltip_text = "Restore the starting height and keep the zoom"
	%Restore.tooltip_text = "Restore the starting view's framing and zoom"
	update_instructions(get_viewport().gui_get_focus_owner() as HSlider)

func update_instructions(slider: HSlider) -> void:
	var instructions: RichTextLabel = %Instructions
	if slider and not editing:
		var hint := "Left/right adjusts %s. Up/down moves between settings." % slider.accessibility_name.to_lower()
		instructions.clear()
		instructions.text = hint
		instructions.accessibility_name = hint
	elif uses_pad:
		Prompts.xbox_copy(instructions, "Left stick Height     Right stick Zoom" if editing else "D-pad Navigate     A Select")
	else:
		instructions.clear()
		instructions.text = "W/S Height     Up/Down Zoom" if editing else "Arrow keys to navigate     Enter to select"
		instructions.accessibility_name = instructions.text

func set_editing(enabled: bool) -> void:
	editing = enabled
	neutral_required = true
	for row in [$Rows/Views, %Tune, $Rows/Settings, $Rows/Options]:
		row.visible = not editing
	$Rows/Title.text = "Camera settings"
	$Rows/Title.add_theme_font_size_override("font_size", 20 if editing else 40)
	%Back.text = "Done" if editing else "Save and back"
	anchor_top = 0.84 if editing else 0.5
	anchor_bottom = anchor_top
	offset_top = 0
	offset_bottom = 0
	update_hint(uses_pad)
	refresh()
	if editing:
		%Back.grab_focus()
	else:
		%Tune.grab_focus()

func back() -> void:
	if editing:
		set_editing(false)
		save_settings()
	else:
		back_requested.emit()

func handle_input(event: InputEvent) -> bool:
	if event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_Y]:
		if event.pressed:
			if event.button_index == JOY_BUTTON_RIGHT_STICK: recenter()
			else: restore_preset()
		return true
	if not editing: return false
	if event is InputEventJoypadMotion: return true
	if event is InputEventKey:
		return event.physical_keycode in [KEY_W, KEY_S, KEY_UP, KEY_DOWN]
	return false

func stick_value(value: float) -> float:
	return signf(value) * maxf(0.0, absf(value) - DEADZONE) / (1.0 - DEADZONE)

func tick_editor(dt: float, pad: int) -> void:
	if not editing or not get_window().has_focus(): return
	var lift := 0.0
	var magnify := 0.0
	if uses_pad and pad >= 0:
		lift = -stick_value(Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		magnify = -stick_value(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
	else:
		lift = float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		magnify = float(Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_DOWN))
	if neutral_required:
		neutral_required = lift != 0.0 or magnify != 0.0
		return
	adjust(zoom[preset] + magnify * 0.5 * dt, camera_height() + lift * 5.0 * dt)

func open() -> void:
	show()
	set_editing(false)
	views[preset].grab_focus()
