extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const DT := 1.0/60.0
var drill: Drill
var hits: Array[float] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	drill = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(drill)
	drill.enter_pitch()
	drill.set_physics_process(false)
	drill.ball.turf_hit.connect(func(_at: Vector3, speed: float): hits.append(speed))
	for scenario in [[4.2, 0.07, true], [5.7, 0.12, true], [Drill.Runner.MAX_SPEED, 0.07, true], [Drill.Runner.MAX_SPEED, 0.16, true], [4.2, 0.05, false], [4.2, 0.82, false]]:
		if not await chase(scenario[0], scenario[1], scenario[2]):
			quit(1)
			return
	if not await chase(2.0, 0.07, true, 4.2):
		push_error("Short chip failed when accelerating from jog into the chase")
		quit(1)
		return
	drill.reset_drill()
	drill.kick_input(true, -1)
	drill.open_menu()
	if drill.phase != Drill.Phase.CARRY or drill.kick_arc.visible or drill.get_node("HUD/PowerBar").visible:
		push_error("Menu did not clear charging")
		quit(1)
		return
	# Let the audio mixer finish the final short turf impact before shutting down.
	await create_timer(0.3).timeout
	quit(0)

func press_x(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_X
	event.pressed = pressed
	drill._unhandled_input(event)

func chase(pace: float, hold: float, keep_running: bool, chase_pace := -1.0) -> bool:
	drill.reset_drill()
	drill.player.position.x = -20.0
	drill.player.rotation.y = 0.24
	var motion := -drill.player.basis.z * pace
	drill.update_pass(DT, motion)
	hits.clear()
	press_x(true)
	drill.charge_started_usec -= roundi(hold * 1e6)
	drill.update_pass(DT, motion)
	var bar := drill.get_node("HUD/PowerBar") as ColorRect
	if not bar.visible or not drill.kick_arc.visible or (hold >= Drill.KICK_HOLD and bar.get_node("Fill").value < 0.999):
		push_error("Charge preview or full bar missing")
		return false
	press_x(false)
	var peak := 0.0
	var departed := false
	var secured := false
	for tick in 440:
		await physics_frame
		var travel := motion if keep_running or not departed else Vector3.ZERO
		if departed and chase_pace >= 0.0: travel = motion.normalized() * chase_pace
		drill.player.position += travel * DT
		drill.update_pass(DT, travel)
		if drill.phase == Drill.Phase.KICK_CHASE:
			departed = true
			peak = maxf(peak, drill.ball.global_position.y)
		elif drill.phase == Drill.Phase.SECURE and not secured:
			secured = true
			for i in 2:
				var arm := drill.player.right_arm if i == 0 else drill.player.left_arm
				var palm := drill.player.joint_position(arm[2]).lerp(drill.player.joint_position(arm[3]), 0.73)
				var on_ball := drill.ball.to_local(drill.player.skeleton.to_global(palm))
				var side := 1 if i == 0 else -1
				var offset := drill.player.global_basis.inverse() * drill.ball.global_basis * on_ball
				if absf((on_ball / drill.ball.RADII).length() - 1.0) > 0.32 or offset.x * side < 0.055:
					push_error("Possession changed before both palms reached opposite sides of the ball")
					return false
		elif drill.phase == Drill.Phase.CARRY and departed:
			break
	var caught := departed and hits.is_empty() and drill.phase == Drill.Phase.CARRY
	print("hold %.2f, pace %.1f, apex %.2f m, caught %s, turf impacts %d" % [hold, pace, peak, caught, hits.size()])
	var expected_phase := Drill.Phase.CARRY if keep_running else Drill.Phase.KICK_CHASE
	if caught != keep_running or secured != keep_running or drill.phase != expected_phase or not departed:
		return false
	if not keep_running and (hits.is_empty() or hits.max() < 1.0):
		return false
	return absf(peak - lerpf(2.65, 15.7, clampf(inverse_lerp(0.14, Drill.KICK_HOLD, hold), 0.0, 1.0))) < 0.25
