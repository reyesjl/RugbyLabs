extends TextureRect

const PHOTOS: Array[Texture2D] = [
	preload("res://assets/menu/ireland_scrum.webp"),
	preload("res://assets/menu/england_wales_lineout.webp"),
	preload("res://assets/menu/springboks_scrum.webp"),
	preload("res://assets/menu/all_blacks_trophies.webp"),
	preload("res://assets/menu/ireland_lineup.webp"),
]
const HOLD_SECONDS := 10.0
const FADE_SECONDS := 1.5

@onready var incoming: TextureRect = $Incoming
var remaining: Array[Texture2D] = []
var elapsed := 0.0

func _ready() -> void:
	texture = PHOTOS.front() # The Irish scrum opens each session.
	remaining.assign(PHOTOS.slice(1))
	remaining.shuffle()
	visibility_changed.connect(func(): set_process(is_visible_in_tree()))
	set_process(is_visible_in_tree())

static func next_photo(deck: Array[Texture2D], previous: Texture2D) -> Texture2D:
	if deck.is_empty():
		deck.assign(PHOTOS)
		deck.shuffle()
		if deck.size() > 1 and deck.back() == previous:
			var other := randi_range(0, deck.size() - 2)
			deck[-1] = deck[other]
			deck[other] = previous
	return deck.pop_back()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed < HOLD_SECONDS:
		return
	if incoming.texture == null:
		incoming.texture = next_photo(remaining, texture)
		incoming.show()
	incoming.self_modulate.a = smoothstep(HOLD_SECONDS, HOLD_SECONDS + FADE_SECONDS, elapsed)
	if elapsed >= HOLD_SECONDS + FADE_SECONDS:
		texture = incoming.texture
		incoming.hide()
		incoming.texture = null
		elapsed = 0.0
