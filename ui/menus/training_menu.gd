extends Control

signal resume_requested
signal exit_mode_requested
signal camera_requested
signal mode_requested(chapter: int)

const Prompts = preload("res://ui/menus/menu_prompts.gd")
const Lessons = preload("res://runtime/mode_catalog.gd")
enum Page { HOME, MODES, PRACTICE, TUTORIAL, BRIEFING, COMPLETE, CONTROLS, FULL_TIME, SETTINGS, CREDITS }

@onready var panel: PanelContainer = %MenuPanel
@onready var title_shade := panel.get_theme_stylebox("panel")
@onready var title_column: VBoxContainer = $Front/Column
@onready var session_center: CenterContainer = $Front/SessionCenter

var page := Page.HOME
var current_chapter := -1
var selected_lesson := Lessons.FIRST_LESSON
var started := false
var uses_pad := false:
	set(value):
		if uses_pad == value: return
		uses_pad = value
		if is_node_ready():
			update_hints()
			if page == Page.BRIEFING:
				update_briefing()

var appearance := preload("res://gameplay/characters/player_appearance.gd").new()
var progress_file := "user://rugbylabs_tutorial_v2.cfg"
var progress := ConfigFile.new()
var lesson_completed: bool:
	get: return progress.get_value("tutorial", "first_lesson", false)

func _ready() -> void:
	var confirm := InputEventJoypadButton.new()
	confirm.device = -1
	confirm.button_index = JOY_BUTTON_A
	if not InputMap.action_has_event("ui_accept", confirm):
		InputMap.action_add_event("ui_accept", confirm)
	progress.load(progress_file)
	for button in [%Play, %Modes, %Settings, %CreditsButton, %Practice, %Tutorial, %ExitMode, %Resume, %ControlsButton, %CameraButton, %Quit, %LessonBack]:
		style_option(button)
	%Modes.pressed.connect(open_modes)
	%Settings.pressed.connect(open_settings)
	%CreditsButton.pressed.connect(open_credits)
	$Credits.closed.connect(go_back)
	$Credits.visibility_changed.connect(func(): $Soundtrack.set_credits_mix($Credits.is_visible_in_tree()))
	%Practice.pressed.connect(open_practice)
	%Tutorial.pressed.connect(open_tutorial)
	%ExitMode.pressed.connect(exit_mode_requested.emit)
	%LessonBack.pressed.connect(go_back)
	%Resume.pressed.connect(resume_requested.emit)
	%CameraButton.pressed.connect(camera_requested.emit)
	%ControlsButton.pressed.connect(open_guides)
	%Back.pressed.connect(func(): home(%ControlsButton))
	%Quit.pressed.connect(func(): get_tree().quit())
	update_hints()
	home()

func update_hints() -> void:
	%SelectIcon.texture = Prompts.ACCEPT if uses_pad else Prompts.ENTER
	%BackIcon.texture = Prompts.BACK if uses_pad else Prompts.ESCAPE
	%SelectIcon.accessibility_name = "A button" if uses_pad else "Enter key"
	%BackIcon.accessibility_name = "B button" if uses_pad else "Escape key"
	%Back.icon = %BackIcon.texture
	$Credits/Return.icon = %BackIcon.texture
	%Back.tooltip_text = "Back (B)" if uses_pad else "Back (Esc)"
	$Soundtrack.update_hints(uses_pad)

func style_option(button: Button) -> void:
	button.theme_type_variation = &"MenuOption"
	align_option(button, panel.get_parent() == session_center)
	button.custom_minimum_size.y = 35
	button.text = button.text.to_upper()
	button.mouse_entered.connect(func():
		if button.is_visible_in_tree() and not button.disabled: button.grab_focus()
	)

func align_option(button: Button, centered: bool) -> void:
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if centered else Control.SIZE_SHRINK_BEGIN

func layout_page() -> void:
	var in_session := started or current_chapter != -1
	var host: Container = session_center if in_session else title_column
	if panel.get_parent() == host: return
	panel.reparent(host, false)
	if in_session:
		panel.remove_theme_stylebox_override("panel")
	else:
		panel.add_theme_stylebox_override("panel", title_shade)
	for button: Button in panel.find_children("*", "Button", true, false):
		align_option(button, in_session)
	%PageHeading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if in_session else HORIZONTAL_ALIGNMENT_LEFT
	%PageHeading.uppercase = in_session
	%PageHeading.add_theme_font_size_override("font_size", 40 if in_session else 28)
	%BriefingText.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if in_session else HORIZONTAL_ALIGNMENT_LEFT
	panel.get_node("Items").add_theme_constant_override("separation", 12 if in_session else 2)
	%Choices.add_theme_constant_override("separation", 6 if in_session else 0)
	title_column.visible = not in_session
	session_center.visible = in_session
	$Wallpaper.visible = not in_session
	var hints: HBoxContainer = $Front/NavigationHints
	hints.anchor_left = 0.0 if in_session else 0.145
	hints.offset_left = 0 if in_session else 16
	hints.alignment = BoxContainer.ALIGNMENT_CENTER if in_session else BoxContainer.ALIGNMENT_BEGIN

