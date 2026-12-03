extends RefCounted

const SupportRun = preload("res://gameplay/attack/support_run.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const POP_HOLD := 0.09
const LONG_HOLD := 0.24
const MAX_HOLD := 0.42
const CHANNEL_HOLD := 0.16
const SKIP_HOLD := 0.40
const SKIP_FLIGHT := 0.78
const PASS_ARRIVAL_GRACE := 0.15

# An unassisted throw can still offer the nearest runner for manual control.
class Delivery extends RefCounted:
	var velocity: Vector3
	var preferred: SupportRun
	var targeted := false
	var arrival_deadline: float

static func has_skip_option(passer: Runner, player: Runner, supports: Array[SupportRun], side: int) -> bool:
	var count := int(SupportRun.on_pass_side(passer, player, side))
	for member in supports:
		if SupportRun.on_pass_side(passer, member.runner, side):
			count += 1
			if count == 2: return true
	return false

static func pass_name(duration: float, passer: Runner, player: Runner, supports: Array[SupportRun], side: int) -> String:
	if not supports.is_empty() and duration >= CHANNEL_HOLD:
		return "Skip" if duration >= SKIP_HOLD and has_skip_option(passer, player, supports, side) else "Pass"
	if duration < POP_HOLD:
		return "Pip"
	return "Pop" if duration < LONG_HOLD else "Pass"

static func pass_range(held_time: float, has_support: bool) -> float:
	# In open play the broad middle band covers one support channel.
	# The solo tutorial retains its marked landing-distance targets.
	if has_support and held_time >= CHANNEL_HOLD:
		if held_time >= SKIP_HOLD: return SupportRun.WIDTH * 2.5
		return lerpf(6.25, 7.5, inverse_lerp(CHANNEL_HOLD, SKIP_HOLD, held_time))
	if held_time < POP_HOLD:
		return 0.65
	if held_time < LONG_HOLD:
		return lerpf(1.15, 2.0, inverse_lerp(POP_HOLD, LONG_HOLD, held_time))
	return lerpf(2.5, 6.5, inverse_lerp(LONG_HOLD, MAX_HOLD, held_time))

static func aim(pass_side: int, power: float) -> Vector3:
	return Vector3(pass_side, 0.0, 0.18 * sqrt(power))

static func plan(player: Runner, velocity: Vector3, origin: Vector3, supports: Array[SupportRun],
		preferred: SupportRun, pass_side: int, held_time: float, power: float, gravity: float, use_channels: bool) -> Delivery:
	var distance := pass_range(held_time, not supports.is_empty())
	# Time to a nearby teammate's hands sets the float; gravity continues past that point.
	var to_hands := 0.28 if held_time < POP_HOLD else 0.46
	if held_time >= LONG_HOLD:
		to_hands = lerpf(0.40, 0.62, power)
	var pass_velocity := aim(pass_side, power) * (distance / to_hands)
	pass_velocity.y = gravity * to_hands * 0.5
	# Order by pitch width, so a deeper first receiver still counts as the
	# inside option. A skip may bypass one eligible runner, never two.
	var options: Array[SupportRun] = []
	for member in supports:
		if SupportRun.on_pass_side(player, member.runner, pass_side):
			options.append(member)
	options.sort_custom(func(a: SupportRun, b: SupportRun) -> bool:
		return a.runner.position.x * pass_side < b.runner.position.x * pass_side)
	var receiver: SupportRun
	var skip := held_time >= SKIP_HOLD and options.size() >= 2
	for slot in range(1 if skip else 0, -1, -1):
		if options.is_empty(): break
		var member := options[slot]
		var flight := to_hands
		if held_time >= CHANNEL_HOLD:
			var width := absf(member.runner.position.x - player.position.x)
			flight = SKIP_FLIGHT if slot == 1 else SupportRun.channel_pass_time(width)
		var aimed := member.pass_velocity(player, velocity, origin, pass_side, distance, flight, gravity)
		if aimed.is_zero_approx(): continue
		receiver = member
		to_hands = flight
		pass_velocity = aimed
		break
	if receiver:
		preferred = receiver
		receiver.flight_left = to_hands + PASS_ARRIVAL_GRACE
		receiver.flight_pace = -velocity.z
	elif use_channels:
		# For an unassisted pass, offer manual control near its flight path.
		var landing := origin + pass_velocity.slide(Vector3.UP) * to_hands
		var best_distance := INF
		for member in supports:
			var separation := landing.distance_squared_to(member.runner.position)
			if separation < best_distance:
				best_distance = separation
				preferred = member
	var delivery := Delivery.new()
	delivery.velocity = pass_velocity
	delivery.preferred = preferred
	delivery.targeted = receiver != null
	delivery.arrival_deadline = to_hands + PASS_ARRIVAL_GRACE
	return delivery
