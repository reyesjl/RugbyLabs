extends ColorRect

signal closed

const SCROLL_SPEED := 32.0
const SPEECH_PATH := "res://assets/audio/coach/credits_speech.mp3"

@onready var roll: RichTextLabel = $Window/Roll
@onready var narration: AudioStreamPlayer = $Narration

func _ready() -> void:
	$Return.pressed.connect(closed.emit)
	narration.finished.connect(restart_roll)
	visibility_changed.connect(sync_visibility)
	set_process(is_visible_in_tree())

func open() -> void:
	show()
	$Return.grab_focus()

func sync_visibility() -> void:
	var active := is_visible_in_tree()
	set_process(active)
	if active:
		if narration.stream == null and ResourceLoader.exists(SPEECH_PATH):
			narration.stream = load(SPEECH_PATH)
		restart_roll()
	else:
		narration.stop()

func restart_roll() -> void:
	if not is_visible_in_tree(): return
	roll.position.y = $Window.size.y * 0.45
	if narration.stream: narration.play()

func _process(delta: float) -> void:
	if narration.stream:
		var start_y: float = $Window.size.y * 0.45
		var progress := clampf(narration.get_playback_position() / narration.stream.get_length(), 0.0, 1.0)
		roll.position.y = lerpf(start_y, -roll.size.y, progress)
	else:
		roll.position.y -= SCROLL_SPEED * delta
		if roll.position.y + roll.size.y <= 0.0: restart_roll()
