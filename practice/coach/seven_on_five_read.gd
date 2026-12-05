extends RefCounted

const Coach = preload("res://practice/coach/practice_coach.gd")
const Guard = preload("res://gameplay/defense/gate_defender.gd")
const Support = preload("res://gameplay/attack/support_run.gd")
const WIDTH := Support.WIDTH
const RECENT_PLAY := 2.5

var pass_side := 0
var passes := 0
var release_x := 0.0
var first_depth := 0.0
var line_start: Dictionary[Guard, float] = {}
var recent := 0.0
var extreme_x := INF
var travel_side := 0
var back_into_side := 0
var reversal_left := 0.0

func released(at: Vector3, direction: float, guards: Array[Guard]) -> void:
	var side := int(signf(direction))
	if side != pass_side or passes == 0:
		passes = 0
		first_depth = at.z
		line_start.clear()
		for guard in guards: line_start[guard] = guard.position.x
	pass_side = side
	release_x = at.x
	recent = RECENT_PLAY

func caught(at: Vector3) -> void:
	if (at.x - release_x) * pass_side >= WIDTH * 0.5 and recent > 0.0:
		passes += 1
		recent = RECENT_PLAY
	else:
		passes = 0

# Require a sustained change of direction so stick corrections do not count.
func observe(dt: float, x: float, guards: Array[Guard]) -> void:
	recent = maxf(0.0, recent - dt)
	reversal_left = maxf(0.0, reversal_left - dt)
	if reversal_left == 0.0: back_into_side = 0
	if recent == 0.0: passes = 0
	if is_inf(extreme_x): extreme_x = x
	var delta := x - extreme_x
	if travel_side != 0 and delta * travel_side >= 0.0:
		extreme_x = x
	elif absf(delta) >= WIDTH * 0.6:
		var side := int(signf(delta))
		back_into_side = 0
		if travel_side == -side:
			var packed := 0
			for guard in guards:
				var ahead := (guard.position.x - extreme_x) * side
				if guard.available_to_track() and ahead > 0.0 and ahead <= WIDTH * 2.5: packed += 1
			if packed >= 3:
				back_into_side = side
				reversal_left = RECENT_PLAY
		travel_side = side
		extreme_x = x

func drifting(at: Vector3, guards: Array[Guard]) -> bool:
	if passes < 2 or recent <= 0.0 or first_depth - at.z > WIDTH or guards.size() != 5: return false
	for guard in guards:
		if not guard.available_to_track() or not line_start.has(guard): return false
		if (guard.position.x - line_start[guard]) * pass_side < 0.75: return false
	return true

func tackle_read(at: Vector3, guards: Array[Guard], supports: Array[Support]) -> Coach.TackleRead:
	var nearby := 0
	for guard in guards:
		if (guard.available_to_track() or guard.dive_time >= 0.0) and guard.position.distance_to(at) <= WIDTH * 1.3: nearby += 1
	var wide_overload := false
	if nearby >= 3:
		for side: int in [-1, 1]:
			var attackers := 0
			var defenders := 0
			for mate in supports:
				if (mate.runner.position.x - at.x) * side >= WIDTH * 0.7 and mate.runner.position.z >= at.z - 0.25:
					attackers += 1
			for guard in guards:
				if guard.available_to_track() and (guard.position.x - at.x) * side >= WIDTH * 0.7 and guard.position.z <= at.z + 1.0:
					defenders += 1
			if attackers > defenders and attackers >= 2:
				if back_into_side == -side: return Coach.TackleRead.BACK_IN_TRAFFIC
				wide_overload = true
	if drifting(at, guards): return Coach.TackleRead.DRIFT
	if wide_overload: return Coach.TackleRead.CROWD
	return Coach.TackleRead.OTHER
