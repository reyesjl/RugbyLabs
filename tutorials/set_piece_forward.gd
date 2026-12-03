extends Node3D

const Runner = preload("res://gameplay/characters/player.gd")
var motion: AnimationLibrary = load("res://assets/tutorial/breakdown_motion.tres")
const Guard = preload("res://gameplay/defense/gate_defender.gd")

var opponent := false
var animator: AnimationPlayer

func _ready() -> void:
	var model := Runner.CharacterMotion.instantiate(load(Runner.ATHLETE_PATH)) as Node3D
	model.rotation.y = PI
	add_child(model)
	if opponent:
		Guard.dress_mesh(model.get_node("Armature/Skeleton3D/Carrier"))
	animator = model.get_node("AnimationPlayer")
	animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	Runner.CharacterMotion.add_library(animator, &"Breakdown", motion)
	play_pose(&"ClassicStand")

func play_pose(clip: StringName, offset := 0.0) -> void:
	var path := StringName("Breakdown/" + clip) if motion.has_animation(clip) else clip
	if animator.current_animation != path:
		animator.play(path)
	animator.seek(offset, true)

func advance(dt: float) -> void:
	animator.advance(dt)
