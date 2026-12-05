extends ColorRect

# Action, controller and keyboard. Group commands by the situation on the pitch.
const SECTIONS := {
	"Attacking": [
		["Run", "Left stick or D-pad", "WASD or arrow keys"],
		["Walk", "Tilt left stick slightly", "Shift + move"],
		["Control running pace", "Vary left stick tilt", "1 + move (60%) / 2 + move (75%)"],
		["Sidestep left / right", "Flick right stick left / right", "Tap J / L"],
		["Shoulder bump", "Flick right stick up", "Tap I"],
		["Stiff arm", "Hold right stick down", "Hold K"],
		["Choose stiff-arm side", "Lean right stick left / right while holding down", "Hold K + J / L"],
		["Ground the ball near the line", "Tap A to place / hold to dive", "Tap T to place / hold to dive"],
		["Aim a try finish", "Left stick to bend the last step / reach in flight", "Movement keys to bend the last step / reach in flight"],
	],
	"Passing": [
		["Pass left / right", "LT / RT", "Q / E"],
		["Pop pass", "Tap and release LT / RT", "Tap and release Q / E"],
		["Pass to the next teammate", "Release LT / RT at mid charge", "Release Q / E at mid charge"],
		["Skip a teammate", "Fully charge LT / RT, then release", "Fully charge Q / E, then release"],
		["Queue one action on receipt", "Use a pass, kick or right-stick move during an incoming pass", "Use a pass, kick or I/J/K/L move during an incoming pass"],
		["Pass immediately on the catch", "Release the trigger before the catch", "Release the pass key before the catch"],
		["Keep charging through the catch", "Hold the trigger until ready to pass", "Hold the pass key until ready to pass"],
		["Cancel a charged pass", "Press the opposite trigger", "Press the opposite pass key"],
	],
	"Kicking": [
		["Chip", "Tap X", "Tap X"],
		["Up and under", "Hold X, then release", "Hold X, then release"],
		["Punt", "Hold A, then release", "Hold V, then release"],
		["Force a punt near the try line", "Hold RB before pressing A", "Hold V, then release"],
		["Grubber", "Hold Y, then release", "Hold G, then release"],
		["Drop goal", "Hold B, release at the centre mark", "Hold F, release at the centre mark"],
		["Aim a kick while charging", "Steer with the left stick", "Steer with WASD or arrow keys"],
		["Cancel a charged kick", "Press LT + RT together", "Press Q + E together"],
	],
	"Loose ball": [
		["Switch to marked runner · tap again to cycle", "Tap LB", "Tap Tab"],
		["Dive onto a loose ball", "Aim and tap A", "Aim and tap T"],
		["Jump for a ball above your head", "Tap Y", "Tap G"],
		["Play a rolling or knee-high ball on", "Keep Y held while chasing", "Keep G held while chasing"],
		["Recall the ball", "Click right stick (R3)", "Press H"],
	],
	"Practice & menus": [
		["Switch defender in Tackling", "Tap LB", "Tab"],
		["Jockey facing the ball carrier", "Hold LT + left stick", "Hold Q + movement"],
		["Dive tackle in Tackling", "Tap A while running or jockeying", "Tap T while running or jockeying"],
		["Cycle camera view", "View button", "C"],
		["Restart the drill", "—", "R"],
		["Open the pause menu", "Menu button", "Esc"],
		["Navigate", "D-pad or left stick", "Arrow keys"],
		["Select", "A", "Enter"],
		["Go back", "B", "Esc"],
		["Previous / next song", "LB / RB", "[ / ]"],
		["Pause / play music", "Click right stick (R3)", "P"],
	],
}

func _ready() -> void:
	var group := ButtonGroup.new()
	for section: String in SECTIONS:
		var tab := Button.new()
		tab.text = section
		tab.theme_type_variation = &"DialogAction"
		tab.toggle_mode = true
		tab.button_group = group
		tab.custom_minimum_size.y = 42
		%GuideTabs.add_child(tab)
		tab.focus_entered.connect(show_section.bind(tab))
		tab.pressed.connect(show_section.bind(tab))

func open() -> void:
	show()
	var first: Button = %GuideTabs.get_child(0)
	first.grab_focus()

func show_section(tab: Button) -> void:
	tab.button_pressed = true
	for cell in %Bindings.get_children():
		%Bindings.remove_child(cell)
		cell.queue_free()
	for heading in ["Action", "Xbox controller", "Keyboard"]:
		add_cell(heading, true)
	for row in SECTIONS[tab.text]:
		for column in row.size():
			if column == 1:
				var binding := RichTextLabel.new()
				binding.fit_content = true
				binding.scroll_active = false
				binding.mouse_filter = Control.MOUSE_FILTER_IGNORE
				binding.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				binding.add_theme_color_override("default_color", get_theme_color("font_color", "Secondary"))
				preload("res://ui/menus/menu_prompts.gd").xbox_copy(binding, row[column])
				%Bindings.add_child(binding)
			else:
				add_cell(row[column], column == 0)

func add_cell(value: String, strong: bool) -> void:
	var cell := Label.new()
	cell.text = value
	cell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if strong:
		cell.add_theme_font_override("font", get_theme_font("font", "Button"))
	else:
		cell.theme_type_variation = &"Secondary"
	%Bindings.add_child(cell)
