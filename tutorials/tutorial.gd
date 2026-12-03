extends "res://runtime/mode_catalog.gd"

signal completed
signal restart_attempt
signal exhausted

const Pitch = preload("res://gameplay/field/pitch.gd")
const Course = preload("res://practice/training_course.gd")
enum TackleRound { STANDING, DIVE, SIDELINE }
const SIDELINE_START := Vector3(Pitch.HALF_WIDTH - 2.5, 0, 14)
const SIDELINE_PACE := 5.7
const INTRO_TIMES := [1.0, 0.5, 0.5, 3.0, 5.0, 8.0, 3.0, 1.0]
const PASSES_EACH_WAY := 4
const SPAWN := Vector3(6, 0, -10)
const TIME_LIMIT := 15.0
const MAX_RETRIES := 5
const ACTIVITIES := {
	RUCK: "res://tutorials/tutorial_breakdown.gd",
	KICKING: "res://tutorials/tutorial_kicking.gd",
	SCRUMS: "res://tutorials/tutorial_breakdown.gd",
	LINEOUTS: "res://tutorials/tutorial_lineout.gd",
	GOAL_KICKING: "res://tutorials/tutorial_kicking.gd",
}

var chapter := -1
var finished := false
var near_line := false
var intro_left := 0.0
var time_left := TIME_LIMIT
var retries_left := MAX_RETRIES
var retry_delay := 0.0
var feedback := ""
var tackle_round := TackleRound.STANDING
var switched := false
var passes := 0
var long_passing := false
var activity
var attempt_limit := TIME_LIMIT

func retry_limit() -> int:
	if activity: return activity.retry_limit(chapter)
	match chapter:
		TACKLING: return 3
		PASSING: return 1
	return MAX_RETRIES

func reset_lesson() -> void:
	long_passing = false
	tackle_round = TackleRound.STANDING
	retries_left = retry_limit()

func required_side() -> int:
	if long_passing: return 1 if passes == 2 * PASSES_EACH_WAY else -1
	return 1 if passes < PASSES_EACH_WAY else -1

func received_pass(side: int, channels: int) -> void:
	if chapter != PASSING or finished or retry_delay > 0.0: return
	if side != required_side() or channels != (2 if long_passing else 1):
		fail_attempt("Skip the nearest teammate" if long_passing else "Pass to the next teammate in line")
		return
	passes += 1
	if passes == PASSES_EACH_WAY * 2:
		long_passing = true
		time_left = TIME_LIMIT
		retries_left = retry_limit()
	elif passes == PASSES_EACH_WAY * 2 + 2:
		complete()

func complete() -> void:
	if finished: return
	finished = true
	completed.emit()

func configure(index: int, course: Course) -> void:
	chapter = index
	activity = load(ACTIVITIES[index]).new() if ACTIVITIES.has(index) else null
	course.freeplay = chapter == FREEPLAY
	if chapter == SEVENS:
		course.sevens = true
		for i in 7: course.spawn_defender(Vector3((i - 3) * 7.2, 0, -1))
	elif chapter == FIRST_LESSON:
		# Four positions from the original inside-heavy line leave a right edge.
		course.cover_defense = true
		course.spawn_defender(Vector3(0, 0, -37.5))
		course.spawn_defender(Vector3(5, 0, -37.5))
		course.spawn_defender(Vector3(-5, 0, -37.5))
		course.spawn_defender(Vector3(-10, 0, -40))
	elif chapter == TACKLING:
		course.spawn_defender(Vector3(-7.5, 0, 4))
		course.spawn_defender(Vector3(0.9, 0, 0))
	reset_lesson()

func reset_attempt() -> void:
	finished = false
	near_line = false
	intro_left = INTRO_TIMES[chapter] if chapter >= 0 else 0.0
	attempt_limit = activity.time_limit(chapter) if activity else (10.0 if chapter == TACKLING else TIME_LIMIT)
	time_left = attempt_limit
	passes = PASSES_EACH_WAY * 2 if long_passing else 0
	switched = chapter == TACKLING and tackle_round == TackleRound.SIDELINE
	retry_delay = 0.0
	feedback = ""

func advance(dt: float, at: Vector3) -> bool:
	if finished: return true
	if retry_delay > 0.0:
		retry_delay = maxf(0.0, retry_delay - dt)
		if retry_delay == 0.0:
			if retries_left == 0:
				exhausted.emit()
			else:
				retries_left -= 1
				restart_attempt.emit()
		return false
	if intro_left > 0.0:
		intro_left = maxf(0, intro_left - dt)
		return false
	var clock_running: bool = not activity or not activity.has_method("clock_running") or activity.clock_running()
	if clock_running: time_left = maxf(0, time_left - dt)
	near_line = at.z <= -Pitch.HALF_LENGTH + 2.0
	if clock_running and attempt_limit > 0.0 and time_left <= 0.0:
		fail_attempt("Time’s up")
		return false
	if not activity and (absf(at.x) >= Pitch.HALF_WIDTH - Pitch.CARRIER_RADIUS or at.z <= -Pitch.DEAD_BALL + Pitch.CARRIER_RADIUS):
		fail_attempt("Ball out of play")
		return false
	return true

func fail_attempt(reason: String) -> void:
	if finished or retry_delay > 0.0: return
	feedback = reason + (" · Try again" if retries_left > 0 else "")
	retry_delay = 1.15

func grounded(at: Vector3) -> void:
	if chapter == FIRST_LESSON and not finished and retry_delay == 0.0 and Pitch.in_attacking_in_goal(at):
		complete()
