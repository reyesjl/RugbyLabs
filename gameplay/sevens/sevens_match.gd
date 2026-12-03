extends RefCounted

const Pitch = preload("res://gameplay/field/pitch.gd")
const Guard = preload("res://gameplay/defense/gate_defender.gd")
const Support = preload("res://gameplay/attack/support_run.gd")
const HALF_SECONDS := 7.0 * 60.0
const NAMES := ["Reds", "Blues"]
enum Stage { RESTART, LIVE, STOPPAGE, CONVERSION, INTERVAL, FULL_TIME, TRY_FINISH }
var stage := Stage.RESTART
var attack := 0
var score := [0, 0]
var half := 1
var remaining := HALF_SECONDS
var elapsed := 0.0
var next_team := 0
var next_mark := Vector3.ZERO
var try_x := 0.0
var try_team := 0
var next_kickoff := false
var caption := ""
var kick_origin := Vector3.ZERO
var bounced_infield := false
var eligible_50_22 := false
var loose_time := 0.0
var organisation := preload("res://gameplay/sevens/sevens_open_play.gd").new()
var kicks := preload("res://gameplay/sevens/sevens_kicks.gd").new()

func start(game) -> void:
	# The away side kicks first. Open-play coordinates always put the
	# possessing team's attacking goal upscreen.
	kickoff(game, 0)

func kickoff(game, receiving: int) -> void:
	stage = Stage.RESTART
	form_teams(game, receiving, Vector3(0, 0, 18))
	for i in game.course.dummies.size():
		var guard = game.course.dummies[i]
		guard.home = Vector3((i - 3) * 7.0, 0, -0.5)
		guard.reset_gate()
	caption = "%s kick off to %s" % [NAMES[1 - receiving], NAMES[receiving]]
	kicks.start_restart(game)
	update_hud(game)

func form_teams(game, team: int, mark: Vector3) -> void:
	# Preserve reserves across restarts, even when a ragdolled guard is replaced.
	var ball_side: Array[float] = [game.player.stamina]
	var other_side: Array[float] = []
	for mate in game.supports: ball_side.append(mate.runner.stamina)
	for guard in game.course.dummies: other_side.append(guard.athlete.stamina)
	var swapped := attack != team
	attack = team
	# Face the other physical end on a turnover or after half-time.
	game.get_node("PracticeGround").rotation.y = PI if (team == 1) != (half == 2) else 0.0
	game.reset_drill(mark, false)
	Guard.dress(game.player, attack == 1)
	var carriers: Array[float] = other_side if swapped else ball_side
	var guards: Array[float] = ball_side if swapped else other_side
	game.player.stamina = carriers[0]
	# Reserve a channel for the ball, then stagger three runners on each
	# side where possible. Near touch, shift the whole group back infield.
	var left := clampf(mark.x - 3.0 * Support.WIDTH, -32.0, 32.0 - 6 * Support.WIDTH)
	var lane := clampi(roundi((mark.x - left) / Support.WIDTH), 0, 6)
	game.carrier_channel = left + Support.WIDTH * lane
	var slot := 0
	for i in 7:
		if i == lane: continue
		var member = game.supports[slot]
		member.reset(game.player, left + Support.WIDTH * i, Pitch.HALF_LENGTH + 6.0, Vector2(left, left + 6.0 * Support.WIDTH))
		member.runner.stamina = carriers[slot + 1]
		Guard.dress(member.runner, attack == 1)
		slot += 1
	for i in game.course.dummies.size():
		var guard = game.course.dummies[i]
		var line_centre := clampf(mark.x, -8, 8)
		guard.home = Vector3(line_centre + (i - 3) * 7.2, 0, maxf(-Pitch.HALF_LENGTH + 0.6, mark.z - 9.0 - (2.0 if i % 2 else 0.0)))
		guard.free_tracking = true
		guard.lateral_bounds = Vector2(-34, 34)
		guard.reset_gate()
		guard.athlete.stamina = guards[i]
		Guard.dress(guard.athlete, attack == 0)
	eligible_50_22 = mark.z > 0.0
	loose_time = 0.0
	game.track_carrier_colliders()
	game.update_stamina_meter()
	game.update_camera(1.0)

func start_live(game) -> void:
	stage = Stage.LIVE
	elapsed = 0.0
	game.get_node("HUD/Result").text = ""
	if attack == 1: organisation.reset(game)
	caption = ""
	update_hud(game)

