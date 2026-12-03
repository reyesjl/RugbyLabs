extends "res://practice/training_course.gd"

# Minimal repeatable pitch for individual equipment, contact and support tests.
const START := Vector3.ZERO

func support_count() -> int:
	return 1

static func install(game, gate := false) -> void:
	var fixture = load("res://tests/contact_course.gd").new()
	game.course.free()
	game.course = fixture
	fixture.bag_spots = PackedVector3Array([Vector3(-28, 0, 10), Vector3(-21, 0, 10)])
	fixture.cone_gate(Vector3(22, 0, 25), 1.65)
	fixture.spawn_defender(START + Vector3.FORWARD * 7 if gate else Vector3(-24.5, 0, 36))
