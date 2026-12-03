extends "res://tests/field_locomotion.gd"

const GridFixture = preload("res://tests/grid_fixture.gd")

var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func replay() -> void:
	var game := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(game)
	game.set_physics_process(false)
	for match_play in [false, true]:
		if match_play: game.select_mode(game.tutorial.SEVENS)
		else: GridFixture.start(game, 3)
		if match_play:
			game.sevens.form_teams(game, 1, Vector3.ZERO)
			game.sevens.start_live(game)
		game.pad = PAD
		var mark := game.player.position
		var tackler := game.course.dummies[0]
		var cover := game.course.dummies[1]
		tackler.position = mark + Vector3.FORWARD * 0.8
		cover.position = mark + Vector3(4, 0, -6)
		cover.speed_x = 2.0
		var wing := game.supports.back() as Drill.SupportRun
		wing.runner.position = wing.line_position(mark) + Vector3.BACK * 3.0
		var original_lane := wing.lane_x
		var wing_start := wing.runner.position
		var cover_start := cover.position
		var manual := game.course.dummies.back() as Drill.Course.GateDefender
		var manual_start := manual.position
		if match_play:
			game.tutorial_defense.select_guard(manual)
			axis(JOY_AXIS_LEFT_X, 1.0)
		game.begin_tackle(Vector3.FORWARD * 4, tackler)
		var contact := game.tackle
		var initial_foot := cover.athlete.joint_position(cover.athlete.forefeet[0])
		var foot_travel := 0.0
		for frame in 32:
			await physics_frame
			var before := cover.position
			game._physics_process(DT)
			check(cover.athlete.last_motion.distance_to((cover.position - before) / DT) < 0.01, "Cover gait disagrees with movement")
			foot_travel = maxf(foot_travel, initial_foot.distance_to(cover.athlete.joint_position(cover.athlete.forefeet[0])))
		check(game.tackle == contact and contact.time > 0.4 and tackler.in_tackle, "Tackle lost its participants")
		check(foot_travel > 0.025, "Off-ball defender's feet stayed in their entry pose")
		check(cover.position.distance_to(cover_start) > 0.25, "Off-ball defender froze during %s tackle" % ("sevens" if match_play else "practice"))
		check(wing.runner.position.distance_to(wing_start) > 0.25 and is_equal_approx(wing.lane_x, original_lane), "Off-ball support lost its run or channel")
		if match_play:
			check(manual.position.x > manual_start.x + 0.5, "Free selected defender ignored steering during tackle")
			axis(JOY_AXIS_LEFT_X, 0.0)
	game.free()
	if not failed: print("PASS: off-ball cover, support channels and manual steering during practice and sevens tackles")
	quit(1 if failed else 0)