func defending() -> bool:
	return attack == 1 and stage == Stage.LIVE

func input_event(game, event: InputEvent) -> bool:
	if event is InputEventKey and event.physical_keycode == KEY_C: return false
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_BACK: return false
	if stage == Stage.RESTART and kicks.stage == kicks.Stage.RESTART_AIR and game.ball.position.z >= 10.0:
		if attack == 0:
			if event is InputEventJoypadButton and event.device == game.pad and event.button_index == JOY_BUTTON_Y:
				game.play_y(event.pressed, game.pad)
			elif event is InputEventKey and not event.echo and event.physical_keycode == KEY_G:
				game.play_y(event.pressed, -1)
		return true
	if stage == Stage.CONVERSION: kicks.input_event(game, event)
	if stage != Stage.LIVE: return true
	if defending():
		organisation.input_event(game, event)
		return true
	# Practice recall and pitch reset are unavailable during competitive possession.
	if event is InputEventKey: return event.physical_keycode in [KEY_H, KEY_R]
	return event is InputEventJoypadButton and event.button_index == JOY_BUTTON_RIGHT_STICK

func note_kick(at: Vector3) -> void:
	kick_origin = at
	bounced_infield = false

func note_bounce(at: Vector3) -> void:
	if absf(at.x) < Pitch.HALF_WIDTH and absf(at.z) < Pitch.HALF_LENGTH:
		bounced_infield = true

func stoppage(game, message: String, team: int, mark: Vector3, restart := false) -> void:
	stage = Stage.STOPPAGE
	elapsed = 0.0
	caption = message
	next_team = team
	next_kickoff = restart
	# Turn the pitch around for the other team's attacking direction.
	next_mark = -mark if team != attack else mark
	next_mark.x = clampf(next_mark.x, -30.0, 30.0)
	next_mark.z = clampf(next_mark.z, -45.0, 45.0)
	next_mark.y = 0.0
	game.ball.carry()
	game.kick_arc.hide()
	game.landing_marker.hide()
	update_hud(game)

func after_tackle(game) -> void:
	# Resolve the breakdown from the first available support on each side.
	var mark: Vector3 = game.ball.position.slide(Vector3.UP)
	var help := INF
	var contest := INF
	for mate in game.supports:
		help = minf(help, mate.runner.position.distance_to(mark))
	for guard in game.course.dummies:
		if guard.available_to_track(): contest = minf(contest, guard.position.distance_to(mark))
	if contest + 1.5 < help:
		stoppage(game, "Turnover at the breakdown", 1 - attack, mark)
	else:
		# A tackle with available support leaves the ball live after the clock expires.
		form_teams(game, attack, Vector3(mark.x, 0, clampf(mark.z, -49, 49)))
		start_live(game)
		game.get_node("HUD/Result").text = "Ball recycled"

func drop_goal(game) -> void:
	if stage != Stage.LIVE: return
	score[attack] += 3
	stoppage(game, "%s drop goal  +3" % NAMES[attack], 1 - attack, Vector3.ZERO, true)

func try_awarded(game, at: Vector3, team := -1) -> void:
	if stage != Stage.LIVE: return
	try_team = attack if team < 0 else team
	score[try_team] += 5
	stage = Stage.TRY_FINISH
	elapsed = 0
	try_x = at.x
	caption = "%s try  +5" % NAMES[try_team]
	game.play_whistle(game.START_WHISTLE)
	update_hud(game)

func begin_conversion(game) -> void:
	if try_team != attack: form_teams(game, try_team, Vector3(try_x, 0, -30))
	stage = Stage.CONVERSION
	# Move the opposition back to their own 10 m line for the conversion.
	for guard in game.course.dummies:
		guard.home.z = -10.0
		guard.reset_gate()
	game.try_recovery = null
	game.tackle = null
	kicks.start_conversion(game, attack == 1, try_x)
	kicks.time_left -= elapsed
	update_hud(game)

func finish_half(game) -> void:
	game.play_whistle(game.FINISH_WHISTLE)
	if half == 2:
		stage = Stage.FULL_TIME
		game.open_menu()
		game.menu.match_result(score[0], score[1])
	else:
		stage = Stage.INTERVAL
		elapsed = 0.0
		caption = "Half-time   ·   Change ends"
		update_hud(game)

