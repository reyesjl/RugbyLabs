extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const DT := 1.0 / 60.0
var game: Drill

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	game.enter_pitch()
	game.set_physics_process(false)
	var passed := true
	for pace in [4.2, Runner.MAX_SPEED]:
		for hold in [0.07, 0.82]:
			if not await chase(pace, hold):
				passed = false
	# Weight a kick at jogging pace and accelerate onto the next bounce.
	var caught_in_stride := false
	for hold in [0.19, 0.20, 0.21, 0.23]:
		if not await chase(4.2, hold, Runner.MAX_SPEED):
			passed = false
		elif game.ball.position.y >= 1.15 and game.scoop_side == 0:
			caught_in_stride = true
	if not caught_in_stride:
		push_error("The chaser never received a rising or descending grubber at hand height")
		passed = false
	# Let the last boot or ball sound finish before closing the audio mixer.
	await create_timer(0.45).timeout
	quit(0 if passed else 1)

func chase(pace: float, hold: float, chase_pace := 0.0) -> bool:
	game.reset_drill()
	game.player.position = Vector3(-20, 0, 18)
	var motion := Vector3.FORWARD * pace
	game.update_pass(DT, motion)
	game.kick_input(true, -1, Runner.Kick.GRUBBER)
	game.charge_started_usec -= roundi(hold * 1e6)
	game.kick_input(false, -1, Runner.Kick.GRUBBER)
	for tick in 30:
		await physics_frame
		game.move_on_pitch(motion * DT)
		game.update_pass(DT, motion)
		if game.phase == Drill.Phase.KICK_CHASE:
			break
	if game.phase != Drill.Phase.KICK_CHASE:
		push_error("Grubber never left the boot")
		return false
	var lead := 0.0
	for tick in 450:
		await physics_frame
		if chase_pace > 0.0:
			pace = move_toward(pace, chase_pace, DT * 6.0)
			motion = Vector3.FORWARD * pace
		# Keep running through contact. Once the kick is away, follow any sideways hop.
		if tick > 30:
			var target := (game.ball.position - game.player.position).slide(Vector3.UP)
			motion = target.limit_length(pace * DT) / DT
			if motion.length() > 0.01:
				game.player.rotation.y = atan2(-motion.x, -motion.z)
		game.move_on_pitch(motion * DT)
		lead = maxf(lead, game.player.position.z - game.ball.position.z)
		game.update_pass(DT, motion)
		if game.phase == Drill.Phase.SECURE:
			var elapsed := (tick + 1) * DT
			print("Grubber at %.1f m/s, hold %.2f s: recovered at %.2f m after %.2f s, peak lead %.2f m" % [pace, hold, game.ball.position.y, elapsed, lead])
			return elapsed >= 0.35 and lead >= 1.1
	push_error("Runner could not chase down a loose grubber")
	return false
