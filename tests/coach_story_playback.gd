extends SceneTree

const Sideline = preload("res://practice/coach/coach_sideline.gd")
const OPENER = preload("res://assets/audio/coach/story_honours_open.mp3")
const FOLLOW = preload("res://assets/audio/coach/story_honours_follow.mp3")
const PUNCHLINE = preload("res://assets/audio/coach/story_honours_punch.mp3")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var panel := Sideline.CoachDialog.new()
	root.add_child(panel)
	for from_kick in [true, false]:
		var coach := Sideline.new()
		root.add_child(coach)
		coach.panel = panel
		coach.unheard.assign([Sideline.STORIES.find([OPENER, FOLLOW, PUNCHLINE])])
		if from_kick:
			coach.exchange_returned(4)
		else:
			seed(37)
			for opportunity in 100:
				coach.observe_runner(60.0, Vector3.BACK * 10, 2.0)
				if coach.story >= 0: break
		var heard: Array[AudioStream] = []
		var previous: AudioStreamPlayback
		var deadline := Time.get_ticks_msec() + int((OPENER.get_length() + FOLLOW.get_length() + PUNCHLINE.get_length() + 6) * 1000)
		while coach.story >= 0 and Time.get_ticks_msec() < deadline:
			await physics_frame
			coach.observe_runner(1.0 / Engine.physics_ticks_per_second, Vector3.BACK * 10, 2.0)
			if coach.playing and coach.get_stream_playback() != previous:
				previous = coach.get_stream_playback()
				heard.append(coach.stream)
				if heard.count(coach.stream) > 1: break
		if heard != [OPENER, FOLLOW, PUNCHLINE] or coach.story >= 0:
			push_error("Clubrooms story repeated or stalled (kick start %s): %s" % [from_kick, heard])
			quit(1)
			return
		coach.free()
	print("Both kick-started and ambient clubrooms stories played all three recordings once.")
	quit()