# Return true only while the ordinary ball-carrier simulation should advance.
func tick(game, dt: float) -> bool:
	elapsed += dt
	if stage in [Stage.LIVE, Stage.RESTART, Stage.TRY_FINISH, Stage.CONVERSION]:
		remaining = maxf(0.0, remaining - dt)
	match stage:
		Stage.RESTART:
			if kicks.tick(game, dt) == &"received": start_live(game)
		Stage.TRY_FINISH:
			if game.phase in [game.Phase.GROUNDING, game.Phase.LOOSE_DIVE]: game.update_grounding(dt)
			elif game.phase == game.Phase.TACKLED and game.tackle:
				game.tackle.advance(dt)
				game.ball.global_transform = game.tackle.ball_pose
				game.advance_course(dt)
			game.update_camera(1.0 - exp(-7.0 * dt))
			if elapsed >= 1.25 or game.phase == game.Phase.TRY_LOOSE: begin_conversion(game)
		Stage.CONVERSION:
			var outcome: StringName = kicks.tick(game, dt)
			if outcome != &"":
				if outcome == &"converted": score[attack] += 2
				stoppage(game, "Conversion  +2" if outcome == &"converted" else "Conversion missed", 1 - attack, Vector3.ZERO, true)
		Stage.STOPPAGE:
			if elapsed >= 1.30:
				if remaining <= 0.0: finish_half(game)
				elif next_kickoff: kickoff(game, next_team)
				else:
					form_teams(game, next_team, next_mark)
					start_live(game)
		Stage.INTERVAL:
			if elapsed >= 3.0:
				half = 2
				remaining = HALF_SECONDS
				kickoff(game, 1)
		Stage.LIVE:
			observe_ball(game, dt)
			if stage != Stage.LIVE: return false
			if defending() and game.phase != game.Phase.DEFENDER_GATHER:
				organisation.tick(game, dt)
			update_hud(game)
			return true
	update_hud(game)
	return false

func observe_ball(game, dt: float) -> void:
	if game.phase in [game.Phase.TACKLED, game.Phase.DEFENDER_GATHER]: return
	var held: bool = game.ball.freeze
	var at: Vector3 = game.player.position if held else game.ball.position
	if game.phase == game.Phase.LOOSE_DIVE and game.loose_diver and held: at = game.ball.position
	var margin := Pitch.CARRIER_RADIUS + 0.001 if held else 0.0
	if absf(at.x) >= Pitch.HALF_WIDTH - margin or absf(at.z) >= Pitch.DEAD_BALL - margin:
		var mark := at
		var receive := 1 - attack
		var message := "Out   ·   Quick restart"
		if absf(at.z) >= Pitch.HALF_LENGTH:
			mark.z = -28.0 if at.z < 0 else 45.0
		elif not held and game.phase == game.Phase.KICK_CHASE:
			if bounced_infield and eligible_50_22 and kick_origin.z > 0 and at.z < -28:
				receive = attack
				message = "50:22   ·   Attacking restart"
			elif not bounced_infield and kick_origin.z < 28:
				mark.z = maxf(mark.z, kick_origin.z)
		stoppage(game, message, receive, mark)
	elif not held and game.ball.landed and game.ball.linear_velocity.length() < 0.6:
		loose_time += dt
		if loose_time > 3.0:
			stoppage(game, "Loose ball   ·   Quick restart", 1 - attack, at)
	else:
		loose_time = 0.0

func update_hud(game) -> void:
	var seconds := ceili(remaining)
	var headline := "Reds  %d   –   %d  Blues     ·     H%d   %d:%02d" % [score[0], score[1], half, floori(seconds / 60.0), seconds % 60]
	var detail := caption
	if stage == Stage.CONVERSION and kicks.stage == kicks.Stage.CONVERSION:
		detail = kicks.conversion_hint(game)
	elif stage == Stage.LIVE:
		if remaining == 0:
			detail = "Final play"
		elif defending():
			detail = "Defend   ·   LB switch   LT jockey   A dive" if game.tutorial_uses_pad else "Defend   ·   Tab switch   Q jockey   T dive"
		else:
			detail = "Reds in possession"
	game.get_node("HUD/CourseProgress").text = headline + "\n" + detail
