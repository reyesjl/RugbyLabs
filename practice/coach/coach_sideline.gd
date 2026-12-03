extends AudioStreamPlayer3D

const CoachDialog = preload("res://practice/coach/practice_coach.gd")
const Runner = preload("res://gameplay/characters/player.gd")
enum Event { IDLE, STOP, SPRINT, LAPS, MISS, HIT, HIGH_CHIP, GRUBBER, CHIP, GOAL, STRAY }
const LINES := {
	Event.IDLE: [preload("res://assets/audio/coach/idle_tea.mp3"), preload("res://assets/audio/coach/idle_lap.mp3"), preload("res://assets/audio/coach/idle_whistle.mp3")],
	Event.STOP: [preload("res://assets/audio/coach/stop_beside.mp3")],
	Event.SPRINT: [preload("res://assets/audio/coach/sprint_past.mp3")],
	Event.LAPS: [preload("res://assets/audio/coach/second_lap.mp3")],
	Event.MISS: [preload("res://assets/audio/coach/kick_near_head.mp3")],
	Event.HIT: [preload("res://assets/audio/coach/kick_hits_coach.mp3")],
	Event.HIGH_CHIP: [preload("res://assets/audio/coach/high_punt.mp3"), preload("res://assets/audio/coach/high_punt_snow.mp3")],
	Event.GRUBBER: [preload("res://assets/audio/coach/own_grubber.mp3")],
	Event.CHIP: [preload("res://assets/audio/coach/own_chip.mp3")],
	Event.GOAL: [preload("res://assets/audio/coach/freeplay_drop.mp3")],
	Event.STRAY: [preload("res://assets/audio/coach/kick_after_stray.mp3")],
}

const INVITE = preload("res://assets/audio/coach/exchange_invite.mp3")
const INTRO = preload("res://assets/audio/coach/exchange_stories.mp3")
const WHISTLE_STORY = preload("res://assets/audio/coach/exchange_whistle.mp3")
const YOURS = preload("res://assets/audio/coach/exchange_miss.mp3")
const STORIES := [
	[
		preload("res://assets/audio/coach/story_mum_open.mp3"),
		preload("res://assets/audio/coach/story_mum_follow.mp3"),
		preload("res://assets/audio/coach/story_mum_punch.mp3"),
	],
	[
		preload("res://assets/audio/coach/story_sidestep_open.mp3"),
		preload("res://assets/audio/coach/story_sidestep_follow.mp3"),
		preload("res://assets/audio/coach/story_sidestep_punch.mp3"),
	],
	[
		preload("res://assets/audio/coach/story_honours_open.mp3"),
		preload("res://assets/audio/coach/story_honours_follow.mp3"),
		preload("res://assets/audio/coach/story_honours_punch.mp3"),
	],
	[
		preload("res://assets/audio/coach/story_captain_open.mp3"),
		preload("res://assets/audio/coach/story_captain_follow.mp3"),
		preload("res://assets/audio/coach/story_captain_punch.mp3"),
	],
	[
		preload("res://assets/audio/coach/story_raffle_open.mp3"),
		preload("res://assets/audio/coach/story_raffle_follow.mp3"),
		preload("res://assets/audio/coach/story_raffle_punch.mp3"),
	],
	[
		preload("res://assets/audio/coach/story_fullback_open.mp3"),
		preload("res://assets/audio/coach/story_fullback_follow.mp3"),
		preload("res://assets/audio/coach/story_fullback_punch.mp3"),
	],
	[
		preload("res://assets/audio/coach/story_report_open.mp3"),
		preload("res://assets/audio/coach/story_report_follow.mp3"),
		preload("res://assets/audio/coach/story_report_punch.mp3"),
	],
	[
		WHISTLE_STORY,
		preload("res://assets/audio/coach/story_whistle_follow.mp3"),
		preload("res://assets/audio/coach/story_whistle_punch.mp3"),
	],
]
const NEXT_STORY_CHANCE := 0.30
var unheard: Array[int] = []
var story := -1
var beat := 0
var quiet_returns := 0
var pending_beat: AudioStream
var awaiting_story_return := false
var narration: Array[AudioStream] = []
var speaking_narration := false
var exchange_kick := false
var watching_miss := false
var panel: CoachDialog
var cooldown := 0.0
var still_time := 0.0
var next_idle := 25.0
var sprint_pass := false
var last_radius := Vector2.ZERO
# Track ordinary running lines, including wide turns at sprint speed.
const LAP_RADIUS := 16.0
const LAP_GRACE := 1.5
var outside_lap_time := 0.0
var orbit := 0.0
var laps_done := false
var kick_from := Vector3.INF
var approached_head := false
var passed_coach := false
var near_boots_time := 0.0
var stray_at_boots := false

