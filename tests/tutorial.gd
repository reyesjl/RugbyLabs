extends "res://tests/field_locomotion.gd"

var failed := false

func check(value: bool, message: String) -> void:
	if not value:
		failed = true
		push_error(message)

func choose(menu: Control, caption: String) -> void:
	for button in menu.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text.nocasecmp_to(caption) == 0:
			button.pressed.emit()
			return
	check(false, "Missing menu option " + caption)

func pad_button(which: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = PAD
		event.button_index = which
		event.pressed = down
		root.push_input(event, true)

func keyboard_button(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event, true)

func check_reaction_rotation(game: Drill) -> void:
	var coach := preload("res://practice/coach/practice_coach.gd").new()
	game.add_child(coach)
	seed(3188)
	var greetings_seen := {}
	var previous_greeting: AudioStream
	for visit in coach.ANY_VISIT.size() * 2:
		coach.greet(false, false)
		var greeting := coach.voice.stream
		check(coach.line.text == coach.ANY_VISIT[greeting], "Greeting caption should match the recording")
		check(greeting != previous_greeting and not greetings_seen.has(greeting), "Any-visit greetings should rotate without repeats")
		greetings_seen[greeting] = true
		previous_greeting = greeting
		if greetings_seen.size() == coach.ANY_VISIT.size(): greetings_seen.clear()
	var recent: AudioStream
	var heard := []
	var count := 0
	var last_rep_spoke := false
	for rep in 150:
		coach.voice.stop() # Simulate the previous clip finishing between reps.
		coach.begin_rep()
		coach.react(coach.Reaction.TACKLED)
		check(not (last_rep_spoke and coach.commented), "The next rep after a quip should stay quiet")
		last_rep_spoke = coach.commented
		if not coach.commented: continue
		var clip := coach.voice.stream
		check(clip != recent and not heard.has(clip), "Tackle lines should rotate without repeats")
		recent = clip
		heard.append(clip)
		count += 1
		if heard.size() == coach.REPLIES[coach.Reaction.TACKLED].size(): heard.clear()
		coach.react(coach.Reaction.CHANNEL)
		check(coach.voice.stream == clip, "Only one quip should play in a rep")
	check(count >= 8 and count < 75, "Expected varied feedback and silent reps")
	for no_pass: bool in [true, false]:
		var failures_heard := {}
		for rep in 100:
			coach.voice.stop()
			coach.begin_rep()
			coach.failed_drill(1, coach.TackleRead.NO_PASS if no_pass else coach.TackleRead.OTHER)
			if coach.commented: failures_heard[coach.voice.stream] = true
		var group := coach.Reaction.DRAW_AND_PASS_NO_PASS if no_pass else coach.Reaction.DRAW_AND_PASS_FAILURE
		var allowed: Array = coach.REPLIES[group]
		check(failures_heard.size() == (2 if no_pass else 1) and failures_heard.has_all(allowed), "2v1 feedback should match whether the carrier was tackled without passing")
		coach.voice.stop()
		coach.begin_rep()
		coach.quiet_rep = false
		coach.failed_drill(2, coach.TackleRead.NO_PASS if no_pass else coach.TackleRead.EARLY_PASS)
		var overlap_group := coach.Reaction.WORK_THE_OVERLAP_NO_PASS if no_pass else coach.Reaction.WORK_THE_OVERLAP_FAILURE
		check(coach.heard_events.size() == 1 and coach.heard_events.has(overlap_group), "3v2 should offer feedback for the correct pass decision")
	for event in [coach.Reaction.TRY, coach.Reaction.SKILL_TRY, coach.Reaction.STEP_TRY, coach.Reaction.TRUCK_TRY, coach.Reaction.FEND_TRY]:
		var eligible: Array = coach.REPLIES[coach.Reaction.TRY].duplicate()
		if event != coach.Reaction.TRY: eligible.append_array(coach.REPLIES[coach.Reaction.SKILL_TRY])
		if event not in [coach.Reaction.TRY, coach.Reaction.SKILL_TRY]: eligible.append_array(coach.REPLIES[event])
		var heard_tries := {}
		for rep in 240:
			coach.voice.stop()
			coach.begin_rep()
			coach.react(event)
			if coach.commented: heard_tries[coach.voice.stream] = true
		check(heard_tries.size() == eligible.size() and heard_tries.has_all(eligible), "Scoring praise should draw only from all applicable lines")
	coach.voice.stop()
	coach.free()

func check_practice_ground(game: Drill) -> void:
	var course := game.course
	var idle: AnimationPlayer = course.coach.get_node("AnimationPlayer")
	check(game.player.athlete_scene.resource_path == "res://assets/womens_winger.glb", "The selected winger should start Freeplay")
	var body: MeshInstance3D = game.player.skeleton.get_node("Carrier")
	check(body.get_surface_override_material(Drill.Runner.KitSurface.SHIRT) == Drill.Runner.PRACTICE_KIT, "The winger should wear the practice strip")
	check(game.practice_coach.speaker.text == "Coach Tama", "Freeplay dialogue must name its active coach")
	check(course.coach_whistle.get_parent() == course.coach and course.coach_whistle.stream == null, "The coach should carry a silent positional whistle into Freeplay")
	check(idle.current_animation == &"Coach/Stand" and idle.get_animation(&"Coach/Stand").loop_mode == Animation.LOOP_LINEAR, "Coach needs the looping Rugby 08 standing take")
	check(course.freeplay and course.get_child_count() == 1 and course.dummies.is_empty() and game.supports.is_empty(), "Freeplay must contain only the coach and carrier on the pitch")
	check(is_equal_approx(game.player.position.z + game.Pitch.HALF_LENGTH, 20.0), "Player should start 20 m out")
	game._process(DT)
	check(game.coach_prompt.visible and not game.coach_prompt.in_range, "Distant coach should only show the speech bubble")
	keyboard_button(KEY_ENTER)
	check(not game.in_menu(), "Coach accepted interaction from outside talking range")
	game.player.position = course.coach.position + Vector3.BACK * 1.5
	game._process(DT)
	check(game.coach_prompt.in_range and game.coach_prompt.glyph == game.coach_prompt.Prompts.ENTER and not game.in_menu(), "Approach must reveal the keyboard prompt without opening dialogue")
	keyboard_button(KEY_ENTER)
	check(game.practice_coach.visible, "Enter did not open the conversation")
	keyboard_button(KEY_ESCAPE)
	check(not game.in_menu(), "Could not leave the conversation")
	pad_button(JOY_BUTTON_LEFT_STICK)
	choose(game.practice_coach, "I’ll keep warming up")
	game._process(DT)
	check(game.coach_prompt.in_range and game.coach_prompt.glyph == game.coach_prompt.Prompts.ACCEPT, "Controller prompt did not follow the last input")
	pad_button(JOY_BUTTON_A)
	check(game.practice_coach.visible and game.phase == game.Phase.CARRY, "A should talk instead of kicking within reach")
	pad_button(JOY_BUTTON_B)
	check(not game.in_menu() and course == game.course and not course.line_practice, "Ending dialogue started a drill or moved the player")
	game.restart_mode()
	check(game.player.position == course.FREEPLAY_START and game.course == course, "Restart should return to the Freeplay start on this field")
	game._process(DT)
	check(not game.coach_prompt.in_range, "Talk prompt stayed visible outside range")

	axis(JOY_AXIS_LEFT_X, 1)
	for tick in 240: game._physics_process(DT)
	axis(JOY_AXIS_LEFT_X, 0)
	check(course.warmup_metres >= course.WARMUP_GREETING_METRES, "Running in Freeplay should qualify as warming up")
	game.player.position = course.coach.position + Vector3.BACK * 1.5
	keyboard_button(KEY_ENTER)
	check(game.practice_coach.voice.stream == game.practice_coach.WARM_GREETING and game.practice_coach.line.text == "Warm enough? I am. Been watching you.", "Coach should notice the warm-up on the next visit")
	keyboard_button(KEY_ESCAPE)

func check_coach_duel(game: Drill) -> void:
	var course := game.course
	game.player.position = course.coach.position + Vector3.BACK * 1.5
	pad_button(JOY_BUTTON_A)
	var dialogue := game.practice_coach
	check(dialogue.primary.has_focus() and dialogue.ANY_VISIT.has(dialogue.voice.stream), "Coach should greet the runner before briefing a drill")
	var opening := dialogue.line.text
	pad_button(JOY_BUTTON_A)
	check(dialogue.page == dialogue.Page.DRILLS and dialogue.drills.get_child_count() == 4, "Asking for drills should show the playable list")
	check(dialogue.line.text == dialogue.drills.get_child(0).accessibility_description and not dialogue.line.text.is_empty() and course.duel == course.Duel.OFF, "Previewing the drill should show its description and leave the pitch alone")
	pad_button(JOY_BUTTON_B)
	check(dialogue.primary.has_focus() and dialogue.page == dialogue.Page.GREETING and dialogue.line.text == opening, "Back should return to the same greeting")
	keyboard_button(KEY_ENTER)
	check(dialogue.drills.get_child(0).has_focus() and dialogue.accept_icon.texture == dialogue.Prompts.ENTER, "Keyboard should focus the drill and show the Enter prompt")
	pad_button(JOY_BUTTON_A)
	check(not game.in_menu() and course.duel == course.Duel.READY, "Controller did not start the drill")
	if course.defender == null: return
	check(dialogue.voice.stream == dialogue.DUEL_BRIEFING, "Selecting 1 v 1 should play the yellow-poles briefing")
	var animator := course.coach.get_node("AnimationPlayer") as AnimationPlayer
	check(animator.current_animation == &"Gesture/Point", "Coach should point at the gate on confirmation")
	var guard := course.defender
	check(guard.athlete.athlete_scene.resource_path in course.PracticeLineup.MODELS, "The 1 v 1 defender needs a practice appearance")
	var home := guard.position
	check(course.dummies.size() == 1 and game.supports.is_empty() and home.is_equal_approx(Vector3(0, 0, -45)), "Defender should start centrally, five metres from the try line")
	check(course.cones.is_empty() and course.poles.size() == 6, "The channel should have six yellow poles")
	for z: int in [-30, -40, -50]:
		check(course.pole_starts.has(Vector3(-4, 0, z)) and course.pole_starts.has(Vector3(4, 0, z)), "Both channel edges need a pole at z = %d" % z)
	check(course.outside_duel(Vector3(6, 0, -49.9)) and not course.outside_duel(Vector3(6, 0, -50)), "The full goal area should open at the try line")
	check(course.outside_duel(Vector3(0, 0, -game.Pitch.DEAD_BALL)) and course.outside_duel(Vector3(game.Pitch.HALF_WIDTH, 0, -55)), "Touch-in-goal and the dead-ball line should remain out")
	var back_edge := game.mode_start() + Vector3.BACK * 6.0
	check(not course.outside_duel(back_edge) and course.outside_duel(back_edge + Vector3.BACK * 0.1), "Coach grid should allow six metres behind the starting runner")
	var notice: PanelContainer = game.get_node("HUD/CourseProgress/Card")
	game._process(game.COURSE_NOTICE_HOLD + game.COURSE_NOTICE_FADE * 0.5)
	check(notice.visible and notice.modulate.a < 1.0 and notice.modulate.a > 0.0, "Drill instruction should fade after four seconds")
	game._process(game.COURSE_NOTICE_FADE)
	check(not notice.visible, "Drill instruction should clear after fading")
	for tick in 40: game._physics_process(DT)
	check(guard.position == home and course.duel == course.Duel.READY, "Defender moved before the gate")
	game.player.position = course.DUEL_GATE + Vector3(-2, 0, -1)
	for tick in 20: game._physics_process(DT)
	check(course.duel == course.Duel.LIVE and guard.position.x < home.x, "Defender did not track the runner")
	check(notice.visible and notice.modulate.a == 1.0, "Crossing the gate should show the new instruction")
	game.player.position = home + Vector3(-2.5, 0, -2)
	for tick in 4: game._physics_process(DT)
	check(guard.chasing, "Beaten defender did not turn and pursue")
	game.player.position.x = course.DUEL_GATE.x + course.DUEL_HALF_WIDTH + 0.1
	dialogue.voice.seek(1.0)
	game._physics_process(DT)
	check(game.practice_coach.visible and game.practice_coach.line.text == "Out of the channel", "Missing touch result")
	check(course.coach_whistle.stream == game.START_WHISTLE and course.coach_whistle.playing, "Ending the rep should blow the short whistle from the coach")
	choose(dialogue, "Choose another drill")
	check(dialogue.page == dialogue.Page.DRILLS and dialogue.last_drill.has_focus(), "Drill picker should remember the completed rep")
	keyboard_button(KEY_ESCAPE)
	check(dialogue.choose_another.has_focus() and dialogue.line.text == "Out of the channel", "Backing out should restore result and focus")
	choose(dialogue, "Run it again")
	check(dialogue.voice.playing and dialogue.voice.stream == dialogue.DUEL_BRIEFING and dialogue.voice.get_playback_position() >= 0.9, "Going out and retrying must let the original briefing continue")
	check(not notice.visible, "Retry should keep the opening instruction dismissed")
	check(not course.coach_whistle.playing, "An immediate retry should clear the previous whistle")
	check(game.course == course and course.defender == guard and course.duel == course.Duel.READY and guard.position == home, "Retry must reuse the pitch and restore the defender")
	game.player.position = course.DUEL_GATE + Vector3.FORWARD
	game._physics_process(DT)
	check(not notice.visible, "Crossing the gate again should keep the scoring instruction dismissed")
	game.ball.release(Vector3.ZERO, 0)
	game.ball.position.x = course.DUEL_GATE.x - course.DUEL_HALF_WIDTH - 1
	game._physics_process(DT)
	check(game.practice_coach.visible and game.practice_coach.line.text == "Out of the channel", "Loose ball outside lane did not end rep")
	dialogue.voice.stop()
	choose(game.practice_coach, "Run it again")
	check(not dialogue.voice.playing, "A finished briefing should stay finished on retry")
	axis(JOY_AXIS_LEFT_Y, -1)
	for tick in 500:
		game._physics_process(DT)
		if game.practice_coach.visible: break
	axis(JOY_AXIS_LEFT_Y, 0)
	check(game.practice_coach.visible and game.practice_coach.line.text == "Tackled", "Straight run into defender did not resolve a tackle")
	choose(game.practice_coach, "Run it again")
	for win_back: bool in [false, true]:
		game.player.position = home + Vector3.BACK * 6
		game._physics_process(DT)
		game.kick_input(true, -1, Drill.Runner.Kick.GRUBBER)
		game.charge_started_usec -= 450000
		game.kick_input(false, -1, Drill.Runner.Kick.GRUBBER)
		for tick in 240:
			await physics_frame
			game._physics_process(DT)
			if game.phase == game.Phase.DEFENDER_GATHER or game.in_menu(): break
		check(game.phase == game.Phase.DEFENDER_GATHER and not game.in_menu(), "A secured kick should start a live chase")
		if game.phase != game.Phase.DEFENDER_GATHER: return
		var caught := guard.position
		var chase_start := game.player.position
		for tick in 50:
			if win_back:
				var toward := (guard.position - game.player.position).normalized()
				axis(JOY_AXIS_LEFT_X, toward.x)
				axis(JOY_AXIS_LEFT_Y, toward.z)
			game._physics_process(DT)
			if game.tackle: break
		axis(JOY_AXIS_LEFT_X, 0)
		axis(JOY_AXIS_LEFT_Y, 0)
		check(guard.position.distance_to(caught) > 0.05 and not game.in_menu(), "Defender should carry the ball during the recovery window")
		if win_back:
			check(game.player.position.distance_to(chase_start) > 0.1 and game.tackle != null, "A runner chasing the return should make a tackle")
			for tick in 400:
				game._physics_process(DT)
				if game.phase == game.Phase.CARRY or game.in_menu(): break
			check(game.in_menu() and dialogue.line.text == "Defender tackled", "Tackling the defender after a turnover should finish the rep")
		else:
			game.open_menu()
			var paused := game.phase_time
			for tick in 30: game._physics_process(DT)
			check(game.phase_time == paused, "Pausing must preserve the recovery window")
			game.enter_pitch()
			for tick in 160:
				game._physics_process(DT)
				if game.in_menu(): break
			check(game.phase_time >= 3.0 and dialogue.visible and dialogue.line.text == "Defender recovered the ball", "Uncontested possession should resolve after three seconds")
			choose(dialogue, "Run it again")
	check(game.duel_try_reaction == dialogue.Reaction.TRY, "A change of possession should clear earlier skill credit")
	for fend: bool in [true, false]:
		game.start_duel()
		game.player.position = course.DUEL_GATE + Vector3.FORWARD
		game._physics_process(DT)
		if fend:
			guard.fend_at(guard.chest.global_position, Vector3.FORWARD, 5.0, 80.0, game.player)
		else:
			guard.bump_at(game.player, Vector3.FORWARD * 5.0, guard.chest.global_position, 1)
		var expected := dialogue.Reaction.FEND_TRY if fend else dialogue.Reaction.TRUCK_TRY
		check(game.duel_try_reaction == expected, "A successful counter should credit the matching try reaction")
	game.start_duel()
	game._physics_process(DT)
	check(game.duel_try_reaction == dialogue.Reaction.TRY, "Retry should clear the prior move")
	game.player.position = Vector3(course.DUEL_GATE.x, 0, -51)
	game._physics_process(DT)
	check(not game.in_menu() and not game.try_scored, "Crossing the line alone awarded a try")
	game.player.position = Vector3(7, 0, -52)
	game.velocity = Vector3.FORWARD * 5
	game.try_input(true, -1)
	for tick in 320:
		await physics_frame
		game._physics_process(DT)
		if game.practice_coach.visible: break
	check(game.diving and game.ball.position.z < -53 and game.practice_coach.visible and game.practice_coach.line.text == "Try scored", "A dive grounded wide and beyond the old back cones should win the rep")
	check(dialogue.heard_events.has(dialogue.Reaction.TRY), "Grounding the ball should offer the coach one try reaction")
	keyboard_button(KEY_ESCAPE)
	check(game.course == course and course.duel == course.Duel.OFF and course.get_child_count() == 1 and course.dummies.is_empty(), "Leaving drill should restore the original Freeplay pitch")
	check(game.phase == game.Phase.CARRY and game.player.position == course.FREEPLAY_START, "Leaving drill should return the ball to the Freeplay carrier")

	game.player.position = course.coach.position + Vector3.BACK * 1.5
	keyboard_button(KEY_ENTER)
	check(dialogue.voice.stream == dialogue.DRILL_GREETING and dialogue.line.text == "Another one? Go on, then.", "Returning to the coach after a drill should get the post-drill greeting")
	choose(dialogue, "Show me the drills")
	for count: int in [1, 2, 6]:
		var title: String = {1: "2 v 1 · Draw and pass", 2: "3 v 2 · Work the overlap", 6: "7 v 5 · Find the space"}[count]
		var failure: int = {1: dialogue.Reaction.DRAW_AND_PASS_FAILURE, 2: dialogue.Reaction.WORK_THE_OVERLAP_FAILURE, 6: dialogue.Reaction.FIND_THE_SPACE_FAILURE}[count]
		var defenders := mini(count, 5)
		choose(dialogue, title)
		var briefing: AudioStream = {1: dialogue.DRAW_AND_PASS_BRIEFING, 2: dialogue.WORK_THE_OVERLAP_BRIEFING, 6: dialogue.FIND_THE_SPACE_BRIEFING}[count]
		check(dialogue.voice.playing and dialogue.voice.stream == briefing, "Wrong coach briefing for " + title)
		check(game.supports.size() == count and course.dummies.size() == defenders and course.poles.size() == 6, "Wrong players or poles for " + title)
		check(course.duel == course.Duel.READY, "Overload should wait for the carrier at the gate")
		var starters := {}
		seed(70253 + count)
		for rep in 48:
			var slot := course.duel_carrier_slot
			var first_slot := 2 if count == 6 else 0
			var last_slot := first_slot + 2 if count > 1 else 0
			check(slot >= first_slot and slot <= last_slot, "Starter outside allowed channels in " + title)
			check(game.player == course.duel_attackers[slot] and game.phase == game.Phase.CARRY, "Wrong player has the opening ball in " + title)
			check(is_equal_approx(game.player.position.x, course.DUEL_GATE.x + (slot - count * 0.5) * course.CHANNEL_WIDTH), "Wrong starting position in " + title)
			starters[game.player] = true
			if starters.size() == last_slot - first_slot + 1: break
			game.restart_mode()
		check(starters.size() == (3 if count > 1 else 1), "Eligible attackers did not all start in " + title)
		game.restart_mode()
		check(game.supports.size() == count and course.dummies.size() == defenders, "Restart changed the selected overload")
		var start_x := game.player.position.x
		var left_count := 0
		for member in game.supports:
			if member.runner.position.x < start_x: left_count += 1
		check(left_count == course.duel_carrier_slot, "Support runners started on the wrong sides in " + title)
		game.player.position.z = course.DUEL_GATE.z - 0.5
		game._physics_process(DT)
		check(course.duel == course.Duel.LIVE, "Crossing the gate should start the overload")
		check(notice.visible and notice.get_node("Caption").text == course.DUEL_CUES[count], "Missing on-field coaching cue for " + title)
		if count == 2:
			var support_positions := {}
			for member in game.supports:
				support_positions[member.runner] = member.runner.position
				member.runner.position = game.player.position + Vector3(3.0 * (1 if support_positions.size() == 1 else -1), 0, 2)
			check(game.missed_pass_at_contact(), "Both legal 3v2 outlets should enable the no-pass quip")
			game.supports[0].runner.position.z = game.player.position.z - 2.0
			check(not game.missed_pass_at_contact(), "An offside support runner should rule out the 3v2 no-pass quip")
			for runner in support_positions: runner.position = support_positions[runner]
		var targets: Array[Drill.Runner] = []
		var seen := {}
		for defender in course.dummies:
			var path := defender.athlete.athlete_scene.resource_path
			check(path in course.PracticeLineup.MODELS, "Unexpected defender model")
			seen[path] = true
		for member in game.supports:
			var path := member.runner.athlete_scene.resource_path
			if member.runner != game.starting_player:
				check(path in course.PracticeLineup.MODELS, "Unexpected support model")
				seen[path] = true
			targets.append(member.runner)
		if game.player != game.starting_player: seen[game.player.athlete_scene.resource_path] = true
		check(seen.size() == mini(count + defenders, course.PracticeLineup.MODELS.size()), "Lineup repeated a player before using all available appearances")
		var lineup := course.practice_lineup
		var side := -1 if count == 2 and left_count > 0 else 1
		var attackers := course.duel_attackers.duplicate()
		var receivers := targets.duplicate()
		if side < 0: receivers.reverse()
		for receiver in receivers:
			if (receiver.position.x - start_x) * side <= 0: continue
			game.pass_input(side, true, -1)
			game.charge_started_usec -= 200000
			game.pass_input(side, false, -1)
			for tick in 130:
				await physics_frame
				game._physics_process(DT)
				if game.phase == game.Phase.CARRY and game.player == receiver: break
			check(game.phase == game.Phase.CARRY and game.player == receiver, "The pass did not reach the next channel in " + title)
		if count == 1:
			check(game.duel_pass_released, "A released 2v1 pass must count even after control changes")
			game.player.position.x = course.duel_half_width + 0.5
			game._physics_process(DT)
			check(dialogue.visible and dialogue.line.text == "Out of the channel", "The widened channel should still have touch")
		else:
			game.player.position.z = -game.Pitch.HALF_LENGTH - 1.0
			game.try_input(true, -1)
			for tick in 320:
				await physics_frame
				game._physics_process(DT)
				if dialogue.visible: break
			check(dialogue.visible and dialogue.line.text == "Try scored", "The outside receiver should be able to ground the ball")
			check(not dialogue.heard_events.has(failure), "Scoring offered failure feedback for " + title)
		choose(dialogue, "Run it again")
		check(not game.duel_pass_released, "Retry should clear the prior rep's pass")
		check(game.player == attackers[course.duel_carrier_slot], "Retry should give the ball to the selected channel after a pass")
		check(course.practice_lineup == lineup, "Retry should keep the practice lineup")
		for member in game.supports: check(member.runner in attackers and member.runner != game.player, "Retry replaced a runner or duplicated the carrier")
		check(course.duel == course.Duel.READY and game.supports.size() == count and game.player.position.is_equal_approx(game.mode_start()), "Retry should restore the selected overload in the new starting channel")
		dialogue.quiet_rep = false
		game.player.position.x = course.duel_half_width + 0.5
		game._physics_process(DT)
		check(dialogue.heard_events.has(failure) == (count != 2) and not dialogue.heard_events.has(dialogue.Reaction.CHANNEL), "Touch should never be diagnosed as an early 3v2 pass: " + title)
		if count == 2:
			choose(dialogue, "Run it again")
			check_overlap_slide(game)
		if count == 6: check_seven_on_five_reads(game)
		if count != 6: choose(dialogue, "Choose another drill")
		else: choose(dialogue, "Back to Freeplay")
	check(course.open_freeplay() and game.supports.is_empty() and course.dummies.is_empty() and course.poles.is_empty(), "Leaving the overload should clear the practice pitch")

func check_overlap_slide(game: Drill) -> void:
	var course := game.course
	var coach := game.practice_coach
	game.player.position.z = course.DUEL_GATE.z - 1.0
	game._physics_process(DT)
	var point := course.defense.pressure
	var other := course.dummies[1] if point == course.dummies[0] else course.dummies[0]
	var passer := game.player
	point.position = passer.position + Vector3.FORWARD
	game.overlap_pass.watch_release(point, passer, Vector3.ZERO)
	check(not game.overlap_pass.point, "A pass that fixed the defender must not earn the early-pass line")
	point.position = passer.position + Vector3.FORWARD * 4.0
	var side := signi(roundi(game.supports[0].runner.position.x - passer.position.x))
	game.begin_pass(side, -1)
	game.release_pass(0.22)
	game.launch()
	check(game.overlap_pass.point == point, "Opening pass should remember the unfixed point defender")
	game.support = game.supports[0]
	game.change_control()
	game.secure_ball()
	var receiver := game.player
	check(not game.overlap_pass.slid_onto(point, receiver), "Receiver running into a stationary defender is not a slide")
	point.position.x += 1.5 * side
	check(not game.overlap_pass.slid_onto(other, receiver), "The receiver's own marker must not earn the early-pass line")
	check(game.overlap_pass.slid_onto(point, receiver), "Original defender sliding across on either side should count")
	game.overlap_pass.time_left = 0.0
	check(not game.overlap_pass.slid_onto(point, receiver), "An eventual chase tackle should not count")
	game.overlap_pass.time_left = 0.5
	point.position = receiver.position + Vector3.FORWARD * 0.5
	coach.quiet_rep = false
	game.begin_tackle(Vector3.FORWARD, point)
	for tick in 480:
		game._physics_process(DT)
		if coach.visible: break
	check(coach.visible and coach.heard_events.has(coach.Reaction.WORK_THE_OVERLAP_FAILURE), "A confirmed slide tackle should offer Tama's early-pass line")

func check_seven_on_five_reads(game: Drill) -> void:
	var guards := game.course.dummies
	var at := Vector3(4, 0, -43)
	var read := game.SevenOnFiveRead.new()
	for i in guards.size(): guards[i].position = at + Vector3(i - 2, 0, -1)
	for i in game.supports.size(): game.supports[i].runner.position = at + Vector3(-5 - i, 0, 2)
	check(read.tackle_read(at, guards, game.supports) == game.PracticeCoach.TackleRead.CROWD, "Crowded 7v5 contact with spare runners wide should get the crowd line")
	for mate in game.supports: mate.runner.position = at
	check(read.tackle_read(at, guards, game.supports) == game.PracticeCoach.TackleRead.OTHER, "Crowded contact alone does not prove an overlap")
	for mate in game.supports: mate.runner.position = at + Vector3(-6, 0, 2)
	for x: float in [4.0, 0.0, 4.0]: read.observe(DT, x, guards)
	check(read.tackle_read(at, guards, game.supports) == game.PracticeCoach.TackleRead.BACK_IN_TRAFFIC, "Coming back into the bunch with space opposite should get the traffic line")
	for side: int in [-1, 1]:
		read = game.SevenOnFiveRead.new()
		read.released(at, side, guards)
		var middle := at + Vector3.RIGHT * 5 * side
		read.caught(middle)
		check(not read.drifting(middle, guards), "One pass is insufficient for a drifting line")
		read.released(middle, side, guards)
		var outside := middle + Vector3.RIGHT * 5 * side
		read.caught(outside)
		for i in 4: guards[i].position.x += side
		check(not read.drifting(outside, guards), "Four drifting defenders do not make a five-man drift")
		guards[4].position.x += side
		check(read.tackle_read(outside, guards, game.supports) == game.PracticeCoach.TackleRead.DRIFT, "Two passes tracking all five defenders should get the drift line")
		read.observe(read.RECENT_PLAY + DT, outside.x, guards)
		check(not read.drifting(outside, guards), "Drift feedback should expire after play moves on")

func check_slideshow(menu: Control) -> void:
	var slides = menu.get_node("Wallpaper")
	check(slides.texture == preload("res://assets/menu/ireland_scrum.webp"), "Menu did not open on the Irish scrum")
	for cycle in 3:
		var seen := {}
		for i in slides.PHOTOS.size():
			var before: Texture2D = slides.texture
			check(not seen.has(before), "Photo repeated in the same shuffle")
			seen[before] = true
			slides._process(slides.HOLD_SECONDS + 0.5 * slides.FADE_SECONDS)
			check(is_equal_approx(slides.incoming.self_modulate.a, 0.5), "Missing photo crossfade")
			menu.open_modes()
			menu.home()
			check(slides.texture == before, "Changing page interrupted the slideshow")
			slides._process(0.5 * slides.FADE_SECONDS)
			check(slides.texture != before, "Slideshow repeated adjacent photos")

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	var model_fixture := "user://tutorial-model-%d.cfg" % OS.get_process_id()
	game.menu.appearance.settings_path = model_fixture
	game.menu.progress_file = "user://temporary-rugbylabs-test-lesson.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.menu.progress_file))
	# This replay drives a pitch-relative route regardless of the local player's saved camera.
	game.camera_settings.settings_path = "user://pitch-replay-%d.cfg" % OS.get_process_id()
	root.add_child(game)
	game.set_physics_process(false)
	var menu: Control = game.menu
	var lesson := game.tutorial
	check(menu.visible and menu.get_node("%Play").disabled and menu.get_node("%Modes").has_focus(), "Home should focus Game Modes while Play Now is disabled")
	# Exercise a two-song shuffle cycle regardless of the current release playlist.
	var test_music = menu.get_node("Soundtrack")
	test_music.tracks.assign(["res://assets/audio/coach/duel_briefing.mp3", "res://assets/audio/coach/idle_tea.mp3"])
	test_music.restart_playlist()
	check(menu.get_node("%Quit").is_visible_in_tree() and menu.get_node("MenuMusic").playing, "Missing exit or soundtrack")
	var navigation: AudioStreamPlayer = menu.get_node("NavigationTone")
	check(not navigation.playing, "The default highlight played a navigation tone on startup")
	check_slideshow(menu)
	game.pad = PAD
	var music: AudioStreamPlayer = menu.get_node("MenuMusic")
	var soundtrack = menu.get_node("Soundtrack")
	var first_song := music.stream
	var first_title: String = soundtrack.title.text
	pad_button(JOY_BUTTON_RIGHT_SHOULDER)
	var second_song := music.stream
	var second_title: String = soundtrack.title.text
	check(second_song != first_song and second_title != first_title, "Next track failed to update the audio and title")
	pad_button(JOY_BUTTON_RIGHT_STICK)
	pad_button(JOY_BUTTON_LEFT_SHOULDER)
	check(music.stream == first_song and music.stream_paused, "Previous track did not preserve pause")
	game.enter_pitch()
	game.open_menu()
	check(music.stream_paused, "Returning to the menu overrode manual pause")
	var play_key := InputEventKey.new()
	play_key.keycode = KEY_P
	play_key.pressed = true
	root.push_input(play_key, true)
	check(not music.stream_paused and soundtrack.toggle.text == "Pause" and soundtrack.toggle.icon == preload("res://assets/tutorial/keyboard_p.svg"), "Keyboard play did not resume the track")
	music.seek(music.stream.get_length() - 0.2)
	var deadline := Time.get_ticks_msec() + 2000
	while music.stream == first_song and Time.get_ticks_msec() < deadline:
		await process_frame
	check(music.stream == second_song and soundtrack.title.text == second_title, "Playlist did not advance in shuffle order")
	soundtrack.next.pressed.emit()
	check(music.stream == first_song, "Playlist did not wrap to the first song")
	menu.started = false
	menu.home(menu.get_node("%Modes"))
	pad_button(JOY_BUTTON_A)
	check(menu.page == menu.Page.MODES, "A did not open the focused menu option")
	check(menu.get_node("%BackHints").is_visible_in_tree() and menu.get_node("%BackIcon").texture == menu.Prompts.BACK, "Submenu must show the controller Back binding")
	await process_frame
	await process_frame
	pad_button(JOY_BUTTON_DPAD_DOWN)
	check(navigation.playing, "Changing the menu highlight did not play the navigation tone")
	check(menu.get_node("%Tutorial").has_focus(), "D-pad did not move focus to Tutorial, focused: " + str(root.gui_get_focus_owner()))
	pad_button(JOY_BUTTON_B)
	check(menu.page == menu.Page.HOME, "B did not return to the home menu")
	check(not menu.get_node("%BackHints").is_visible_in_tree(), "Title must only advertise actions that work")
	choose(menu, "Settings")
	choose(menu, "Female")
	menu.go_back()
	choose(menu, "Game Modes")
	choose(menu, "Practice")
	check(menu.page == menu.Page.PRACTICE and menu.visible, "Practice should open its submenu")
	var choices: Array[Node] = menu.get_node("%LessonList").get_children()
	check(choices.size() == 2 and choices[0].text == "FREEPLAY" and choices[0].has_focus(), "Freeplay should be the focused practice option")
	check(choices[1].text == "SCENARIOS" and choices[1].disabled and choices[1].focus_mode == Control.FOCUS_NONE, "Scenarios should be visible and unavailable")
	choose(menu, "Freeplay")
	check_practice_ground(game)
	await check_coach_duel(game)
	check_reaction_rotation(game)
	game.open_menu()
	check(not menu.get_node("%Modes").is_visible_in_tree() and menu.get_node("%ExitMode").is_visible_in_tree(), "Pause must offer exit to the main menu")
	menu.open_tutorial()
	check(menu.get_node("%LessonList").get_child_count() == lesson.NAMES.size(), "Tutorial selection does not match the playable lessons")
	choose(menu, lesson.TITLE)
	choose(menu, "Start Lesson")
	game.pad = PAD
	check(not menu.visible and menu.get_node("MenuMusic").stream_paused, "Menu music continued into the lesson")
	check(game.player.position == lesson.SPAWN and game.supports.is_empty() and game.course.dummies.size() == 4, "Wrong lesson formation")
	for tick in 65: game._physics_process(DT)
	var kick := InputEventKey.new()
	kick.physical_keycode = KEY_X
	kick.pressed = true
	game._unhandled_input(kick)
	check(game.phase == Drill.Phase.CARRY, "Could kick during a movement lesson")
	game.open_menu()
	var saved_time := lesson.time_left
	for tick in 20: game._physics_process(DT)
	check(saved_time == lesson.time_left and not menu.get_node("MenuMusic").stream_paused, "Pause consumed tutorial time or muted menu")
	menu.go_back()
	for tick in 990: game._physics_process(DT)
	check(lesson.retries_left == lesson.MAX_RETRIES - 1 and lesson.time_left == lesson.TIME_LIMIT, "Timeout failed to retry the lesson")
	for tick in 65: game._physics_process(DT)
	# Run wide using ordinary stick input, then straighten past the inside defenders.
	axis(JOY_AXIS_LEFT_X, 0.78)
	axis(JOY_AXIS_LEFT_Y, -0.65)
	for tick in 135: game._physics_process(DT)
	axis(JOY_AXIS_LEFT_X, 0.0)
	axis(JOY_AXIS_LEFT_Y, -1.0)
	for tick in 500:
		game._physics_process(DT)
		if game.player.position.z < -51.2: break
	check(game.player.position.z < -51.2 and not lesson.finished, "Carrier failed to reach in-goal or completed without grounding")
	axis(JOY_AXIS_LEFT_Y, 0.0)
	var ground := InputEventJoypadButton.new()
	ground.device = PAD
	ground.button_index = JOY_BUTTON_A
	ground.pressed = true
	game._unhandled_input(ground)
	ground.pressed = false
	game._unhandled_input(ground)
	for tick in 320: game._physics_process(DT)
	check(menu.visible and menu.page == menu.Page.COMPLETE and menu.lesson_completed and lesson.finished, "Legal grounding did not complete lesson")
	check(FileAccess.file_exists(menu.progress_file), "Completion was not saved")
	menu.open_tutorial()
	check(menu.get_node("%LessonList").get_child(0).text == lesson.TITLE.to_upper(), "Completion should leave the lesson name clean")
	choose(menu, lesson.TITLE)
	check(menu.get_node("%BriefingText").accessibility_name.begins_with("Completed\n"), "Briefing lost the completion status")
	menu.go_back()
	choose(menu, "Replay Lesson")
	lesson.retries_left = 0
	lesson.intro_left = 0
	lesson.time_left = 0.01
	for tick in 100: game._physics_process(DT)
	check(menu.visible and menu.get_node("%PageHeading").text == "Out of attempts", "Missing retry option after final attempt")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(menu.progress_file))
	for voice in [menu.get_node("MenuMusic"), game.tutorial_audio, game.whistle_audio]:
		voice.stream_paused = false
		voice.stop()
	game.free()
	await create_timer(0.4).timeout
	if not failed: print("Menu, coach-led 1 v 1, 2 v 1 and 3 v 2, soundtrack, tutorial retry, sprint, grounding and replay passed.")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(model_fixture))
	quit(1 if failed else 0)