func display(next: Page, title := "") -> void:
	show()
	page = next
	layout_page()
	%Front.show()
	%Guides.hide()
	$Credits.hide()
	%PageHeading.text = title
	%PageHeading.visible = not title.is_empty()
	%Choices.visible = next == Page.HOME
	%ModeChoices.visible = next == Page.MODES
	%Quit.get_parent().visible = next == Page.HOME and not started
	%BackHints.visible = next != Page.HOME or started
	%LessonBack.get_parent().visible = next not in [Page.HOME, Page.FULL_TIME, Page.COMPLETE]
	%BriefingText.visible = next == Page.BRIEFING
	for child in %LessonList.get_children():
		%LessonList.remove_child(child)
		child.queue_free()
	%LessonList.visible = next in [Page.PRACTICE, Page.TUTORIAL, Page.BRIEFING, Page.COMPLETE, Page.FULL_TIME, Page.SETTINGS]

func home(focus: Button = null) -> void:
	display(Page.HOME, "Paused" if started else "")
	%Play.get_parent().visible = not started
	%Modes.visible = not started
	%Settings.visible = not started
	%CreditsButton.visible = not started
	%ExitMode.get_parent().visible = started
	%Resume.visible = started
	%CameraButton.visible = started
	%ControlsButton.visible = started
	if focus: focus.grab_focus()
	elif started: %Resume.grab_focus()
	else: %Modes.grab_focus()

func open_settings() -> void:
	display(Page.SETTINGS, "Settings")
	var selected := appearance.selected()
	for choice: String in appearance.MODELS:
		var button := option(choice.capitalize(), choose_appearance.bind(choice))
		if choice == selected:
			button.text += "  (SELECTED)"
			button.grab_focus()

	if not OS.has_feature("web"):
		option("Music folder…", $Soundtrack.choose_folder)

func open_credits() -> void:
	page = Page.CREDITS
	%Front.hide()
	$Credits.open()

func choose_appearance(choice: String) -> void:
	if choice == appearance.selected(): return
	if appearance.save(choice) != OK:
		%PageHeading.text = "Could not save player model"
		return
	open_settings()

func match_result(reds: int, blues: int) -> void:
	started = false
	display(Page.FULL_TIME, "Full time   ·   Reds %d – %d Blues" % [reds, blues])
	option("Play Again", mode_requested.emit.bind(Lessons.SEVENS)).grab_focus()
	option("Main Menu", exit_mode_requested.emit, true)

func open_modes(focus: Button = %Practice) -> void:
	display(Page.MODES, "Game Modes")
	focus.grab_focus()

func option(caption: String, action := Callable(), footer := false) -> Button:
	var button := Button.new()
	button.text = caption
	style_option(button)
	if action.is_valid():
		button.pressed.connect(action)
	else:
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
	if footer:
		var group := MarginContainer.new()
		group.theme_type_variation = &"ActionFooter"
		%LessonList.add_child(group)
		group.add_child(button)
	else:
		%LessonList.add_child(button)
	return button

func open_practice() -> void:
	display(Page.PRACTICE, "Practice")
	option("Freeplay", mode_requested.emit.bind(Lessons.FREEPLAY)).grab_focus()
	option("Scenarios")

func open_tutorial() -> void:
	display(Page.TUTORIAL, "Tutorial")
	for id in Lessons.NAMES.size():
		var button := option(Lessons.NAMES[id], open_briefing.bind(id))
		if id == selected_lesson: button.grab_focus()

func open_briefing(id := Lessons.FIRST_LESSON) -> void:
	selected_lesson = id
	display(Page.BRIEFING, Lessons.NAMES[id])
	update_briefing()
	option("Start Lesson", mode_requested.emit.bind(id)).grab_focus()

func update_briefing() -> void:
	var copy := Lessons.briefing(uses_pad, selected_lesson)
	if progress.get_value("tutorial", progress_key(selected_lesson), false):
		copy = "Completed\n" + copy
	if uses_pad:
		Prompts.xbox_copy(%BriefingText, copy)
	else:
		%BriefingText.clear()
		%BriefingText.text = copy
		%BriefingText.accessibility_name = copy

func progress_key(id: int) -> String:
	return ["first_lesson", "tackling", "short_passing", "ruck", "kicking", "scrums", "lineouts", "goal_kicking"][id]

func record_completion() -> void:
	progress.set_value("tutorial", progress_key(current_chapter), true)
	progress.save(progress_file)

func lesson_result(success: bool) -> void:
	started = false
	display(Page.COMPLETE, "Lesson complete" if success else "Out of attempts")
	option("Replay Lesson", mode_requested.emit.bind(current_chapter)).grab_focus()
	if success and current_chapter + 1 < Lessons.NAMES.size():
		option("Next Lesson", open_briefing.bind(current_chapter + 1))
	option("Main Menu", exit_mode_requested.emit, true)

func go_back() -> void:
	match page:
		Page.MODES: home(%Modes)
		Page.SETTINGS: home(%Settings)
		Page.CREDITS: home(%CreditsButton)
		Page.FULL_TIME, Page.COMPLETE: exit_mode_requested.emit()
		Page.PRACTICE, Page.TUTORIAL:
			open_modes(%Tutorial if page == Page.TUTORIAL else %Practice)
		Page.BRIEFING:
			if current_chapter >= 0: lesson_result(true)
			else: open_tutorial()
		Page.CONTROLS: home(%ControlsButton)
		Page.HOME:
			if started: resume_requested.emit()

func open_guides() -> void:
	page = Page.CONTROLS
	%Front.hide()
	%Guides.open()
