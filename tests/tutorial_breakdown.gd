extends "res://tests/field_locomotion.gd"

const Breakdown = preload("res://tutorials/tutorial_breakdown.gd")
var game: Drill
var failed := false

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true

func frames(count: int) -> void:
	for i in count:
		await physics_frame
		game._physics_process(DT)

func key(code: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	game._unhandled_input(event)

func tap(code: Key) -> void:
	key(code)
	key(code, false)

func button(index: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = index
	for down: bool in [true, false]:
		event.pressed = down
		game._unhandled_input(event)

func trigger(index: JoyAxis) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = PAD
	event.axis = index
	for value: float in [1.0, 0.0]:
		event.axis_value = value
		game._unhandled_input(event)

func open(chapter: int) -> void:
	game.select_mode(chapter)
	await frames(ceili(game.tutorial.intro_left / DT) + 3)

func wait_for(stage: Breakdown.Stage, limit := 200) -> void:
	var activity: Breakdown = game.tutorial.activity
	for i in limit:
		if activity.stage == stage or game.tutorial.retry_delay > 0.0: break
		await frames(1)
	check(activity.stage == stage, "Expected stage %s, got %s (%s)" % [Breakdown.Stage.keys()[stage], activity.stage, game.tutorial.feedback])

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	game.menu.progress_file = "user://temporary-rugbylabs-breakdown-test.cfg"
	root.add_child(game)
	game.set_physics_process(false)
	game.pad = PAD
	await open(Breakdown.RUCK)
	tap(KEY_E)
	tap(KEY_T)
	tap(KEY_T)
	await frames(80)
	check(game.tutorial.activity.joined == 2 and game.tutorial.activity.stage == Breakdown.Stage.BIND, "Two binders must not win the ball")
	key(KEY_G)
	tap(KEY_T)
	await wait_for(Breakdown.Stage.RELEASE)
	await frames(20)
	key(KEY_G, false)
	await wait_for(Breakdown.Stage.PASS)
	check(game.tutorial.time_left > 4.8, "Disposal did not start a fresh five-second window")
	await frames(24)
	var breakdown: Breakdown = game.tutorial.activity
	check(game.ball.position.is_equal_approx(breakdown.ground_at), "Scrum-half lifted the ball before the pass input")
	tap(KEY_Z)
	await frames(25)
	check(game.ball.position.is_equal_approx(breakdown.ground_at), "Ball moved before the deck pickup")
	await frames(4)
	var palms := game.player.to_global(breakdown.palm_center(game.player))
	check(palms.y < 0.30 and palms.distance_to(game.ball.position) < 0.12, "Passer missed the ball on the ground")
	await wait_for(Breakdown.Stage.FLIGHT)
	check(game.ball.linear_velocity.x < 0 and game.ball.position.y > 0.45, "Deck pass missed its left release")
	await frames(45)
	check(game.tutorial.finished, "Close forward did not receive the ruck pass: %s" % game.tutorial.feedback)
	await open(Breakdown.RUCK)
	button(JOY_BUTTON_A)
	button(JOY_BUTTON_A)
	button(JOY_BUTTON_A)
	await wait_for(Breakdown.Stage.PASS)
	trigger(JOY_AXIS_TRIGGER_RIGHT)
	await frames(85)
	check(game.tutorial.finished, "Right back did not catch the ruck pass")
	await open(Breakdown.SCRUMS)
	var activity: Breakdown = game.tutorial.activity
	check(activity.pack.get_child_count() == 16, "Missing scrum forwards")
	button(JOY_BUTTON_A)
	button(JOY_BUTTON_B)
	check(game.tutorial.retry_delay > 0.0, "Early hook unexpectedly succeeded")
	await frames(560)
	check(game.tutorial.retries_left == 4, "Scrum retry did not restore the feed")
	button(JOY_BUTTON_A)
	await frames(28)
	button(JOY_BUTTON_B)
	axis(JOY_AXIS_LEFT_Y, -1.0)
	await wait_for(Breakdown.Stage.PASS)
	axis(JOY_AXIS_LEFT_Y, 0)
	trigger(JOY_AXIS_TRIGGER_LEFT)
	check(game.tutorial.retry_delay > 0.0, "Scrum accepted pass away from the backs")
	await frames(560)
	tap(KEY_T)
	await frames(28)
	tap(KEY_F)
	axis(JOY_AXIS_LEFT_Y, -1.0)
	await wait_for(Breakdown.Stage.PASS)
	axis(JOY_AXIS_LEFT_Y, 0)
	tap(KEY_E)
	await frames(90)
	check(game.tutorial.finished, "Scrum feed, hook, drive and pass right failed: %s" % game.tutorial.feedback)
	var scrum_ground := game.course
	game.select_mode(game.tutorial.FREEPLAY)
	check(game.ball.freeze and not scrum_ground.is_inside_tree() and game.course.dummies.is_empty(), "Set-piece props survived mode exit")
	game.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://temporary-rugbylabs-breakdown-test.cfg"))
	await create_timer(0.4).timeout
	if not failed: print("Ruck bind, optional delayed release, forwards/backs disposal and scrum feed, hook, drive, pass, retries passed")
	quit(1 if failed else 0)
