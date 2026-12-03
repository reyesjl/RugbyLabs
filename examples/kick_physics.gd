extends Node3D

const Ball = preload("res://gameplay/ball/rugby_ball.gd")
const MARK := Vector3(0, 0.6, -32)
@onready var ball: Ball = $Ball
@onready var camera: Camera3D = $Camera3D

func _ready() -> void:
	kick(false)

func kick(chip: bool) -> void:
	ball.carry()
	ball.position = MARK
	ball.rotation = Vector3(deg_to_rad(-25.0), 0.0, 0.0)
	if chip:
		ball.release(Vector3(0, 9, -7), 0.0, Ball.TurfResponse.LOFTED)
		ball.angular_velocity = Vector3.LEFT * 10.0
	else:
		ball.release(Vector3(0, -1, -12), 0.0, Ball.TurfResponse.DRIVEN)
		ball.angular_velocity = Vector3.LEFT * 27.0
	frame_ball()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_G: kick(false)
			KEY_X: kick(true)

func _process(_delta: float) -> void:
	frame_ball()

func frame_ball() -> void:
	var target := Vector3(0, maxf(0.35, ball.position.y), ball.position.z)
	camera.position = Vector3(4.2, 2.0, target.z + 3.0)
	camera.look_at(target)
