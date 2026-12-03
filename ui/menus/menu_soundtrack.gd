extends PanelContainer

const Prompts = preload("res://ui/menus/menu_prompts.gd")
const PLAYLIST := "res://assets/audio/soundtrack/playlist.cfg"
const MUSIC_SETTINGS := "user://menu_music.cfg"
var tracks: Array[String] = []
var folder := ""
var track_titles: Dictionary[String, String] = {}

@onready var player: AudioStreamPlayer = $"../MenuMusic"
@onready var normal_volume_db := player.volume_db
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
	var config := ConfigFile.new()
	if not OS.has_feature("web") and config.load(MUSIC_SETTINGS) == OK:
		folder = config.get_value("music", "folder", "")
	# Remember the last picker location, but start every launch with the game mix.
	load_default_tracks()
	if OS.has_feature("web"):
		get_window().files_dropped.connect(import_web_drop)
	restart_playlist()

func load_default_tracks(manifest := PLAYLIST) -> void:
	var playlist := ConfigFile.new()
	track_titles.clear()
	if playlist.load(manifest) == OK and playlist.has_section("tracks"):
		for filename in playlist.get_section_keys("tracks"):
			var path := manifest.get_base_dir().path_join(filename)
			if ResourceLoader.exists(path, "AudioStreamMP3"):
				track_titles[path] = playlist.get_value("tracks", filename)
	tracks.assign(track_titles.keys())

func folder_tracks(directory: String) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(directory)
	if dir:
		for name in dir.get_files():
			if name.get_extension().to_lower() == "mp3":
				found.append(directory.path_join(name))
	return found

func choose_folder() -> void:
	var picker := FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	picker.use_native_dialog = true
	picker.title = "Choose your MP3 music folder"
	if not folder.is_empty() and DirAccess.dir_exists_absolute(folder):
		picker.current_dir = folder
	add_child(picker)
	picker.dir_selected.connect(func(directory: String):
		picker.queue_free()
		var found := folder_tracks(directory)
		if found.is_empty():
			var notice := AcceptDialog.new()
			notice.dialog_text = "This folder has no MP3 files."
			add_child(notice)
			notice.confirmed.connect(notice.queue_free)
			notice.canceled.connect(notice.queue_free)
			notice.popup_centered()
			return
		folder = directory
		var config := ConfigFile.new()
		config.set_value("music", "folder", folder)
		config.save(MUSIC_SETTINGS)
		tracks = found
		restart_playlist()
	)
	picker.canceled.connect(picker.queue_free)
	picker.popup_centered_ratio(0.7)

func import_web_drop(paths: PackedStringArray) -> void:
	if not is_visible_in_tree(): return
	var found: Array[String] = []
	for path in paths:
		if DirAccess.dir_exists_absolute(path):
			found.append_array(folder_tracks(path))
		elif path.get_extension().to_lower() == "mp3":
			found.append(path)
	if found.is_empty(): return
	# Godot frees browser drag-and-drop files after this signal returns.
	var base := "/tmp/rugby-music-%d" % Time.get_ticks_usec()
	if DirAccess.make_dir_recursive_absolute(base) != OK: return
	var saved: Array[String] = []
	for path in found:
		var dir := base.path_join(str(saved.size()))
		if DirAccess.make_dir_absolute(dir) != OK: continue
		var target := dir.path_join(path.get_file())
		if DirAccess.copy_absolute(path, target) == OK: saved.append(target)
	if saved.is_empty(): return
	var old := tracks
	tracks = saved
	restart_playlist()
	for path in old:
		if path.begins_with("/tmp/rugby-music-"):
			DirAccess.remove_absolute(path)
			DirAccess.remove_absolute(path.get_base_dir())
	if not old.is_empty() and old[0].begins_with("/tmp/rugby-music-"):
		DirAccess.remove_absolute(old[0].get_base_dir().get_base_dir())

func restart_playlist() -> void:
	player.stop()
	player.stream = null
	position_in_order = 0
	play_order = shuffled_cycle()
	$Rows/Buttons.visible = not tracks.is_empty()
	if tracks.is_empty():
		title.text = "Drop an MP3 folder here for music" if OS.has_feature("web") else "Choose a music folder in Settings"
		repeat_title.text = ""
		window.tooltip_text = title.text
		reset_scroll()
	else: change_track(0)

func shuffled_cycle(adjacent := -1) -> Array[int]:
	var cycle: Array[int] = []
	cycle.assign(range(tracks.size()))
	cycle.shuffle()
	if cycle.size() > 1 and cycle.front() == adjacent:
		var swap := randi_range(1, cycle.size() - 1)
		cycle[0] = cycle[swap]
		cycle[swap] = adjacent
	return cycle

func change_track(direction: int) -> void:
	if play_order.is_empty(): return
	position_in_order += direction
	if position_in_order == play_order.size():
		play_order.append_array(shuffled_cycle(play_order.back()))
	elif position_in_order < 0:
		var earlier := shuffled_cycle(play_order.front())
		earlier.reverse()
		play_order = earlier + play_order
		position_in_order = earlier.size() - 1
	var path := tracks[play_order[position_in_order]]
	var stream: AudioStream
	if path.begins_with("res://"):
		stream = load(path)
	else:
		stream = AudioStreamMP3.load_from_file(path)
	if not stream:
		tracks.erase(path)
		play_order.clear()
		restart_playlist.call_deferred()
		return
	title.text = track_titles.get(path, path.get_file().get_basename())
	repeat_title.text = title.text
	window.tooltip_text = title.text
	player.stream = stream
	player.play()
	sync_playback()

func toggle_playback() -> void:
	paused_by_user = not paused_by_user
	sync_playback()

func set_credits_mix(active: bool) -> void:
	player.volume_db = normal_volume_db + (linear_to_db(0.05) if active else 0.0)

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
	if not player.stream or player.stream_paused or not is_visible_in_tree() or window.size.x <= 0:
		return
	scroll = create_tween().set_loops()
	scroll.tween_interval(3.0)
	scroll.tween_property(title, "position:x", -distance, distance / 36.0).from(0.0)
	scroll.parallel().tween_property(repeat_title, "position:x", 0.0, distance / 36.0).from(distance)

func handle_shortcut(event: InputEvent) -> bool:
	if tracks.is_empty(): return false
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
