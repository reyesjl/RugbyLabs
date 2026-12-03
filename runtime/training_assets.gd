extends Node

func _init() -> void:
	if not ProjectSettings.load_resource_pack("res://runtime/training.pck", true):
		push_error("Could not mount the RugbyLabs training assets.")
