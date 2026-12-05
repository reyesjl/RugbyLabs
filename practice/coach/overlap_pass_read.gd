extends RefCounted

const Guard = preload("res://gameplay/defense/gate_defender.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const CATCH_WINDOW := 1.25
const MIN_SLIDE := 1.0

var point: Guard
var receiver: Runner
var passer_x := 0.0
var point_x := 0.0
var side := 0.0
var time_left := 0.0

func clear() -> void:
	point = null
	receiver = null
	time_left = 0.0

func watch_release(guard: Guard, passer: Runner, motion: Vector3) -> void:
	clear()
	if not guard or not guard.available_to_track() or guard.wrong_foot_time >= 0.0: return
	if guard.position.z > passer.position.z or guard.fixed_on(passer, motion): return
	point = guard
	point_x = guard.position.x
	passer_x = passer.position.x

func caught_by(runner: Runner) -> void:
	if not point: return
	receiver = runner
	side = signf(runner.position.x - passer_x)
	time_left = CATCH_WINDOW

func slid_onto(guard: Guard, carrier: Runner) -> bool:
	return guard == point and receiver == carrier and time_left > 0.0 and (guard.position.x - point_x) * side >= MIN_SLIDE
