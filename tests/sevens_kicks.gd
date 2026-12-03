extends SceneTree

const GridFixture = preload("res://tests/grid_fixture.gd")

const Drill = preload("res://gameplay/drill.gd")
const Kicks = preload("res://gameplay/sevens/sevens_kicks.gd")
const DT := 1.0 / 60.0
var game: Drill
var kicks := Kicks.new()
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true

func result() -> StringName:
	for i in 900:
		await physics_frame
		var decision := kicks.tick(game, DT)
		if decision != &"": return decision
	return &"timeout"

func run() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	GridFixture.start(game, 0)
	game.set_physics_process(false)
	game.pad = 5
	for x in [0.0, 3.5, -2.0]:
		game.player.position = Vector3(x, 0, 18)
		game.player.rotation.y = 0
		kicks.start_restart(game)
		var bounced := false
		var airborne := false
		var caught := false
		for i in 600:
			await physics_frame
			bounced = bounced or (kicks.stage == Kicks.Stage.RESTART_DROP and game.ball.landed)
			var decision := kicks.tick(game, DT)
			airborne = airborne or kicks.stage == Kicks.Stage.RESTART_AIR
			if decision != &"":
				caught = decision == &"received" and game.ball.freeze and game.player.position.z >= 10.0
				break
		check(bounced and airborne and caught, "Kick-off must bounce, clear 10m, and reach the receiver's hands: %s %s" % [kicks.stage, game.ball.position])

	for mark_x in [0.0, 30.0, -32.0]:
		kicks.start_conversion(game, false, mark_x)
		check(is_equal_approx(game.player.position.x, mark_x), "Conversion was not in line with the try")
		var down := InputEventKey.new()
		down.physical_keycode = KEY_F
		down.pressed = true
		kicks.input_event(game, down)
		game.charge_started_usec -= roundi(0.25 * game.drop_sweep_period() * 1e6)
		down.pressed = false
		kicks.input_event(game, down)
		var decision := await result()
		check(decision == &"converted", "Centred human conversion at %s: %s" % [mark_x, decision])
		check(kicks.tick(game, DT) == &"", "Conversion was awarded twice")

	kicks.start_conversion(game, true, 0)
	check(await result() == &"converted", "CPU missed a straightforward conversion")
	kicks.start_conversion(game, false, 0)
	var late: StringName
	for i in 1802:
		late = kicks.tick(game, DT)
		if late != &"": break
	check(late == &"missed" and game.phase == game.Phase.CARRY, "Timed-out kicker never relinquished possession")
	if not failed: print("PASS: three live 10m restarts, in-line drop conversions, CPU kick and 30s limit")
	quit(1 if failed else 0)
