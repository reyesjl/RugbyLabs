extends PanelContainer

signal dismissed

const Prompts = preload("res://ui/menus/menu_prompts.gd")
const ANY_VISIT := {
	preload("res://assets/audio/coach/greeting.wav"): "Morning. What do you want to work on?",
	preload("res://assets/audio/coach/greeting_mate.mp3"): "How we going, mate?",
	preload("res://assets/audio/coach/greeting_righto.mp3"): "Righto. What do you fancy today?",
	preload("res://assets/audio/coach/greeting_ten_minutes.mp3"): "You’ve got a ball. I’ve got ten minutes.",
	preload("res://assets/audio/coach/greeting_pick_a_drill.mp3"): "Pick a drill. I’ll tell you how good I used to be.",
	preload("res://assets/audio/coach/greeting_sidestep.mp3"): "What are we working on? My sidestep’s coming along nicely.",
}
const WARM_GREETING := preload("res://assets/audio/coach/greeting_warm_enough.mp3")
const DRILL_GREETING := preload("res://assets/audio/coach/greeting_another_one.mp3")
const DUEL_BRIEFING := preload("res://assets/audio/coach/duel_briefing.mp3")
const DRAW_AND_PASS_BRIEFING := preload("res://assets/audio/coach/draw_and_pass_briefing.mp3")
const WORK_THE_OVERLAP_BRIEFING := preload("res://assets/audio/coach/work_the_overlap_briefing.mp3")
const FIND_THE_SPACE_BRIEFING := preload("res://assets/audio/coach/find_the_space_briefing.mp3")
const REACTION_CHANCE := 0.45
enum Reaction {
	CHANNEL, TACKLED, TURNOVER, TRY, SKILL_TRY, STEP_TRY, TRUCK_TRY, FEND_TRY,
	DRAW_AND_PASS_FAILURE, WORK_THE_OVERLAP_FAILURE, FIND_THE_SPACE_FAILURE,
	DRAW_AND_PASS_NO_PASS, WORK_THE_OVERLAP_NO_PASS,
	FIND_THE_SPACE_CROWD, FIND_THE_SPACE_DRIFT, FIND_THE_SPACE_TRAFFIC,
}
const FAILURE_BY_SUPPORT_COUNT := {
	1: Reaction.DRAW_AND_PASS_FAILURE,
	6: Reaction.FIND_THE_SPACE_FAILURE,
}
enum TackleRead { OTHER, NO_PASS, EARLY_PASS, CROWD, DRIFT, BACK_IN_TRAFFIC }
const SEVEN_ON_FIVE_REACTIONS := {
	TackleRead.CROWD: Reaction.FIND_THE_SPACE_CROWD,
	TackleRead.DRIFT: Reaction.FIND_THE_SPACE_DRIFT,
	TackleRead.BACK_IN_TRAFFIC: Reaction.FIND_THE_SPACE_TRAFFIC,
}
const NO_PASS_TACKLE_BY_SUPPORT_COUNT := {
	1: Reaction.DRAW_AND_PASS_NO_PASS,
	2: Reaction.WORK_THE_OVERLAP_NO_PASS,
}
const REPLIES := {
	Reaction.DRAW_AND_PASS_FAILURE: [preload("res://assets/audio/coach/draw_and_pass_failure.mp3")],
	Reaction.DRAW_AND_PASS_NO_PASS: [
		preload("res://assets/audio/coach/draw_and_pass_failure.mp3"),
		preload("res://assets/audio/coach/draw_and_pass_no_pass.mp3"),
	],
	Reaction.WORK_THE_OVERLAP_FAILURE: [preload("res://assets/audio/coach/work_the_overlap_failure.mp3")],
	Reaction.WORK_THE_OVERLAP_NO_PASS: [preload("res://assets/audio/coach/work_the_overlap_no_pass.mp3")],
	Reaction.FIND_THE_SPACE_FAILURE: [preload("res://assets/audio/coach/find_the_space_failure.mp3")],
	Reaction.FIND_THE_SPACE_CROWD: [preload("res://assets/audio/coach/find_the_space_crowd.mp3")],
	Reaction.FIND_THE_SPACE_DRIFT: [preload("res://assets/audio/coach/find_the_space_drift.mp3")],
	Reaction.FIND_THE_SPACE_TRAFFIC: [preload("res://assets/audio/coach/find_the_space_traffic.mp3")],
	Reaction.CHANNEL: [
		preload("res://assets/audio/coach/channel_wing.mp3"),
		preload("res://assets/audio/coach/channel_cricket.mp3"),
	],
	Reaction.TACKLED: [
		preload("res://assets/audio/coach/tackled_step.mp3"),
		preload("res://assets/audio/coach/tackled_fend.mp3"),
		preload("res://assets/audio/coach/tackled_straight.mp3"),
		preload("res://assets/audio/coach/tackled_working.mp3"),
	],
	Reaction.TURNOVER: [
		preload("res://assets/audio/coach/recovery_journey.mp3"),
		preload("res://assets/audio/coach/recovery_phone.mp3"),
	],
	Reaction.TRY: [
		preload("res://assets/audio/coach/try_coaching.mp3"),
		preload("res://assets/audio/coach/try_whistle.mp3"),
	],
	Reaction.STEP_TRY: [
		preload("res://assets/audio/coach/try_step_wrong_way.mp3"),
		preload("res://assets/audio/coach/try_step_good_feet.mp3"),
	],
	Reaction.TRUCK_TRY: [
		preload("res://assets/audio/coach/try_truck_shortest.mp3"),
		preload("res://assets/audio/coach/try_truck_over_here.mp3"),
	],
	Reaction.FEND_TRY: [
		preload("res://assets/audio/coach/try_fend_arms_length.mp3"),
		preload("res://assets/audio/coach/try_fend_visitors.mp3"),
	],
	Reaction.SKILL_TRY: [
		preload("res://assets/audio/coach/try_skill_other_side.mp3"),
		preload("res://assets/audio/coach/try_skill_saturday.mp3"),
	],
}
var remaining_lines := {}
var last_line := {}
var commented := false
var quiet_rep := false
var heard_events := {}
enum Page { GREETING, DRILLS, RESULT }

