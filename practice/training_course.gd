extends Node3D

signal progress_changed(message: String)
signal counter_struck(at: Vector3, speed: float, fend: bool)

const Prop = preload("res://practice/equipment/training_prop.gd")
const TackleBag = preload("res://practice/equipment/tackle_bag.gd")
const Pole = preload("res://practice/equipment/slalom_pole.gd")
const Physics = preload("res://gameplay/field/training_physics.gd")
const Dummy = preload("res://practice/equipment/playground_dummy.gd")
const GateDefender = preload("res://gameplay/defense/gate_defender.gd")
const CharacterMotion = preload("res://gameplay/characters/character_motion.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const PracticeLineup = preload("res://gameplay/characters/practice_lineup.gd")
var practice_lineup: PracticeLineup
const COACH_MODEL_PATH := "res://assets/characters/coach_tama.tscn"
const GRID_COUNT := 4
const GRID_GAP := 3.0
const OUTER_HALF_WIDTH := 12.5
const Pitch = preload("res://gameplay/field/pitch.gd")
const FREEPLAY_START := Vector3(0, 0, -Pitch.HALF_LENGTH + 20)
const COACH_SPOT := FREEPLAY_START + Vector3(1.4, 0, -4.5)
const DUEL_GATE := FREEPLAY_START
const GATE_INSTRUCTION := "Carry the ball between the yellow poles."
const DUEL_CUES := {
	0: "Beat the defender. Ground the ball over the line.",
	1: "If the defender comes to you, pass. If they stay wide, run.",
	2: "Draw the first defender, then pass.",
	6: "Move the ball. Run into the gap.",
}
const DUEL_HALF_WIDTH := 4.0
const REAR_ALLOWANCE := 5.0
enum Duel { OFF, READY, LIVE }
var duel := Duel.OFF
var shown_instructions: Array[String] = []
var duel_supports := 0
var duel_carrier_slot := 0
# Left-to-right starting lineup for this drill, retained across passes and retries.
var duel_attackers: Array[Runner] = []
var duel_half_width: float:
	get: return DUEL_HALF_WIDTH if duel_supports == 0 else (duel_supports + 1) * CHANNEL_WIDTH * 0.5 + 1.0
var coach_move: Tween
const CHASE_LENGTH := 26.0
const GRID_LENGTH := 18.0
const FIRST_GRID_ENTRY := 48.0
const CHANNEL_WIDTH := preload("res://gameplay/attack/support_run.gd").WIDTH
var defense := preload("res://gameplay/defense/defensive_line.gd").new()
var grid_number := 1
var dummies: Array[GateDefender] = []
var defender: GateDefender:
	get: return dummies.front() if not dummies.is_empty() else null
var line_practice := false
var sevens := false
var use_channels: bool:
	get: return line_practice or sevens or duel_supports > 0
var cover_defense := false
var freeplay := false
var chase_lane: bool:
	get: return line_practice and grid_number == 0
var outer_cones_from := 0
const WARMUP_GREETING_METRES := 20.0
var warmup_metres := 0.0
var returned_from_drill := false
var coach: Node3D
var coach_whistle: AudioStreamPlayer3D
const Sideline = preload("res://practice/coach/coach_sideline.gd")
const CoachLook = preload("res://practice/coach/coach_look.gd")
const CoachExchange = preload("res://practice/coach/coach_exchange.gd")
var exchange: CoachExchange
var sideline: Sideline
var coach_look: CoachLook
var coach_body: StaticBody3D

var circuit := false
var bag_spots := PackedVector3Array()
var pole_starts := PackedVector3Array()
var cone_starts := PackedVector3Array()

var bags: Array[TackleBag] = []
var cones: Array[Prop] = []
var poles: Array[RigidBody3D] = []
var bag_count := 0

func open_freeplay() -> bool:
	return freeplay and duel == Duel.OFF

func _ready() -> void:
	if freeplay:
		spawn_coach()
	for spot in bag_spots:
		var bag := TackleBag.new()
		bag.position = spot
		add_child(bag)
		bags.append(bag)
		bag.first_carrier_hit.connect(count_bag)
	build_poles()
	if not cone_starts.is_empty(): build_cones()
	reset()

func build_poles() -> void:
	for spot in pole_starts:
		var pole := Pole.new()
		pole.position = spot
		poles.append(pole)
		add_child(pole)

func support_count() -> int:
	if sevens: return 6
	if duel != Duel.OFF: return duel_supports
	return grid_number if line_practice and not chase_lane else 0

func grid_rect(number: int) -> Rect2:
	if number == 0:
		return Rect2(-5, FIRST_GRID_ENTRY - CHASE_LENGTH, 10, CHASE_LENGTH)
	var width := (number + 1) * CHANNEL_WIDTH + 2.0
	var entry := FIRST_GRID_ENTRY - CHASE_LENGTH - GRID_GAP - (number - 1) * (GRID_LENGTH + GRID_GAP)
	return Rect2(-width * 0.5, entry - GRID_LENGTH, width, GRID_LENGTH)

func grid_start() -> Vector3:
	return Vector3(-grid_number * CHANNEL_WIDTH * 0.5, 0, grid_rect(grid_number).end.y - 3.0)

func drill_back_line() -> float:
	if duel != Duel.OFF: return DUEL_GATE.z + 2.0 + REAR_ALLOWANCE
	if line_practice: return grid_rect(grid_number).end.y + REAR_ALLOWANCE
	return INF

func spawn_coach() -> void:
	coach = CharacterMotion.instantiate(load(COACH_MODEL_PATH))
	coach.position = COACH_SPOT
	var toward_player := FREEPLAY_START - COACH_SPOT
	coach.rotation.y = atan2(toward_player.x, toward_player.z)
	add_child(coach)
	coach_whistle = AudioStreamPlayer3D.new()
	coach_whistle.name = "Whistle"
	coach_whistle.position.y = 1.65
	coach_whistle.unit_size = 15.0
	coach_whistle.max_db = -12.0
	coach.add_child(coach_whistle)
	sideline = Sideline.new()
	sideline.position = coach_whistle.position
	coach.add_child(sideline)
	sideline.load_story_progress("user://tama_stories.cfg")
	coach_look = CoachLook.new()
	coach_look.coach = coach
	CharacterMotion.skeleton_of(coach).add_child(coach_look)
	var animator: AnimationPlayer = coach.get_node("AnimationPlayer")
	animator.play(&"Coach/Stand")
	coach_body = StaticBody3D.new()
	coach_body.collision_layer = Physics.Layer.DUMMY
	coach_body.collision_mask = 0
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.30
	capsule.height = 1.75
	Physics.collider(coach_body, capsule, Vector3.UP * 0.875)
	coach.add_child(coach_body)
	exchange = CoachExchange.new(coach)

func face_practice_player(at: Vector3, dt: float, watching_miss := false) -> void:
	var idle_stance := exchange.stage == exchange.Stage.IDLE and not exchange.walking_home and not (coach_move and coach_move.is_running())
	coach_look.face_player(at, dt, idle_stance and not watching_miss)

func set_grid(number: int) -> void:
	defense.clear()
	if grid_number != number: shown_instructions.clear()
	grid_number = number
	for guard in dummies:
		remove_child(guard)
		guard.queue_free()
	dummies.clear()
	if not line_practice: return
	var rect := grid_rect(number)
	var guards := maxi(1, number)
	practice_lineup = PracticeLineup.new(guards, support_count())
	var sector := rect.size.x / guards
	for i in guards:
		var center := rect.position.x + (i + 0.5) * sector
		var guard_z := rect.end.y - 14.0 if chase_lane else rect.position.y + 4.0
		spawn_defender(Vector3(center, 0, guard_z))

func spawn_defender(at: Vector3, slot := -1) -> void:
	var guard := GateDefender.new()
	if practice_lineup:
		var index := dummies.size() if slot < 0 else slot
		guard.athlete.athlete_scene = load(practice_lineup.defenders[index])
	guard.free_tracking = use_channels or cover_defense or duel != Duel.OFF
	guard.position = at
	if line_practice:
		var rect := grid_rect(grid_number)
		guard.lateral_bounds = Vector2(rect.position.x, rect.end.x)
	elif duel != Duel.OFF:
		guard.lateral_bounds = Vector2(DUEL_GATE.x - duel_half_width, DUEL_GATE.x + duel_half_width)
	elif cover_defense:
		# Hold a channel before the break. Pursuit can cross the whole pitch.
		guard.lateral_bounds = Vector2(at.x - GateDefender.HALF_WIDTH, at.x + GateDefender.HALF_WIDTH)
	guard.counter_struck.connect(counter_struck.emit)
	if slot < 0:
		dummies.append(guard)
	else:
		var old := dummies[slot]
		remove_child(old)
		old.queue_free()
		dummies[slot] = guard
	add_child(guard)

func set_up_duel(briefing := false, support_runners := 0, defenders := 1) -> void:
	if not freeplay: return
	if duel != Duel.OFF and (briefing or duel_supports != support_runners or dummies.size() != defenders): clear_duel()
	var middle := floori(support_runners * 0.5)
	duel_carrier_slot = middle + randi_range(-1, 1) if support_runners in [2, 6] else middle
	if duel == Duel.OFF:
		shown_instructions.clear()
		duel_supports = support_runners
		practice_lineup = PracticeLineup.new(defenders, support_runners)
		if defenders > 1: defense = preload("res://gameplay/defense/connected_defense.gd").new()
		duel = Duel.READY
		for metres: int in [0, 10, 20]:
			var center := DUEL_GATE + Vector3.FORWARD * metres
			for side: int in [-1, 1]:
				pole_starts.append(center + Vector3.RIGHT * side * duel_half_width)
		build_poles()
		for slot in defenders:
			var offset := lerpf(-duel_half_width, duel_half_width, (slot + 0.5) / defenders)
			spawn_defender(Vector3(DUEL_GATE.x + offset, 0, -Pitch.HALF_LENGTH + 5.0))
	elif not briefing:
		return
	move_coach(Vector3(DUEL_GATE.x + duel_half_width + 2, 0, COACH_SPOT.z), -PI / 2, briefing)

func move_coach(spot: Vector3, facing: float, point := false) -> void:
	if coach_move: coach_move.kill()
	var animator: AnimationPlayer = coach.get_node("AnimationPlayer")
	var travel := spot - coach.position
	var heading := coach.rotation.y
	coach_move = create_tween()
	if point:
		var gate := DUEL_GATE - coach.position
		heading += angle_difference(heading, atan2(gate.x, gate.z))
		animator.play(&"Gesture/Point", 0.10)
		coach_move.tween_property(coach, "rotation:y", heading, 0.23)
		coach_move.tween_interval(0.82)
	if travel.length() > 0.05:
		heading += angle_difference(heading, atan2(travel.x, travel.z))
		coach_move.tween_callback(animator.play.bind(&"ClassicWalk", 0.12))
		coach_move.tween_property(coach, "position", spot, travel.length() / 1.6)
		coach_move.parallel().tween_property(coach, "rotation:y", heading, 0.16)
	coach_move.tween_callback(animator.play.bind(&"Coach/Stand", 0.16))
	coach_move.tween_property(coach, "rotation:y", heading + angle_difference(heading, facing), 0.20)

func clear_duel() -> void:
	if duel == Duel.OFF: return
	duel = Duel.OFF
	duel_supports = 0
	duel_carrier_slot = 0
	duel_attackers.clear()
	practice_lineup = null
	defense.clear()
	defense = preload("res://gameplay/defense/defensive_line.gd").new()
	for fixtures: Array in [dummies, cones, poles]:
		for fixture: Node in fixtures:
			remove_child(fixture)
			fixture.queue_free()
		fixtures.clear()
	cone_starts.clear()
	pole_starts.clear()
	var toward_player := FREEPLAY_START - COACH_SPOT
	move_coach(COACH_SPOT, atan2(toward_player.x, toward_player.z))

func outside_duel(at: Vector3) -> bool:
	if at.z <= -Pitch.HALF_LENGTH:
		return not Pitch.in_attacking_in_goal(at)
	return absf(at.x - DUEL_GATE.x) > duel_half_width or at.z > drill_back_line()

func reset_defenders() -> void:
	defense.clear()
	for i in dummies.size():
		if dummies[i].simulator.is_simulating_physics():
			spawn_defender(dummies[i].home, i)
		else:
			dummies[i].reset_gate()

func cone_gate(center: Vector3, half_width: float) -> void:
	for side in [-1, 1]:
		cone_starts.append(center + Vector3.RIGHT * half_width * side)

func build_cones() -> void:
	var orange := StandardMaterial3D.new()
	orange.albedo_color = Color("#ff7022")
	var cone := CylinderMesh.new()
	cone.height = 0.27
	cone.top_radius = 0.025
	cone.bottom_radius = 0.14
	cone.radial_segments = 12
	cone.material = orange
	var white := orange.duplicate() as StandardMaterial3D
	white.albedo_color = Color("#e9e6dc")
	var white_cone := cone.duplicate() as CylinderMesh
	white_cone.material = white
	var hull := cone.create_convex_shape()
	var base := BoxMesh.new()
	base.size = Vector3(0.32, 0.024, 0.32)
	base.material = orange
	var white_base := base.duplicate() as BoxMesh
	white_base.material = white
	var sole := BoxShape3D.new()
	sole.size = base.size
	for i in cone_starts.size():
		var spot := cone_starts[i]
		var outer := line_practice and i >= outer_cones_from
		var body := Prop.new()
		body.position = spot + Vector3.UP * 0.014
		body.mass = 0.38
		body.collision_layer = Physics.Layer.CONE
		body.collision_mask = Physics.Layer.GROUND | Physics.Layer.CONE | Physics.Layer.BALL | Physics.Layer.BAG | Physics.Layer.FOOT | Physics.Layer.POLE
		body.physics_material_override = Physics.material(0.75, 0.06)
		body.continuous_cd = true
		Physics.mesh_piece(body, white_base if outer else base)
		Physics.mesh_piece(body, white_cone if outer else cone, Vector3.UP * 0.146)
		Physics.collider(body, sole)
		Physics.collider(body, hull, Vector3.UP * 0.146)
		cones.append(body)
		add_child(body)

func reset() -> void:
	bag_count = 0
	if line_practice and dummies.is_empty(): set_grid(grid_number)
	reset_defenders()
	for bag in bags:
		bag.reset()
	for i in cones.size():
		var spot := cone_starts[i]
		reset_body(cones[i], spot + Vector3.UP * 0.014)
	for i in poles.size():
		reset_body(poles[i], pole_starts[i])

func start_live_play() -> void:
	duel = Duel.LIVE
	report_progress()

func report_progress() -> void:
	var instruction := ""
	if duel == Duel.READY:
		instruction = "Pass to start, or carry through the yellow poles." if duel_supports > 0 else GATE_INSTRUCTION
	elif duel == Duel.LIVE:
		instruction = DUEL_CUES.get(duel_supports, "Ground the ball over the try line.")
	elif chase_lane:
		instruction = "1 v 1   ·   Beat the defender and reach the gold line"
	elif line_practice:
		instruction = "%d v %d   ·   Carry over the gold line" % [grid_number + 1, grid_number]
	if instruction in shown_instructions: instruction = ""
	elif not instruction.is_empty(): shown_instructions.append(instruction)
	progress_changed.emit(instruction)

func reset_body(body: RigidBody3D, at: Vector3) -> void:
	body.transform = Transform3D(Basis.IDENTITY, at)
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.sleeping = false
	body.reset_physics_interpolation()

func count_bag() -> void:
	if line_practice: return
	bag_count += 1
	progress_changed.emit("Bags  %d/%d" % [bag_count, bags.size()])

func advance(dt: float, carrier: Vector3, manual_guard: GateDefender = null) -> void:
	for slot in dummies.size():
		var dummy := dummies[slot]
		if dummy != manual_guard: dummy.advance(dt)
		if dummy.ready_to_reset(carrier):
			dummy.begin_recovery()
	for bag in bags:
		bag.advance(dt, carrier)
