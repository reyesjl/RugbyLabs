extends Node

const Catalog = preload("res://runtime/mode_catalog.gd")
const Slideshow = preload("res://ui/menus/menu_slideshow.gd")
const GAME_SCENE := "res://gameplay/drill.tscn"

@onready var menu := $FrontEnd/Menu
@onready var loading: ColorRect = $FrontEnd/Loading
@onready var caption: Label = $FrontEnd/Loading/Caption
@onready var progress_bar: ProgressBar = $FrontEnd/Loading/Progress
@onready var photo: TextureRect = $FrontEnd/Loading/Photo
var loading_photos: Array[Texture2D] = []
var session: Node
var pad := -1

func _ready() -> void:
	menu.get_node("Soundtrack").follow_loading_screen(loading)
	menu.mode_requested.connect(start_mode)
	menu.exit_mode_requested.connect(exit_mode)
	Input.joy_connection_changed.connect(controller_changed)
	controller_changed(0, false)
	get_viewport().gui_focus_changed.connect(menu_focus_changed)
	if "--zoo" in OS.get_cmdline_user_args() and Catalog.zoo_enabled():
		start_mode.call_deferred(Catalog.ZOO)

func controller_changed(_device: int, _connected: bool) -> void:
	var pads := Input.get_connected_joypads()
	pad = -1 if pads.is_empty() else pads[0]
	menu.uses_pad = pad >= 0

func menu_focus_changed(control: Control) -> void:
	if menu.is_ancestor_of(control) and control.is_visible_in_tree():
		menu.get_node("NavigationTone").play()

func _input(event: InputEvent) -> void:
	if loading.visible:
		get_viewport().set_input_as_handled()
		return
	if session: return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if event.device != pad:
			get_viewport().set_input_as_handled()
			return
		if (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.35):
			menu.uses_pad = true
	elif event is InputEventKey and event.pressed:
		menu.uses_pad = false
	if not event.is_pressed() or event.is_echo(): return
	var back: bool = event is InputEventKey and event.physical_keycode == KEY_ESCAPE
	if event is InputEventJoypadButton:
		back = event.button_index in [JOY_BUTTON_B, JOY_BUTTON_START]
	if back:
		menu.go_back()
		get_viewport().set_input_as_handled()
	elif menu.get_node("Soundtrack").handle_shortcut(event):
		get_viewport().set_input_as_handled()

func show_loading(message: String) -> void:
	caption.text = message
	loading.show()
	menu.hide()
	if session: session.process_mode = Node.PROCESS_MODE_DISABLED

func unload_session() -> void:
	if session:
		remove_child(session)
		session.free()
		session = null

func start_mode(chapter: int) -> void:
	if loading.visible or not Catalog.playable(chapter): return
	photo.texture = Slideshow.next_photo(loading_photos, photo.texture)
	progress_bar.value = 0.0
	progress_bar.show()
	show_loading("Loading %s…" % Catalog.mode_name(chapter))
	var path := "res://tools/previews/animation_zoo.tscn" if chapter == Catalog.ZOO else GAME_SCENE
	var scene: PackedScene
	if OS.has_feature("web") and not OS.has_feature("threads"):
		# Single-threaded web builds can only draw the track before the blocking load.
		await RenderingServer.frame_post_draw
		scene = load(path)
	elif ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
		var progress := []
		var status := ResourceLoader.load_threaded_get_status(path, progress)
		while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			if not progress.is_empty():
				progress_bar.value = progress[0]
			await get_tree().process_frame
			status = ResourceLoader.load_threaded_get_status(path, progress)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			scene = ResourceLoader.load_threaded_get(path)
	unload_session()
	if not scene:
		return_home()
		menu.get_node("%PageHeading").text = "Could not load " + Catalog.mode_name(chapter)
		menu.get_node("%PageHeading").show()
		return
	progress_bar.value = progress_bar.max_value
	session = scene.instantiate()
	if chapter == Catalog.ZOO:
		session.exit_requested.connect(exit_mode)
		add_child(session)
	else:
		session.menu = menu
		add_child(session)
		session.select_mode(chapter)
	loading.hide()

func exit_mode() -> void:
	if loading.visible: return
	progress_bar.hide()
	show_loading("Returning to main menu…")
	# Finish the button or gameplay input callback before freeing its session.
	finish_exit.call_deferred()

func finish_exit() -> void:
	unload_session()
	return_home()

func return_home() -> void:
	menu.started = false
	menu.current_chapter = -1
	menu.home()
	loading.hide()
