extends RefCounted

const MODELS: Array[String] = [
	"res://assets/characters/practice/lomu.glb",
	"res://assets/characters/practice/mccaw.glb",
	"res://assets/characters/practice/dupont.glb",
	"res://assets/characters/practice/kolisi.glb",
]

var defenders: Array[String] = []
var supports: Array[String] = []

func _init(guard_count: int, support_count: int) -> void:
	# Keep cosmetic draws independent of tackle and ball randomness.
	var rng := RandomNumberGenerator.new()
	var order: Array[String] = MODELS.duplicate()
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := order[i]
		order[i] = order[j]
		order[j] = swap
	for i in guard_count:
		defenders.append(order[i % order.size()])
	for i in support_count:
		supports.append(order[(guard_count + i) % order.size()])
