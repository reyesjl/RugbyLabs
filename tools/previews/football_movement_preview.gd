extends Node3D

const Capture = preload("res://tools/previews/football_stride_motion.gd")
const SPRINT = preload("res://assets/gameplay_football/sprint.tres")
const TURN = preload("res://assets/gameplay_football/turn_left.tres")
const BRAKE = preload("res://assets/gameplay_football/brake.tres")

var motion := Capture.new()
var elapsed := 0.0
var heading := 0.0
var step_side := 1.0
var queued_cut := 0
var stick_latched := false
var demonstration := true
var demo_steps := 0
var demo_cut := 1
var stopped := false
var camera_anchor := Vector3.ZERO

func _ready() -> void:
	get_window().title = "RugbyLabs - Gameplay Football"
	restart()

func restart() -> void:
	heading = 0.0
	step_side = 1.0
	demo_steps = 0
	queued_cut = 0
	stopped = false
	motion.origin = Vector3(0, 0, 8)
	camera_anchor = motion.origin
	start_clip(SPRINT, step_side, false)
	motion.apply($Athlete, 0.0, true)
	update_camera(1.0)

func start_clip(clip: Animation, flip: float, blend: bool, from_rest := false) -> void:
	var duration := 0.0
	if blend:
		duration = 0.075 if motion.clip == SPRINT and clip == SPRINT else 0.13
	motion.enter(clip, flip, heading, duration, from_rest)
	elapsed = 0.0
	var action := "Sprint"
	if clip == TURN:
		action = "Cut left" if flip > 0 else "Cut right"
	elif clip == BRAKE:
		action = "Brake"
	$Title.text = "Gameplay Football   ·   " + action + ("   ·   Demo" if demonstration else "")

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_LEFT, KEY_RIGHT] and not stopped:
			queued_cut = -1 if event.keycode == KEY_LEFT else 1
		elif event.keycode == KEY_R:
			demonstration = true
			restart()

func _physics_process(dt: float) -> void:
	var running := Input.is_physical_key_pressed(KEY_W)
	var stick_x := 0.0
	for device in Input.get_connected_joypads():
		running = running or Input.get_joy_axis(device, JOY_AXIS_LEFT_Y) < -0.35
		var axis := Input.get_joy_axis(device, JOY_AXIS_RIGHT_X)
		if absf(axis) > absf(stick_x):
			stick_x = axis
	if absf(stick_x) < 0.35:
		stick_latched = false
	elif absf(stick_x) > 0.65 and not stick_latched:
		stick_latched = true
		if not stopped:
			queued_cut = int(signf(stick_x))
	if demonstration and running:
		demonstration = false
		$Title.text = $Title.text.trim_suffix("   ·   Demo")
	if stopped:
		elapsed += dt
		if demonstration and elapsed >= 0.9:
			demo_cut *= -1
			restart()
		elif running:
			stopped = false
			start_clip(SPRINT, step_side, true, true)
		update_camera(1.0 - exp(-12.0 * dt))
		return

	var time_left := dt
	while time_left > 0.00001 and not stopped:
		var advance := minf(time_left, motion.clip.length - elapsed)
		elapsed += advance
		time_left -= advance
		motion.apply($Athlete, elapsed, true)
		if elapsed >= motion.clip.length:
			finish_step(running)
	update_camera(1.0 - exp(-12.0 * dt))

func finish_step(running: bool) -> void:
	if motion.clip == BRAKE:
		stopped = true
		queued_cut = 0
		elapsed = 0.0
		return
	if motion.clip == TURN:
		heading += motion.mirror * PI / 4.0
	step_side = -motion.mirror
	demo_steps += 1
	if (demonstration and demo_steps == 13) or (not demonstration and not running):
		start_clip(BRAKE, step_side, true)
	elif queued_cut != 0 or (demonstration and demo_steps == 7):
		var direction := queued_cut if queued_cut != 0 else demo_cut
		queued_cut = 0
		start_clip(TURN, -float(direction), true)
	else:
		start_clip(SPRINT, step_side, true)

func update_camera(weight: float) -> void:
	var hip: Vector3 = $Athlete.skeleton.to_global($Athlete.joint_position($Athlete.pelvis))
	camera_anchor = camera_anchor.lerp(hip.slide(Vector3.UP), weight)
	var focus := camera_anchor + Vector3.UP * 0.90
	$Camera.position = focus + Vector3(3.5, 1.05, 4.2)
	$Camera.look_at(focus)
