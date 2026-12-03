extends SceneTree

var failed := false
var app
var menu

func _initialize() -> void:
	replay.call_deferred()

func check(value: bool, message: String) -> void:
	if not value:
		failed = true
		push_error(message)

func choose(text: String) -> void:
	for button: Button in menu.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text == text.to_upper():
			button.pressed.emit()
			return
	check(false, "Missing menu option " + text)

func settle() -> void:
	var deadline := Time.get_ticks_msec() + 30000
	while app.loading.visible and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not app.loading.visible, "Transition timed out")

func replay() -> void:
	app = load("res://runtime/game_flow.tscn").instantiate()
	var fixture := "user://game-flow-model-%d.cfg" % OS.get_process_id()
	app.get_node("FrontEnd/Menu").appearance.settings_path = fixture
	root.add_child(app)
	menu = app.menu
	for retired_id in [-2, -3, -4, -5, -6, -8]:
		app.start_mode(retired_id)
		check(app.session == null and not app.loading.visible, "Retired mode should not start a session")
	check(app.session == null and not ResourceLoader.has_cached("res://gameplay/drill.tscn") and not ResourceLoader.has_cached("res://assets/rugby08_player.glb") and not ResourceLoader.has_cached("res://assets/penaud_player.glb"), "Title loaded the pitch or players")
	check(menu.get_node("%Play").disabled and menu.get_node("%Play").focus_mode == Control.FOCUS_NONE, "Play Now must be unavailable")
	var soon: Label = menu.get_node("%Play").get_parent().get_node("Availability")
	check(soon.is_visible_in_tree() and soon.text == "(Coming soon)", "Missing availability beside Play Now")
	check(menu.get_node_or_null("%Zoo") == null, "Game Modes still exposes the development gallery")
	var credits: ColorRect = menu.get_node("Credits")
	var roll: RichTextLabel = credits.get_node("Window/Roll")
	var narration: AudioStreamPlayer = credits.get_node("Narration")
	var music: AudioStreamPlayer = menu.get_node("MenuMusic")
	var soundtrack = menu.get_node("Soundtrack")
	var normal_volume := music.volume_linear
	choose("Credits")
	var start_y := roll.position.y
	check(narration.playing and is_equal_approx(music.volume_linear, normal_volume * 0.05), "Credits did not start narration and duck music")
	if not narration.stream:
		quit(1)
		return
	check(narration.stream.resource_path == credits.SPEECH_PATH, "Credits loaded the wrong recording")
	narration.seek(narration.stream.get_length() * 0.5)
	await process_frame
	credits._process(1.0)
	check(credits.is_visible_in_tree() and roll.position.y < start_y and roll.size.y > 0, "Credits did not scroll")
	narration.seek(narration.stream.get_length() - 0.25)
	var deadline := Time.get_ticks_msec() + 4000
	while narration.get_playback_position() > 1.0 and Time.get_ticks_msec() < deadline:
		await process_frame
	await process_frame
	check(credits.visible and narration.playing and narration.get_playback_position() < 1.0 and absf(roll.position.y - start_y) < 10.0, "Completed narration did not restart the credits")
	menu.go_back()
	check(not narration.playing and is_equal_approx(music.volume_linear, normal_volume), "Leaving credits did not restore the mix")
	check(menu.get_node("%CreditsButton").has_focus(), "Leaving credits lost title menu focus")
	soundtrack.toggle_playback()
	choose("Credits")
	check(narration.playing and music.stream_paused and is_equal_approx(roll.position.y, start_y), "Reopening credits lost the opening or resumed paused music")
	credits.get_node("Return").pressed.emit()
	check(music.stream_paused and not narration.playing, "Back lost the paused soundtrack preference")
	soundtrack.toggle_playback()
	choose("Settings")
	check(menu.get_viewport().gui_get_focus_owner().text == "MALE  (SELECTED)", "Fresh install should select Male")
	choose("Female")
	check(menu.get_viewport().gui_get_focus_owner().text == "FEMALE  (SELECTED)", "Female choice needs a visible selected state")
	var reopened := preload("res://gameplay/characters/player_appearance.gd").new()
	reopened.settings_path = fixture
	check(reopened.selected() == "female", "Player model did not persist")
	menu.go_back()
	check(menu.get_node("%Settings").has_focus(), "Back should return focus to Settings")
	check(not ResourceLoader.has_cached("res://assets/womens_winger.glb"), "Settings loaded a player on the title screen")
	choose("Game Modes")
	choose("Tutorial")
	choose("Ruck")
	check(not ResourceLoader.has_cached("res://assets/tutorial/breakdown_motion.tres"), "Previewing a lesson loaded its animations")
	if soundtrack.tracks.is_empty():
		soundtrack.tracks.assign(["res://assets/audio/coach/duel_briefing.mp3"])
		soundtrack.restart_playlist()
		var test_track: AudioStreamMP3 = music.stream.duplicate()
		test_track.loop = true
		music.stream = test_track
		music.play()
	music.seek(1.0)
	var playback_id := music.get_stream_playback().get_instance_id()
	choose("Start Lesson")
	check(not menu.visible and (app.loading.visible or app.session != null), "Mode selection did not begin loading")
	if app.loading.visible:
		check(not music.stream_paused, "Entering the loading screen interrupted the music")
	check(not app.progress_bar.show_percentage and app.progress_bar.get_layout_direction() == Control.LAYOUT_DIRECTION_LTR, "Loading bar must fill left to right without a percentage")
	await settle()
	if not app.session:
		quit(1)
		return
	check(app.session.starting_player.athlete_scene.resource_path == reopened.scene_path(), "Tutorial did not use the selected winger")
	check(app.session.tutorial.chapter == menu.Lessons.RUCK, "Wrong lesson loaded")
	check(music.stream_paused and music.get_playback_position() >= 0.9, "Gameplay did not pause the song at its current position")
	check(app.progress_bar.ratio == 1.0 and not app.loading.visible, "Completed load did not enter gameplay immediately")
	var seen_photos: Array[int] = []
	for iteration in 3:
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
		var photo_id: int = app.photo.texture.get_instance_id()
		check(app.photo.texture in app.Slideshow.PHOTOS and photo_id not in seen_photos, "Loading photo repeated or came from outside the menu set")
		seen_photos.append(photo_id)
		var old_session: WeakRef = weakref(app.session)
		app.session.open_menu()
		check(not soon.is_visible_in_tree() and not menu.get_node("%Modes").is_visible_in_tree() and not menu.get_node("%Quit").is_visible_in_tree(), "Pause exposes the title menu")
		await process_frame
		var middle := root.get_visible_rect().get_center()
		check(not menu.get_node("Wallpaper").is_visible_in_tree() and menu.get_node("%MenuPanel").get_global_rect().get_center().distance_to(middle) < 2.0, "Pause should center its actions on black")
		if iteration == 0:
			choose("Controls")
			check(menu.get_node("%Guides").is_visible_in_tree() and menu.get_node("%GuideTabs").get_child(0).has_focus(), "Controls should open on its first tab")
			menu.go_back()
			choose("Camera Settings")
			await process_frame
			var camera_panel: PanelContainer = app.session.camera_settings
			check(camera_panel.is_visible_in_tree() and not menu.visible and camera_panel.get_global_rect().get_center().distance_to(middle) < 2.0, "Camera settings should be centered over the pitch")
			# Use the same close path as the Back button.
			camera_panel.get_node("%Back").pressed.emit()
			check(menu.get_node("%CameraButton").has_focus(), "Camera settings should restore the pause menu focus")
		choose("Resume")
		check(not app.session.in_menu(), "Resume failed")
		app.session.open_menu()
		if iteration == 1: soundtrack.toggle_playback()
		choose("Exit to Main Menu")
		check(music.stream_paused == soundtrack.paused_by_user, "Exit loading lost the soundtrack playback state")
		await settle()
		check(music.stream_paused == soundtrack.paused_by_user and music.get_stream_playback().get_instance_id() == playback_id, "Returning to the menu changed the current playback")
		check(app.session == null and not old_session.get_ref() and not root.get_camera_3d(), "Exit left a gameplay scene or camera active")
		await process_frame
		check(not ResourceLoader.has_cached("res://assets/grounds/training_ground.glb"), "Exit retained the stadium")
		check(not ResourceLoader.has_cached("res://assets/rugby08_player.glb") and not ResourceLoader.has_cached("res://assets/penaud_player.glb"), "Exit retained the player scene")
		check(not ResourceLoader.has_cached("res://assets/tutorial/breakdown_motion.tres"), "Exit retained the ruck animations")
		check(menu.get_node("Wallpaper").is_visible_in_tree(), "Title did not restore the slideshow")
		check(menu.get_node("%Modes").has_focus() and not menu.get_node("%Resume").is_visible_in_tree(), "Title did not regain focus")
		if iteration == 2: break
		if iteration == 0:
			choose("Settings")
			choose("Male")
			choose("Back")
			# Match simulation remains available to development replays.
			app.start_mode(menu.Lessons.SEVENS)
		else:
			choose("Game Modes")
			choose("Practice")
			check(app.session == null and not app.loading.visible and menu.page == menu.Page.PRACTICE, "Practice opened the pitch before selecting Freeplay")
			choose("Freeplay")
			check(music.stream_paused, "Loading resumed a song paused by the player")
		await settle()
		check(app.session != null and not menu.visible, "Failed to enter another mode")
		check(app.session.starting_player.athlete_scene.resource_path == "res://assets/penaud_player.glb", "Returning to Male should restore Penaud")
	menu.get_node("MenuMusic").stop()
	menu.get_node("NavigationTone").stop()
	app.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture))
	await create_timer(0.4).timeout
	if not failed: print("Cold title, briefing, loading, resume and exit across tutorial, sevens and practice passed")
	quit(int(failed))
