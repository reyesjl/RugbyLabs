extends "res://tests/field_locomotion.gd"

const Lineout = preload("res://tutorials/tutorial_lineout.gd")
const CHAPTER := 6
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

func press(key: int, pad_button: int, down: bool, controller: bool) -> void:
	var event: InputEvent
	if controller:
		var button := InputEventJoypadButton.new()
		button.device = PAD
		button.button_index = pad_button
		button.pressed = down
		event = button
	else:
		var stroke := InputEventKey.new()
		stroke.physical_keycode = key
		stroke.pressed = down
		event = stroke
	game._input(event)
	game._unhandled_input(event)

func attempt(target: int, pod: int, frames_after_call: int, controller: bool) -> void:
	press(Lineout.THROW_KEYS[target], Lineout.THROW_BUTTONS[target], true, controller)
	await frames(12)
	if pod >= 0:
		press(Lineout.CALL_KEYS[pod], Lineout.CALL_BUTTONS[pod], true, controller)
		await frames(frames_after_call)
	press(Lineout.THROW_KEYS[target], Lineout.THROW_BUTTONS[target], false, controller)
	for i in 160:
		await frames(1)
		if game.tutorial.finished or game.tutorial.retry_delay > 0.0: break

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process_unhandled_input(false)
	game.menu.progress = ConfigFile.new()
	game.menu.progress_file = "user://rugbylabs-lineout-test.cfg"
	game.pad = PAD
	for target in 3:
		game.select_mode(CHAPTER)
		var formation := game.course.get_node_or_null("Lineout")
		check(formation != null and formation.get_child_count() == 14, "Missing two line-out ranks")
		check(game.player.position.x < -game.Pitch.HALF_WIDTH, "Thrower should start in touch")
		await frames(190)
		await attempt(target, target, 25, target == 1)
		check(game.tutorial.finished, "Front, middle and back must each complete the lesson")
	game.select_mode(CHAPTER)
	await frames(190)
	await attempt(1, -1, 0, false)
	check(game.tutorial.retry_delay > 0.0, "A throw without a jumper counted")
	await frames(270)
	check(game.tutorial.retries_left == 4 and game.course.get_node("Lineout").get_child_count() == 14, "Retry lost the formation or allowance")
	await attempt(2, 0, 25, false)
	check(game.tutorial.retry_delay > 0.0, "Wrong receiver counted")
	await frames(270)
	await attempt(0, 0, 90, true)
	check(game.tutorial.retry_delay > 0.0 and not game.tutorial.finished, "Late release counted")
	if not failed: print("Line-Outs passed all three lengths, controller and keyboard, unmatched/late calls, retries and setup")
	quit(1 if failed else 0)