func _ready() -> void:
	for index in STORIES.size(): unheard.append(index)
	unheard.shuffle()
	unit_size = 18.0
	volume_db = -8.0
	max_db = -6.0

func comment(event: Event) -> void:
	if event == Event.LAPS:
		narrate(LINES[Event.LAPS][0])
		return
	if awaiting_story_return or pending_beat or not narration.is_empty() or playing or cooldown > 0.0 or panel.voice.playing or panel.visible: return
	var chance := 0.20 if event == Event.IDLE else CoachDialog.REACTION_CHANCE
	if randf() >= chance: return
	stream = panel.draw_cue("sideline_%d" % event, LINES[event])
	play()
	cooldown = stream.get_length() + 7.0

func exchange_caught(count: int) -> void:
	if count == 1: narrate(INVITE)
	elif count == 3: narrate(INTRO)
	awaiting_story_return = count >= 4 and quiet_returns == 0 and not unheard.is_empty()

func exchange_returned(count: int) -> void:
	awaiting_story_return = false
	if count < 4 or unheard.is_empty(): return
	if quiet_returns > 0:
		quiet_returns -= 1
		return
	if pending_beat: return # A fast exchange earns no extra lines while this one waits.
	if story < 0:
		if unheard.size() < STORIES.size() and randf() >= NEXT_STORY_CHANCE: return
		story = unheard.back()
	pending_beat = STORIES[story][beat]
	pump_narration()

func narrate(line: AudioStream) -> void:
	narration.append(line)
	pump_narration()

func pump_narration() -> void:
	if playing or stream_paused or panel.visible or panel.voice.playing: return
	speaking_narration = false
	# Keep the invitation and the promise ahead of the story. Other quips
	# wait behind a beat earned by a successful return.
	if pending_beat or awaiting_story_return:
		var earlier := narration.find_custom(is_story_narration)
		if earlier >= 0:
			stream = narration.pop_at(earlier)
		elif pending_beat:
			stream = pending_beat
		else:
			return
	elif not narration.is_empty():
		stream = narration.pop_front()
	else:
		return
	speaking_narration = true
	play()
	if pending_beat and stream == pending_beat and playing:
		pending_beat = null
		beat += 1
		if beat == STORIES[story].size():
			unheard.pop_back()
			story = -1
			beat = 0
			quiet_returns = 2
	cooldown = stream.get_length() + 7.0

func is_story_narration(clip: AudioStream) -> bool:
	if clip in [INVITE, INTRO]: return true
	for lines: Array in STORIES:
		if clip in lines: return true
	return false

func interrupt_for_dialog() -> void:
	if playing and speaking_narration: narration.push_front(stream)
	speaking_narration = false
	stop()

func reset_observations() -> void:
	# Drill resets reuse the coach. The visit and its story deck belong to this instance.
	interrupt_for_dialog()
	for index in range(narration.size() - 1, -1, -1):
		var line := narration[index]
		if not is_story_narration(line): narration.remove_at(index)
	awaiting_story_return = false
	exchange_kick = false
	watching_miss = false
	still_time = 0.0
	next_idle = 25.0
	sprint_pass = false
	last_radius = Vector2.ZERO
	outside_lap_time = 0.0
	orbit = 0.0
	laps_done = false
	kick_from = Vector3.INF
	approached_head = false
	passed_coach = false
	near_boots_time = 0.0
	stray_at_boots = false

