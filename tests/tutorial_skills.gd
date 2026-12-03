extends "res://tests/field_locomotion.gd"

var game: Drill
var failed := false

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true

func tick() -> void:
	await physics_frame
	game._physics_process(DT)

func choose(caption: String) -> void:
	for control: Button in game.menu.find_children("*", "Button", true, false):
		if control.is_visible_in_tree() and control.text == caption.to_upper():
			control.pressed.emit()
			return
	check(false, "Missing menu option " + caption)

func button(which: JoyButton) -> void:
	var action := InputEventJoypadButton.new()
	action.device = PAD
	action.button_index = which
	action.pressed = true
	game._unhandled_input(action)

func pass_trigger(side: int, down: bool) -> void:
	var action := InputEventJoypadMotion.new()
	action.device = PAD
	action.axis = JOY_AXIS_TRIGGER_RIGHT if side > 0 else JOY_AXIS_TRIGGER_LEFT
	action.axis_value = 0.9 if down else 0.1
	game._unhandled_input(action)

func check_chase_down(dive: bool) -> void:
	game.restart_attempt()
	for i in 40: await tick()
	button(JOY_BUTTON_LEFT_SHOULDER)
	var guard := game.tutorial_defense.selected
	var launched := false
	for i in 500:
		var gap := game.player.position - guard.position
		var aim := Vector2.ZERO
		if game.player.position.z >= 3.2:
			aim = Vector2(gap.x, gap.z + 0.6).normalized()
		axis(JOY_AXIS_LEFT_X, aim.x)
		axis(JOY_AXIS_LEFT_Y, aim.y)
		if dive and not launched and aim != Vector2.ZERO and gap.length() < 1.6:
			button(JOY_BUTTON_A)
			launched = true
		await tick()
		if game.tackle or game.tutorial.retry_delay > 0.0: break
	check(game.tackle != null and game.tackle.finish == Drill.FrontTackle.Finish.CHASE, "A rear approach missed the chase tackle")
	check((guard.dive_time >= 0.0) == dive and game.player.position.z > 4.0, "Chase-down ended before the defender could close")
	axis(JOY_AXIS_LEFT_X, 0.0)
	axis(JOY_AXIS_LEFT_Y, 0.0)

func check_sideline_chase() -> void:
	var lesson := game.tutorial
	check(lesson.tackle_round == lesson.TackleRound.SIDELINE and not lesson.finished, "Dive did not advance to the sideline chase")
	for attempt in 3:
		for i in 40: await tick()
		var guard := game.tutorial_defense.selected
		var taps := 0
		var contacted := false
		var retries := lesson.retries_left
		for i in 620:
			var gap := game.player.position - guard.position
			var lead := clampf(gap.length() / 7.4, 0.10, 3.0)
			var aim := Vector2(gap.x, gap.z + lesson.SIDELINE_PACE * lead).normalized()
			axis(JOY_AXIS_LEFT_X, aim.x)
			axis(JOY_AXIS_LEFT_Y, aim.y)
			var tap := attempt == 2 and gap.length() < 3.0 and taps < 6
			axis(JOY_AXIS_TRIGGER_LEFT, 1.0 if attempt == 0 or tap else 0.0)
			if tap: taps += 1
			await tick()
			if game.tackle: contacted = true
			if lesson.finished or lesson.retry_delay > 0.0: break
		axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		axis(JOY_AXIS_LEFT_X, 0.0)
		axis(JOY_AXIS_LEFT_Y, 0.0)
		if attempt == 2:
			check(contacted and taps == 6 and lesson.finished, "A brief late jockey and tackle must complete the chase")
			break
		check(contacted == (attempt == 1) and not lesson.finished, "Holding jockey throughout or tackling without jockey incorrectly cleared the chase")
		for i in 95:
			await tick()
			if lesson.retries_left < retries: break
		check(lesson.retries_left == retries - 1 and lesson.tackle_round == lesson.TackleRound.SIDELINE, "Retry did not restore the sideline scenario")

