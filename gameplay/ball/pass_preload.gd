extends RefCounted

const Passing = preload("res://gameplay/ball/passing.gd")

var side := 0
var device := -1
var started_usec := 0
var released_duration := -1.0

func clear() -> bool:
	if side == 0: return false
	side = 0
	released_duration = -1.0
	return true

func charge() -> float:
	if released_duration >= 0.0: return released_duration
	return minf(Passing.MAX_HOLD, (Time.get_ticks_usec() - started_usec) / 1_000_000.0)

# True when the opposite trigger cancels the pending pass.
func input(requested_side: int, pressed: bool, input_device: int) -> bool:
	if side != 0 and input_device != device: return false
	if pressed:
		if side == -requested_side: return clear()
		if side == requested_side: return false
		side = requested_side
		device = input_device
		started_usec = Time.get_ticks_usec()
		released_duration = -1.0
	elif requested_side == side and released_duration < 0.0:
		released_duration = charge()
	return false
