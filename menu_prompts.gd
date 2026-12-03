extends RefCounted

const ACCEPT := preload("res://assets/tutorial/xbox_button_color_a.svg")
const BACK := preload("res://assets/tutorial/xbox_button_color_b.svg")
const ENTER := preload("res://assets/tutorial/keyboard_enter.svg")
const ESCAPE := preload("res://assets/tutorial/keyboard_escape.svg")
const LB := preload("res://assets/tutorial/xbox_lb.svg")
const RB := preload("res://assets/tutorial/xbox_rb.svg")
const R3 := preload("res://assets/tutorial/xbox_stick_r_press.svg")

# These standalone control names come from the Xbox column and lesson copy.
const XBOX := {
	"A": ACCEPT, "B": BACK, "LB": LB, "RB": RB, "R3": R3,
	"X": preload("res://assets/tutorial/xbox_button_color_x.svg"),
	"Y": preload("res://assets/tutorial/xbox_button_color_y.svg"),
	"LT": preload("res://assets/tutorial/xbox_lt.svg"),
	"RT": preload("res://assets/tutorial/xbox_rt.svg"),
	"Left stick": preload("res://assets/tutorial/xbox_stick_l.svg"),
	"Right stick": preload("res://assets/tutorial/xbox_stick_r.svg"),
	"D-pad": preload("res://assets/tutorial/xbox_dpad.svg"),
	"View button": preload("res://assets/tutorial/xbox_button_view.svg"),
	"Menu button": preload("res://assets/tutorial/xbox_button_menu.svg"),
}

static var tokens := RegEx.create_from_string("\\b(A|B|X|Y|LT|RT|LB|RB|R3|Left stick|Right stick|D-pad|View button|Menu button)\\b")

static func xbox_copy(label: RichTextLabel, copy: String) -> void:
	label.clear()
	label.accessibility_name = copy
	var start := 0
	for token in tokens.search_all(copy):
		label.add_text(copy.substr(start, token.get_start() - start))
		var name := token.get_string()
		label.add_image(XBOX[name], 28, 28, Color.WHITE, INLINE_ALIGNMENT_CENTER, Rect2(), null, false, name)
		start = token.get_end()
	label.add_text(copy.substr(start))