var greeting_text := ""
var previous_greeting: AudioStream
var page := Page.GREETING
var result_text := ""
var speaker := Label.new()
var line := Label.new()
var primary := Button.new()
var choose_another := Button.new()
var drills := VBoxContainer.new()
var last_drill: Button
var retry: Callable
var done := Button.new()
var accept_icon := TextureRect.new()
var accept_label := Label.new()
var voice := AudioStreamPlayer.new()

func _ready() -> void:
	theme = preload("res://ui/training_ui.tres")
	theme_type_variation = &"FieldPanel"
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_bottom = -36
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	add_child(rows)
	speaker.modulate = Color("#ffcf56")
	rows.add_child(speaker)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	get_viewport().size_changed.connect(fit_panel)
	fit_panel()
	rows.add_child(line)
	add_action(rows, primary)
	primary.pressed.connect(primary_pressed)
	add_action(rows, choose_another)
	choose_another.text = "Choose another drill"
	choose_another.pressed.connect(show_drills)
	rows.add_child(drills)

	var footer := MarginContainer.new()
	footer.theme_type_variation = &"ActionFooter"
	rows.add_child(footer)
	var hints := HBoxContainer.new()
	footer.add_child(hints)
	accept_icon.custom_minimum_size = Vector2(26, 26)
	accept_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	accept_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hints.add_child(accept_icon)
	accept_label.theme_type_variation = &"Secondary"
	hints.add_child(accept_label)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hints.add_child(space)
	add_action(hints, done)
	done.pressed.connect(back)
	done.focus_entered.connect(func(): accept_label.text = "Select")
	update_hint(false)
	add_child(voice)
	voice.volume_db = -7.0
	hide()

func fit_panel() -> void:
	line.custom_minimum_size.x = clampf(get_viewport_rect().size.x - 64.0, 120.0, 420.0)
	reset_size()

func add_action(parent: Control, button: Button) -> void:
	button.theme_type_variation = &"DialogAction"
	button.custom_minimum_size.y = 44
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(button)
	button.mouse_entered.connect(func():
		if button.is_visible_in_tree(): button.grab_focus()
	)

func add_drill(title: String, briefing: String, start: Callable, briefing_voice: AudioStream) -> void:
	var option := Button.new()
	option.text = title
	option.accessibility_description = briefing
	add_action(drills, option)
	option.theme_type_variation = &"DrillOption"
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.focus_entered.connect(func():
		line.text = briefing
		accept_label.text = "Start drill"
	)
	option.pressed.connect(start_drill.bind(option, start, briefing_voice))
	if not last_drill:
		last_drill = option
		retry = start

