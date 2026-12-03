extends MeshInstance3D

const Support = preload("res://gameplay/attack/support_run.gd")
const Guard = preload("res://gameplay/defense/gate_defender.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const REPEAT_WINDOW := 0.55
const COVER_WINDOW := 1.35 # Seconds behind the best available teammate.

var order: Array[Runner] = []
var next: Runner
var repeat_left := 0.0
var context := -1

func _ready() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.39
	ring.outer_radius = 0.43
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#eee9da")
	ring.material = material
	mesh = ring
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clear()

func clear() -> void:
	order.clear()
	next = null
	repeat_left = 0.0
	context = -1
	hide()

func preview_runners(dt: float, situation: int, current: Runner, motion: Vector3, members: Array[Support],
		at: Vector3, travel: Vector3, receiver: Runner) -> void:
	var scores: Dictionary[Runner, float] = {}
	scores[current] = current.time_to_play(motion, at, travel)
	for member in members:
		if member.runner.leap_time < 0.0:
			scores[member.runner] = member.runner.time_to_play(member.motion, at, travel)
	if receiver and receiver in scores and receiver != current:
		scores[receiver] = scores.values().min() - 0.12
	preview(dt, situation, current, scores)

func preview_guards(dt: float, situation: int, current: Guard, guards: Array[Guard], at: Vector3, travel: Vector3) -> void:
	var scores: Dictionary[Runner, float] = {}
	for guard in guards:
		if guard.available_to_track() and guard.wrong_foot_time < 0.0 and guard.athlete.leap_time < 0.0:
			var motion := Vector3(guard.speed_x, 0, guard.speed_z)
			scores[guard.athlete] = guard.athlete.time_to_play(motion, at, travel)
	preview(dt, situation, current.athlete, scores)

func preview(dt: float, situation: int, current: Runner, scores: Dictionary[Runner, float]) -> void:
	if situation != context: clear()
	context = situation
	repeat_left = maxf(0.0, repeat_left - dt)
	if repeat_left == 0.0 or not order.any(func(candidate: Runner) -> bool: return candidate != current and candidate in scores):
		order.clear()
		for runner in scores:
			if runner != current: order.append(runner)
		order.sort_custom(func(a: Runner, b: Runner) -> bool: return scores[a] < scores[b])
		if not order.is_empty():
			var cutoff := scores[order[0]] + COVER_WINDOW
			# Honour the displayed choice on the button edge and suppress near ties.
			if is_instance_valid(next) and next in order and (dt == 0.0 or scores[next] <= scores[order[0]] + 0.08):
				order.erase(next)
				order.push_front(next)
			while order.size() > 1 and (order.size() > 3 or scores[order.back()] > cutoff):
				order.pop_back()
		# The previous player is the last option in this sequence.
		if current in scores: order.append(current)
	next = null
	for runner in order:
		if is_instance_valid(runner) and runner != current and runner in scores:
			next = runner
			break
	visible = next != null
	if visible: global_position = next.global_position + Vector3.UP * 0.065

func take() -> Runner:
	if not is_instance_valid(next): return null
	var chosen := next
	order.erase(chosen)
	order.append(chosen)
	repeat_left = REPEAT_WINDOW
	next = null
	return chosen
