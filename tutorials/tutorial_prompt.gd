extends PanelContainer

const MOVE := preload("res://assets/tutorial/xbox_stick_l.svg")
const A := preload("res://assets/tutorial/xbox_button_color_a.svg")

var icon := TextureRect.new()
var key := Label.new()
var heading := Label.new()
var objective := Label.new()
var last_instruction := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_END
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color(0.0, 0.0, 0.0, 0.8)
	surface.set_corner_radius_all(8)
	surface.content_margin_left = 14
	surface.content_margin_right = 18
	surface.content_margin_top = 10
	surface.content_margin_bottom = 11
	add_theme_stylebox_override("panel", surface)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(64, 64)
	row.add_child(icon)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key.custom_minimum_size = Vector2(40, 0)
	var cap := StyleBoxFlat.new()
	cap.bg_color = Color.BLACK
	cap.border_color = Color.WHITE
	cap.set_border_width_all(2)
	cap.set_corner_radius_all(5)
	cap.content_margin_left = 7
	cap.content_margin_right = 7
	cap.content_margin_top = 4
	cap.content_margin_bottom = 4
	key.add_theme_stylebox_override("normal", cap)
	row.add_child(key)
	var copy := VBoxContainer.new()
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(copy)
	for label in [key, heading, objective]:
		label.add_theme_color_override("font_color", Color.WHITE)
	heading.add_theme_font_size_override("font_size", 15)
	copy.add_child(heading)
	objective.add_theme_font_size_override("font_size", 18)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	get_viewport().size_changed.connect(fit_objective)
	copy.add_child(objective)

func fit_objective() -> void:
	var width := objective.get_theme_font("font").get_string_size(objective.text, HORIZONTAL_ALIGNMENT_LEFT, -1, objective.get_theme_font_size("font_size")).x
	var available := get_viewport_rect().size.x - 140.0
	objective.custom_minimum_size.x = minf(ceilf(width) + 2.0, clampf(available, 110.0, 650.0))
	reset_size()

func present(lesson, controller: bool, activity_hint := "") -> bool:
	var words := "Sprint past the defenders"
	var control_icon := A if lesson.near_line else MOVE
	var control_key := "T" if lesson.near_line else "WASD"
	if lesson.activity:
		words = activity_hint
		control_icon = null
		control_key = ""
	elif lesson.chapter == lesson.TACKLING:
		words = "Close on the carrier or jockey into their path"
		control_key = "WASD"
		control_icon = MOVE
		if not lesson.switched:
			words = "Switch to the nearest defender"
			control_icon = preload("res://ui/menus/menu_prompts.gd").LB
			control_key = "Tab"
		elif lesson.tackle_round == lesson.TackleRound.SIDELINE:
			words = "Sprint across, then tap jockey to line up the tackle"
			control_icon = preload("res://assets/tutorial/xbox_lt.svg")
			control_key = "Q"
		elif lesson.tackle_round == lesson.TackleRound.DIVE:
			words = "Close the gap and dive before contact"
			control_icon = A
			control_key = "T"
	elif lesson.chapter == lesson.PASSING:
		var right: bool = lesson.required_side() > 0
		var count: int = lesson.passes if right else lesson.passes - lesson.PASSES_EACH_WAY
		words = "Pass %s   %d / %d" % ["right" if right else "left", count, lesson.PASSES_EACH_WAY]
		if lesson.long_passing:
			words = "Hold into red and skip one runner right" if right else "Let support get back, then skip one runner left"
		control_key = "E" if right else "Q"
		control_icon = preload("res://assets/tutorial/xbox_rt.svg") if right else preload("res://assets/tutorial/xbox_lt.svg")
	elif lesson.near_line: words = "Ground the ball beyond the try line"
	if lesson.finished: words = ["Try scored", "Sideline tackle made", "Passes complete", "Ball recycled", "Touch found", "Scrum won", "Throw secured", "Goal kicked"][lesson.chapter]
	elif not lesson.feedback.is_empty(): words = lesson.feedback
	elif lesson.intro_left > 0.0 and not lesson.activity: words = "Get ready"
	var show_control: bool = lesson.intro_left <= 0.0 and lesson.feedback.is_empty() and not lesson.finished
	icon.texture = control_icon
	icon.visible = show_control and controller and control_icon != null
	key.text = control_key
	key.visible = show_control and not icon.visible and not control_key.is_empty()
	var title: String = lesson.NAMES[lesson.chapter]
	if lesson.chapter == lesson.TACKLING:
		title = ["Standing tackle", "Dive tackling", "Sideline chase"][lesson.tackle_round]
	if lesson.intro_left > 0.0 and lesson.activity:
		heading.text = "%s   ·   Ready in %d" % [title, ceili(lesson.intro_left)]
	elif lesson.attempt_limit >= 999.0 or lesson.attempt_limit <= 0.0:
		heading.text = title
	else:
		heading.text = "%s   ·   %ds" % [title, ceili(lesson.time_left)]
	var changed := words != last_instruction
	if changed:
		objective.text = words
		last_instruction = words
		fit_objective()
	return changed
