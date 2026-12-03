extends PanelContainer

const Prompts = preload("res://menu_prompts.gd")
const TRACKS := [
	{"title": "College Kids", "artist": "Relient K", "year": 2003, "audio": preload("res://assets/menu/college_kids.mp3")},
	{"title": "The Spaces Between", "artist": "Expatriate", "year": 2007, "audio": preload("res://assets/menu/the_spaces_between.mp3")},
]

@onready var player: AudioStreamPlayer = $"../MenuMusic"
@onready var window: Control = $Rows/Window
@onready var title: Label = $Rows/Window/Title
@onready var repeat_title: Label = $Rows/Window/Repeat
@onready var previous: Button = $Rows/Buttons/Previous
@onready var toggle: Button = $Rows/Buttons/Toggle
@onready var next: Button = $Rows/Buttons/Next

var play_order: Array[int] = []
var position_in_order := 0
var paused_by_user := false
var loading_screen: Control
var pad_hints := false
var scroll: Tween

func _ready() -> void:
	previous.pressed.connect(change_track.bind(-1))
	next.pressed.connect(change_track.bind(1))
	toggle.pressed.connect(toggle_playback)
	player.finished.connect(change_track.bind(1))
	visibility_changed.connect(sync_playback)
	window.resized.connect(reset_scroll)
	play_order = shuffled_cycle()
	change_track(0)

func shuffled_cycle(adjacent := -1) -> Array[int]:
	var cycle: Array[int] = []
	cycle.assign(range(TRACKS.size()))
	cycle.shuffle()
	if cycle.size() > 1 and cycle.front() == adjacent:
		var swap := randi_range(1, cycle.size() - 1)
		cycle[0] = cycle[swap]
		cycle[swap] = adjacent
	return cycle

func change_track(direction: int) -> void:
	position_in_order += direction
	if position_in_order == play_order.size():
		play_order.append_array(shuffled_cycle(play_order.back()))
	elif position_in_order < 0:
		var earlier := shuffled_cycle(play_order.front())
		earlier.reverse()
		play_order = earlier + play_order
		position_in_order = earlier.size() - 1
	var track: Dictionary = TRACKS[play_order[position_in_order]]
	title.text = "%s  ·  %s  ·  %d" % [track.title, track.artist, track.year]
	repeat_title.text = title.text
	window.tooltip_text = title.text
	player.stream = track.audio
	player.play()
	sync_playback()

func toggle_playback() -> void:
	paused_by_user = not paused_by_user
	sync_playback()

func follow_loading_screen(screen: Control) -> void:
	loading_screen = screen
	screen.visibility_changed.connect(sync_playback)
	sync_playback()

func sync_playback() -> void:
	var loading_visible := is_instance_valid(loading_screen) and loading_screen.is_visible_in_tree()
	player.stream_paused = paused_by_user or not (is_visible_in_tree() or loading_visible)
	update_hints(pad_hints)
	reset_scroll()

func update_hints(use_pad: bool) -> void:
	pad_hints = use_pad
	var action := "Play" if paused_by_user else "Pause"
	previous.text = "Prev"
	next.text = "Next"
	toggle.text = action
	previous.icon = Prompts.LB if use_pad else preload("res://assets/tutorial/keyboard_bracket_open.svg")
	next.icon = Prompts.RB if use_pad else preload("res://assets/tutorial/keyboard_bracket_close.svg")
	toggle.icon = Prompts.R3 if use_pad else preload("res://assets/tutorial/keyboard_p.svg")
	previous.tooltip_text = "Previous track (LB or [)"
	next.tooltip_text = "Next track (RB or ])"
	toggle.tooltip_text = action + " music (R3 or P)"

func reset_scroll() -> void:
	if scroll:
		scroll.kill()
	# Start each pass with the title at rest, including while manually paused.
	var distance := maxf(window.size.x, title.get_minimum_size().x) + 24.0
	title.position.x = 0
	repeat_title.position.x = distance
	if player.stream_paused or not is_visible_in_tree() or window.size.x <= 0:
		return
	scroll = create_tween().set_loops()
	scroll.tween_interval(3.0)
	scroll.tween_property(title, "position:x", -distance, distance / 36.0).from(0.0)
	scroll.parallel().tween_property(repeat_title, "position:x", 0.0, distance / 36.0).from(distance)

func handle_shortcut(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		match event.button_index:
			JOY_BUTTON_LEFT_SHOULDER: change_track(-1)
			JOY_BUTTON_RIGHT_SHOULDER: change_track(1)
			JOY_BUTTON_RIGHT_STICK: toggle_playback()
			_: return false
	elif event is InputEventKey:
		match event.keycode if event.keycode != KEY_NONE else event.physical_keycode:
			KEY_BRACKETLEFT: change_track(-1)
			KEY_BRACKETRIGHT: change_track(1)
			KEY_P: toggle_playback()
			_: return false
	else:
		return false
	return true
