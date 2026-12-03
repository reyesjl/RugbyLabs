extends "res://tests/field_locomotion.gd"

const Kicking = preload("res://tutorials/tutorial_kicking.gd")
var game: Drill
var failed := false

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true

func ticks(count: int) -> void:
	for i in count:
		await physics_frame
		game._physics_process(DT)

func key(which: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = which
	event.pressed = down
	game._unhandled_input(event)

func choose(caption: String) -> void:
	for button: Button in game.menu.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text == caption.to_upper():
			button.pressed.emit()
			return
	check(false, "Missing menu option " + caption)

func punt_for_touch() -> void:
	choose("Game Modes")
	choose("Tutorial")
	choose("Kicking")
	choose("Start Lesson")
	await ticks(310)
	var activity: Kicking = game.tutorial.activity
	check(activity.stage == Kicking.Stage.PASS and game.support != null, "Fly-half missing")
	key(KEY_V, true)
	await ticks(1)
	key(KEY_V, false)
	check(not game.tutorial.feedback.is_empty(), "Kicking from the ruck should require a pass first")
	await ticks(386)
	check(game.tutorial.retries_left == 4, "Failed punt did not debit one retry")
	key(KEY_E, true)
	game.charge_started_usec -= 385000
	key(KEY_E, false)
	await ticks(63)
	check(activity.stage == Kicking.Stage.PUNT and game.phase == Drill.Phase.CARRY, "Real pass did not reach the fly-half")
	key(KEY_V, true)
	axis(JOY_AXIS_LEFT_X, 0.707)
	axis(JOY_AXIS_LEFT_Y, -0.707)
	await ticks(28)
	game.charge_started_usec -= 820000
	key(KEY_V, false)
	await ticks(12)
	axis(JOY_AXIS_LEFT_X, 0.0)
	axis(JOY_AXIS_LEFT_Y, 0.0)
	for i in 180:
		if activity.punt_live: game.tutorial.time_left = DT * 0.5
		await ticks(1)
		if game.tutorial.finished or not game.tutorial.feedback.is_empty(): break
	check(game.tutorial.finished, "Full diagonal punt failed to find the red zone: %s, ball at %s" % [game.tutorial.feedback, game.ball.position])

func kick_goals() -> void:
	game.select_mode(Kicking.GOAL_KICKING)
	await ticks(70)
	var activity: Kicking = game.tutorial.activity
	check(activity.stage == Kicking.Stage.AIM and game.ball.freeze, "Place kick must start from the tee")
	key(KEY_V, true)
	key(KEY_V, false)
	await ticks(86)
	check(not game.tutorial.feedback.is_empty(), "Missing input let power run indefinitely")
	await ticks(139)
	# First kick straight ahead from ten metres left, so the ball must miss.
	for should_score in [false, true]:
		if should_score:
			axis(JOY_AXIS_LEFT_X, 1.0)
			await ticks(42)
			axis(JOY_AXIS_LEFT_X, 0.0)
		for wait_ticks in [57, 36, 0]:
			var press := InputEventJoypadButton.new()
			press.device = PAD
			press.button_index = JOY_BUTTON_A
			press.pressed = true
			game._unhandled_input(press)
			press.pressed = false
			game._unhandled_input(press)
			await ticks(wait_ticks)
		check(activity.stage == Kicking.Stage.APPROACH, "The third press did not start the run-up")
		for i in 210:
			await ticks(1)
			if game.tutorial.finished or not game.tutorial.feedback.is_empty(): break
		check(game.tutorial.finished == should_score, "Place kick result did not match aim: %s, ball at %s" % [game.tutorial.feedback, game.ball.position])
		if not should_score:
			check(not game.tutorial.feedback.is_empty(), "No coaching on wide kick")
			await ticks(139)

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	game.menu.progress_file = "user://temporary-kicking-lesson-test.cfg"
	root.add_child(game)
	game.set_physics_process(false)
	game.pad = PAD
	await punt_for_touch()
	await kick_goals()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.menu.progress_file))
	if not failed: print("PASS: kicking lesson pass, punt to touch, retry, placed goal, wide miss and both input bindings")
	quit(1 if failed else 0)
