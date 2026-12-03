extends ColorRect

signal exit_requested

const Exhibit = preload("res://zoo_exhibit.gd")
const SECTIONS := {
	"Try scoring": "try", "Tackles": "tackle", "Sidesteps": "sidestep",
	"Fends": "fend", "Front bumps": "bump", "Passing": "pass",
	"Catching": "catch", "Kicking": "kick", "Movement": "movement",
	"Changes of direction": "turn", "Get-ups": "getup", "Scrums": "scrum",
	"Rucks": "ruck", "Lineouts": "lineout", "Facial expressions": "face", "Hand poses": "hands",
}
const PAGE_SIZE := 6
var library: AnimationLibrary
var exhibits: Array
var page := 0

func _ready() -> void:
	for section in SECTIONS: %Section.add_item(section)
	%Section.item_selected.connect(open_section)
	%Previous.pressed.connect(turn_page.bind(-1))
	%Next.pressed.connect(turn_page.bind(1))
	%Back.pressed.connect(exit_requested.emit)
	open_section(0)
	%Section.grab_focus()

func open_section(index: int) -> void:
	%Section.select(index)
	var path := "res://assets/zoo/%s.res" % SECTIONS.values()[index]
	library = load(path)
	exhibits = library.get_meta("exhibits")
	page = 0
	show_page()

func turn_page(direction: int) -> void:
	page = wrapi(page + direction, 0, ceili(float(exhibits.size()) / PAGE_SIZE))
	show_page()

func show_page() -> void:
	for old in %Grid.get_children():
		%Grid.remove_child(old)
		old.queue_free()
	var first := page * PAGE_SIZE
	var end := mini(first + PAGE_SIZE, exhibits.size())
	for i in range(PAGE_SIZE):
		if first + i < end:
			var exhibit := Exhibit.new()
			%Grid.add_child(exhibit)
			exhibit.display(exhibits[first + i], library)
		else:
			var spacer := Control.new()
			spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
			%Grid.add_child(spacer)
	%Page.text = "%d–%d of %d" % [first + 1, end, exhibits.size()]
	%Previous.disabled = exhibits.size() <= PAGE_SIZE
	%Next.disabled = %Previous.disabled

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo(): return
	if event.is_action_pressed("ui_cancel"):
		exit_requested.emit()
	elif event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		turn_page(-1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1)
	elif event is InputEventKey and event.physical_keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		turn_page(-1 if event.physical_keycode == KEY_PAGEUP else 1)
	else:
		return
	get_viewport().set_input_as_handled()
