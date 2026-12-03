extends Node3D

const STEPS := [
	preload("res://assets/audio/grass_step_a.wav"), preload("res://assets/audio/grass_step_b.wav"),
	preload("res://assets/audio/grass_step_c.wav"), preload("res://assets/audio/grass_step_d.wav"),
	preload("res://assets/audio/grass_step_e.wav"), preload("res://assets/audio/grass_step_f.wav"),
]
var last_step := -1
const BOUNCE := preload("res://assets/audio/turf_bounce.wav")
const PUNT := preload("res://assets/audio/punt.wav")
const BAG := preload("res://assets/audio/bag_hit.wav")
const CONE := preload("res://assets/audio/cone_hit.wav")
const POST := preload("res://assets/audio/post_ping.wav")
const TACKLE_IMPACT := preload("res://assets/audio/tackles/impact.tres")
const TACKLE_IMPACT_LAYER := preload("res://assets/audio/tackles/impact_layer.tres")
const TACKLE_GROUND := preload("res://assets/audio/tackles/ground.tres")
const TACKLE_GROUND_LAYER := preload("res://assets/audio/tackles/ground_layer.tres")
const TRY_SLIDE := preload("res://assets/audio/try_slide.wav")
const FEND_CONTACT := preload("res://assets/audio/tackles/fend_contact.wav")
var equipment: Array[AudioStreamPlayer3D] = []
var next_voice := 0
var metal := AudioStreamPlayer3D.new()
var foot_raised := [false, false]
var feet: Array[AudioStreamPlayer3D] = []
var impact := AudioStreamPlayer3D.new()
var strike := AudioStreamPlayer3D.new()

func _ready() -> void:
	for i in 2:
		var foot := AudioStreamPlayer3D.new()
		feet.append(foot)
		add_child(foot)
	impact.stream = BOUNCE
	strike.stream = PUNT
	add_child(impact)
	add_child(strike)
	for i in 6:
		var voice := AudioStreamPlayer3D.new()
		add_child(voice)
		equipment.append(voice)
	metal.stream = POST
	metal.unit_size = 18.0
	add_child(metal)

func update_boot(index: int, sole: Vector3, speed: float) -> void:
	if speed < 0.45:
		foot_raised[index] = false
	elif sole.y > 0.165:
		foot_raised[index] = true
	elif foot_raised[index] and sole.y < 0.115:
		foot_raised[index] = false
		last_step = (last_step + randi_range(1, STEPS.size()-1)) % STEPS.size()
		feet[index].stream = STEPS[last_step]
		play_at(feet[index], sole, lerpf(-26.0, -18.0, clampf(speed/7.4, 0.0, 1.0)))

func bounce(at: Vector3, speed: float) -> void:
	if speed > 0.85:
		play_at(impact, at, lerpf(-23.0, -10.0, clampf(speed/11.0, 0.0, 1.0)))

func kick(at: Vector3, power: float) -> void:
	play_at(strike, at, lerpf(-14.0, -9.0, power))

func bag_hit(at: Vector3, speed: float) -> void:
	play_one_shot(BAG, at, lerpf(-19.0, -6.0, smoothstep(0.75, 7.5, speed)))

func cone_hit(at: Vector3, speed: float) -> void:
	play_one_shot(CONE, at, lerpf(-23.0, -11.0, smoothstep(0.75, 6.0, speed)))

func tackle_hit(at: Vector3, closing_speed: float) -> void:
	var level := lerpf(-12.0, -4.0, smoothstep(1.0, 9.0, closing_speed))
	play_one_shot(TACKLE_IMPACT, at, level)
	play_one_shot(TACKLE_IMPACT_LAYER, at, level - 7.0)

func tackle_ground(at: Vector3) -> void:
	play_one_shot(TACKLE_GROUND, at, -8.0)
	play_one_shot(TACKLE_GROUND_LAYER, at, -14.0)

func try_slide(at: Vector3, speed: float) -> void:
	play_one_shot(TACKLE_GROUND, at, -15.0)
	play_one_shot(TRY_SLIDE, at, lerpf(-10.0, -5.0, smoothstep(0.5, 6.0, speed)))

func counter_hit(at: Vector3, speed: float, fend: bool) -> void:
	var intensity := smoothstep(1.0, 7.4, speed)
	if fend:
		play_one_shot(FEND_CONTACT, at, lerpf(-16.0, -10.0, intensity))
	else:
		play_one_shot(TACKLE_IMPACT, at, lerpf(-15.0, -8.0, intensity))

func play_one_shot(sound: AudioStream, at: Vector3, level: float) -> void:
	var voice := equipment[next_voice]
	next_voice = (next_voice + 1) % equipment.size()
	voice.stream = sound
	play_at(voice, at, level)

func post_ping(at: Vector3, speed: float) -> void:
	if speed >= 0.85:
		play_at(metal, at, lerpf(-20.0, -4.0, smoothstep(0.85, 16.0, speed)))

func play_at(source: AudioStreamPlayer3D, at: Vector3, level: float) -> void:
	source.global_position = at
	source.volume_db = level
	source.pitch_scale = randf_range(0.94, 1.06)
	source.play()
