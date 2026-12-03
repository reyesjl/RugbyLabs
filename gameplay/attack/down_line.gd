extends RefCounted

const Runner = preload("res://gameplay/characters/player.gd")
const Support = preload("res://gameplay/attack/support_run.gd")
const Guard = preload("res://gameplay/defense/gate_defender.gd")

var offer: Support
var pressure: Guard
var open_side := 0.0
var recover_left := 0.0

func clear() -> void:
	if offer: offer.down_target = Vector3.INF
	offer = null
	pressure = null
	recover_left = 0.0

func has_cover(gap: Vector3, guards: Array[Guard], on_ball: Guard, arrival: float) -> bool:
	# Read cover through the next pass. A defender who could chase the runner
	# later can still make that tackle in play.
	var read_time := minf(arrival, Support.channel_pass_time(Support.WIDTH) + 0.15)
	for guard in guards:
		if guard == on_ball or not guard.available_to_track(): continue
		var travel := Vector3(guard.speed_x, 0.0, guard.speed_z)
		var next_step := guard.position + travel * minf(0.28, arrival)
		var time_to_cover := maxf(0.0, next_step.distance_to(gap) - 0.7) / Guard.CONTAIN_SPEED
		if time_to_cover + 0.20 < read_time: return true
	return false

func read(dt: float, carrier: Runner, motion: Vector3, guards: Array[Guard], on_ball: Guard,
		members: Array[Support], carrying: bool, pass_to: Runner) -> void:
	recover_left = maxf(0.0, recover_left - dt)
	if offer:
		if pass_to == offer.runner and offer.flight_left > 0.0: return
		var target := offer.down_target
		var finished := offer.down_age >= Support.DOWN_RUN_TIME or offer.runner.position.z <= target.z + 0.3
		var closed := false
		if carrying and offer.down_age < Support.SHOW_STRIDE and is_instance_valid(pressure):
			var eta := target.distance_to(offer.runner.position) / offer.runner.sprint_speed()
			closed = pressure != on_ball or pressure.speed_x * open_side > 0.6 or has_cover(target, guards, pressure, eta)
		if not carrying or finished or closed:
			clear()
			recover_left = 0.8
		return
	if not carrying or recover_left > 0.0 or not is_instance_valid(on_ball): return
	if not on_ball.available_to_track() or absf(on_ball.speed_x) < 1.35: return
	# Read the defender's actual shuffle in response to the carrier's drift.
	var dragged := signf(on_ball.speed_x)
	if motion.x * dragged < 1.2: return
	var separation := carrier.position - on_ball.position
	if separation.z < 1.9 or separation.z > 8.5 or absf(separation.x) > 3.8: return
	var neighbour: Support
	var width := INF
	for member in members:
		var lateral := (member.runner.position.x - carrier.position.x) * -dragged
		if lateral > 0.0 and lateral < width:
			width = lateral
			neighbour = member
	if not neighbour or width < 1.8 or width > Support.WIDTH * 1.65: return
	if neighbour.runner.position.z - carrier.position.z < 0.55: return
	# Aim off the shoulder they are leaving. Check the runner actually needs
	# to angle in, and that the covering defender cannot get there comfortably.
	var shoulder_width := clampf(width * 0.4, 1.45, 2.8)
	var gap := on_ball.position + Vector3(-dragged * shoulder_width, 0, -0.65)
	var angle_in := (neighbour.runner.position.x - gap.x) * -dragged
	if angle_in < 0.65 or angle_in > Support.WIDTH: return
	var eta := neighbour.runner.position.distance_to(gap) / neighbour.runner.sprint_speed()
	if has_cover(gap, guards, on_ball, eta): return
	pressure = on_ball
	open_side = -dragged
	offer = neighbour
	neighbour.offer_down_line(gap, carrier, motion)
