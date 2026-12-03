extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const Pitch = preload("res://gameplay/field/pitch.gd")
var game: Drill
var pings := 0
var cone_hits := 0
var bag_hits := 0
var kicked_bag_hits := 0
var boot_cone_hits := 0
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true

func run() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	preload("res://tests/contact_course.gd").install(game)
	root.add_child(game)
	game.enter_pitch()
	game.set_physics_process(false)
	var cone := game.course.cones[0]
	var bag := game.course.bags[0]
	cone.struck.connect(func(_at: Vector3, _speed: float): cone_hits += 1)
	bag.struck.connect(func(_at: Vector3, _speed: float): bag_hits += 1)
	game.ball.frame_hit.connect(func(_at: Vector3, _speed: float): pings += 1)
	for tick in 45: await physics_frame
	check(bag_hits == 0 and cone_hits == 0, "Idle equipment made a sound")

	game.player.position = bag.position + Vector3.BACK * 0.60
	game.velocity = Vector3.FORWARD * 5.0
	game.move_on_pitch(Vector3.FORWARD * 0.30)
	check(bag_hits == 1, "Missing runner/bag thud")
	game.move_on_pitch(Vector3.FORWARD * 0.10)
	check(bag_hits == 1, "Continuous bag contact retriggered the thud")
	var still_bag := game.course.bags[1]
	still_bag.struck.connect(func(_at: Vector3, _speed: float): kicked_bag_hits += 1)
	await fire(still_bag.position + Vector3(0, 0.85, 0.9), Vector3.FORWARD * 12)
	check(kicked_bag_hits == 1, "Missing ball/bag thud")

	await fire(cone.position + Vector3(0, 0.19, 0.85), Vector3.FORWARD * 11)
	check(cone_hits > 0, "Missing ball/cone tap")
	var boot := game.boots[0]
	var kick_cone := game.course.cones[1]
	kick_cone.struck.connect(func(_at: Vector3, _speed: float): boot_cone_hits += 1)
	var start := kick_cone.position + Vector3(0, 0.15, 0.85)
	for tick in 15:
		boot.global_position = start + Vector3.FORWARD * tick * 0.09
		await physics_frame
	check(boot_cone_hits > 0, "Missing boot/cone tap")
	for end in [-1.0, 1.0]:
		var dz := float(end)
		var toward := Vector3(0, 0, dz) * 18.0
		var z := dz * (Pitch.HALF_LENGTH - 1.3)
		var prev := pings
		await fire(Vector3(Pitch.POST_X, 4.0, z), toward)
		check(pings == prev + 1, "Upright should ping once")
		await fire(Vector3(0, 2.96, z), toward)
		check(pings == prev + 2, "Crossbar should ping once")
		await fire(Vector3(Pitch.POST_X, 0.85, z), toward)
		await fire(Vector3(0, 4.0, z), toward)
		check(pings == prev + 2, "Padding or clear kick triggered a ping")
	check(game.pitch_audio.metal.stream == game.pitch_audio.POST, "Wrong goal frame sound")
	print("Equipment hits: bags ", bag_hits, ", ball/bag ", kicked_bag_hits, ", cones ", cone_hits + boot_cone_hits, ", metal ", pings)
	game.ball.carry()
	await create_timer(1.1).timeout
	quit(1 if failed else 0)

func fire(at: Vector3, travel: Vector3) -> void:
	game.ball.carry()
	game.ball.position = at
	await physics_frame
	game.ball.release(travel, 0.0)
	for tick in 15: await physics_frame