func observe_runner(dt: float, at: Vector3, speed: float) -> void:
	pump_narration()
	cooldown = maxf(0.0, cooldown - dt)
	var radius := Vector2(at.x - global_position.x, at.z - global_position.z)
	var distance := radius.length()
	if distance < 3.0 and speed >= Runner.SPRINT_TUCK_ENTER and not sprint_pass:
		sprint_pass = true
		comment(Event.SPRINT)
	elif distance > 4.0:
		sprint_pass = false

	if distance <= 8.0 and speed < 0.35:
		var before := still_time
		still_time += dt
		if distance <= 2.4 and before < 2.5 and still_time >= 2.5:
			comment(Event.STOP)
		if still_time >= next_idle:
			next_idle = still_time + randf_range(25.0, 40.0)
			comment(Event.IDLE)
	else:
		still_time = 0.0
		next_idle = 25.0

	if distance > LAP_RADIUS:
		outside_lap_time += dt
		if outside_lap_time >= LAP_GRACE:
			last_radius = Vector2.ZERO
			orbit = 0.0
			laps_done = false
		return
	outside_lap_time = 0.0
	if distance < 0.8:
		last_radius = Vector2.ZERO
		orbit = 0.0
		return
	if not last_radius.is_zero_approx() and not laps_done:
		var angle := last_radius.angle_to(radius)
		if absf(angle) < PI / 3.0:
			orbit += angle
		else:
			orbit = 0.0
		if absf(orbit) >= 2.0 * TAU - 0.015:
			laps_done = true
			comment(Event.LAPS)
	last_radius = radius

func kicked(kind: Runner.Kick, at: Vector3, rise: float, catchable := false, exchanging := false) -> void:
	exchange_kick = exchanging and kind in [Runner.Kick.PUNT, Runner.Kick.CHIP, Runner.Kick.GRUBBER]
	watching_miss = false
	kick_from = at
	approached_head = false
	passed_coach = false
	if stray_at_boots:
		stray_at_boots = false
		if not (catchable and exchanging and quiet_returns == 0 and not unheard.is_empty()): comment(Event.STRAY)
	elif not catchable and kind == Runner.Kick.CHIP and rise >= 9.0 and at.distance_to(global_position) <= 9.0:
		comment(Event.HIGH_CHIP)
	near_boots_time = 0.0

func hit() -> void:
	if not kick_from.is_finite() or passed_coach: return
	passed_coach = true
	comment(Event.HIT)

func observe_ball(dt: float, ball: Runner.Ball) -> void:
	if ball.freeze:
		watching_miss = false
		kick_from = Vector3.INF
		near_boots_time = 0.0
		return
	var at := ball.global_position
	if ball.landed and ball.linear_velocity.length_squared() < 0.16 and at.y < 0.30 and Vector2(at.x - global_position.x, at.z - global_position.z).length() < 1.35:
		near_boots_time += dt
		if near_boots_time >= 0.5: stray_at_boots = true
	else:
		near_boots_time = 0.0
	if not kick_from.is_finite(): return
	# Wait until the ball has left head range so a true body hit wins.
	var airborne := not ball.landed or (ball.turf_response == ball.TurfResponse.DRIVEN and at.y > 0.80)
	if not passed_coach and airborne and kick_from.distance_squared_to(at) > 0.00001:
		var closest := Geometry3D.get_closest_point_to_segment(global_position, kick_from, at)
		if closest.distance_to(global_position) < 0.85: approached_head = true
		if approached_head and at.distance_to(global_position) > 1.0:
			passed_coach = true
			if exchange_kick:
				watching_miss = true
				narrate(YOURS)
			else: comment(Event.MISS)
	kick_from = at