func replay() -> void:
	game = preload("res://gameplay/drill.tscn").instantiate()
	game.menu.progress_file = "user://temporary-rugbylabs-skills-test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.menu.progress_file))
	root.add_child(game)
	game.set_physics_process(false)
	game.pad = PAD
	choose("Game Modes")
	choose("Tutorial")
	choose("Tackling")
	choose("Start Lesson")
	await check_chase_down(false)
	await check_chase_down(true)
	game.restart_attempt()
	for stage in 2:
		for i in 40: await tick()
		check(game.tutorial.tackle_round == stage, "Tackling stage failed to advance")
		button(JOY_BUTTON_LEFT_SHOULDER)
		check(game.tutorial_defense.selected == game.course.dummies[1], "LB did not select the near defender")
		var defender := game.tutorial_defense.selected
		game.update_camera(1.0)
		game._process(DT)
		var marker: Polygon2D = game.get_node("HUD/PlayerMarker")
		var camera: Camera3D = game.get_node("Camera")
		var head := defender.athlete.skeleton.to_global(defender.athlete.joint_position(defender.athlete.head))
		var expected := camera.unproject_position(head + Vector3.UP * 0.24) + Vector2.UP * 5.0
		check(marker.visible and marker.position.distance_to(expected) < 1.0, "Triangle did not switch to the tutorial defender's head")
		axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		axis(JOY_AXIS_LEFT_X, 1.0)
		for i in 24: await tick()
		var facing := -defender.athlete.basis.z
		var toward := defender.position.direction_to(game.player.position)
		check(facing.dot(toward) > 0.98 and defender.speed_x > 3.8 and defender.speed_x <= defender.SHUFFLE_SPEED + 0.01, "Jockey lost the carrier while strafing")
		if stage == 1:
			button(JOY_BUTTON_A)
			check(defender.dive_line.dot(facing) > 0.99, "Strafing launched the dive sideways")
			axis(JOY_AXIS_TRIGGER_LEFT, 0)
			axis(JOY_AXIS_LEFT_X, 0)
			for i in 320:
				await tick()
				if game.tutorial.retries_left < 3: break
			check(game.tutorial.tackle_round == game.tutorial.TackleRound.DIVE and game.tutorial.retries_left == 2 and not game.tutorial.switched, "Missed dive did not restart the dive stage")
			for i in 40: await tick()
			button(JOY_BUTTON_LEFT_SHOULDER)
		else:
			axis(JOY_AXIS_LEFT_X, 0.0)
			axis(JOY_AXIS_LEFT_Y, 1.0)
			for i in 20: await tick()
			check(defender.speed_z > 3.8 and (-defender.athlete.basis.z).dot(defender.position.direction_to(game.player.position)) > 0.98, "Backpedal turned away from the carrier")
			axis(JOY_AXIS_LEFT_Y, 0.0)
			axis(JOY_AXIS_LEFT_X, 1.0)
			axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
			for i in 36: await tick()
			check((-defender.athlete.basis.z).dot(Vector3.RIGHT) > 0.9 and defender.speed_x > defender.SHUFFLE_SPEED, "Releasing jockey failed to restore running and turning")
		axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		var dived := false
		for i in 180:
			var gap := game.player.position - game.tutorial_defense.selected.position
			var aim := Vector2(gap.x, gap.z).normalized()
			if stage == 0:
				# Slide into the running lane and let the carrier meet a set defender.
				aim = Vector2(clampf(gap.x, -1.0, 1.0), 0.0)
			axis(JOY_AXIS_LEFT_X, aim.x)
			axis(JOY_AXIS_LEFT_Y, aim.y)
			if stage == 1 and not dived and gap.length() <= 2.45:
				button(JOY_BUTTON_A)
				dived = true
			await tick()
			if game.tackle or game.tutorial.retry_delay > 0.0: break
		check(game.tackle != null, "User could not complete tackle stage %d" % stage)
		if not game.tackle: break
		check((game.tackle.finish == game.FrontTackle.Finish.DIVE) == (stage == 1), "Wrong tackle take for lesson stage")
		axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		axis(JOY_AXIS_LEFT_X, 0.0)
		axis(JOY_AXIS_LEFT_Y, 0.0)
		for i in 320:
			await tick()
			if not game.tackle: break
	await check_sideline_chase()
	check(game.tutorial.finished, "Tackle lesson did not finish")
	for i in 200: await tick()
	choose("Next Lesson")
	choose("Start Lesson")
	check(game.tutorial.chapter == game.tutorial.PASSING, "Next Lesson opened the wrong tutorial")
	for i in 40: await tick()
	pass_trigger(1, true)
	pass_trigger(1, false)
	for i in 200:
		await tick()
		if game.tutorial.retries_left == 0: break
	check(game.tutorial.retries_left == 0 and game.tutorial.passes == 0, "Dropped pass was counted as a catch")
	for i in 40: await tick()
	for n in 10:
		if n == 9:
			for i in 150: await tick() # Let the original passer get back behind the ball.
		var side := 1 if n < 4 or n == 8 else -1
		pass_trigger(side, true)
		game.charge_started_usec -= 510000 if n >= 8 else 350000
		pass_trigger(side, false)
		for i in 120:
			await tick()
			if game.tutorial.finished or game.tutorial.retry_delay > 0 or game.phase == game.Phase.CARRY: break
		check(game.tutorial.passes == n + 1, "Passing lesson missed catch %d (%s)" % [n+1, game.tutorial.feedback])
		if game.tutorial.passes != n + 1: break
	check(game.tutorial.finished, "Passing lesson did not finish")
	for i in 220: await tick()
	check(game.menu.visible and game.menu.page == game.menu.Page.COMPLETE, "Passing lesson did not return to results")
	var saved := ConfigFile.new()
	check(saved.load(game.menu.progress_file) == OK and saved.get_value("tutorial", "tackling", false) and saved.get_value("tutorial", "short_passing", false), "Lesson progress was lost")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.menu.progress_file))
	game.free()
	await create_timer(0.5).timeout
	if not failed: print("Tackling, player switch, manual dive, short and skip passes and lesson results passed")
	quit(1 if failed else 0)
