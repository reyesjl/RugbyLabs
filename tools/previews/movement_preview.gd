extends Node3D

const Capture = preload("res://gameplay/contact/contact_motion.gd")
const RUN = preload("res://assets/movement/run.tres")
const VEER = preload("res://assets/movement/veer_right.tres")
const TURN = preload("res://assets/movement/turn_right.tres")
const TAKES = [RUN, VEER, TURN, TURN]
const TITLES = ["Run from a standing start", "Running veer right", "Running turn right", "Running turn left (mirrored)"]

var capture := Capture.new()
var take := 0
var elapsed := 0.0

func _ready() -> void:
	capture.origin = Vector3(0, 0, 1.6)
	show_take()

func show_take() -> void:
	capture.clip = TAKES[take]
	capture.mirror = -1.0 if take == 3 else 1.0
	$Title.text = TITLES[take]
	elapsed = 0.0
	draw_pose()

func _process(dt: float) -> void:
	elapsed += dt
	if elapsed >= capture.clip.length + 0.4:
		take = (take + 1) % TAKES.size()
		show_take()
	else:
		draw_pose()

func draw_pose() -> void:
	var t := clampf(elapsed - 0.2, 0.0, capture.clip.length)
	capture.apply($Athlete, t, true)
	var midpoint := capture.origin + capture.sample(Capture.Track.HIP, capture.clip.length) * 0.5
	midpoint.y = 0.85
	# Keep the turf stationary so the viewer can judge the supporting boot.
	var offset := Vector3(6.5, 1.1, 0.8) if take == 0 else Vector3(1.5, 1.75, 6.6)
	$Camera.position = midpoint + offset
	$Camera.look_at(midpoint)
