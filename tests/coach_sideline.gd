extends "res://tests/field_locomotion.gd"

class Probe extends Drill.Course.Sideline:
	var events: Array[Event] = []
	func comment(event: Event) -> void:
		events.append(event)

var failed := false
func check(ok: bool, msg: String) -> void:
	if not ok:
		failed = true
		push_error(msg)

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.select_mode(game.tutorial.FREEPLAY)
	game.set_physics_process(false)
	var course := game.course
	var coach := course.coach
	var voice := course.sideline
	var probe := Probe.new()
	probe.position = voice.position
	coach.add_child(probe)
	course.sideline = probe
	probe.panel = game.practice_coach
	var feet := coach.global_position
	game.player.position = coach.to_global(Vector3(2, 0, 3))
	for tick in 30:
		game._physics_process(DT)
		await process_frame
	check(course.coach_look.glance.x > 0.1, "Coach should turn toward the nearby player")
	var look := course.coach_look
	check(look.leg_tracks.size() == 6, "Both legs should have turning footsteps")
	game.player.position = coach.to_global(Vector3(0.3, 0, -3))
	var largest_step := 0.0
	for tick in 180:
		var before := coach.rotation.y
		game._physics_process(DT)
		largest_step = maxf(largest_step, absf(angle_difference(before, coach.rotation.y)))
		await process_frame
	var bearing := coach.to_local(game.player.position)
	check(absf(atan2(bearing.x, bearing.z)) < deg_to_rad(6), "Coach should finish facing a player who approaches from behind")
	check(largest_step <= look.TURN_SPEED * DT + 0.0001, "Body turn should be speed limited")
	var animator: AnimationPlayer = coach.get_node("AnimationPlayer")
	check(coach.global_position.is_equal_approx(feet) and animator.current_animation == &"Coach/Stand", "The coach should turn in place over the playing idle")
	var settled := coach.rotation.y
	game.player.position = coach.to_global(Vector3(0.3, 0, 3))
	for tick in 20: game._physics_process(DT)
	check(is_equal_approx(settled, coach.rotation.y), "Small changes in direction should only move the gaze")
	game.player.position = coach.to_global(Vector3(-2, 0, 0))
	game.practice_coach.show()
	for tick in 100: game._physics_process(DT)
	game.practice_coach.hide()
	check(coach.to_local(game.player.position).z > 1.95, "Coach should finish turning even when Talk opens")
	game.ball.release(Vector3.ZERO, 0)
	game.ball.position = coach.to_global(Vector3(-2, 2.5, 3))
	game.phase = game.Phase.KICK_CHASE
	game._physics_process(DT)
	check(course.coach_look.target.is_equal_approx(game.ball.position), "Nearby loose ball should attract the coach's gaze")
	game.rearm()
	probe.reset_observations()
	probe.events.clear()
	for tick in 1700: probe.observe_runner(DT, feet + Vector3.BACK * 2, 0)
	check(probe.events.count(probe.Event.STOP) == 1 and probe.events.count(probe.Event.IDLE) == 1, "Stop and rare idle opportunities must not repeat every frame")
	for tick in 15: probe.observe_runner(DT, feet + Vector3.RIGHT * 2, 7.2)
	check(probe.events.count(probe.Event.SPRINT) == 1, "Sprint past should fire only once per pass")
	probe.observe_runner(DT, feet + Vector3.RIGHT * 12, 2)
	for tick in 261:
		var offset := (Vector3.RIGHT * 3).rotated(Vector3.UP, TAU * tick / 120.0)
		probe.observe_runner(DT, feet + offset, 4)
	check(probe.events.count(probe.Event.LAPS) == 1, "Two consecutive laps should give one opportunity")
	probe.events.clear()
	# Start a real shot through the coach collider and follow actual physics contacts.
	game.ball.position = probe.global_position + Vector3.BACK * 1.6
	game.ball.release(Vector3.FORWARD * 12 + Vector3.UP, 0)
	game.kick_kind = Drill.Runner.Kick.CHIP
	game.assign_kick_chase(feet)
	game.phase = game.Phase.KICK_CHASE
	for tick in 30:
		await physics_frame
		probe.observe_ball(DT, game.ball)
	check(probe.events.count(probe.Event.HIT) == 1 and not probe.events.has(probe.Event.MISS), "A kick hitting the coach should beat the near-miss reaction")
	var eye := probe.global_position
	for kind in [Drill.Runner.Kick.PUNT, Drill.Runner.Kick.GRUBBER, Drill.Runner.Kick.DROP_GOAL]:
		probe.kicked(kind, eye, 12)
	probe.kicked(Drill.Runner.Kick.CHIP, eye, 6.5)
	probe.kicked(Drill.Runner.Kick.CHIP, eye + Vector3.RIGHT * 12, 11)
	probe.kicked(Drill.Runner.Kick.CHIP, eye, 11, true)
	check(not probe.events.has(probe.Event.HIGH_CHIP), "Height, kick type, proximity and exchange priority should gate the high-chip lines")
	probe.kicked(Drill.Runner.Kick.CHIP, eye + Vector3(-2, 0.5, 0), 11)
	game.ball.position = eye + Vector3(2, 0.5, 0)
	game.ball.landed = false
	probe.observe_ball(DT, game.ball)
	check(probe.events.count(probe.Event.HIGH_CHIP) == 1 and probe.events.count(probe.Event.MISS) == 1, "High X kick and near-head flyby")
	game.ball.position = feet + Vector3(0.8, 0.12, 0)
	game.ball.landed = true
	game.ball.linear_velocity = Vector3.ZERO
	for tick in 35: probe.observe_ball(DT, game.ball)
	probe.kicked(Drill.Runner.Kick.GRUBBER, feet, 0)
	check(probe.events.count(probe.Event.STRAY) == 1, "A settled stray should count on the following kick")
	for kind in [Drill.Runner.Kick.CHIP, Drill.Runner.Kick.GRUBBER]:
		game.phase = game.Phase.KICK_CHASE
		game.kick_kind = kind
		game.released_by = game.player
		game.secure_ball()
	check(probe.events.count(probe.Event.CHIP) == 1 and probe.events.count(probe.Event.GRUBBER) == 1, "Own kick regathers")
	game.last_ball_at = Vector3(0, 5, -49)
	game.ball.position = Vector3(0, 5, -51)
	game.ball.landed = false
	game.judge_drop_goal()
	check(probe.events.has(probe.Event.GOAL), "Successful Freeplay drop goal")
	# Exercise the real randomized voice and its per-event deck.
	var high_chips := {}
	for i in 45:
		voice.cooldown = 0
		voice.stop()
		voice.comment(voice.Event.HIGH_CHIP)
		if voice.playing: high_chips[voice.stream] = true
	check(high_chips.size() == 2, "Both high-chip recordings should be playable")
	# Run wide clockwise laps while the coach is already speaking. A small
	# overshoot on the first lap should still be part of that circuit.
	voice.reset_observations()
	voice.narrate(voice.INVITE)
	for tick in 1061:
		var radius := 16.2 if tick >= 240 and tick < 250 else 12.0
		var offset := (Vector3.RIGHT * radius).rotated(Vector3.UP, -TAU * tick / 530.0)
		voice.observe_runner(DT, feet + offset, 8.5)
		if tick == 530:
			check(voice.narration.is_empty(), "One lap should stay quiet")
	check(voice.narration == [voice.LINES[voice.Event.LAPS][0]], "Two wide laps should queue the cone line exactly once even when the coach is busy")
	voice.stop()
	voice.pump_narration()
	check(voice.playing and voice.stream == voice.LINES[voice.Event.LAPS][0], "The cone line should play when the voice becomes available")
	game.free()
	if not failed: print("Freeplay coach gaze, sideline events, two-lap voice, physical kick hit and high-chip rotation passed.")
	quit(1 if failed else 0)