func start_drill(option: Button, start: Callable, briefing_voice: AudioStream) -> void:
	last_drill = option
	retry = start
	if briefing_voice: play_voice(briefing_voice)
	else: voice.stop()
	start.call(true)

func update_hint(pad: bool) -> void:
	accept_icon.texture = Prompts.ACCEPT if pad else Prompts.ENTER
	accept_icon.accessibility_name = "A button" if pad else "Enter key"
	done.icon = Prompts.BACK if pad else Prompts.ESCAPE

func greet(after_drill: bool, warmed_up: bool) -> void:
	var cue: AudioStream
	if after_drill and previous_greeting != DRILL_GREETING:
		cue = DRILL_GREETING
		greeting_text = "Another one? Go on, then."
	elif warmed_up and previous_greeting != WARM_GREETING:
		cue = WARM_GREETING
		greeting_text = "Warm enough? I am. Been watching you."
	else:
		cue = draw_cue(&"greeting", ANY_VISIT.keys())
		greeting_text = ANY_VISIT[cue]
	previous_greeting = cue
	play_voice(cue)
	open_replies("")

func open_replies(result: String) -> void:
	result_text = result
	show()
	show_replies()

func show_replies() -> void:
	page = Page.GREETING if result_text.is_empty() else Page.RESULT
	drills.hide()
	line.custom_minimum_size.y = 0
	primary.show()
	choose_another.visible = page == Page.RESULT
	line.text = greeting_text if page == Page.GREETING else result_text
	primary.text = "Show me the drills" if page == Page.GREETING else "Run it again"
	done.text = "I’ll keep warming up" if page == Page.GREETING else "Back to Freeplay"
	accept_label.text = "Select"
	primary.grab_focus()
	reset_size()

func show_drills() -> void:
	page = Page.DRILLS
	primary.hide()
	choose_another.hide()
	drills.show()
	line.custom_minimum_size.y = line.get_line_height() * 2 + line.get_theme_constant("line_spacing")
	done.text = "Back"
	last_drill.grab_focus()
	reset_size()

func primary_pressed() -> void:
	if page == Page.RESULT:
		retry.call(false)
	else:
		show_drills()

func back() -> void:
	if page == Page.DRILLS:
		show_replies()
		if page == Page.RESULT: choose_another.grab_focus()
	else:
		dismissed.emit()

func play_voice(cue: AudioStream) -> void:
	voice.stream = cue
	voice.play()

func begin_rep() -> void:
	quiet_rep = commented
	commented = false
	heard_events.clear()

func failed_drill(support_count: int, read := TackleRead.OTHER) -> void:
	if support_count == 6 and SEVEN_ON_FIVE_REACTIONS.has(read):
		react(SEVEN_ON_FIVE_REACTIONS[read])
	elif read == TackleRead.EARLY_PASS and support_count == 2:
		react(Reaction.WORK_THE_OVERLAP_FAILURE)
	elif read == TackleRead.NO_PASS and NO_PASS_TACKLE_BY_SUPPORT_COUNT.has(support_count):
		react(NO_PASS_TACKLE_BY_SUPPORT_COUNT[support_count])
	elif FAILURE_BY_SUPPORT_COUNT.has(support_count):
		react(FAILURE_BY_SUPPORT_COUNT[support_count])

func react(event: Reaction) -> void:
	if quiet_rep or commented or heard_events.has(event): return
	heard_events[event] = true
	if voice.playing: return
	if randf() >= REACTION_CHANCE: return
	commented = true
	# Roll for speech once. Then choose how specific the praise should be.
	var group := event
	if event in [Reaction.SKILL_TRY, Reaction.STEP_TRY, Reaction.TRUCK_TRY, Reaction.FEND_TRY]:
		var detail := randf()
		if detail < 0.20: group = Reaction.TRY
		elif detail < 0.45: group = Reaction.SKILL_TRY
	play_voice(draw_cue(group, REPLIES[group]))

func draw_cue(group: Variant, options: Array) -> AudioStream:
	var deck: Array = remaining_lines.get(group, [])
	if deck.is_empty():
		deck = options.duplicate()
		deck.shuffle()
		if deck.size() > 1 and deck.back() == last_line.get(group):
			deck.push_front(deck.pop_back())
		remaining_lines[group] = deck
	var cue: AudioStream = deck.pop_back()
	last_line[group] = cue
	return cue
