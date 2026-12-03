extends RefCounted

enum Kind { NONE, PASS, KICK, SKILL }

var kind := Kind.NONE
var choice := 0 # Pass side or kick type.
var gesture := Vector2.ZERO
var device := -1
var started_usec := 0
var released_duration := -1.0
var kick_steering := Vector2.ZERO

func clear() -> void:
	kind = Kind.NONE
	released_duration = -1.0
	kick_steering = Vector2.ZERO

func duration() -> float:
	if released_duration >= 0.0: return released_duration
	return (Time.get_ticks_usec() - started_usec) / 1_000_000.0

func button(action: Kind, value: int, pressed: bool, source: int, steering := Vector2.ZERO) -> void:
	if kind == action and choice == value:
		if not pressed and source == device and released_duration < 0.0:
			released_duration = duration()
			kick_steering = steering
		return
	if not pressed: return
	if action == Kind.PASS and kind == Kind.PASS:
		if source == device: clear()
		return
	clear()
	kind = action
	choice = value
	device = source
	started_usec = Time.get_ticks_usec()

func skill(stick: Vector2) -> void:
	clear()
	kind = Kind.SKILL
	gesture = stick
