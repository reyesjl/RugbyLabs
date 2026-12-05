extends Node3D

const Possession = preload("res://gameplay/ball/possession.gd")
const Passing = preload("res://gameplay/ball/passing.gd")
const DefenseUpdate = preload("res://gameplay/defense/defense_update.gd")
const Physics = preload("res://gameplay/field/training_physics.gd")
const TackleBag = preload("res://practice/equipment/tackle_bag.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const SupportRun = preload("res://gameplay/attack/support_run.gd")
const Pitch = preload("res://gameplay/field/pitch.gd")
const LandingMarker = preload("res://gameplay/ball/landing_marker.gd")
const CameraSettings = preload("res://ui/menus/camera_settings.gd")
const BACKPEDAL_TIME := 0.65
const RUN_SPEED := 5.7
const RUN_ACCELERATION := 18.0
const TOP_END_ACCELERATION := 2.5
const EASE_OFF_DECELERATION := 14.0
const PLANT_TIME := 0.085
const ACTION_TRAVEL := preload("res://assets/rugby08_travel.tres")
enum Travel { BUMP, STEP, FEND, TRY_DIVE, TRY_BIG_DIVE, FEND_SIDE, LOOSE_DIVE, TRY_REACH, TRY_LEFT, TRY_LONG }
const DIVE_TRACKS := {&"TryDive": Travel.TRY_DIVE, &"TryBigDive": Travel.TRY_BIG_DIVE, &"LooseDive": Travel.LOOSE_DIVE, &"TryReachDive": Travel.TRY_REACH, &"TryLeftDive": Travel.TRY_LEFT, &"TryLongDive": Travel.TRY_LONG}
const STEP_TIME := 11.0 / 15.0
const STEP_WIDTH_SCALE := 1.55
const CUTBACK_PLANT_TIME := 0.245
const DRIVE_TIME := 0.64
const CATCH_TIME := 0.33
const BUMP_SHOULDER_REACH := 0.18
const RUN_ENTER_SPEED := 4.4
const RUN_EXIT_SPEED := 3.4
const BACKPEDAL_SPEED := 3.0
const TURN_RATE := TAU * 1.1
const POP_HOLD := Passing.POP_HOLD
const LONG_HOLD := Passing.LONG_HOLD
const MAX_HOLD := Passing.MAX_HOLD
const CHANNEL_HOLD := Passing.CHANNEL_HOLD
const SKIP_HOLD := Passing.SKIP_HOLD
const SKIP_FLIGHT := Passing.SKIP_FLIGHT
const MIN_GATHER := 0.05
const GRAVITY := Runner.Ball.GRAVITY
const FOLLOW_THROUGH := 0.06
const KICK_HOLD := 0.82
const KICK_DROP := 0.29
const KICK_AIM_RATE := deg_to_rad(540.0)
const PUNT_APPROACH_SPEED := 3.8
const DROP_GOAL_APPROACH_SPEED := 2.8

const FrontTackle = preload("res://gameplay/contact/front_tackle.gd")

var tackle_went_out := false
var tackle: FrontTackle
var contact_starts: Dictionary[Course.GateDefender, Vector3] = {}
var capsule_guard: Course.GateDefender
var capsule_fraction := INF
var manual_contact_guard: Course.GateDefender
var square_contacts := 0
var fend_age := INF
var queued_fend_left := 0.0

const Phase = Possession.Phase
var ball := Runner.Ball.new()
var possession := Possession.new(ball)

enum StickMove { READY, STEP, FEND, WAIT_NEUTRAL }
var stick_move := StickMove.READY
var fend_side := 1
var held_step_side := 0
var buffered_step := 0
var step_side := 0
var step_elapsed := STEP_TIME
var step_entry_yaw := 0.0
var step_entry_velocity := Vector3.ZERO
var step_entry_opposition := 0.0
var recovering_cut_heading := false
var drive_elapsed := DRIVE_TIME
var drive_entry_speed := 0.0
var drive_hit_bag := false
var drive_forward := Vector3.FORWARD
var drive_catch_side := 1

@export var athlete_scene: PackedScene
var starting_player := Runner.new()
var player := starting_player
var support_lineup: Course.PracticeLineup
var supports: Array[SupportRun] = []
var defense_update := DefenseUpdate.new(possession, supports)
var down_line := preload("res://gameplay/attack/down_line.gd").new()
# Preferred receiver or loose-ball switching option.
var support: SupportRun
var carrier_channel := 0.0
var released_by: Runner:
	get: return possession.released_by
	set(value): possession.released_by = value
var kick_chaser: Runner
const DUEL_RECOVERY_SECONDS := 3.0
var duel_return_target := Vector3.ZERO
var kick_winner: Course.GateDefender
var interception := preload("res://gameplay/defense/pass_interception.gd").new()
var pass_tipper: Course.GateDefender:
	get: return interception.tipper
var intercepted_pass := false
var camera_focus := Vector3.ZERO
var boots: Array[AnimatableBody3D] = []
var boot_toes: Array[int] = []
var bag_boot_sweep := ShapeCast3D.new()
var fend_contact := preload("res://gameplay/contact/fend_contact.gd").new()
var torso := AnimatableBody3D.new()
var runner_capsule := CapsuleShape3D.new()
var catch_palms: Array[AnimatableBody3D] = []
var leap_deflected := false
var velocity := Vector3.ZERO
var retreat_time := 0.0
var running := false
var last_play_result := ""
var pass_side := 0
var pass_pose_side := 0
var incoming_receiver: Runner
var incoming_targeted := false
var incoming_deadline := 0.0
const ReceivingAction = preload("res://gameplay/ball/receiving_action.gd")
var pending_action := ReceivingAction.new()
var queued_side: int:
	get: return pending_action.choice if pending_action.kind == ReceivingAction.Kind.PASS else 0
var queued_duration: float:
	get: return pending_action.released_duration
var queued_start_usec: int:
	get: return pending_action.started_usec
	set(value): pending_action.started_usec = value
var phase: Possession.Phase:
	get: return possession.phase
	set(value): possession.phase = value
var charge_started_usec := 0
var held_time := 0.0
var phase_time: float:
	get: return possession.elapsed
	set(value): possession.elapsed = value
var power := 0.0
var charge_device := -1
var rumble_step := -1
var kick_entry_velocity := Vector3.ZERO
var kick_entry_yaw := 0.0
var kick_aim_yaw := 0.0
var kick_drop_from := Vector3.ZERO
const TRY_ZONE := 6.0
const DivePlant = preload("res://gameplay/contact/dive_plant.gd")
const DIVE_HOLD := 0.15
const BIG_DIVE_HOLD := 0.32
var try_clip: StringName = &"TryStanding"
const TryRecovery = preload("res://gameplay/contact/ground_recovery.gd")
var try_travel_track := Travel.TRY_DIVE
var try_travel_scale := 1.0
var try_aim := Vector3.FORWARD
var try_entry_line := Vector3.FORWARD
var try_windup: StringName
var try_plant_sample := 0.0
var try_pose_yaw_offset := 0.0
var try_hand_reach := 0.0
var loose_diver: Course.GateDefender
var loose_dive_start_time := 0.0
var loose_plant_limit := PI
var try_recovery: TryRecovery
const SET_SWEEP_PERIOD := 1.70
const RUSHED_SWEEP_PERIOD := 0.83
var diving := false
var try_load := 0.0
var try_scored := false
var sweep := 0.0
var sweep_cycles := 0.0
var sweep_sample_age := 0.0
var drop_difficulty := 0.0
var drop_to_boot_time := 0.32
var impact_yaw := 0.0
var kick_plant_line := Vector3.FORWARD
var drop_contacts := 0
var goal_pending := false
var last_ball_at := Vector3.ZERO
var kick_kind: Runner.Kick:
	get: return possession.kick_kind
	set(value): possession.kick_kind = value
var punt_modifier := false
var kick_arc := preload("res://gameplay/ball/kick_arc.gd").new()
var landing_marker := LandingMarker.new()
const PlayerSwitch = preload("res://gameplay/control/player_switch.gd")
const TurnoverChase = preload("res://gameplay/defense/turnover_chase.gd")
var player_switch := PlayerSwitch.new()
var scoop_side: int:
	get: return possession.scoop_side
var still_ball_time := 0.0
var loose_y_device := -2
const TOE_HOLD := 0.15
var toe_hold_time := 0.0
var toe_runner: Runner
const TOE_CONTACT_HEIGHT := 0.65
var toe_cooldown := 0.0
var toe_reach := 0.0
var toe_leg := 0
var toe_finish := Vector3.ZERO
var pitch_audio := preload("res://gameplay/field/pitch_audio.gd").new()
var throw_time := 0.10
var launch_velocity := Vector3.ZERO
var pad := -1
var triggers_held := [false, false]
var pass_keys_held := [false, false]
var coach_prompt := preload("res://practice/coach/coach_prompt.gd").new()
const PracticeCoach = preload("res://practice/coach/practice_coach.gd")
var practice_coach := PracticeCoach.new()
var duel_try_reaction := PracticeCoach.Reaction.TRY
var duel_pass_released := false
var duel_tackle_read := PracticeCoach.TackleRead.OTHER
var overlap_pass := preload("res://practice/coach/overlap_pass_read.gd").new()
const SevenOnFiveRead = preload("res://practice/coach/seven_on_five_read.gd")
var seven_on_five: SevenOnFiveRead
var camera_settings := preload("res://ui/menus/camera_settings.tscn").instantiate() as CameraSettings
const TrainingMenu = preload("res://ui/menus/training_menu.gd")
var menu: TrainingMenu:
	get:
		if not menu: menu = preload("res://ui/menus/training_menu.tscn").instantiate()
		return menu
var camera_blend := 0.0
const Course = preload("res://practice/training_course.gd")
var course := Course.new()
var sevens: SevensMatch
const SevensMatch = preload("res://gameplay/sevens/sevens_match.gd")
var tutorial := preload("res://tutorials/tutorial.gd").new()
var tutorial_defense := preload("res://tutorials/tutorial_defense.gd").new()
var tutorial_prompt := preload("res://tutorials/tutorial_prompt.gd").new()
const INSTRUCTION_CUE := preload("res://assets/tutorial/instruction.wav")
const START_WHISTLE := preload("res://assets/tutorial/start_whistle.wav")
const FINISH_WHISTLE := preload("res://assets/tutorial/whistle.wav")
const WHISTLE_DELAY := 0.70
var tutorial_audio := AudioStreamPlayer.new()
var whistle_audio := AudioStreamPlayer.new()
var finish_elapsed := 0.0
var tutorial_uses_pad := false:
	set(value):
		if tutorial_uses_pad == value: return
		tutorial_uses_pad = value
		menu.uses_pad = value
		practice_coach.update_hint(value)
		camera_settings.update_hint(value)
var camera_roll := 0.0
var camera_lead := 0.0
var camera_stride := 0.0
var marked_runner: Runner
var marker_head_offset := Vector3.ZERO

func configure_power_meter() -> void:
	var channel := CHANNEL_HOLD / MAX_HOLD
	var skip := SKIP_HOLD / MAX_HOLD
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, channel, (channel + skip) * 0.5, skip, 1.0])
	gradient.colors = PackedColorArray([Color("#87e69c"), Color("#ffe466"), Color("#ffa44a"), Color("#fc6653"), Color("#ef5153")])
	var texture := GradientTexture2D.new()
	var meter: TextureProgressBar = $HUD/PowerBar/Fill
	texture.width = roundi(meter.size.x)
	texture.height = roundi(meter.size.y)
	texture.fill_to = Vector2.RIGHT
	texture.gradient = gradient
	meter.texture_under = texture
	meter.texture_progress = texture

func _ready() -> void:
	configure_power_meter()
	get_viewport().size_changed.connect(resize_progress)
	var environment := Environment.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#527c9c")
	sky_material.sky_horizon_color = Color("#aec3c9")
	sky_material.ground_horizon_color = sky_material.sky_horizon_color
	sky_material.ground_bottom_color = Color("#637d6e")
	environment.sky = Sky.new()
	environment.sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#ebf3ff")
	environment.ambient_light_energy = 0.68
	$Camera.environment = environment
	add_child(Pitch.new())
	course.progress_changed.connect(set_course_progress)
	add_child(course)
	player.athlete_scene = athlete_scene if athlete_scene else load(menu.appearance.scene_path())
	add_child(player)
	add_child(ball)
	add_child(kick_arc)
	add_child(landing_marker)
	add_child(player_switch)
	add_child(pitch_audio)
	ball.turf_hit.connect(pitch_audio.bounce)
	ball.frame_hit.connect(pitch_audio.post_ping)
	wire_equipment_audio()
	add_child(tutorial)
	$HUD/TutorialOverlay.add_child(tutorial_prompt)
	tutorial_prompt.hide()
	add_child(tutorial_audio)
	add_child(whistle_audio)
	whistle_audio.volume_db = -15.0
	tutorial.completed.connect(menu.record_completion)
	tutorial.restart_attempt.connect(restart_attempt)
	tutorial.exhausted.connect(func():
		open_menu()
		menu.lesson_result(false)
	)
	ball.turf_hit.connect(func(_at: Vector3, _speed: float):
		if sevens: sevens.note_bounce(_at)
		if phase == Phase.DROP_BOUNCE:
			drop_contacts += 1
	)
	build_carrier_colliders()
	ball.body_entered.connect(func(other: Node):
		if course.open_freeplay() and other == course.coach_body and phase == Phase.KICK_CHASE:
			course.sideline.hit()
		if player.leap_time >= 0.0 and other is AnimatableBody3D and (other == torso or other in catch_palms):
			leap_deflected = true
	)
	add_child(fend_contact)
	var menus := CanvasLayer.new()
	menus.layer = 2
	add_child(menus)
	var local_menu := not menu.is_inside_tree()
	if local_menu:
		menus.add_child(menu)
		menu.mode_requested.connect(start_local_mode)
		menu.exit_mode_requested.connect(func(): get_tree().change_scene_to_file("res://runtime/game_flow.tscn"))
	menus.add_child(camera_settings)
	menus.add_child(practice_coach)
	$HUD.add_child(coach_prompt)
	practice_coach.dismissed.connect(dismiss_coach)
	practice_coach.add_drill("1 v 1 · Beat the defender", "Get past one defender to score.", start_duel, practice_coach.DUEL_BRIEFING)
	practice_coach.add_drill("2 v 1 · Draw and pass", "Make the defender choose who to tackle.", start_duel.bind(1), practice_coach.DRAW_AND_PASS_BRIEFING)
	practice_coach.add_drill("3 v 2 · Work the overlap", "Create space for the outside runner.", start_duel.bind(2, 2), practice_coach.WORK_THE_OVERLAP_BRIEFING)
	practice_coach.add_drill("7 v 5 · Find the space", "Pull the defence across to open a gap.", start_duel.bind(6, 5), practice_coach.FIND_THE_SPACE_BRIEFING)
	landing_marker.animate = camera_settings.ring_motion.button_pressed
	camera_settings.ring_motion.toggled.connect(func(enabled: bool): landing_marker.animate = enabled)
	menu.resume_requested.connect(enter_pitch)
	menu.camera_requested.connect(open_camera_settings)
	camera_settings.back_requested.connect(close_camera_settings)
	Input.joy_connection_changed.connect(controller_changed)
	refresh_input()
	if local_menu:
		reset_drill()
		open_menu()
	get_viewport().gui_focus_changed.connect(func(control: Control):
		if menus.is_ancestor_of(control) and control.is_visible_in_tree():
			menu.get_node("NavigationTone").play()
	)

func wire_equipment_audio() -> void:
	course.counter_struck.connect(pitch_audio.counter_hit)
	if course.freeplay:
		course.counter_struck.connect(record_duel_counter)
		practice_coach.speaker.text = course.coach.name
		course.sideline.panel = practice_coach
	for bag in course.bags:
		bag.struck.connect(pitch_audio.bag_hit)
	for cone in course.cones:
		cone.struck.connect(pitch_audio.cone_hit)

func start_local_mode(chapter: int) -> void:
	if not tutorial.playable(chapter): return
	var path := menu.appearance.scene_path()
	if not athlete_scene and starting_player.athlete_scene.resource_path != path:
		var previous := starting_player
		starting_player = Runner.new()
		starting_player.athlete_scene = load(path)
		add_child(starting_player)
		add_runner_capsule(starting_player)
		if player == previous: player = starting_player
		for member in supports:
			if member.runner == previous: member.runner = starting_player
		remove_child(previous)
		previous.queue_free()
	select_mode(chapter)

func select_mode(chapter: int) -> void:
	if tutorial.playable(chapter):
		start_course(chapter, Course.new())

func start_course(chapter: int, next_course: Course) -> void:
	if sevens:
		$PracticeGround.rotation.y = 0
		Course.GateDefender.dress(player, false)
		for member in supports: Course.GateDefender.dress(member.runner, false)
	sevens = SevensMatch.new() if chapter == tutorial.SEVENS else null
	square_contacts = 0
	remove_child(course)
	course.queue_free()
	course = next_course
	tutorial_defense = preload("res://tutorials/tutorial_defense.gd").new()
	tutorial.configure(chapter, course)
	course.progress_changed.connect(set_course_progress)
	add_child(course)
	wire_equipment_audio()
	menu.current_chapter = chapter
	if chapter >= 0: menu.selected_lesson = chapter
	tutorial_prompt.visible = chapter >= 0
	$HUD/CourseProgress.visible = chapter < 0 and not course.freeplay
	coach_prompt.visible = course.freeplay
	restart_attempt(chapter >= 0)
	if sevens: sevens.start(self)
	enter_pitch()

func restart_attempt(chapter_start := false) -> void:
	tutorial_audio.stop()
	whistle_audio.stop()
	finish_elapsed = 0.0
	tutorial_prompt.last_instruction = ""
	tutorial.reset_attempt()
	reset_drill(mode_start())
	if tutorial.activity: tutorial.activity.setup(self)
	if tutorial.chapter == tutorial.TACKLING:
		player.rotation.y = PI
		tutorial_defense.reset(course.dummies, tutorial.tackle_round)
		update_camera(1.0)
	if chapter_start:
		tutorial_prompt.present(tutorial, tutorial_uses_pad, tutorial.activity.hint(self, tutorial_uses_pad) if tutorial.activity else "")
		play_whistle(START_WHISTLE)
	elif tutorial.chapter >= 0:
		present_tutorial()

func mode_start() -> Vector3:
	if course.duel != Course.Duel.OFF:
		var offset := (course.duel_carrier_slot - course.duel_supports * 0.5) * SupportRun.WIDTH
		return Course.DUEL_GATE + Vector3.BACK + Vector3.RIGHT * offset
	if course.line_practice: return course.grid_start()
	if course.freeplay: return Course.FREEPLAY_START
	if tutorial.chapter == tutorial.TACKLING:
		return tutorial.SIDELINE_START if tutorial.tackle_round == tutorial.TackleRound.SIDELINE else Vector3(0, 0, -15)
	if tutorial.chapter == tutorial.PASSING: return Vector3(-10, 0, 0)
	return tutorial.SPAWN if tutorial.chapter == tutorial.FIRST_LESSON else Vector3.ZERO

func restart_mode() -> void:
	if course.duel != Course.Duel.OFF:
		start_duel(false, course.duel_supports, course.dummies.size())
		return
	if tutorial.chapter < 0:
		reset_drill(mode_start())
		return
	if tutorial.activity:
		select_mode(tutorial.chapter)
		return
	tutorial.reset_lesson()
	restart_attempt(true)

func play_tutorial_cue(stream: AudioStream, level_db: float) -> void:
	tutorial_audio.stream = stream
	tutorial_audio.volume_db = level_db
	tutorial_audio.play()

func play_whistle(stream: AudioStream) -> void:
	if course.coach_whistle:
		course.coach_whistle.stream = stream
		course.coach_whistle.volume_db = -21.0 if practice_coach.voice.playing else -15.0
		course.coach_whistle.play()
		return
	whistle_audio.stream = stream
	whistle_audio.play()

func present_tutorial() -> void:
	if tutorial_prompt.present(tutorial, tutorial_uses_pad, tutorial.activity.hint(self, tutorial_uses_pad) if tutorial.activity else ""):
		play_tutorial_cue(INSTRUCTION_CUE, -18.0)

func advance_chapter_finish(dt: float) -> void:
	var previous := finish_elapsed
	finish_elapsed += dt
	if previous < WHISTLE_DELAY and finish_elapsed >= WHISTLE_DELAY:
		play_whistle(FINISH_WHISTLE)
	if finish_elapsed >= WHISTLE_DELAY + FINISH_WHISTLE.get_length() + 0.25:
		open_menu()
		menu.lesson_result(true)

func controller_changed(_id: int, _connected: bool) -> void:
	refresh_input.call_deferred()

func refresh_input() -> void:
	var pads := Input.get_connected_joypads()
	var next_pad := pads[0] if not pads.is_empty() else -1
	if charging() and charge_device >= 0 and charge_device != next_pad:
		rearm()
	if next_pad != pad:
		clear_receiving_action()
		tutorial_uses_pad = next_pad >= 0
		punt_modifier = false
		loose_y_device = -2
		clear_carrier_controls()
	pad = next_pad
	for i in 2:
		triggers_held[i] = pad >= 0 and Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT + i) > 0.30

func build_carrier_colliders() -> void:
	var foot_shape := CapsuleShape3D.new()
	foot_shape.radius = 0.065
	foot_shape.height = 0.28
	for leg in player.legs:
		var boot := AnimatableBody3D.new()
		boot.sync_to_physics = false
		boot.collision_layer = Physics.Layer.FOOT
		boot.collision_mask = Physics.Layer.CONE
		Physics.collider(boot, foot_shape)
		add_child(boot)
		boots.append(boot)
		boot_toes.append(player.skeleton.get_bone_children(leg[2])[0])
	bag_boot_sweep.shape = foot_shape
	bag_boot_sweep.enabled = false
	bag_boot_sweep.collision_mask = Physics.Layer.BAG
	add_child(bag_boot_sweep)
	runner_capsule.radius = Pitch.CARRIER_RADIUS
	runner_capsule.height = 1.5
	torso.sync_to_physics = false
	torso.collision_layer = Physics.Layer.TORSO
	torso.collision_mask = Physics.Layer.POLE
	add_runner_capsule(player)
	Physics.collider(torso, runner_capsule)
	add_child(torso)
	var palm_shape := SphereShape3D.new()
	palm_shape.radius = 0.035
	for i in 2:
		var palm := AnimatableBody3D.new()
		palm.sync_to_physics = false
		palm.collision_layer = Physics.Layer.PALM
		palm.collision_mask = 0
		Physics.collider(palm, palm_shape)
		add_child(palm)
		catch_palms.append(palm)

func add_runner_capsule(runner: Runner) -> void:
	runner.collision_mask = Physics.Layer.BAG | Physics.Layer.DUMMY
	Physics.collider(runner, runner_capsule, Vector3.UP * 0.9)

func prepare_attackers() -> void:
	var passing_lesson := tutorial.chapter == tutorial.PASSING
	var count := tutorial.PASSES_EACH_WAY if passing_lesson else course.support_count()
	if tutorial.chapter == tutorial.KICKING: count = 1
	var keep := count if support_lineup == course.practice_lineup else 0
	support_lineup = course.practice_lineup
	while supports.size() > keep:
		var removed: SupportRun = supports.pop_back()
		remove_child(removed.runner)
		removed.runner.queue_free()
	while supports.size() < count:
		var member := SupportRun.new()
		member.runner = Runner.new()
		if support_lineup:
			member.runner.athlete_scene = load(support_lineup.supports[supports.size()])
		add_child(member.runner)
		add_runner_capsule(member.runner)
		supports.append(member)
	if course.duel == Course.Duel.OFF: return
	if course.duel_attackers.is_empty():
		for member in supports: course.duel_attackers.append(member.runner)
		course.duel_attackers.insert(floori(count * 0.5), starting_player)
	player = course.duel_attackers[course.duel_carrier_slot]

func reset_support() -> void:
	down_line.clear()
	var practice_kit := tutorial.chapter < 0 and not sevens
	player.wear_practice_kit(practice_kit)
	var count := supports.size()
	var passing_lesson := tutorial.chapter == tutorial.PASSING
	carrier_channel = player.position.x
	var grid_back := course.drill_back_line() - 0.5
	var carrier_slot := course.duel_carrier_slot if course.duel != Course.Duel.OFF else 0
	var left_channel := carrier_channel - carrier_slot * SupportRun.WIDTH
	var channels := Vector2(left_channel, left_channel + count * SupportRun.WIDTH)
	for i in count:
		var slot := i if i < carrier_slot else i + 1
		if course.duel != Course.Duel.OFF: supports[i].runner = course.duel_attackers[slot]
		var channel := left_channel + slot * SupportRun.WIDTH
		supports[i].runner.wear_practice_kit(practice_kit)
		supports[i].reset(player, channel if course.line_practice or course.duel_supports > 0 or passing_lesson else INF, grid_back, channels)
	support = supports.front() if count > 0 else null

func exchange_occupied_channel() -> void:
	for member in supports:
		# Cross into the next channel before exchanging. This leaves a buffer
		# on either side of the midpoint when the carrier changes direction.
		if absf(player.position.x - member.lane_x) + 1.0 < absf(player.position.x - carrier_channel):
			var vacated := carrier_channel
			carrier_channel = member.lane_x
			member.lane_x = vacated

func track_carrier_colliders(dt := 0.0) -> void:
	velocity += fend_contact.update_palms(player, dt)
	torso.position = player.position + Vector3.UP * 0.9
	var leap_mask := Physics.Layer.PALM | Physics.Layer.TORSO
	if player.leap_time >= 0.0 and not ball.freeze:
		for i in catch_palms.size():
			var arm := player.right_arm if i == 0 else player.left_arm
			var palm := player.joint_position(arm[2]).lerp(player.joint_position(arm[3]), 0.73)
			catch_palms[i].global_position = player.skeleton.to_global(palm)
		ball.collision_mask |= leap_mask
		# While both hands close around a central ball, the first fingertip
		# must not bat it away a physics frame before the opposite palm arrives.
		var local := player.to_local(ball.global_position)
		if player.reaching_overhead() and absf(local.x) < 0.36 and local.z < 0.08:
			ball.collision_mask &= ~Physics.Layer.PALM
	elif ball.collision_mask & leap_mask:
		ball.collision_mask &= ~leap_mask
	for i in boots.size():
		var ankle := player.skeleton.to_global(player.joint_position(player.legs[i][2]))
		var forefoot := player.skeleton.to_global(player.joint_position(boot_toes[i]))
		var sole := ankle.lerp(forefoot, 0.48) - Vector3.UP * 0.01
		var foot_basis := Basis(Quaternion(Vector3.UP, ankle.direction_to(forefoot)))
		if dt > 0.0:
			bag_boot_sweep.global_transform = Transform3D(foot_basis, boots[i].global_position)
			bag_boot_sweep.target_position = bag_boot_sweep.to_local(sole)
			bag_boot_sweep.force_shapecast_update()
			var foot_speed := ((sole - boots[i].global_position) / dt).limit_length(12.0)
			for hit in bag_boot_sweep.get_collision_count():
				var bag := bag_boot_sweep.get_collider(hit) as TackleBag
				if bag:
					bag.push_from_carrier(bag_boot_sweep.get_collision_point(hit), -bag_boot_sweep.get_collision_normal(hit), foot_speed, 4.0)
		boots[i].global_transform = Transform3D(foot_basis, sole)
		pitch_audio.update_boot(i, sole, velocity.length())

func clear_carrier_controls() -> void:
	loose_y_device = -2
	toe_runner = null
	toe_reach = 0.0
	toe_cooldown = 0.0
	queued_fend_left = 0.0
	fend_contact.target = null
	fend_contact.pushed = null
	player.fend_target_side = 0
	player.fend_support = Vector3.ZERO
	player.field_step.reset()
	step_elapsed = STEP_TIME
	recovering_cut_heading = false
	player.cut_square = 0.0
	drive_elapsed = DRIVE_TIME
	player.bump_clip = &""
	player.cut_unload = 0.0
	player.cut_feint = 0.0
	buffered_step = 0
	held_step_side = 0
	player.plant_weight = 0.0
	stick_move = StickMove.WAIT_NEUTRAL
	player.fend = 0.0

func reset_drill(start := Vector3.ZERO, reset_equipment := true) -> void:
	seven_on_five = SevenOnFiveRead.new() if course.duel_supports == 6 and course.duel != Course.Duel.OFF else null
	overlap_pass.clear()
	duel_tackle_read = PracticeCoach.TackleRead.OTHER
	# Return the starter before the next drill resizes its support group.
	if not sevens and player != starting_player:
		for member in supports:
			if member.runner == starting_player:
				clear_carrier_controls()
				member.runner = player
				player = starting_player
				break
	if course.exchange: course.exchange.reset()
	if course.sideline: course.sideline.reset_observations()
	try_recovery = null
	loose_diver = null
	capsule_guard = null
	manual_contact_guard = null
	contact_starts.clear()
	tackle = null
	fend_age = INF
	loose_y_device = -2
	toe_cooldown = 0.0
	toe_reach = 0.0
	try_scored = false
	goal_pending = false
	last_play_result = ""
	if reset_equipment:
		course.reset()
	else:
		course.reset_defenders()
	course.report_progress()
	prepare_attackers()
	player.leap_time = -1.0
	player.skeleton.reset_bone_poses()
	clear_carrier_controls()
	for guard in course.dummies:
		guard.athlete.stamina = 1.0
	camera_roll = 0.0
	camera_lead = 0.0
	camera_stride = 0.0
	fend_side = 1
	player.position = start
	player.rotation.y = 0
	retreat_time = 0.0
	running = false
	player.reset_pose()
	player.stamina = 1.0
	update_stamina_meter()
	reset_support()
	velocity = Vector3.ZERO
	rearm()
	track_carrier_colliders()
	update_camera(1.0)

func rearm() -> void:
	player_switch.clear()
	clear_incoming_pass()
	released_by = null
	kick_chaser = null
	kick_winner = null
	interception.reset()
	intercepted_pass = false
	player.receive_clip = &""
	for member in supports: member.runner.receive_clip = &""
	player.catch_turn = 0.0
	still_ball_time = 0.0
	$HUD/Sweep.hide()
	goal_pending = false
	possession.reset_pickup()
	landing_marker.hide()
	stop_charge_rumble()
	kick_arc.hide()
	$HUD/PowerBar.hide()
	ball.carry()
	possession.enter(Phase.CARRY)
	pass_side = 0
	pass_pose_side = 0
	held_time = 0.0
	power = 0.0
	charge_device = -1
	player.pose(0.0, player.last_motion, 0, 0.0, 0.0, 0.0, 0.0)
	hold_ball()

func hold_ball() -> void:
	possession.hold(player)

func recall_ball() -> void:
	if ball.freeze and phase != Phase.KICK_DROP_BALL:
		return
	if seven_on_five: seven_on_five = SevenOnFiveRead.new()
	clear_incoming_pass()
	var recovering_from_dive := phase in [Phase.GROUNDING, Phase.LOOSE_DIVE]
	possession.begin_recall(player)
	goal_pending = false
	kick_arc.hide()
	landing_marker.hide()
	$HUD/PowerBar.hide()
	loose_y_device = -2
	toe_reach = 0.0
	toe_cooldown = 0.0
	if recovering_from_dive:
		try_recovery = null
		player.model.basis = Basis(Vector3.UP, PI)

func pass_name(duration := held_time, passer := player, side := pass_side) -> String:
	return Passing.pass_name(duration, passer, player, supports, side)

func pass_range() -> float:
	return Passing.pass_range(held_time, not supports.is_empty())

func set_pass_charge(duration: float) -> void:
	held_time = clampf(duration, 0.0, MAX_HOLD)
	power = clampf((pass_range() - 0.65) / 5.85, 0.0, 1.0)

func update_charge_rumble(load_fraction: float) -> void:
	if charge_device < 0 or not Input.has_joy_vibration(charge_device):
		return
	var level := floori(load_fraction * 15.0)
	if level == rumble_step:
		return
	rumble_step = level
	if level == 15:
		Input.start_joy_vibration(charge_device, 0.38, 0.42, 0.09)
	elif level > 0:
		Input.start_joy_vibration(charge_device, 0.20 * load_fraction, 0.28 * load_fraction, 0.09)

func stop_charge_rumble() -> void:
	if rumble_step >= 0 and charge_device >= 0:
		Input.stop_joy_vibration(charge_device)
	rumble_step = -1

func charging() -> bool:
	return phase in [Phase.GATHER, Phase.KICK_CHARGE, Phase.TRY_READY]

func show_power(fraction: float) -> void:
	if sevens and sevens.defending(): return
	$HUD/PowerBar/Fill.value = clampf(fraction, 0.0, 1.0)
	$HUD/PowerBar.show()

func _exit_tree() -> void:
	stop_charge_rumble()
	Runner.practice_back = null

func pass_button_edge(index: int, pressed: bool, device: int) -> void:
	var held := pass_keys_held if device == -1 else triggers_held
	if held[index] == pressed:
		return
	held[index] = pressed
	if phase in [Phase.KICK_CHARGE, Phase.TRY_READY] and device == charge_device and held[0] and held[1]:
		rearm()
		return
	pass_input(-1 if index == 0 else 1, pressed, device)

func clear_receiving_action() -> void:
	if pending_action.kind != ReceivingAction.Kind.NONE:
		pending_action.clear()
		$HUD/PowerBar.hide()
		$HUD/Sweep.hide()

func receiving_input() -> bool:
	# Unassisted throws can still suggest a runner for switching. A and Y must
	# remain available for contesting that loose ball until someone catches it.
	return (incoming_targeted or phase == Phase.SECURE) and possession.accepts_preload(player, incoming_receiver, incoming_deadline)

func clear_incoming_pass() -> void:
	clear_receiving_action()
	incoming_receiver = null
	incoming_targeted = false

func pass_input(side: int, pressed: bool, device: int) -> void:
	if possession.accepts_preload(player, incoming_receiver, incoming_deadline):
		pending_action.button(ReceivingAction.Kind.PASS, side, pressed, device)
		update_preload_meter()
		return
	if pressed and device == charge_device and side == -pass_side and phase in [Phase.GATHER, Phase.THROW]:
		rearm()
		return
	if pressed and phase == Phase.CARRY:
		begin_pass(side, device)
	elif not pressed and phase == Phase.GATHER and side == pass_side and device == charge_device:
		release_pass((Time.get_ticks_usec() - charge_started_usec) / 1_000_000.0)

func begin_pass(side: int, device: int, preload_start_usec := -1) -> void:
	player.running_pass = velocity.length() >= 2.4
	phase = Phase.GATHER
	pass_side = side
	pass_pose_side = -side if player.basis.x.x < -0.05 else side
	charge_device = device
	charge_started_usec = preload_start_usec if preload_start_usec >= 0 else Time.get_ticks_usec()
	set_pass_charge((Time.get_ticks_usec() - charge_started_usec) / 1_000_000.0)
	show_power(held_time / MAX_HOLD)

func release_pass(duration: float) -> void:
	set_pass_charge(duration)
	stop_charge_rumble()
	show_power(held_time / MAX_HOLD)
	possession.enter(Phase.THROW)
	throw_time = lerpf(0.085, 0.10, power) + maxf(MIN_GATHER - held_time, 0.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(camera_settings) and camera_settings.visible:
		camera_settings.save_settings()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		clear_receiving_action()
		pass_keys_held.fill(false)
		punt_modifier = false
		clear_carrier_controls()
		if charging():
			rearm()

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if event.device != pad:
			if in_menu():
				get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed:
		tutorial_uses_pad = false
	elif (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.35):
		tutorial_uses_pad = true
	if camera_settings.visible and camera_settings.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if not event.is_pressed() or event.is_echo():
		return
	if menu.visible and menu.get_node("Soundtrack").handle_shortcut(event):
		get_viewport().set_input_as_handled()
		return
	var escape: bool = event is InputEventKey and event.physical_keycode == KEY_ESCAPE
	var options: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START
	var back: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B
	if not (escape or options or (back and in_menu())):
		return
	get_viewport().set_input_as_handled()
	if practice_coach.visible:
		practice_coach.back()
	elif camera_settings.visible:
		camera_settings.back()
	elif menu.visible:
		menu.go_back()
	else:
		open_menu()

func in_menu() -> bool:
	return menu.visible or camera_settings.visible or practice_coach.visible

func open_menu() -> void:
	if course.sideline: course.sideline.stream_paused = true
	if course.coach_whistle: course.coach_whistle.stream_paused = true
	practice_coach.voice.stream_paused = true
	clear_receiving_action()
	tutorial_audio.stream_paused = true
	whistle_audio.stream_paused = true
	loose_y_device = -2
	punt_modifier = false
	if charging():
		rearm()
	PhysicsServer3D.space_set_active(get_world_3d().space, false)
	$HUD.hide()
	menu.home()

func enter_pitch() -> void:
	if course.sideline: course.sideline.stream_paused = false
	if course.coach_whistle: course.coach_whistle.stream_paused = false
	practice_coach.voice.stream_paused = false
	tutorial_audio.stream_paused = false
	whistle_audio.stream_paused = false
	menu.started = true
	pass_keys_held = [Input.is_physical_key_pressed(KEY_Q), Input.is_physical_key_pressed(KEY_E)]
	menu.hide()
	practice_coach.hide()
	$HUD.show()
	PhysicsServer3D.space_set_active(get_world_3d().space, true)
	stick_move = StickMove.WAIT_NEUTRAL
	for i in 2:
		triggers_held[i] = pad >= 0 and Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT + i) > 0.30

const COURSE_NOTICE_HOLD := 4.0
const COURSE_NOTICE_FADE := 0.35
var course_notice_left := 0.0

func set_course_progress(copy: String) -> void:
	var card: PanelContainer = $HUD/CourseProgress/Card
	var caption: Label = card.get_node("Caption")
	course_notice_left = 0.0 if copy.is_empty() else COURSE_NOTICE_HOLD + COURSE_NOTICE_FADE
	card.modulate.a = 1.0
	card.visible = not copy.is_empty()
	if caption.text == copy: return
	caption.text = copy
	resize_progress()

func resize_progress() -> void:
	var caption: Label = $HUD/CourseProgress/Card/Caption
	var font := caption.get_theme_font("font")
	var width := font.get_multiline_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, caption.get_theme_font_size("font_size")).x
	caption.custom_minimum_size.x = minf(ceilf(width) + 2.0, get_viewport().get_visible_rect().size.x * 0.42)

func open_camera_settings() -> void:
	menu.hide()
	camera_settings.update_hint(tutorial_uses_pad)
	camera_settings.open()

func close_camera_settings() -> void:
	camera_settings.hide()
	camera_settings.save_settings()
	menu.home(menu.get_node("%CameraButton"))

func can_talk_to_coach() -> bool:
	return course.open_freeplay() and course.exchange.stage == course.exchange.Stage.IDLE and phase in [Phase.CARRY, Phase.KICK_CHASE, Phase.TRY_LOOSE, Phase.FLIGHT] and player.position.distance_squared_to(course.coach.position) <= 2.4 ** 2

func record_duel_counter(_at: Vector3, _speed: float, fend: bool) -> void:
	if course.duel == Course.Duel.LIVE:
		duel_try_reaction = PracticeCoach.Reaction.FEND_TRY if fend else PracticeCoach.Reaction.TRUCK_TRY

func start_duel(briefing := false, support_runners := 0, defenders := 1) -> void:
	course.coach_whistle.stop()
	practice_coach.begin_rep()
	duel_try_reaction = PracticeCoach.Reaction.TRY
	duel_pass_released = false
	course.set_up_duel(briefing, support_runners, defenders)
	course.duel = Course.Duel.READY
	reset_drill(mode_start())
	coach_prompt.hide()
	$HUD/CourseProgress.show()
	enter_pitch()

func finish_duel(result: String, carrier_tackled := false) -> void:
	if practice_coach.visible: return
	if not try_scored:
		var read := duel_tackle_read if carrier_tackled else PracticeCoach.TackleRead.OTHER
		if not carrier_tackled and seven_on_five and carrying_into_contact() and seven_on_five.drifting(player.position, course.dummies):
			read = PracticeCoach.TackleRead.DRIFT
		practice_coach.failed_drill(course.duel_supports, read)
	play_whistle(START_WHISTLE)
	PhysicsServer3D.space_set_active(get_world_3d().space, false)
	$HUD.hide()
	practice_coach.update_hint(tutorial_uses_pad)
	practice_coach.open_replies(result)

func dismiss_coach() -> void:
	course.coach_whistle.stop()
	practice_coach.voice.stop()
	if course.duel != Course.Duel.OFF:
		course.returned_from_drill = true
		course.clear_duel()
		reset_drill(mode_start())
		$HUD/CourseProgress.hide()
	enter_pitch()

func check_duel() -> bool:
	if course.outside_duel(player.position):
		if course.duel_supports == 0: practice_coach.react(practice_coach.Reaction.CHANNEL)
		finish_duel("Out of the channel")
		return true
	if not ball.freeze and course.outside_duel(ball.position):
		finish_duel("Out of the channel")
		return true
	if course.duel == Course.Duel.READY:
		if not ball.freeze:
			finish_duel(Course.GATE_INSTRUCTION)
			return true
		if player.position.z <= Course.DUEL_GATE.z:
			course.start_live_play()
	return false

func _process(delta: float) -> void:
	if $HUD.visible:
		if course_notice_left > 0.0:
			course_notice_left = maxf(0.0, course_notice_left - delta)
			var card: PanelContainer = $HUD/CourseProgress/Card
			card.modulate.a = smoothstep(0.0, COURSE_NOTICE_FADE, course_notice_left)
			card.visible = course_notice_left > 0.0
		update_player_marker(delta)
		update_jump_prompt()
	if course.freeplay and course.duel == Course.Duel.OFF and not in_menu():
		if course.exchange.stage != course.exchange.Stage.IDLE:
			coach_prompt.hide()
			return
		coach_prompt.present($Camera, course.coach.global_position + Vector3.UP * 2.05, can_talk_to_coach(), tutorial_uses_pad, not ball.freeze)

func update_jump_prompt() -> void:
	var hint: PanelContainer = $HUD/JumpPrompt
	if not loose_ball_prompt_available():
		hint.hide()
		return
	var runner := prompted_jumper()
	var aerial := runner != null
	var low := false
	if not runner and not receiving_input():
		runner = controlled_runner()
		low = runner != null and runner.leap_time < 0.0 and runner.to_local(ball.global_position).y <= TOE_CONTACT_HEIGHT and runner.global_position.distance_squared_to(ball.global_position) <= 4.0 ** 2
	hint.visible = low or aerial
	if not hint.visible: return
	var motion := velocity
	if sevens and sevens.defending():
		var guard := tutorial_defense.selected
		motion = Vector3(guard.speed_x, 0, guard.speed_z)
	hint.get_node("Row/Controller").visible = tutorial_uses_pad
	hint.get_node("Row/Keyboard").visible = not tutorial_uses_pad
	hint.get_node("Row/Action").text = "Hold to grubber" if low else "Jump catch"
	hint.get_node("Row/Action").self_modulate = Color("#ffdc70") if not low and runner.jump_correction(ball, motion).is_finite() else Color("#c8c8c8")

func loose_ball_prompt_available() -> bool:
	if not contestable_flight() or ball.freeze or tutorial.chapter >= 0 or in_menu(): return false
	if sevens and sevens.stage == sevens.Stage.RESTART:
		return sevens.kicks.stage == sevens.kicks.Stage.RESTART_AIR and ball.position.z >= 10.0
	return true

func prompted_jumper() -> Runner:
	if not loose_ball_prompt_available(): return null
	var runner := controlled_runner()
	if not runner or runner.leap_time >= 0.0 or not ball_above_head(runner): return null
	# Give the chaser time to read a high kick before it comes down.
	if ball.global_position.y < 3.0 and (ball.linear_velocity.y >= 0.0 or not runner.can_jump_for(ball)): return null
	var t := ball.time_to_catch_height(runner.global_position.y + Runner.HIGH_GRIP_HEIGHT)
	if t <= 0.0: return null
	var intercept := (ball.global_position + ball.linear_velocity * t - runner.global_position).slide(Vector3.UP)
	if intercept.length() > runner.sprint_speed() * t + Runner.JUMP_ASSIST_REACH: return null
	if sevens and sevens.defending():
		return runner if tutorial_defense.selected.available_to_track() else null
	return null if (receiving_input() and incoming_receiver != runner) or loose_y_device != -2 else runner

func _unhandled_input(event: InputEvent) -> void:
	if in_menu(): return
	if event.is_pressed() and not event.is_echo():
		var interact: bool = event is InputEventKey and event.physical_keycode == KEY_ENTER
		if event is InputEventJoypadButton:
			interact = event.device == pad and (event.button_index == JOY_BUTTON_LEFT_STICK or (event.button_index == JOY_BUTTON_A and ball.freeze))
		if interact and can_talk_to_coach():
			course.exchange.reset()
			PhysicsServer3D.space_set_active(get_world_3d().space, false)
			$HUD.hide()
			practice_coach.update_hint(tutorial_uses_pad)
			course.sideline.interrupt_for_dialog()
			course.coach_look.target = player.global_position + Vector3.UP * 1.65
			practice_coach.greet(course.returned_from_drill, course.warmup_metres >= Course.WARMUP_GREETING_METRES)
			course.returned_from_drill = false
			course.warmup_metres = 0.0
			get_viewport().set_input_as_handled()
			return
	if sevens and sevens.input_event(self, event): return
	if tutorial.chapter >= 0:
		if event is InputEventKey and not event.echo:
			if event.physical_keycode == KEY_R and event.pressed:
				restart_mode()
				return
			if event.physical_keycode == KEY_C and event.pressed:
				camera_settings.cycle()
				return
		if tutorial.intro_left > 0 or not tutorial.feedback.is_empty() or tutorial.finished: return
		if tutorial.activity:
			if event is InputEventKey and event.echo: return
			if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and event.device != pad: return
			tutorial.activity.input_event(self, event)
			if tutorial.chapter != tutorial.KICKING or not tutorial.feedback.is_empty(): return
			if event is InputEventKey and event.physical_keycode not in [KEY_E, KEY_V]: return
			if event is InputEventJoypadButton and event.button_index != JOY_BUTTON_A: return
			if event is InputEventJoypadMotion and event.axis != JOY_AXIS_TRIGGER_RIGHT: return
		elif tutorial.chapter == tutorial.PASSING:
			if event is InputEventKey and event.physical_keycode not in [KEY_Q, KEY_E]: return
			if event is not InputEventKey and event is not InputEventJoypadMotion: return
		else:
			var action: bool = event is InputEventKey and not event.echo and event.physical_keycode == KEY_T
			var change: bool = event is InputEventKey and not event.echo and event.physical_keycode == KEY_TAB
			if event is InputEventJoypadButton and event.device == pad:
				action = event.button_index == JOY_BUTTON_A
				change = event.button_index == JOY_BUTTON_LEFT_SHOULDER
			if tutorial.chapter == tutorial.TACKLING and not tackle:
				if change and event.is_pressed() and not tutorial.switched:
					tutorial_defense.switch_to_nearest(course.dummies, player)
					tutorial.switched = true
				if action and event.is_pressed() and tutorial.switched:
					tutorial_defense.start_dive(jockey_held(), player)
			elif action and tutorial.chapter == tutorial.FIRST_LESSON:
				try_input(event.is_pressed(), pad if event is InputEventJoypadButton else -1)
			return
	if event is InputEventKey and not event.echo:
		match event.physical_keycode:
			KEY_C:
				if event.pressed:
					camera_settings.cycle()
			KEY_R:
				if event.pressed:
					restart_mode()
			KEY_H:
				if event.pressed: recall_ball()
			KEY_TAB:
				if event.pressed: switch_loose_ball_runner()
			KEY_Q: pass_button_edge(0, event.pressed, -1)
			KEY_E: pass_button_edge(1, event.pressed, -1)
			KEY_X: kick_input(event.pressed, -1)
			KEY_T: try_input(event.pressed, -1)
			KEY_F: kick_input(event.pressed, -1, Runner.Kick.DROP_GOAL)
			KEY_V: kick_input(event.pressed, -1, Runner.Kick.PUNT)
			KEY_G: play_y(event.pressed, -1)
	elif event is InputEventJoypadButton and event.device == pad:
		match event.button_index:
			JOY_BUTTON_X: kick_input(event.pressed, pad)
			JOY_BUTTON_A:
				if receiving_input():
					kick_input(event.pressed, pad, Runner.Kick.PUNT)
				elif phase in [Phase.FLIGHT, Phase.TRY_LOOSE, Phase.KICK_CHASE] or phase == Phase.TRY_READY or (phase == Phase.CARRY and event.pressed and can_start_try(punt_modifier)):
					try_input(event.pressed, pad)
				else:
					kick_input(event.pressed, pad, Runner.Kick.PUNT)
			JOY_BUTTON_B: kick_input(event.pressed, pad, Runner.Kick.DROP_GOAL)
			JOY_BUTTON_Y: play_y(event.pressed, pad)
			JOY_BUTTON_BACK:
				if event.pressed: camera_settings.cycle()
			JOY_BUTTON_RIGHT_SHOULDER:
				punt_modifier = event.pressed
			JOY_BUTTON_LEFT_SHOULDER:
				if event.pressed: switch_loose_ball_runner()
			JOY_BUTTON_RIGHT_STICK:
				if event.pressed: recall_ball()
	elif event is InputEventJoypadMotion and event.device == pad and pad >= 0:
		if event.axis != JOY_AXIS_TRIGGER_LEFT and event.axis != JOY_AXIS_TRIGGER_RIGHT:
			return
		var index: int = event.axis - JOY_AXIS_TRIGGER_LEFT
		if event.axis_value <= 0.30:
			pass_button_edge(index, false, pad)
		elif event.axis_value >= 0.55:
			pass_button_edge(index, true, pad)

func jockey_held() -> bool:
	return Input.is_physical_key_pressed(KEY_Q) or (pad >= 0 and Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT) > 0.30)

func move_input() -> Vector2:
	# The UI arrows also bind the left stick. Read gameplay inputs once per device.
	var keys := Vector2(float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT)),
			float(Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_UP)))
	keys += Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	keys = keys.limit_length(1.0)
	if Input.is_physical_key_pressed(KEY_SHIFT):
		keys *= 1.6 / Runner.MAX_SPEED
	elif Input.is_physical_key_pressed(KEY_1):
		keys *= 0.60
	elif Input.is_physical_key_pressed(KEY_2):
		keys *= 0.75
	if pad >= 0:
		keys += Vector2(float(Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_RIGHT)) - float(Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_LEFT)),
				float(Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_DOWN)) - float(Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_UP)))
		var stick := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		var magnitude := stick.length()
		if magnitude > 0.15:
			keys += stick.normalized() * minf((magnitude-0.15)/0.85, 1.0)
	return keys.limit_length(1.0)

func skill_input() -> Vector2:
	var stick := Vector2(float(Input.is_physical_key_pressed(KEY_L)) - float(Input.is_physical_key_pressed(KEY_J)),
			float(Input.is_physical_key_pressed(KEY_K)) - float(Input.is_physical_key_pressed(KEY_I)))
	if pad >= 0:
		stick += Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
	return stick.limit_length(1.0)

func start_step(side: int) -> void:
	buffered_step = 0
	step_entry_yaw = player.rotation.y
	step_entry_velocity = velocity
	step_entry_opposition = cut_opposition(move_input(), side)
	recovering_cut_heading = true
	step_side = side
	step_elapsed = 0.0
	# The flick is pitch-relative like the left stick. Choose the boot in body space.
	player.plant_side = -side if player.basis.x.x >= 0.0 else side
	place_cut_foot()

func place_cut_foot() -> void:
	var stance := Basis(Vector3.UP, step_entry_yaw)
	player.plant_position = player.position + stance * Vector3(0.26 * player.plant_side, 0.085, -0.26)

func cut_opposition(input: Vector2, side: int) -> float:
	var approach := Vector2(step_entry_velocity.x, step_entry_velocity.z)
	return maxf(maxf(0.0, -input.x * side), -input.dot(approach.normalized()))

func update_skill(dt: float, stick: Vector2) -> void:
	if phase != Phase.CARRY:
		buffered_step = 0
	if receiving_input():
		if stick.length() < 0.28:
			stick_move = StickMove.READY
		elif stick_move == StickMove.READY and stick.length() >= 0.62:
			pending_action.skill(stick)
			update_preload_meter()
			stick_move = StickMove.WAIT_NEUTRAL
		elif pending_action.kind == ReceivingAction.Kind.SKILL and is_fend_gesture(pending_action.gesture) and is_fend_gesture(stick):
			pending_action.gesture = stick
		return
	if queued_fend_left > 0.0:
		queued_fend_left = maxf(0.0, queued_fend_left - dt)
		if phase == Phase.CARRY and stick.length() < 0.28:
			return
	if stick.length() < 0.28:
		stick_move = StickMove.READY
	elif phase != Phase.CARRY or drive_elapsed < DRIVE_TIME:
		stick_move = StickMove.WAIT_NEUTRAL
	elif stick.length() >= 0.62:
		var side := int(signf(stick.x))
		var sideways := absf(stick.x) * 0.90 > absf(stick.y)
		if sideways and (stick_move == StickMove.READY or (stick_move == StickMove.STEP and side != held_step_side)):
			stick_move = StickMove.STEP
			held_step_side = side
			if step_elapsed >= STEP_TIME:
				start_step(side)
			else:
				buffered_step = side if side != step_side else 0
		elif not sideways and stick_move == StickMove.READY:
			buffered_step = 0
			if stick.y > 0.0:
				stick_move = StickMove.FEND
				fend_age = 0.0
			elif step_elapsed >= STEP_TIME:
				stick_move = StickMove.WAIT_NEUTRAL
				drive_elapsed = 0.0
				recovering_cut_heading = false
				drive_forward = -player.basis.z
				drive_entry_speed = maxf(0.0, velocity.dot(drive_forward))
				drive_hit_bag = false
				drive_catch_side = player.recovery_foot()
				player.bump_clip = &"BumpCarrierMirrored" if drive_catch_side < 0 else &"BumpCarrier"
				player.bump_time = 0.0
			else:
				stick_move = StickMove.WAIT_NEUTRAL
	if stick_move == StickMove.FEND:
		if stick.y < 0.24:
			stick_move = StickMove.WAIT_NEUTRAL
		elif absf(stick.x) >= 0.20:
			fend_side = 1 if stick.x > 0.0 else -1

func is_fend_gesture(stick: Vector2) -> bool:
	return stick.y >= 0.24 and absf(stick.x) * 0.90 <= stick.y

func carrying_into_contact() -> bool:
	return possession.carrying_into_contact() or (phase == Phase.GROUNDING and ball.freeze and not try_scored and not try_recovery and not loose_diver)

func second_tackler(first: Course.GateDefender, late_helper: Course.GateDefender = null) -> Course.GateDefender:
	if not late_helper and not first.available_to_track(): return null
	if first.dive_time >= 0.0 or first.wrong_foot_time >= 0.0: return null
	# The carrier root travels with the wrap. Keep the original shoulder when
	# assessing a later arrival, even after that root has passed the point.
	var lead := player.global_basis.inverse() * (first.global_position - tackle.entry_position) if late_helper else player.to_local(first.global_position)
	if lead.z > 0.30: return null
	var closest := 1.15
	var partner: Course.GateDefender
	for guard in course.dummies:
		if late_helper and guard != late_helper: continue
		if guard == first or not guard.available_to_track() or guard.wrong_foot_time >= 0.0: continue
		var offset := player.to_local(guard.global_position)
		if offset.z > 0.30 or absf(offset.x) < 0.18: continue
		if absf(lead.x) >= 0.15 and lead.x * offset.x >= 0.0: continue
		if absf(lead.x) < 0.15 and guard != course.defense.seam_helper: continue
		var gap := (player.global_position - guard.global_position).slide(Vector3.UP)
		if gap.length() >= closest or (-guard.athlete.global_basis.z).dot(gap.normalized()) < 0.10: continue
		closest = gap.length()
		partner = guard
	return partner

func missed_pass_at_contact() -> bool:
	if course.duel != Course.Duel.LIVE or duel_pass_released: return false
	if course.duel_supports != 2: return course.duel_supports == 1
	for member in supports:
		if not (SupportRun.on_pass_side(player, member.runner, -1) or SupportRun.on_pass_side(player, member.runner, 1)):
			return false
	return supports.size() == 2

func begin_tackle(approach: Vector3, guard: Course.GateDefender) -> void:
	if phase == Phase.GROUNDING and diving and not is_zero_approx(try_pose_yaw_offset):
		# The scoring take turns its rig across the travel axis. Hand that live
		# pose to the wrap while restoring the true heading for both paired roles.
		var rig := player.skeleton
		var hip := rig.global_transform * rig.get_bone_global_pose(player.pelvis)
		var grip := player.ball_socket.global_transform
		player.rotation.y = atan2(-try_aim.x, -try_aim.z)
		rig.set_bone_global_pose(player.pelvis, rig.global_transform.affine_inverse() * hip)
		player.ball_socket.global_transform = grip
	duel_tackle_read = PracticeCoach.TackleRead.OTHER
	if missed_pass_at_contact(): duel_tackle_read = PracticeCoach.TackleRead.NO_PASS
	elif overlap_pass.slid_onto(guard, player): duel_tackle_read = PracticeCoach.TackleRead.EARLY_PASS
	elif seven_on_five: duel_tackle_read = seven_on_five.tackle_read(player.position, course.dummies, supports)
	overlap_pass.clear()
	tackle_went_out = false
	down_line.clear()
	var finish := FrontTackle.contact_finish(player, guard.global_position, approach, square_contacts)
	var reached_at := -1.0
	var helper := second_tackler(guard)
	if helper:
		finish = FrontTackle.Finish.DOUBLE
		helper.in_tackle = true
	elif guard.dive_time >= 0.0:
		# A reach from the flank hands off to the authored side wrap at contact.
		if not guard.free_tracking or finish not in [FrontTackle.Finish.SIDE, FrontTackle.Finish.REAR_QUARTER, FrontTackle.Finish.CHASE]:
			finish = FrontTackle.Finish.DIVE
			reached_at = guard.dive_time
	elif FrontTackle.advances_front_rotation(finish):
		square_contacts += 1
	tackle = FrontTackle.new(player, guard.preparation, finish, reached_at, helper.preparation if helper else null)
	var guard_motion := guard.dive_momentum if guard.dive_time >= 0.0 else Vector3(guard.speed_x, 0, guard.speed_z)
	var hit_at := player.skeleton.to_global(player.joint_position(player.pelvis).lerp(player.joint_position(player.chest), 0.5))
	pitch_audio.tackle_hit(hit_at, (approach - guard_motion).length())
	clear_incoming_pass()
	phase = Phase.TACKLED
	guard.in_tackle = true
	velocity = Vector3.ZERO
	clear_carrier_controls()
	stop_charge_rumble()
	kick_arc.hide()
	landing_marker.hide()
	$HUD/PowerBar.hide()
	$HUD/Sweep.hide()

func update_stamina_meter() -> void:
	var fill: ColorRect = $HUD/Stamina/Fill
	var runner := controlled_runner()
	if not runner: runner = player
	fill.anchor_right = runner.stamina
	fill.color = Color("#ffd17b").lerp(Color("#8ce5b4"), smoothstep(0.10, Runner.LOW_STAMINA, runner.stamina))

func advance_stamina(dt: float) -> void:
	var live_chase := phase == Phase.DEFENDER_GATHER and course.duel == Course.Duel.LIVE
	var stopped := phase in [Phase.DEFENDER_GATHER, Phase.TACKLED, Phase.GROUNDING] and not live_chase
	player.advance_stamina(dt, 0.0 if stopped or (live_chase and tackle and tackle.tackler.actor == player) else velocity.length())
	var off_ball_stopped := (phase == Phase.DEFENDER_GATHER and not live_chase) or try_recovery != null
	for member in supports:
		var in_contact := live_chase and tackle and tackle.tackler.actor == member.runner
		member.runner.advance_stamina(dt, 0.0 if off_ball_stopped or in_contact else member.motion.length())
	for guard in course.dummies:
		var tracking := not off_ball_stopped and guard.available_to_track()
		var pace := Vector2(guard.speed_x, guard.speed_z).length() if tracking else 0.0
		guard.athlete.advance_stamina(dt, pace)
	update_stamina_meter()

func _physics_process(dt: float) -> void:
	refresh_switch_preview(dt, sevens != null and sevens.defending())
	if in_menu():
		if practice_coach.visible and course.open_freeplay():
			course.face_practice_player(player.global_position, dt)
		if camera_settings.visible:
			camera_settings.tick_editor(dt, pad)
			update_camera(1.0-exp(-8.0*dt))
		return
	if loose_y_device != -2: toe_hold_time += dt
	toe_cooldown = maxf(0.0, toe_cooldown - dt)
	if course.freeplay:
		var look_at_point := Vector3.INF
		var eye := course.sideline.global_position
		if not ball.freeze and ball.global_position.distance_squared_to(eye) < 6.0 * 6.0:
			look_at_point = ball.global_position
		elif phase == Phase.COACH_PUNT or player.global_position.distance_squared_to(course.coach.global_position) < Course.CoachLook.NOTICE_RADIUS ** 2:
			look_at_point = player.global_position + Vector3.UP * 1.65
		var coach_animator: AnimationPlayer = course.coach.get_node("AnimationPlayer")
		course.coach_look.target = Vector3.INF if coach_animator.current_animation == &"Gesture/Point" else look_at_point
		var watching_miss := false
		if course.open_freeplay():
			course.exchange.track(self, dt)
			if course.exchange.stage == course.exchange.Stage.FOLLOW: course.exchange.finish_swing(dt)
			course.sideline.observe_runner(dt, player.position, velocity.length())
			course.sideline.observe_ball(dt, ball)
			watching_miss = course.sideline.watching_miss and ball.position.distance_squared_to(eye) < 36.0
			course.exchange.return_home_if_idle(dt, watching_miss or (course.coach_move and course.coach_move.is_running()))
			if watching_miss:
				course.exchange.turn_toward(ball.position, dt)
		course.face_practice_player(player.global_position, dt, watching_miss)
	begin_contact_frame()
	if sevens and not sevens.tick(self, dt): return
	if course.duel != Course.Duel.OFF and not try_scored and phase not in [Phase.TACKLED, Phase.DEFENDER_GATHER] and check_duel(): return
	if tutorial.chapter >= 0 and not tutorial.finished and not (tutorial.chapter == tutorial.TACKLING and tackle):
		if tutorial.intro_left > 0.0 and tutorial.activity and tutorial.activity.has_method("intro_tick"):
			tutorial.activity.intro_tick(self, dt)
		var active: bool = tutorial.advance(dt, player.position)
		if in_menu(): return
		present_tutorial()
		if not active: return
		if tutorial.activity:
			tutorial.activity.tick(self, dt)
			if tutorial.finished or tutorial.retry_delay > 0 or tutorial.chapter != tutorial.KICKING:
				present_tutorial()
				return
	advance_stamina(dt)
	if seven_on_five and course.duel == Course.Duel.LIVE and (carrying_into_contact() or phase == Phase.FLIGHT):
		seven_on_five.observe(dt, ball.position.x if phase == Phase.FLIGHT else player.position.x, course.dummies)
	if overlap_pass.point:
		if phase != Phase.FLIGHT and not carrying_into_contact():
			overlap_pass.clear()
		elif overlap_pass.receiver:
			overlap_pass.time_left -= dt
			if overlap_pass.time_left <= 0.0: overlap_pass.clear()
	if phase == Phase.DEFENDER_GATHER:
		finish_defensive_gather(dt)
		update_camera(1.0 - exp(-8.0 * dt))
		return
	if phase == Phase.TACKLED:
		var helper := course.defense.seam_helper
		if helper and (tackle.assist or tackle.time - tackle.contact > course.defense.JOIN_WINDOW):
			course.defense.seam_helper = null
		elif helper and course.defense.pressure and tackle.tackler.actor == course.defense.pressure.athlete:
			if second_tackler(course.defense.pressure, helper):
				tackle.join_wrap(helper.preparation)
				helper.in_tackle = true
		var before := tackle.time
		var was_released := tackle.ball_released
		var recovered := tackle.advance(dt)
		ball.global_transform = tackle.ball_pose
		advance_course(dt)
		if not try_scored and not was_released and (tutorial.chapter < 0 or tutorial.chapter == tutorial.FIRST_LESSON):
			var body := player.global_position
			if course.duel == Course.Duel.LIVE and course.outside_duel(body):
				finish_duel("Out of the channel")
				return
			if absf(body.x) >= Pitch.HALF_WIDTH or body.z <= -Pitch.DEAD_BALL:
				tackle_went_out = true
			if not tackle_went_out and tackle.ball_on_turf and Pitch.in_attacking_in_goal(tackle.turf_contact):
				tackle.ball_released = true
				award_grounded_try(tackle.turf_contact)
		if course.duel == Course.Duel.LIVE and tackle.ball_released and not was_released and not try_scored:
			if course.duel_supports == 0: practice_coach.react(practice_coach.Reaction.TACKLED)
			else: practice_coach.failed_drill(course.duel_supports, duel_tackle_read)
		if before < tackle.grounded and tackle.time >= tackle.grounded:
			var hip := player.skeleton.to_global(player.joint_position(player.pelvis))
			pitch_audio.tackle_ground(Vector3(hip.x, player.global_position.y, hip.z))
		if recovered:
			if try_scored:
				tackle = null
				finish_grounding()
			elif tutorial.chapter == tutorial.FIRST_LESSON: tutorial.fail_attempt("Tackled")
			elif tutorial.chapter == tutorial.TACKLING:
				var was_dive := tutorial_defense.selected.dive_time >= 0.0
				tackle = null
				phase = Phase.CARRY
				if tutorial.tackle_round == tutorial.TackleRound.SIDELINE:
					if tutorial_defense.jockey_credit_left > 0.0:
						tutorial.complete()
						present_tutorial()
					else:
						tutorial.fail_attempt("Jockey close to the runner before contact")
				elif was_dive != (tutorial.tackle_round == tutorial.TackleRound.DIVE):
					tutorial.fail_attempt("This round needs a dive tackle" if tutorial.tackle_round == tutorial.TackleRound.DIVE else "This round needs a standing tackle")
				else:
					tutorial.tackle_round = tutorial.TackleRound.SIDELINE if was_dive else tutorial.TackleRound.DIVE
					tutorial.retries_left = tutorial.retry_limit()
					restart_attempt(true)
			elif course.duel != Course.Duel.OFF: finish_duel("Tackled", true)
			elif sevens: sevens.after_tackle(self)
			else: reset_drill(mode_start(), false)
		update_camera(1.0-exp(-8.0*dt))
		return
	if tutorial.finished:
		advance_chapter_finish(dt)
		if in_menu(): return
		if tutorial.chapter == tutorial.PASSING and phase == Phase.SECURE:
			update_pass(dt, velocity)
		if tutorial.chapter != tutorial.FIRST_LESSON: return
	if tutorial.chapter == tutorial.TACKLING:
		var sideline := tutorial.tackle_round == tutorial.TackleRound.SIDELINE
		velocity = Vector3.BACK * (tutorial.SIDELINE_PACE if sideline else 4.0)
		player.position += velocity * dt
		player.pose(dt, velocity, 0, 0.0, 0.0, 0.0, 0.0)
		hold_ball()
		track_carrier_colliders(dt)
		for guard in course.dummies:
			if guard != tutorial_defense.selected: guard.advance(dt)
		if sideline and player.position.z >= Pitch.HALF_LENGTH:
			tutorial.fail_attempt("The runner reached the try line")
		elif tutorial_defense.advance(dt, move_input(), player, tutorial, jockey_held()):
			begin_tackle(velocity, tutorial_defense.selected)
			tutorial.feedback = "Dive tackle made" if tutorial_defense.selected.dive_time >= 0.0 else "Standing tackle made"
			if tackle.finish == FrontTackle.Finish.CHASE: tutorial.feedback = "Chase tackle made"
			elif tackle.finish == FrontTackle.Finish.REAR_QUARTER: tutorial.feedback = "Rear-quarter tackle made"
			elif tackle.finish == FrontTackle.Finish.SIDE: tutorial.feedback = "Side tackle made"
			present_tutorial()
		update_camera(1.0 - exp(-8.0 * dt))
		return
	if phase in [Phase.TRY_READY, Phase.GROUNDING, Phase.LOOSE_DIVE]:
		fend_contact.aim(player, false, fend_side, dt)
		update_grounding(dt)
		track_carrier_colliders(dt)
		update_camera(1.0-exp(-8.0*dt))
		return
	if tutorial.chapter < 0 and not (sevens and sevens.defending()): update_skill(dt, skill_input())
	fend_age = fend_age + dt if stick_move == StickMove.FEND else INF
	# The receiving foot can plant again before the full recovery finishes.
	if step_elapsed >= CUTBACK_PLANT_TIME and buffered_step != 0:
		start_step(buffered_step)
	var previous_side_speed := velocity.x
	var steering := Vector2.ZERO if tutorial.chapter == tutorial.PASSING else move_input()
	if sevens and sevens.defending():
		steering = sevens.organisation.steering(self)
		if contestable_flight():
			player.read_high_ball(ball, velocity, GRAVITY)
			if player.leap_time == 0.0: leap_deflected = false
	var previous_position := player.position
	move_carrier(dt, steering)
	if course.freeplay and course.duel == Course.Duel.OFF:
		course.warmup_metres += player.position.distance_to(previous_position)
	if phase == Phase.TACKLED: return
	if course.duel != Course.Duel.OFF and check_duel(): return
	fend_contact.aim(player, phase == Phase.CARRY and stick_move == StickMove.FEND, fend_side, dt)
	if phase in [Phase.KICK_CHARGE, Phase.KICK_DROP_BALL] and kick_kind != Runner.Kick.DROP_GOAL:
		update_kick_aim(dt, steering)
	if step_elapsed < PLANT_TIME:
		# Track the hips during the reach, then hold this pitch point through push-off.
		place_cut_foot()
	advance_course(dt)
	if carrying_into_contact() and resolve_tackle_contact(): return
	if course.duel == Course.Duel.LIVE and phase == Phase.CARRY:
		var stepping := step_elapsed < STEP_TIME
		var guard := course.defender
		if duel_try_reaction == PracticeCoach.Reaction.TRY and (stepping or stick_move == StickMove.FEND or player.bump_clip != &""):
			duel_try_reaction = PracticeCoach.Reaction.SKILL_TRY
		if stepping:
			var passed_shoulder := previous_position.z >= guard.position.z and player.position.z < guard.position.z and absf(player.position.x - guard.position.x) < 3.0
			var escaped_dive := guard.dive_time > guard.DIVE_REACH_END and guard.dive_time - dt <= guard.DIVE_REACH_END
			if guard.wrong_foot_time >= 0.0 or escaped_dive or (passed_shoulder and guard.available_to_track()):
				duel_try_reaction = PracticeCoach.Reaction.STEP_TRY
	var lateral_acceleration := (velocity.x - previous_side_speed) / dt
	var bank := deg_to_rad(0.8) * clampf(lateral_acceleration / 18.0, -1.0, 1.0)
	camera_roll = lerpf(camera_roll, bank, 1.0 - exp(-6.0 * dt))
	camera_lead = lerpf(camera_lead, clampf(velocity.x * 0.10, -0.65, 0.65), 1.0 - exp(-6.0 * dt))
	camera_stride = fposmod(camera_stride + velocity.length() * dt * TAU / 2.5, TAU)
	step_elapsed = minf(STEP_TIME, step_elapsed + dt)
	player.plant_weight = smoothstep(0.0, PLANT_TIME, step_elapsed) * (1.0 - smoothstep(PLANT_TIME, 0.17, step_elapsed))
	player.cut_feint = player.plant_side * player.plant_weight
	player.cut_unload = smoothstep(0.10, 0.175, step_elapsed) * (1.0 - smoothstep(0.175, 0.255, step_elapsed))
	if drive_elapsed < DRIVE_TIME:
		drive_elapsed = minf(DRIVE_TIME, drive_elapsed + dt)
	if player.bump_clip != &"":
		player.bump_time += dt
		if phase != Phase.CARRY or stick_move in [StickMove.FEND, StickMove.STEP] or player.bump_time >= player.action_clips[player.bump_clip].length:
			player.bump_clip = &""
	var free_footwork := phase in [Phase.CARRY, Phase.GATHER, Phase.THROW, Phase.FLIGHT, Phase.TRY_LOOSE, Phase.KICK_CHASE, Phase.RECALL]
	var braking := free_footwork and drive_elapsed >= DRIVE_TIME and steering.length() < 0.15 and not recovering_cut_heading
	player.field_step.update(player, dt, step_elapsed, STEP_TIME, player.plant_side,
			braking, velocity.length())
	update_pass(dt, velocity)
	track_carrier_colliders(dt)
	if course.line_practice and check_grid_boundary(): return
	update_camera(1.0-exp(-8.0*dt))

func check_grid_boundary() -> bool:
	var rect := course.grid_rect(course.grid_number)
	var at := player.position if ball.freeze else ball.position
	if absf(at.x) > rect.end.x or at.z > course.drill_back_line():
		reset_drill(mode_start(), false)
		last_play_result = "Out · retry"
		return true
	if not carrying_into_contact() or player.position.z > rect.position.y: return false
	var completed := course.grid_number
	if course.circuit: course.set_grid((completed + 1) % Course.GRID_COUNT)
	reset_drill(mode_start(), false)
	if completed == 0:
		last_play_result = "Line break complete"
	elif course.circuit and completed == Course.GRID_COUNT - 1:
		last_play_result = "Circuit complete"
	else:
		last_play_result = "%d v %d complete" % [completed + 1, completed]
	return true

func contestable_flight() -> bool:
	return possession.contestable_flight()

# Relative starts let standing reaches, swept arms and grounding use one tick clock.
func begin_contact_frame() -> void:
	capsule_guard = null
	capsule_fraction = INF
	manual_contact_guard = null
	contact_starts.clear()
	for guard in course.dummies:
		contact_starts[guard] = (player.position - guard.position).slide(Vector3.UP)

func standing_reach_fraction(guard: Course.GateDefender, radius: float) -> float:
	var end := (player.position - guard.position).slide(Vector3.UP)
	if not contact_starts.has(guard): return 1.0
	var start := contact_starts[guard]
	if start.length_squared() <= radius * radius: return 0.0
	var change := end - start
	var length_squared := change.length_squared()
	if length_squared < 0.0000001: return 1.0
	var approach := -start.dot(change)
	var discriminant := approach * approach - length_squared * (start.length_squared() - radius * radius)
	return clampf((approach - sqrt(maxf(0.0, discriminant))) / length_squared, 0.0, 1.0)

func resolve_tackle_contact(before := INF) -> bool:
	if player.committed_to_jump(): return false
	var first: Course.GateDefender
	var earliest := before
	var nearest := INF
	var glance: Course.GateDefender
	var first_glance := before
	for guard in course.dummies:
		if guard.waiting_for_clearance or guard.athlete.committed_to_jump(): continue
		var when := capsule_fraction if guard == capsule_guard else INF
		if guard.dive_reaches(player):
			when = minf(when, guard.dive_contact.fraction)
		elif guard == manual_contact_guard:
			if guard.available_to_track() and tutorial_defense.standing_reaches(player, jockey_held()):
				when = minf(when, standing_reach_fraction(guard, 0.72 if guard.chasing else 0.90))
		elif guard.reached_in_pursuit(player):
			when = minf(when, standing_reach_fraction(guard, 0.72))
		elif guard.closed_on(player, phase == Phase.SECURE):
			when = minf(when, standing_reach_fraction(guard, 0.71))
		var brush := guard.glancing_fraction(player)
		if brush < before:
			if brush < first_glance or (brush == first_glance and guard.get_instance_id() < glance.get_instance_id()):
				first_glance = brush
				glance = guard
		if not is_finite(when) or when >= before: continue
		var distance := guard.position.distance_squared_to(player.position)
		if when < earliest or (when == earliest and (distance < nearest or (distance == nearest and guard.get_instance_id() < first.get_instance_id()))):
			first = guard
			earliest = when
			nearest = distance
	if not first:
		if glance:
			for guard in course.dummies:
				guard.try_glancing_contact(player, before, guard == glance)
		return false
	begin_tackle(velocity, first)
	return true

func advance_course(dt: float) -> void:
	if course.use_channels and carrying_into_contact(): exchange_occupied_channel()
	var pass_live := phase == Phase.FLIGHT and not ball.landed and not pass_tipper
	if course.use_channels:
		var on_ball := course.defense.pressure if course.defense.carrier == player else null
		var can_offer := phase in [Phase.CARRY, Phase.GATHER, Phase.THROW]
		down_line.read(dt, player, velocity, course.dummies, on_ball, supports, can_offer, incoming_receiver if pass_live else null)
	var origin := player.position
	var line_motion := velocity
	# During an assisted pass, the other runners can already see where the
	# next pair of hands is. The intended receiver keeps the booked catch line.
	if course.use_channels and pass_live and support and incoming_receiver == support.runner and support.flight_left > 0.0:
		origin = support.runner.position
		line_motion = support.motion
	for member in supports:
		var point := Vector3.INF
		if phase == Phase.KICK_CHASE and kick_chaser == member.runner:
			point = kick_intercept()
		if contestable_flight():
			member.runner.read_high_ball(ball, member.motion, GRAVITY)
		member.runner.advance_catch_leap(dt)
		member.advance(dt, origin, line_motion, pass_live, point, course.use_channels or tutorial.chapter == tutorial.PASSING)
	var manual_guard := tutorial_defense.selected if sevens and sevens.defending() else null
	if phase == Phase.LOOSE_DIVE and loose_diver: manual_guard = loose_diver
	defense_update.advance(dt, course, player, velocity, pass_live, carrying_into_contact(), manual_guard, capsule_guard,
			fend_age, step_elapsed if step_elapsed < STEP_TIME else INF, step_entry_velocity)
	course.advance(dt, player.position, manual_guard)

func assign_kick_chase(target: Vector3, kicker := player) -> void:
	if course.open_freeplay():
		course.exchange.receive_kick(self, target)
		course.sideline.kicked(kick_kind, ball.position, ball.linear_velocity.y, course.exchange.stage == course.exchange.Stage.TRACK, course.exchange.exchanges > 0)
	if sevens: sevens.note_kick(ball.position)
	ball.collision_mask |= Physics.Layer.DUMMY
	course.defense.kick_guard = null
	for guard in course.dummies:
		guard.fielding.pickup_dip = 0.0
		guard.fielding.scoop_hand = 0
	released_by = kicker
	kick_chaser = player
	var nearest_channel := INF
	for member in supports:
		var distance := absf(target.x - member.runner.position.x)
		if distance < nearest_channel:
			nearest_channel = distance
			support = member
	if nearest_channel < absf(target.x - player.position.x):
		kick_chaser = support.runner

func time_to_catch_height(height := 1.30) -> float:
	return ball.time_to_catch_height(height)

func kick_intercept() -> Vector3:
	var flat := ball.linear_velocity.slide(Vector3.UP)
	if ball.landed:
		var arrival := kick_chaser.position.distance_to(ball.position) / kick_chaser.sprint_speed()
		var roll := (1.0 - exp(-ball.roll_drag() * arrival)) / ball.roll_drag()
		return ball.position + flat * roll
	if kick_kind == Runner.Kick.GRUBBER and landing_marker.visible:
		return landing_marker.position
	var to_ground := LandingMarker.time_to_turf(ball.position, ball.linear_velocity, GRAVITY)
	# Prefer the high intercept if there is time to run onto the jump.
	var high := time_to_catch_height(Runner.HIGH_GRIP_HEIGHT)
	if high >= Runner.LEAP_PLANT + 0.5 * Runner.LEAP_AIR:
		var meet := ball.position + flat * high
		if (meet - kick_chaser.position).slide(Vector3.UP).length() <= kick_chaser.sprint_speed() * high:
			return meet
	var t := time_to_catch_height()
	var hands := ball.position + flat * t
	if t > 0.0 and (hands - kick_chaser.position).slide(Vector3.UP).length() <= kick_chaser.sprint_speed() * t + 0.6:
		return hands
	return ball.position + flat * to_ground

# The standing capsule is disabled during the paired push. Slide around the
# moving torso until the break is clear, without letting the two roots cross.
func fend_displacement(defender: Course.GateDefender, displacement: Vector3, dt: float) -> Vector3:
	var torso := defender.segment_pose(defender.chest).origin
	var next_torso := torso + defender.counter_velocity * dt
	var trunk := player.joint_position(player.pelvis).lerp(player.joint_position(player.chest), 0.6)
	var at := player.skeleton.to_global(trunk)
	var offset := (at + displacement - next_torso).slide(Vector3.UP)
	var clearance := 0.44
	if offset.length_squared() >= clearance * clearance: return displacement
	var away := (at - torso).slide(Vector3.UP)
	var normal := offset.normalized() if offset.dot(away) > 0.0 else away.normalized()
	var escape := -player.counter_hand * player.counter_right
	if normal.is_zero_approx(): normal = escape
	var inward := maxf(0.0, -(displacement - defender.counter_velocity * dt).dot(normal))
	var around := escape.slide(normal).normalized() * inward
	return displacement + normal * clearance - offset + around

func fended_defender() -> Course.GateDefender:
	for guard in course.dummies:
		if guard.counter_carrier == player and guard.reacting_to_fend: return guard
	return null

func try_bump_defender(hit: KinematicCollision3D, motion: Vector3) -> bool:
	var defender := hit.get_collider() as Course.GateDefender
	if not defender or phase != Phase.CARRY or player.bump_clip == &"": return false
	var normal := hit.get_normal().slide(Vector3.UP).normalized()
	if drive_forward.dot(-normal) <= 0.55 or motion.dot(normal) >= 0.0: return false
	if not defender.approaching_from_front(player.position - defender.position, motion): return false
	if not defender.counter_lands(drive_elapsed, 0.095, 0.34): return false
	defender.bump_at(player, motion.project(normal), hit.get_position(), drive_catch_side)
	return true

func move_on_pitch(displacement: Vector3) -> Vector3:
	var step_dt := get_physics_process_delta_time()
	var fended := fended_defender()
	if fended:
		displacement = fend_displacement(fended, displacement, step_dt)
	var remaining := Pitch.constrain_carrier(player.position, displacement, course.open_freeplay()) - player.position
	var carry_velocity := Vector3.ZERO
	var floor_y := player.position.y
	var time_left := 1.0
	for slide in 3:
		if remaining.length_squared() < 0.00000001:
			break
		var hit := player.move_and_collide(remaining, false, 0.002)
		if hit == null:
			# The striking shoulder leads the capsule. Sweep only ahead of a
			# moving charge, after resolving the runner's actual displacement.
			if course.defender and phase == Phase.CARRY and player.bump_clip != &"" and remaining.dot(drive_forward) > 0.0:
				var reach_hit := player.move_and_collide(drive_forward * BUMP_SHOULDER_REACH, true, 0.002)
				if reach_hit: try_bump_defender(reach_hit, remaining / step_dt)
			break
		time_left *= clampf(hit.get_remainder().length() / remaining.length(), 0.0, 1.0)
		var normal := hit.get_normal().slide(Vector3.UP).normalized()
		if normal.is_zero_approx():
			break
		var dummy := hit.get_collider() as Course.Dummy
		if dummy and remaining.dot(normal) < 0.0:
			var facing_contact := player.global_basis.z.dot(normal) > 0.25
			var guard := dummy as Course.GateDefender
			if guard and (player.committed_to_jump() or guard.athlete.committed_to_jump()):
				remaining = hit.get_remainder().slide(normal).slide(Vector3.UP)
				continue
			if guard and (course.use_channels or course.duel != Course.Duel.OFF or phase in [Phase.KICK_CHASE, Phase.GROUNDING]) and not carrying_into_contact():
				remaining = hit.get_remainder().slide(normal).slide(Vector3.UP)
				continue
			if guard and facing_contact and carrying_into_contact() and guard.approaching_from_front(player.position - dummy.position, remaining / step_dt):
				if not try_bump_defender(hit, remaining / step_dt):
					capsule_guard = guard
					capsule_fraction = 1.0 - time_left
					break
				remaining = hit.get_remainder()
				continue
			if guard and carrying_into_contact() and guard.free_tracking and guard.available_to_track() and guard.wrong_foot_time < 0.0:
				# Rear contact still requires pursuit, independently of the wrap animation.
				var behind := FrontTackle.rear_alignment(player, guard.global_position)
				if behind > -FrontTackle.REAR_ALIGNMENT and (behind < FrontTackle.REAR_ALIGNMENT or guard.chasing):
					capsule_guard = guard
					capsule_fraction = 1.0 - time_left
					break
			dummy.knock_over(hit.get_position(), remaining.project(normal) / step_dt)
			remaining = hit.get_remainder()
			continue
		var bag := hit.get_collider() as TackleBag
		if bag and not bag.freeze:
			var effective_mass := TackleBag.CARRIER_MASS * (1.0 if drive_elapsed < CATCH_TIME else 0.65)
			var pace := (remaining / step_dt).limit_length(velocity.length())
			if drive_elapsed < CATCH_TIME and not drive_hit_bag and drive_forward.dot(-normal) > 0.6:
				# Spend the approach momentum once through the planted shoulder.
				pace += drive_forward * maxf(0.0, drive_entry_speed - pace.dot(drive_forward))
			var exchanged := bag.push_from_torso(hit.get_position(), -normal, pace, effective_mass)
			if exchanged > 0 and drive_elapsed < CATCH_TIME and drive_forward.dot(-normal) > 0.6:
				drive_hit_bag = true
			var blocked_speed := hit.get_remainder().dot(-normal) / step_dt
			carry_velocity -= normal * maxf(0.0, blocked_speed - exchanged / effective_mass)
		remaining = hit.get_remainder().slide(normal).slide(Vector3.UP)
	player.position.y = floor_y
	return carry_velocity

func action_velocity(track: Travel, elapsed: float, dt: float) -> Vector3:
	var start := ACTION_TRAVEL.position_track_interpolate(track, elapsed)
	var finish := ACTION_TRAVEL.position_track_interpolate(track, elapsed + dt)
	return (finish - start) / dt

func move_carrier(dt: float, input: Vector2) -> void:
	if player.committed_to_jump():
		var before := player.position
		move_on_pitch(player.leap_motion * dt)
		velocity = (player.position - before).slide(Vector3.UP) / dt
		player.leap_motion = velocity
		return
	# The stick aims the ball from button-down through foot contact. Run on
	# the entry velocity, which can be sideways relative to the body's facing.
	if phase in [Phase.KICK_CHARGE, Phase.KICK_SET, Phase.KICK_DROP_BALL, Phase.DROP_BOUNCE]:
		player.field_step.read_turn(player, dt, velocity, Vector3.ZERO, false)
		var approach := kick_entry_velocity
		if kick_kind == Runner.Kick.PUNT: approach = approach.limit_length(PUNT_APPROACH_SPEED)
		elif kick_kind == Runner.Kick.DROP_GOAL: approach = approach.limit_length(DROP_GOAL_APPROACH_SPEED)
		player.rotation.y = kick_entry_yaw
		velocity = velocity.move_toward(approach, RUN_ACCELERATION * dt)
		var start := player.position
		var recoil := move_on_pitch(velocity * dt)
		if phase != Phase.TACKLED: velocity = (player.position - start) / dt + recoil
		return
	var recovering_kick := phase == Phase.KICK_CHASE and released_by == player
	var requested := Vector3(input.x, 0.0, input.y) * Runner.MAX_SPEED
	var target := requested.limit_length(player.sprint_speed())
	var ordinary_run := phase == Phase.CARRY and step_elapsed >= STEP_TIME and not recovering_cut_heading and player.bump_clip == &"" and stick_move != StickMove.FEND and player.counter_weight == 0.0
	player.field_step.read_turn(player, dt, velocity, target, ordinary_run)
	# Only a deliberate retreat from a square stance gets the backpedal delay.
	var retreat := not running and input.normalized().y >= 0.80
	if retreat:
		target = requested.limit_length(BACKPEDAL_SPEED)
	var acceleration := RUN_ACCELERATION
	var receiving_turn := 0.0
	var steering_target := target
	var exit_target := target
	if recovering_cut_heading and buffered_step == 0:
		var opposite_input := cut_opposition(input, step_side)
		step_entry_opposition = minf(step_entry_opposition, opposite_input)
		var opposition := smoothstep(0.15, 0.85, opposite_input - step_entry_opposition)
		receiving_turn = opposition * smoothstep(0.16, CUTBACK_PLANT_TIME, step_elapsed)
	# Brake before driving into a turn behind the body. Let the feet catch the hips.
	var behind := Vector3.FORWARD.rotated(Vector3.UP, step_entry_yaw).dot(target.normalized()) < -0.25
	if receiving_turn > 0.0 and behind:
		var alignment := (-player.basis.z).dot(target.normalized())
		exit_target *= smoothstep(-0.05, 0.65, alignment)
	if step_elapsed < STEP_TIME:
		var travel := action_velocity(Travel.STEP, step_elapsed, dt)
		var stance := Basis(Vector3.UP, step_entry_yaw)
		var forward := -stance.z
		var lateral := stance.x * -player.plant_side
		var approach := maxf(0.0, step_entry_velocity.dot(forward))
		target = lateral * (travel.x * STEP_WIDTH_SCALE) + forward * minf(-travel.z, approach)
		target = target.lerp(exit_target, receiving_turn)
		acceleration = 48.0
	elif receiving_turn > 0.0 and behind:
		target = exit_target
	elif player.bump_clip != &"" and phase == Phase.CARRY:
		var travel := action_velocity(Travel.BUMP, player.bump_time, dt)
		var pace := maxf(0.0, -travel.z)
		var drive := smoothstep(0.0, 0.12, drive_elapsed) * (1.0 - smoothstep(0.28, 0.60, drive_elapsed))
		var push := maxf(0.0, target.dot(drive_forward)) + drive * (1.0 - input.length())
		target = drive_forward * minf(pace, push)
		acceleration = 40.0
	elif not recovering_cut_heading and target.length_squared() < velocity.length_squared() and target.dot(velocity) >= 0.0:
		acceleration = EASE_OFF_DECELERATION
	elif target.length_squared() > velocity.length_squared():
		# Build the last few metres per second more gradually on a committed run.
		var speed_along_run := velocity.dot(target.normalized())
		acceleration = running_acceleration(speed_along_run)
	if phase == Phase.CARRY and fended_defender():
		var track := Travel.FEND_SIDE if player.counter_clip.begins_with("FendCarrierSide") else Travel.FEND
		var travel := action_velocity(track, Runner.FEND_PLANT_TIME + player.counter_time, dt)
		var forward := Vector3.UP.cross(player.counter_right)
		var approach := maxf(0.0, target.dot(forward))
		var break_weight := smoothstep(0.0, 2.0, approach)
		target -= forward * maxf(0.0, approach + travel.z)
		target += player.counter_right * (travel.x * player.counter_hand * 0.75 * break_weight)
		acceleration = 32.0
	if recovering_kick and kick_kind in [Runner.Kick.PUNT, Runner.Kick.DROP_GOAL]:
		var limit := PUNT_APPROACH_SPEED if kick_kind == Runner.Kick.PUNT else DROP_GOAL_APPROACH_SPEED
		var recovery := 0.30 if kick_kind == Runner.Kick.PUNT else Runner.SWING_RECOVERY
		target = target.limit_length(lerpf(limit, Runner.MAX_SPEED, smoothstep(0.06, recovery, phase_time)))
	if phase == Phase.FLIGHT and released_by == player and support and incoming_receiver == support.runner and support.flight_left > 0.0 and not ball.landed:
		# Check the passer's stride from release. Once the receiver pulls clear,
		# the passer can match their pace from a playable depth.
		var depth := player.position.z - support.runner.position.z
		var support_pace := minf(0.0, support.motion.z + (SupportRun.DEPTH - depth) * SupportRun.FORMATION_RESPONSE)
		if target.z < support_pace:
			target.z = support_pace
			acceleration = 24.0
	var previous := player.position
	velocity = velocity.move_toward(target, acceleration * dt)
	var carry_velocity := move_on_pitch(velocity * dt)
	if capsule_guard: return
	var actual := (player.position - previous) / dt
	var speed := actual.length()
	var committed := requested.length() >= RUN_ENTER_SPEED
	if retreat and committed and actual.z > 0.08:
		retreat_time += dt
	else:
		retreat_time = 0.0
	if running:
		# A full-stick reversal briefly passes through zero. Finish that cut
		# without making the runner square up and start a new retreat timer.
		var cutting := committed and velocity.distance_squared_to(actual) < 0.0001
		running = speed > RUN_EXIT_SPEED or cutting
	else:
		running = (not retreat and speed >= RUN_ENTER_SPEED) or retreat_time >= BACKPEDAL_TIME
	var yaw := 0.0
	if running:
		yaw = atan2(-actual.x, -actual.z) if speed > 0.12 else player.rotation.y
	if step_elapsed < STEP_TIME:
		yaw = step_entry_yaw
	elif player.bump_clip != &"" and phase == Phase.CARRY:
		yaw = atan2(-drive_forward.x, -drive_forward.z)
	elif recovering_cut_heading:
		# Follow the stick through landing while sideways momentum dissipates.
		if behind or input.x * step_side >= -0.15:
			yaw = atan2(-input.x, -input.y) if running and input.length() >= 0.12 else 0.0
		recovering_cut_heading = input.length() > 0.15 and actual.distance_to(steering_target) > 0.1 and actual.distance_to(velocity) < 0.01
	player.cut_square = move_toward(player.cut_square, 1.0 if recovering_cut_heading else 0.0, 8.0 * dt)
	if recovering_kick and kick_kind == Runner.Kick.DROP_GOAL and phase_time < Runner.SWING_RECOVERY:
		yaw = lerp_angle(impact_yaw, yaw, smoothstep(0.12, Runner.SWING_RECOVERY, phase_time))
	elif recovering_kick and kick_kind == Runner.Kick.PUNT:
		yaw = lerp_angle(impact_yaw, yaw, smoothstep(0.04, 0.30, phase_time))
	player.rotation.y = rotate_toward(player.rotation.y, yaw, TURN_RATE * dt)
	velocity = actual + carry_velocity

# Release four fifths of the way through the sweep, then finish the wrist roll.
func throw_extension(elapsed: float) -> float:
	var gather_delay := maxf(MIN_GATHER - held_time, 0.0)
	var stroke := throw_time - gather_delay
	return smoothstep(gather_delay, throw_time + stroke * 0.25, elapsed)

func update_pass(dt: float, movement: Vector3) -> void:
	player.advance_catch_leap(dt)
	if loose_y_device != -2 and toe_runner and toe_runner != player and toe_runner == controlled_runner() and contestable_flight() and not ball.freeze and toe_hold_time >= TOE_HOLD and toe_cooldown <= 0.0:
		if play_ground_ball(toe_runner, tutorial_defense.movement, dt): return
	advance_ball_action(dt, movement)
	update_ball_gaze(dt, movement)

func update_ball_gaze(dt: float, movement: Vector3) -> void:
	var attention := 0.0
	var loose := phase in [Phase.FLIGHT, Phase.KICK_CHASE, Phase.TRY_LOOSE, Phase.RECALL]
	if loose:
		var offset := ball.global_position - player.global_position
		var nearby := 1.0 - smoothstep(3.0, 9.0, offset.length())
		var falling := 0.0
		if phase == Phase.KICK_CHASE and not ball.landed:
			falling = (1.0 - smoothstep(0.0, 3.2, ball.linear_velocity.y)) * smoothstep(0.55, 1.18, offset.y)
		attention = maxf(nearby * 0.90, falling)
		if phase == Phase.KICK_CHASE and kick_kind == Runner.Kick.DROP_GOAL:
			attention *= smoothstep(0.16, Runner.SWING_RECOVERY, phase_time)
		var still := ball.landed and ball.linear_velocity.length_squared() < 0.04 and movement.length_squared() < 0.04
		still_ball_time = still_ball_time + dt if still else 0.0
		attention *= 1.0 - smoothstep(1.25, 3.0, still_ball_time)
	elif phase == Phase.SECURE:
		attention = 1.0 - smoothstep(0.0, 0.24, phase_time)
	if attention > 0.0 or not player.ball_look.is_zero_approx():
		player.look_at_ball(ball.global_position, attention, dt, phase == Phase.KICK_CHASE and not ball.landed)

func update_preload_meter() -> void:
	if pending_action.kind == ReceivingAction.Kind.KICK and pending_action.choice == Runner.Kick.DROP_GOAL:
		sample_drop_goal(incoming_receiver, incoming_receiver.last_motion, pending_action.duration())
		return
	$HUD/Sweep.hide()
	match pending_action.kind:
		ReceivingAction.Kind.PASS: show_power(pending_action.duration() / MAX_HOLD)
		ReceivingAction.Kind.KICK: show_power(lerpf(0.05, 1.0, kick_power(pending_action.duration())))
		_: $HUD/PowerBar.hide()

func finish_reception() -> void:
	if pending_action.kind == ReceivingAction.Kind.NONE:
		rearm()
		return
	# Detach the one instruction before rearm clears the incoming pass.
	var action := pending_action
	pending_action = ReceivingAction.new()
	rearm()
	match action.kind:
		ReceivingAction.Kind.PASS:
			begin_pass(action.choice, action.device, action.started_usec)
			if action.released_duration >= 0.0: release_pass(action.released_duration)
		ReceivingAction.Kind.KICK:
			if not begin_kick(action.device, action.choice, action.started_usec): return
			if action.released_duration >= 0.0:
				update_kick_aim(action.released_duration, action.kick_steering)
				release_kick(action.released_duration)
			else:
				sample_kick()
		ReceivingAction.Kind.SKILL:
			stick_move = StickMove.READY
			update_skill(0.0, action.gesture)
			if stick_move == StickMove.FEND: queued_fend_left = Runner.FEND_PLANT_TIME

func advance_ball_action(dt: float, movement: Vector3) -> void:
	phase_time += dt
	if incoming_receiver and phase == Phase.FLIGHT and (ball.landed or phase_time > incoming_deadline):
		clear_incoming_pass()
	if pending_action.kind != ReceivingAction.Kind.NONE:
		update_preload_meter()
	if phase == Phase.RECALL:
		if possession.advance_recall(player, dt, movement): rearm()
		return
	if phase == Phase.COACH_PUNT:
		player.pose(dt, movement, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1.0)
		course.exchange.hold_and_punt(self, dt)
		return
	if phase == Phase.TRY_LOOSE:
		player.pose(dt, movement, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1.0)
		if not resolve_high_catch(dt): try_receive(dt)
		return
	if phase == Phase.SECURE:
		if possession.advance_secure(player, dt, movement, pending_action.kind != ReceivingAction.Kind.NONE):
			finish_reception()
		return
	if phase in [Phase.KICK_CHARGE, Phase.KICK_DROP_BALL, Phase.KICK_CHASE, Phase.KICK_SET, Phase.DROP_BOUNCE]:
		update_kick(dt, movement)
		return
	var gather := 0.0
	var extension := 0.0
	var follow := 1.0
	var pass_stroke := 0.0
	match phase:
		Phase.GATHER:
			set_pass_charge((Time.get_ticks_usec() - charge_started_usec) / 1_000_000.0)
			show_power(held_time / MAX_HOLD)
			update_charge_rumble(held_time / MAX_HOLD)
			gather = smoothstep(0.0, 0.11, held_time)
		Phase.THROW:
			gather = smoothstep(0.0, 0.11, held_time + phase_time)
			extension = throw_extension(phase_time)
			var gather_delay := maxf(MIN_GATHER - held_time, 0.0)
			pass_stroke = clampf(inverse_lerp(gather_delay, throw_time, phase_time), 0.0, 1.0)
		Phase.FLIGHT:
			gather = 1.0
			extension = throw_extension(throw_time + phase_time)
			follow = 1.0 - smoothstep(FOLLOW_THROUGH, FOLLOW_THROUGH + 0.20, phase_time)
			pass_stroke = 1.0 + clampf(phase_time / (FOLLOW_THROUGH + 0.20), 0.0, 1.0)
	var load_amount := smoothstep(0.0, MAX_HOLD, held_time)
	var aim := player.basis.inverse() * field_pass_aim()
	if phase == Phase.FLIGHT:
		# Keep pointing at the released ball's target while the runner steers away.
		aim = player.basis.inverse() * launch_velocity.slide(Vector3.UP).normalized()
	var released := smoothstep(0.0, FOLLOW_THROUGH, phase_time) if phase == Phase.FLIGHT else 0.0
	var free_run := 1.0 - follow if phase == Phase.FLIGHT else 0.0
	var sprint_carry := phase == Phase.CARRY and stick_move != StickMove.FEND and drive_elapsed >= DRIVE_TIME and step_elapsed >= STEP_TIME
	var style := smoothstep(POP_HOLD - 0.06, POP_HOLD, held_time) + smoothstep(LONG_HOLD - 0.06, LONG_HOLD, held_time)
	if phase == Phase.FLIGHT and released_by and released_by != player:
		player.pose(dt, movement, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1.0)
	else:
		player.pose(dt, movement, pass_pose_side, gather, extension, load_amount, follow, aim, released, 1.0, free_run, sprint_carry, pass_stroke, style)
	if phase != Phase.FLIGHT:
		hold_ball()
		if phase == Phase.THROW and phase_time + 0.000001 >= throw_time:
			launch()
	else:
		landing_marker.track(ball, GRAVITY)
		if resolve_high_catch(dt) or contest_pass(dt): return
		if support and support.runner.leap_time < 0.0 and not ball.landed and support.runner != released_by and receive_support_air(dt): return
		if tutorial.chapter == tutorial.PASSING and ball.landed:
			tutorial.fail_attempt("Pass dropped")
			return
		if ball.landed and (nearby_support_gather(dt) or nearby_guard_gather(dt)): return
		# A released pass has to leave the hands before it becomes a loose ball.
		var closing := (movement - ball.linear_velocity).dot(ball.global_position - player.global_position) > 0.0
		if (player != released_by or ball.landed or (phase_time > 0.32 and (closing or ball.linear_velocity.y <= 0.0))) and try_receive(dt):
			return

# The buttons select attacking width. +Z is back toward our own try line.
func field_pass_aim() -> Vector3:
	return Passing.aim(pass_side, power)

# Upfield (-Z) is the attacking direction for this solo drill.
func can_start_try(punt_requested := false) -> bool:
	if player.leap_time >= 0.0:
		return false
	if player.position.z <= -Pitch.HALF_LENGTH:
		return Pitch.in_attacking_in_goal(player.position)
	if punt_requested or player.position.z > -Pitch.HALF_LENGTH + TRY_ZONE:
		return false
	if velocity.length() < 0.35:
		return false
	return velocity.normalized().z < -0.25

func try_input(pressed: bool, device: int) -> void:
	if pressed and phase in [Phase.FLIGHT, Phase.TRY_LOOSE, Phase.KICK_CHASE]:
		begin_loose_dive()
		return
	if pressed and phase == Phase.CARRY and can_start_try():
		possession.enter(Phase.TRY_READY)
		charge_device = device
		try_scored = false
		diving = false
		clear_carrier_controls()
		if velocity.length() > 0.35:
			player.rotation.y = atan2(-velocity.x, -velocity.z)
		try_aim = -player.basis.z
		try_entry_line = try_aim
		try_hand_reach = 0.0
		try_clip = &"TryRunning" if velocity.length() >= 1.6 else &"TryStanding"
		try_windup = try_clip
		try_plant_sample = 0.0
		try_load = 0.18
		show_power(0.0)
		player.pose_try(0.0, velocity, try_clip, 0.0, try_load, true)
		hold_ball()
		last_play_result = ""
	elif not pressed and phase == Phase.TRY_READY and charge_device == device:
		begin_grounding(phase_time + 0.00001)

func begin_grounding(held: float) -> void:
	diving = held >= DIVE_HOLD
	if diving:
		player.try_plant_grip = player.ball_socket.transform
		var metres := maxf(0.0, player.position.z + Pitch.HALF_LENGTH)
		if held >= BIG_DIVE_HOLD and velocity.length() >= 2.4:
			try_clip = &"TryLongDive" if metres >= 2.0 else &"TryBigDive"
		elif absf(try_aim.x) >= 0.45:
			try_clip = &"TryReachDive"
		elif metres <= 1.25 and velocity.length() >= 1.6:
			try_clip = &"TryLeftDive"
		else:
			try_clip = &"TryDive"
		set_dive_travel(maxf(2.4, velocity.length()))
	$HUD/PowerBar.hide()
	possession.enter(Phase.GROUNDING)
	if not diving: phase_time = try_plant_sample

func set_dive_travel(pace: float) -> void:
	try_travel_track = DIVE_TRACKS[try_clip]
	try_pose_yaw_offset = 0.0
	# The big and reaching takes lean across the model axes. Turn the pose
	# into the flight line while preserving the capture's forward speed.
	if try_clip in [&"TryBigDive", &"TryReachDive", &"LooseDive"]:
		var path := action_velocity(try_travel_track, 0, Runner.try_contact_time(try_clip))
		try_pose_yaw_offset = -atan2(-path.x, -path.z)
	try_travel_scale = pace / -action_velocity(try_travel_track, 0.0, 1.0 / 15.0).z

func begin_loose_dive(guard: Course.GateDefender = null) -> void:
	if guard and not guard.available_to_track(): return
	var runner := guard.athlete if guard else player
	if ball.freeze or runner.leap_time >= 0.0: return
	if goal_pending or (phase == Phase.TRY_LOOSE and try_scored): return
	var touch := Runner.try_contact_time(&"LooseDive")
	var roll := (1.0 - exp(-ball.roll_drag() * touch)) / ball.roll_drag()
	var target := (ball.position + ball.linear_velocity * (roll if ball.rolling_on_turf() else touch) - runner.global_position).slide(Vector3.UP)
	var stick := move_input()
	var motion := Vector3(guard.speed_x, 0.0, guard.speed_z) if guard else velocity
	var moving := motion.length() >= 1.6
	try_entry_line = motion.normalized() if moving else -runner.global_basis.z
	if target.length_squared() >= 0.55 ** 2 and target.length_squared() <= 4.0 ** 2:
		var lead := Vector2(target.x, target.z).normalized()
		try_entry_line = DivePlant.target(try_entry_line, lead, deg_to_rad(25.0)) if moving else target.normalized()
	loose_plant_limit = deg_to_rad(35.0) if moving else PI
	var aim := DivePlant.target(try_entry_line, stick, loose_plant_limit)
	if moving:
		# Keep reach prediction inside the arc we can actually plant into.
		aim = DivePlant.target(motion.normalized(), Vector2(aim.x, aim.z), DivePlant.TURN_RATE * DivePlant.QUICK_PLANT)
	var reach := target.dot(aim)
	var height_at_reach := ball.position.y + ball.linear_velocity.y * touch - 0.5 * GRAVITY * touch * touch
	var within_stride := reach >= 0.55 and reach <= 4.0 and (target - aim * reach).length() <= 0.75 and height_at_reach < 1.25
	loose_diver = guard
	possession.loose_dive_from = phase
	loose_dive_start_time = phase_time
	try_aim = motion.normalized() if moving else aim
	try_windup = &""
	try_hand_reach = 0.0
	try_clip = &"LooseDive"
	try_recovery = null
	try_load = 0.035
	try_scored = false
	diving = true
	clear_carrier_controls()
	# At source pose 12 the two hands are about 0.72 m ahead of the hips.
	var stride := -ACTION_TRAVEL.position_track_interpolate(Travel.LOOSE_DIVE, touch).z
	var entry_pace := -action_velocity(Travel.LOOSE_DIVE, 0, 1.0 / 15.0).z
	var pace := (reach - 0.72) / stride * entry_pace if within_stride else maxf(3.0, motion.length())
	set_dive_travel(clampf(pace, 1.2, Runner.MAX_SPEED))
	possession.enter(Phase.LOOSE_DIVE)

func update_grounding(dt: float) -> void:
	var previous_time := phase_time
	phase_time += dt
	if phase == Phase.TRY_READY:
		if charge_device >= -1:
			try_aim = DivePlant.steer(try_aim, try_entry_line, move_input(), PI / 3.0, dt)
		velocity = try_aim * velocity.length()
		player.rotation.y = atan2(-try_aim.x, -try_aim.z)
		show_power(phase_time / BIG_DIVE_HOLD)
		try_load = lerpf(0.18, 0.80, smoothstep(0.0, BIG_DIVE_HOLD, phase_time))
		try_plant_sample = minf(phase_time, BIG_DIVE_HOLD) * 0.55
		move_on_pitch(velocity * dt)
		if phase == Phase.TACKLED: return
		advance_course(dt)
		player.pose_try(dt, velocity, try_clip, try_plant_sample, try_load, true)
		hold_ball()
		if resolve_tackle_contact(): return
		if phase_time + 0.00001 >= BIG_DIVE_HOLD: begin_grounding(BIG_DIVE_HOLD)
		return

	var guard := loose_diver if phase == Phase.LOOSE_DIVE else null
	var runner := guard.athlete if guard else player
	if guard and not ball.freeze:
		# The attacking chaser can still win the ball during the defender's dive.
		move_carrier(dt, sevens.organisation.steering(self))
		player.pose(dt, velocity, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)
		if try_receive(dt):
			try_recovery = null
			loose_diver = null
			return
	if phase == Phase.LOOSE_DIVE and not ball.freeze:
		if possession.loose_dive_from == Phase.KICK_CHASE:
			other_kick_fielders(dt)
		elif possession.loose_dive_from == Phase.FLIGHT and not contest_pass(dt):
			if ball.landed:
				if not nearby_support_gather(dt): nearby_guard_gather(dt)
			elif support and support.runner != released_by and support.runner.leap_time < 0.0:
				receive_support_air(dt)
		if phase != Phase.LOOSE_DIVE:
			try_recovery = null
			loose_diver = null
			return
	if try_recovery:
		advance_course(dt)
		var upright := try_recovery.advance(dt)
		if ball.freeze and not try_scored:
			var carried := runner.try_palm(runner.left_arm if try_clip in [&"TryLeftDive", &"TryLongDive"] else runner.right_arm)
			carried.y = maxf(carried.y, ball.RADII.x)
			runner.ball_socket.position = carried
			ball.global_transform = runner.ball_socket.global_transform
		if upright:
			try_recovery = null
			if phase == Phase.LOOSE_DIVE:
				loose_diver = null
				if guard and ball.freeze:
					gather_defensive_ball(guard)
				else:
					phase = possession.loose_dive_from
					phase_time += loose_dive_start_time
			elif try_clip == &"LooseDive" and not try_scored:
				rearm()
			else:
				finish_grounding()
		return

	var duration := runner.action_clips[try_clip].length
	var motion := velocity
	if diving:
		if try_clip == &"LooseDive":
			var grounded_dt := clampf(DivePlant.QUICK_PLANT - previous_time, 0.0, dt)
			var steer := move_input()
			if steer.is_zero_approx(): steer = Vector2(try_entry_line.x, try_entry_line.z)
			try_aim = DivePlant.steer(try_aim, try_entry_line, steer, loose_plant_limit, grounded_dt)
		elif charge_device >= -1:
			var side := try_aim.cross(Vector3.UP)
			var stick := move_input()
			var reach := Vector3(stick.x, 0, stick.y).dot(side) if phase_time <= Runner.try_contact_time(try_clip) else 0.0
			try_hand_reach = move_toward(try_hand_reach, reach, dt * 7.0)
		runner.rotation.y = rotate_toward(runner.rotation.y, atan2(-try_aim.x, -try_aim.z) + try_pose_yaw_offset, dt * 12.0)
		motion = try_aim * -action_velocity(try_travel_track, maxf(0.0, phase_time - dt), dt).z * try_travel_scale
	elif try_clip == &"TryStanding" or phase_time > Runner.try_contact_time(try_clip):
		motion = velocity.move_toward(Vector3.ZERO, 9.0 * dt)
	if guard:
		guard.position = Pitch.constrain_carrier(guard.position, motion * dt)
	else:
		velocity = motion
		move_on_pitch(velocity * dt)
	if phase == Phase.TACKLED: return
	advance_course(dt)
	var blend := lerpf(try_load, 1.0, smoothstep(0.0, 0.12, phase_time))
	if not diving: blend *= 1.0 - smoothstep(duration - 0.14, duration, phase_time)
	runner.pose_try(dt, motion, try_clip, minf(phase_time, duration), blend, ball.freeze and not try_scored and try_clip != &"LooseDive", try_hand_reach, try_windup if diving else &"", try_plant_sample)
	if try_clip == &"LooseDive" and ball.freeze and not try_scored:
		runner.carry_dive_gather(dt, phase_time)
	# Play once as the hands enter the clip's turf-contact window, even on a missed dive.
	var contact_time := Runner.try_contact_time(try_clip)
	var landing_time := contact_time - (0.08 if try_clip == &"LooseDive" else 1.0 / 15.0)
	if diving and previous_time < landing_time and phase_time >= landing_time:
		var hip := runner.skeleton.to_global(runner.joint_position(runner.pelvis))
		pitch_audio.try_slide(Vector3(hip.x, runner.global_position.y, hip.z), motion.length())
	if phase == Phase.LOOSE_DIVE and not ball.freeze:
		if claim_dive_ball(runner, guard, dt) and try_scored: return
	elif not try_scored:
		var previous_ball := ball.global_position
		ball.global_transform = runner.ball_socket.global_transform
		var in_reach := phase_time >= contact_time - 1.0 / 15.0
		var ground_height := ball.RADII.x + 0.015
		var grounded := in_reach and ball.position.y <= ground_height and Pitch.in_attacking_in_goal(-ball.position if guard else ball.position)
		if not guard and phase == Phase.GROUNDING:
			var ground_fraction := INF
			if grounded:
				ground_fraction = clampf((contact_time - 1.0 / 15.0 - previous_time) / dt, 0.0, 1.0)
				if previous_ball.y > ground_height and ball.position.y < previous_ball.y:
					ground_fraction = maxf(ground_fraction, inverse_lerp(previous_ball.y, ball.position.y, ground_height))
				if previous_ball.z > -Pitch.HALF_LENGTH and ball.position.z < previous_ball.z:
					ground_fraction = maxf(ground_fraction, inverse_lerp(previous_ball.z, ball.position.z, -Pitch.HALF_LENGTH))
			if resolve_tackle_contact(ground_fraction): return
		if grounded:
			if guard:
				try_scored = true
				sevens.try_awarded(self, -ball.position, 1 - sevens.attack)
				return
			if course.duel != Course.Duel.OFF and course.outside_duel(player.position):
				if course.duel_supports == 0: practice_coach.react(practice_coach.Reaction.CHANNEL)
				finish_duel("Out of the channel")
				return
			if not diving: pitch_audio.bounce(ball.position, 2.0)
			award_grounded_try(ball.position)
			if sevens: return
	if phase_time >= duration:
		if diving:
			if not guard: velocity = Vector3.ZERO
			try_recovery = TryRecovery.new(runner)
		else:
			finish_grounding()

func claim_dive_ball(runner: Runner, guard: Course.GateDefender, dt: float) -> bool:
	# Follow the arms from their extension through the slide. The oval can
	# reach either hand before the recorded turf-contact pose.
	if phase_time < 0.04: return false
	var at := ball.global_position
	if not course.open_freeplay() and (absf(at.x) >= Pitch.HALF_WIDTH or absf(at.z) >= Pitch.DEAD_BALL): return false
	if not runner.reach_in_dive(ball, dt, phase_time): return false
	var radius_y := (ball.RADII * (ball.global_basis.inverse() * Vector3.UP)).length()
	var grounded := at.y <= radius_y + 0.015
	clear_incoming_pass()
	runner.ball_socket.global_transform = ball.global_transform
	ball.carry()
	landing_marker.hide()
	if guard:
		if grounded and Pitch.in_attacking_in_goal(-at):
			try_scored = true
			sevens.try_awarded(self, -at, 1 - sevens.attack)
	else:
		phase = Phase.GROUNDING
		if grounded and Pitch.in_attacking_in_goal(at) and (course.duel != Course.Duel.LIVE or not course.outside_duel(player.position)):
			award_grounded_try(at)
	return true

func award_grounded_try(at: Vector3) -> void:
	try_scored = true
	last_play_result = "Try   +5"
	if course.duel == Course.Duel.LIVE: practice_coach.react(duel_try_reaction)
	tutorial.grounded(at)
	if sevens: sevens.try_awarded(self, at)
	elif tutorial.chapter >= 0: present_tutorial()

func finish_grounding() -> void:
	if try_scored:
		if course.duel == Course.Duel.LIVE:
			finish_duel("Try scored")
			return
		ball.release(Vector3.ZERO, 0.0)
		possession.enter(Phase.TRY_LOOSE)
	else:
		rearm()
		last_play_result = "No try"

func begin_drop_goal() -> void:
	possession.enter(Phase.DROP_BOUNCE)
	drop_contacts = 0
	$HUD/Sweep.hide()
	var foot := player.to_global(Runner.kick_contact(kick_kind))
	var to_foot := (foot - ball.position).slide(Vector3.UP)
	ball.quaternion = player.quaternion
	drop_to_boot_time = (sqrt(2.2*2.2 + 2.0*GRAVITY*maxf(0.0, ball.position.y - ball.RADII.y)) - 2.2) / GRAVITY + 0.025
	ball.release(velocity + to_foot / drop_to_boot_time + Vector3.DOWN * 2.2, 0.0)
	player.kick_support = player.to_global(Vector3(-0.15, 0.09, -0.10)) + velocity * drop_to_boot_time

func update_drop_goal(dt: float, motion: Vector3) -> void:
	player.pose(dt, motion, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0)
	var foot := player.to_global(Runner.kick_contact(kick_kind))
	var strike := drop_contacts == 1 and ball.linear_velocity.y > 0.0 and ball.position.y >= ball.RADII.y and ball.position.distance_to(foot) < 0.55
	var stroke := 1.0 if strike else minf(0.97, phase_time / drop_to_boot_time)
	var contact := player.to_local(ball.position) if strike else Runner.kick_contact(kick_kind)
	player.pose_drop_swing(stroke * Runner.SWING_CONTACT, contact, player.to_local(ball.position))
	kick_arc.aim(foot, kick_velocity(foot, motion), GRAVITY)
	if strike:
		launch_velocity = kick_velocity(ball.position, motion)
		ball.release(launch_velocity, 0.0)
		ball.landed = false
		ball.angular_velocity = -player.global_basis.x * 10.0
		pitch_audio.kick(ball.position, 0.8)
		if course.open_freeplay():
			ball.collision_mask |= Physics.Layer.DUMMY
			course.sideline.kicked(kick_kind, ball.position, launch_velocity.y)
		if sevens: sevens.note_kick(ball.position)
		goal_pending = absf(ball.position.z) < Pitch.HALF_LENGTH and absf(ball.position.x) < Pitch.HALF_WIDTH
		if not goal_pending:
			last_play_result = "Kick outside field of play"
		last_ball_at = ball.position
	elif phase_time < 0.70 and drop_contacts < 2:
		return
	else:
		last_play_result = "Missed the drop"
	impact_yaw = player.rotation.y
	released_by = player
	kick_chaser = null
	possession.enter(Phase.KICK_CHASE)
	kick_arc.hide()

func judge_drop_goal() -> void:
	var result := Pitch.judge_goal(last_ball_at, ball.position, ball.landed)
	last_ball_at = ball.position
	goal_pending = result == Pitch.GoalFlight.IN_PLAY
	match result:
		Pitch.GoalFlight.OVER:
			if sevens: sevens.drop_goal(self)
			if course.open_freeplay(): course.sideline.comment(course.sideline.Event.GOAL)
			play_whistle(START_WHISTLE)
			last_play_result = "Drop goal   +3"
		Pitch.GoalFlight.WIDE_OR_LOW:
			last_play_result = "Drop goal missed"
		Pitch.GoalFlight.SHORT:
			last_play_result = "Drop goal short"

func ball_above_head(runner: Runner) -> bool:
	return ball.global_position.y > runner.skeleton.to_global(runner.joint_position(runner.head)).y

func play_y(pressed: bool, device: int) -> void:
	if not pressed and device == loose_y_device:
		loose_y_device = -2
		toe_reach = 0.0
		return
	var runner := controlled_runner()
	# A booked pass can still preload a kick. A high ball takes priority for
	# the runner actually receiving it, and a bouncing ball is open play.
	var aerial := runner != null and not ball.freeze and ball_above_head(runner)
	var foot_height := runner != null and not ball.freeze and runner.to_local(ball.global_position).y <= TOE_CONTACT_HEIGHT
	if receiving_input() and (not pressed or incoming_receiver != runner or (not foot_height and not aerial)) and not (sevens and sevens.defending()):
		kick_input(pressed, device, Runner.Kick.GRUBBER)
		return
	if pressed and phase in [Phase.FLIGHT, Phase.KICK_CHASE, Phase.TRY_LOOSE]:
		if loose_y_device != -2 or not runner or runner.leap_time >= 0.0 or ball.freeze or goal_pending:
			return
		toe_hold_time = 0.0
		loose_y_device = device
		toe_runner = null if aerial else runner
		if aerial:
			runner.jump_for_ball(ball, velocity if runner == player else tutorial_defense.movement)
			leap_deflected = false
		return
	if runner == player: kick_input(pressed, device, Runner.Kick.GRUBBER)

func kick_input(pressed: bool, device: int, kind := Runner.Kick.CHIP) -> void:
	if receiving_input():
		var starting_drop := pressed and kind == Runner.Kick.DROP_GOAL and (pending_action.kind != ReceivingAction.Kind.KICK or pending_action.choice != kind)
		if starting_drop: reset_drop_meter()
		pending_action.button(ReceivingAction.Kind.KICK, kind, pressed, device, move_input())
		update_preload_meter()
	elif pressed and phase == Phase.CARRY:
		if begin_kick(device, kind):
			if kind == Runner.Kick.DROP_GOAL: reset_drop_meter()
			sample_kick()
	elif not pressed and phase == Phase.KICK_CHARGE and device == charge_device and kind == kick_kind:
		release_kick((Time.get_ticks_usec() - charge_started_usec) / 1_000_000.0)

func begin_kick(device: int, kind: int, started_at := -1) -> bool:
	if player.leap_time >= 0.0 or (kind == Runner.Kick.DROP_GOAL and absf(player.position.z) >= Pitch.HALF_LENGTH):
		return false
	phase = Phase.KICK_CHARGE
	kick_kind = kind
	kick_entry_yaw = player.rotation.y
	kick_entry_velocity = velocity.slide(Vector3.UP)
	kick_aim_yaw = kick_entry_yaw
	charge_device = device
	charge_started_usec = started_at if started_at >= 0 else Time.get_ticks_usec()
	power = 0.0
	if kind == Runner.Kick.DROP_GOAL: last_play_result = ""
	return true

func release_kick(duration: float) -> void:
	if seven_on_five: seven_on_five = SevenOnFiveRead.new()
	sample_kick(duration)
	stop_charge_rumble()
	possession.enter(Phase.KICK_DROP_BALL)
	kick_drop_from = player.to_local(ball.global_position)
	if kick_kind == Runner.Kick.DROP_GOAL:
		var foot := player.to_global(Runner.kick_contact(kick_kind)) + velocity * KICK_DROP
		kick_plant_line = drop_goal_line(foot)
		$HUD/Sweep.hide()
		phase = Phase.KICK_SET

func kick_power(duration: float) -> float:
	return clampf(inverse_lerp(0.14, KICK_HOLD, duration), 0.0, 1.0)

func sample_kick(duration := -1.0) -> void:
	held_time = duration if duration >= 0.0 else (Time.get_ticks_usec() - charge_started_usec) / 1_000_000.0
	if kick_kind == Runner.Kick.DROP_GOAL:
		sample_drop_goal(player, velocity, held_time)
	else:
		power = kick_power(held_time)
		show_power(lerpf(0.05, 1.0, power))

func reset_drop_meter() -> void:
	sweep_cycles = 0.0
	sweep_sample_age = 0.0

func sample_drop_goal(kicker: Runner, motion: Vector3, duration: float) -> void:
	var target := Vector3(0, 0, -Pitch.HALF_LENGTH) - kicker.position
	var angle := (-kicker.global_basis.z).angle_to(target.slide(Vector3.UP))
	var speed_load := smoothstep(0.4, DROP_GOAL_APPROACH_SPEED, motion.length())
	var angle_load := smoothstep(deg_to_rad(8.0), deg_to_rad(100.0), angle)
	drop_difficulty = 1.0 - (1.0 - 0.70 * speed_load) * (1.0 - 0.90 * angle_load)
	var elapsed := maxf(0.0, duration - sweep_sample_age)
	sweep_cycles = fposmod(sweep_cycles + elapsed / drop_sweep_period(), 1.0)
	sweep_sample_age = duration
	sweep = -cos(TAU * sweep_cycles)
	var meter := $HUD/Sweep as Control
	meter.show()
	var origin := kicker.to_global(Runner.kick_contact(Runner.Kick.DROP_GOAL)) + motion * KICK_DROP
	var posts := Vector3(0.0, 0.0, -Pitch.HALF_LENGTH) - origin.slide(Vector3.UP)
	var band := meter.get_node("Window") as ColorRect
	var left := posts.signed_angle_to(posts + Vector3.LEFT * 2.8, Vector3.UP)
	var right := posts.signed_angle_to(posts + Vector3.RIGHT * 2.8, Vector3.UP)
	band.anchor_left = clampf(0.5 - 0.5 * left / drop_sweep_angle(), 0.0, 1.0)
	band.anchor_right = clampf(0.5 - 0.5 * right / drop_sweep_angle(), 0.0, 1.0)
	meter.get_node("Cursor").position.x = (meter.size.x - 4.0) * (0.5 + 0.5 * sweep)
	$HUD/PowerBar.hide()

func drop_sweep_period() -> float:
	return lerpf(SET_SWEEP_PERIOD, RUSHED_SWEEP_PERIOD, drop_difficulty)

func drop_sweep_angle() -> float:
	return deg_to_rad(lerpf(10.0, 28.0, drop_difficulty))

func kick_name() -> String:
	match kick_kind:
		Runner.Kick.DROP_GOAL: return "Drop goal · release at centre"
		Runner.Kick.PUNT: return "Punt"
		Runner.Kick.GRUBBER: return "Grubber"
	return "Chip" if power == 0.0 else "Up and under"

func update_kick_aim(dt: float, steering: Vector2) -> void:
	if steering.length() < 0.08:
		return
	var local := Vector3(steering.x, 0.0, steering.y).rotated(Vector3.UP, -kick_entry_yaw)
	# Project onto the forward semicircle. Directly behind has no preferred side.
	if local.z > 0.0 and absf(local.x) < 0.08: return
	var desired := atan2(-local.x, maxf(0.0, -local.z)) * steering.length()
	var current := angle_difference(kick_entry_yaw, kick_aim_yaw)
	kick_aim_yaw = kick_entry_yaw + move_toward(current, desired, KICK_AIM_RATE * dt)

func drop_goal_line(origin: Vector3) -> Vector3:
	var posts := Vector3(0, 0, -Pitch.HALF_LENGTH) - origin
	var ahead := Vector3(posts.x, 0, minf(-0.01, posts.z)).normalized()
	return ahead.rotated(Vector3.UP, -sweep * drop_sweep_angle())

static func running_acceleration(pace: float) -> float:
	return lerpf(RUN_ACCELERATION, TOP_END_ACCELERATION, smoothstep(3.4, 6.4, pace))

func chip_chase_pace(forward: Vector3, movement: Vector3, flight: float) -> float:
	var pace := maxf(0.0, movement.dot(forward))
	if charge_device < -1: return pace
	var stick := move_input()
	var requested := (Vector3(stick.x, 0, stick.y) * Runner.MAX_SPEED).limit_length(player.sprint_speed())
	var target := requested.dot(forward)
	if target <= pace or requested.normalized().dot(forward) < 0.94: return pace
	# Integrate the same acceleration curve as the runner until the oval
	# comes down to hand height. Steering only ever affects the kick at strike.
	var step := flight / 8.0
	var distance := 0.0
	for i in 8:
		var next := move_toward(pace, target, running_acceleration(pace) * step)
		distance += (pace + next) * 0.5 * step
		pace = next
	return distance / flight

func kick_velocity(origin: Vector3, movement: Vector3) -> Vector3:
	var forward := Vector3.FORWARD.rotated(Vector3.UP, kick_aim_yaw)
	if kick_kind == Runner.Kick.DROP_GOAL:
		var to_posts := (Vector3(0, 0, -Pitch.HALF_LENGTH) - origin).slide(Vector3.UP)
		var line := drop_goal_line(origin) if phase == Phase.KICK_CHARGE else kick_plant_line
		return line * clampf(to_posts.length()/1.3, 5.0, 22.0) + Vector3.UP * 11.5
	var forward_pace := maxf(0.0, movement.dot(-player.global_basis.z))
	if kick_kind == Runner.Kick.PUNT:
		# A flatter, distance-first punt. Stepping into it adds a little carry.
		return forward * (lerpf(12.0, 20.0, power) + 0.23*forward_pace) + Vector3.UP * lerpf(6.5, 12.1, power)
	if kick_kind == Runner.Kick.GRUBBER:
		# Strike forward and into the turf; spin and the oval shape drive subsequent hops.
		var approach := maxf(0.0, movement.dot(forward))
		var speed := lerpf(7.6, 22.8, power) + 0.65 * approach
		# A short touch at full sprint must clear the advancing boot on the first bounce.
		speed += (1.0 - power) * smoothstep(4.2, Runner.MAX_SPEED, approach)
		return forward * speed + Vector3.DOWN * lerpf(0.75, 1.4, power)
	var apex := lerpf(2.65, 15.7, power)
	var rise := sqrt(2.0 * GRAVITY * (apex - origin.y))
	# Aim for a consistent carry point. The rendered hands bob with the stride
	# between aiming and boot contact and should not steer the kick.
	var hands := player.to_global(Vector3(0.0, 1.18, -0.28))
	# At hand height on descent, meet the kicker's running line. A longer
	# hold buys extra lead as well as airtime, even at full sprint.
	var time_to_hands := (rise + sqrt(2.0 * GRAVITY * (apex - hands.y))) / GRAVITY
	var flight_time := LandingMarker.time_to_turf(origin, Vector3.UP * rise, GRAVITY)
	var inline_weight := maxf(0.0, cos(kick_aim_yaw - kick_entry_yaw))
	var boot_to_hands := (hands - player.to_global(Runner.KICK_CONTACT)).slide(Vector3.UP)
	var tap_pace := maxf(maxf(4.2, forward_pace), chip_chase_pace(forward, movement, time_to_hands))
	var aimed_speed := lerpf(tap_pace, 15.0 / flight_time, power)
	var chase_speed := movement.dot(forward) + 4.0 * power / time_to_hands
	var travel := forward * maxf(aimed_speed, chase_speed)
	travel += boot_to_hands * inline_weight * (1.0 - power) / time_to_hands
	return travel + Vector3.UP * rise

func aim_kick(foot: Vector3, movement: Vector3, time_to_strike: float) -> void:
	var origin := foot + movement * time_to_strike
	var travel := kick_velocity(foot, movement)
	if kick_kind == Runner.Kick.GRUBBER:
		kick_arc.aim_grubber(origin, travel)
	else:
		kick_arc.aim(origin, travel, GRAVITY)

func update_kick(dt: float, movement: Vector3) -> void:
	match phase:
		Phase.KICK_CHARGE:
			var previous_sweep := sweep
			sample_kick()
			if kick_kind == Runner.Kick.DROP_GOAL:
				# Build towards each centre crossing; let its short pulse ring out.
				if signf(previous_sweep) != signf(sweep):
					update_charge_rumble(1.0)
				elif absf(sweep) < absf(previous_sweep):
					update_charge_rumble(1.0 - absf(sweep))
			else:
				update_charge_rumble(clampf(held_time / KICK_HOLD, 0.0, 1.0))
			player.pose(dt, movement, 0, 0.0, 0.0, 0.0, 0.0)
			if kick_kind in [Runner.Kick.PUNT, Runner.Kick.DROP_GOAL]:
				player.prepare_kick(kick_kind, smoothstep(0.0, 0.15, held_time))
			hold_ball()
			var origin := player.to_global(Runner.kick_contact(kick_kind))
			aim_kick(origin, movement, KICK_DROP)
		Phase.KICK_SET:
			player.pose(dt, movement, 0, 0.0, 0.0, 0.0, 0.0)
			var set_weight := smoothstep(0.0, 0.15, held_time + phase_time)
			player.prepare_kick(kick_kind, set_weight)
			hold_ball()
			var foot := player.to_global(Runner.kick_contact(kick_kind)) + movement * KICK_DROP
			kick_arc.aim(foot, kick_velocity(foot, movement), GRAVITY)
			if set_weight >= 0.99:
				begin_drop_goal()
		Phase.DROP_BOUNCE:
			update_drop_goal(dt, movement)
		Phase.KICK_DROP_BALL:
			var stroke := clampf(phase_time / KICK_DROP, 0.0, 1.0)
			player.pose(dt, movement, 0, 0.0, 0.0, 0.0, 0.0, Vector3.ZERO, 0.0, 1.0 - smoothstep(0.0, 0.85, stroke))
			if stroke < 0.65 or phase_time - dt <= 0.0:
				player.kick_support = player.to_global(Vector3(-0.15, 0.095, -0.04)) + movement * (KICK_DROP - phase_time)
			var contact := Runner.kick_contact(kick_kind)
			var drop := kick_drop_from.lerp(contact, stroke)
			drop.y = lerpf(kick_drop_from.y, contact.y, stroke * stroke)
			if kick_kind == Runner.Kick.PUNT:
				ball.quaternion = player.quaternion * Quaternion(Vector3.RIGHT, -1.05 * stroke)
			elif kick_kind == Runner.Kick.GRUBBER:
				var ball_yaw := lerp_angle(kick_entry_yaw, kick_aim_yaw, stroke)
				ball.quaternion = Quaternion(Vector3.UP, ball_yaw) * Quaternion(Vector3.RIGHT, -0.65 * stroke)
			player.pose_punt(stroke, 0.0, power, kick_kind, drop, smoothstep(0.0, 0.15, held_time + phase_time))
			ball.global_position = player.to_global(drop)
			var foot := player.to_global(contact)
			aim_kick(foot, movement, maxf(0.0, KICK_DROP - phase_time))
			if stroke >= 1.0:
				impact_yaw = player.rotation.y
				launch_velocity = kick_velocity(ball.global_position, movement)
				var response := ball.TurfResponse.NORMAL
				var spin := -player.global_basis.x * lerpf(7.0, 12.0, power)
				match kick_kind:
					Runner.Kick.CHIP:
						response = ball.TurfResponse.LOFTED
					Runner.Kick.PUNT:
						spin = ball.global_basis.y * lerpf(16.0, 32.0, power)
					Runner.Kick.GRUBBER:
						response = ball.TurfResponse.DRIVEN
						var horizontal := launch_velocity.slide(Vector3.UP)
						spin = Vector3.UP.cross(horizontal.normalized()) * minf(horizontal.length() / ball.ROLL_RADIUS, 90.0)
				ball.release(launch_velocity, 0.0, response)
				ball.angular_velocity = spin
				if kick_kind == Runner.Kick.GRUBBER:
					landing_marker.mark_grubber(kick_arc.landing.global_position)
				else:
					landing_marker.track(ball, GRAVITY)
				kick_arc.hide()
				pitch_audio.kick(ball.global_position, power)
				assign_kick_chase(kick_arc.landing.global_position)
				possession.enter(Phase.KICK_CHASE)
				$HUD/PowerBar.hide()
		Phase.KICK_CHASE:
			if goal_pending:
				judge_drop_goal()
			if kick_kind == Runner.Kick.GRUBBER:
				landing_marker.track_grubber(ball, phase_time, dt, GRAVITY)
			else:
				landing_marker.track(ball, GRAVITY)
			var free_run := smoothstep(0.08, Runner.SWING_RECOVERY if kick_kind == Runner.Kick.DROP_GOAL else 0.30, phase_time)
			if released_by != player: free_run = 1.0
			player.pose(dt, movement, 0, 0.0, 0.0, 0.0, 0.0, Vector3.ZERO, 0.0, 0.0, free_run)
			if free_run < 1.0 and kick_kind == Runner.Kick.DROP_GOAL and phase_time < Runner.SWING_RECOVERY:
				player.pose_drop_swing(Runner.SWING_CONTACT + phase_time, Vector3.ZERO, Runner.kick_contact(kick_kind))
			elif free_run < 1.0 and phase_time < 0.30:
				player.pose_punt(1.0, phase_time / 0.30, power, kick_kind)
			if resolve_high_catch(dt): return
			if player.leap_time < 0.0 and (can_chase_kick(player) or loose_y_device != -2 or toe_cooldown > 0.0) and try_receive(dt):
				return
			other_kick_fielders(dt)

func other_kick_fielders(dt: float) -> void:
	if nearby_support_gather(dt): return
	if kick_kind != Runner.Kick.DROP_GOAL and phase_time + (loose_dive_start_time if phase == Phase.LOOSE_DIVE else 0.0) >= course.defense.KICK_READ_TIME:
		nearby_guard_gather(dt)

func nearby_guard_gather(dt: float) -> bool:
	for guard in course.dummies:
		if phase == Phase.LOOSE_DIVE and guard == loose_diver: continue
		if guard.global_position.distance_squared_to(ball.global_position) > 3.0 ** 2: continue
		if guard.athlete == toe_runner and (loose_y_device != -2 or toe_cooldown > 0.0): continue
		if guard.field_kick(ball, dt):
			gather_defensive_ball(guard)
			return true
	return false

# Only the assigned chaser changes running line. Anyone whose hands the
# loose ball actually reaches is eligible to gather it.
func nearby_support_gather(dt: float) -> bool:
	for member in supports:
		if member.runner.leap_time >= 0.0 or member.runner.global_position.distance_squared_to(ball.global_position) > 3.0 ** 2: continue
		if possession.chasing_open_kick() and not can_chase_kick(member.runner): continue
		if not member.field_loose_ball(ball, dt): continue
		support = member
		var dip := member.pickup_dip
		var hand := member.scoop_hand
		change_control()
		possession.pickup_dip = dip
		possession.scoop_side = hand
		secure_ball()
		return true
	return false

func can_chase_kick(runner: Runner) -> bool:
	if released_by != runner: return true
	# Finish the striking stride. After that, even a ball moving away can
	# be caught if it pops up into the runner's arms.
	if kick_kind == Runner.Kick.GRUBBER: return phase_time >= 0.38
	if kick_kind == Runner.Kick.CHIP and phase_time >= 0.30 and ball.linear_velocity.y < 0.0:
		return true
	return ball.landed or phase_time > 0.43

func try_receive(dt: float) -> bool:
	if player.leap_time >= 0.0: return false
	var local := player.to_local(ball.global_position)
	if toe_cooldown > 0.0 and toe_runner == player:
		var finish := smoothstep(0.13, 0.34, toe_cooldown)
		if finish > 0.0:
			player.toe_loose_ball(toe_finish + Vector3.FORWARD * (1.0 - finish) * 0.16, toe_leg, finish)
		return false
	if loose_y_device != -2 and toe_runner == player:
		return toe_hold_time >= TOE_HOLD and play_ground_ball(player, velocity, dt)
	if toe_runner == player: toe_reach = 0.0
	var at := ball.global_position
	if local.length_squared() <= (2.5 + ball.linear_velocity.length() * dt) ** 2:
		var grip := player.to_global((player.try_palm(player.right_arm) + player.try_palm(player.left_arm)) * 0.5)
		at = ball.contact_near(grip, dt)
	if not possession.reach_for_ball(player, player.to_local(at), dt): return false
	ball.global_position = at
	secure_ball()
	return true

func resolve_high_catch(dt: float) -> bool:
	if ball.freeze: return false
	var best := INF
	var winning_mate: SupportRun
	var winning_guard: Course.GateDefender
	if player.leap_time >= 0.0 and not leap_deflected:
		best = player.high_catch_error(ball, dt)
	for member in supports:
		if member.runner.leap_time < 0.0: continue
		var score := member.runner.high_catch_error(ball, dt)
		if score < best:
			best = score
			winning_mate = member
	for guard in course.dummies:
		if guard.athlete.leap_time < 0.0: continue
		var score := guard.athlete.high_catch_error(ball, dt)
		if score < best:
			best = score
			winning_guard = guard
	if not is_finite(best): return false
	var winner := winning_guard.athlete if winning_guard else (winning_mate.runner if winning_mate else player)
	ball.global_position = winner.leap_contact
	if winning_guard:
		gather_defensive_ball(winning_guard)
	else:
		if winning_mate:
			support = winning_mate
			change_control()
		secure_ball()
	return true

func contest_pass(dt: float) -> bool:
	var contact := interception.sample(ball, course.dummies, incoming_receiver, phase_time, dt)
	match contact:
		Course.GateDefender.PassContact.CATCH:
			gather_defensive_ball(interception.catcher)
		Course.GateDefender.PassContact.TIP:
			clear_incoming_pass()
			if support: support.flight_left = 0.0
	return contact != Course.GateDefender.PassContact.NONE

func gather_defensive_ball(guard: Course.GateDefender) -> void:
	intercepted_pass = phase == Phase.FLIGHT or (phase == Phase.LOOSE_DIVE and possession.loose_dive_from == Phase.FLIGHT)
	kick_winner = guard
	possession.capture(guard.athlete, Phase.DEFENDER_GATHER)
	landing_marker.hide()
	clear_incoming_pass()
	if course.duel == Course.Duel.LIVE:
		duel_try_reaction = PracticeCoach.Reaction.TRY
		duel_return_target = Course.DUEL_GATE
		var side := 1.0 if player.position.x <= guard.position.x else -1.0
		duel_return_target.x += side * (course.duel_half_width - 1.0)
		practice_coach.react(practice_coach.Reaction.TURNOVER)
		set_course_progress("Intercepted · Chase and tackle the defender" if intercepted_pass else "Chase and tackle the defender")

func finish_defensive_gather(dt: float) -> void:
	phase_time += dt
	var runner := kick_winner.athlete
	var chase := course.duel == Course.Duel.LIVE
	# The winner owns the gather pose. Other participants keep their own clocks.
	if chase:
		if runner.committed_to_jump(): kick_winner.travel_with_jump(dt)
		runner.advance_catch_leap(dt)
	else:
		for guard in course.dummies:
			if guard.athlete.committed_to_jump(): guard.travel_with_jump(dt)
			guard.athlete.advance_catch_leap(dt)
			if guard != kick_winner and guard.athlete.leap_time >= 0.0: guard.athlete.pose(dt, guard.athlete.leap_motion, 0, 0, 0, 0, 0)
		for member in supports:
			if member.runner.leap_time >= 0.0:
				member.runner.advance_catch_leap(dt)
				member.advance(dt, player.position, velocity, false)
	var airborne := player.leap_time >= 0.0
	if airborne:
		move_carrier(dt, Vector2.ZERO)
		player.advance_catch_leap(dt)
		player.pose(dt, velocity, 0, 0, 0, 0, 0)
	var motion := runner.leap_motion if runner.committed_to_jump() else Vector3.ZERO
	if chase:
		if not tackle and not runner.committed_to_jump():
			motion = run_turnover_return(dt)
		if not airborne and (not tackle or tackle.tackler.actor != player):
			move_turnover_chaser(dt)
		var contact := TurnoverChase.advance(dt, kick_winner, course.dummies, supports, player, velocity,
				Course.DUEL_GATE, tackle.tackler.actor if tackle else null)
		if not tackle and not runner.committed_to_jump():
			if not airborne and turnover_contact(): start_turnover_tackle(player, velocity, motion)
			elif contact: start_turnover_tackle(contact.runner, contact.motion, motion)
	if chase and tackle:
		tackle.advance(dt)
		ball.global_transform = tackle.ball_pose
		if tackle.ball_on_turf:
			pitch_audio.tackle_ground(tackle.turf_contact)
			finish_duel("Defender tackled")
		return
	var tuck := smoothstep(0.0, 0.32, phase_time)
	var fielding := kick_winner.fielding
	runner.pose(dt, motion, 0, 0.0, 0.0, 0.0, 0.0)
	var held := possession.caught_at.interpolate_with(runner.ball_socket.transform, tuck)
	ball.global_transform = runner.global_transform * held
	if fielding.scoop_hand != 0:
		runner.lower_for_pickup(held.origin, fielding.pickup_dip * (1.0 - tuck), fielding.scoop_hand)
		runner.scoop_with_hand(ball.global_position, ball.global_basis, fielding.scoop_hand, 1.0 - tuck)
	else:
		runner.receive_with_hands(ball.global_position, ball.global_basis, 1.0 - tuck, true)
	if chase:
		if supports.is_empty():
			if check_duel(): return
			if phase_time >= DUEL_RECOVERY_SECONDS: finish_duel("Defender recovered the ball")
		elif course.outside_duel(kick_winner.position) or kick_winner.position.distance_squared_to(duel_return_target) < 0.25:
			finish_duel("Defender returned the ball")
		return
	if phase_time >= 0.85:
		if sevens:
			sevens.stoppage(self, "Pass intercepted" if intercepted_pass else "Kick gathered", 1 - sevens.attack, kick_winner.position)
			return
		reset_drill(mode_start(), false)
		last_play_result = "Defender recovered · retry"

# Return toward the gate while the former attacking side folds into cover.
func run_turnover_return(dt: float) -> Vector3:
	var runner := kick_winner.athlete
	var travel := (duel_return_target - kick_winner.position).limit_length(4.0 * smoothstep(0.08, 0.55, phase_time) * dt)
	kick_winner.position += travel
	kick_winner.speed_x = travel.x / dt
	kick_winner.speed_z = travel.z / dt
	if travel.length_squared() > 0.000001:
		runner.rotation.y = rotate_toward(runner.rotation.y, atan2(-travel.x, -travel.z), 7.0 * dt)
	return travel / dt

func move_turnover_chaser(dt: float) -> void:
	var runner := kick_winner.athlete
	var input := move_input()
	var toward := (runner.global_position - player.global_position).slide(Vector3.UP)
	var jockey := jockey_held()
	var pace := Course.GateDefender.SHUFFLE_SPEED if jockey else player.sprint_speed()
	velocity = velocity.move_toward(Vector3(input.x, 0, input.y) * pace, RUN_ACCELERATION * dt)
	var facing := toward if jockey else velocity
	if facing.length_squared() > 0.04:
		player.rotation.y = rotate_toward(player.rotation.y, atan2(-facing.x, -facing.z), 9.0 * dt)
	move_on_pitch(velocity * dt)
	player.pose(dt, velocity, 0, 0, 0, 0, 0, Vector3.ZERO, 0, 0, 1)

func turnover_contact() -> bool:
	var gap := (kick_winner.global_position - player.global_position).slide(Vector3.UP)
	var line := gap.normalized()
	return gap.length_squared() <= 0.92 * 0.92 and (-player.basis.z).dot(line) > 0.45 and (velocity.dot(line) > 0.25 or jockey_held())

func start_turnover_tackle(chaser: Runner, chaser_motion: Vector3, return_motion: Vector3) -> void:
	var runner := kick_winner.athlete
	var finish := FrontTackle.contact_finish(runner, chaser.global_position, return_motion, square_contacts)
	tackle = FrontTackle.new(runner, FrontTackle.Role.new(chaser), finish)
	practice_coach.failed_drill(course.duel_supports)
	if FrontTackle.advances_front_rotation(finish): square_contacts += 1
	kick_winner.collision_layer = 0
	pitch_audio.tackle_hit(runner.global_position + Vector3.UP, (chaser_motion - return_motion).length())
	if chaser == player: velocity = Vector3.ZERO

func receive_support_air(dt: float) -> bool:
	if not support.catch_air(ball, dt): return false
	change_control()
	secure_ball()
	return true

func refresh_switch_preview(dt: float, defending := false) -> void:
	if in_menu() or tackle or tutorial.chapter >= 0 or (sevens and sevens.stage != sevens.Stage.LIVE):
		player_switch.clear()
		return
	var turnover := phase == Phase.DEFENDER_GATHER and course.duel == Course.Duel.LIVE
	var loose := phase in [Phase.FLIGHT, Phase.KICK_CHASE, Phase.TRY_LOOSE] and not ball.freeze
	if (not defending and (supports.is_empty() or player.leap_time >= 0 or not (turnover or loose))) or (defending and not (carrying_into_contact() or loose)):
		player_switch.clear()
		return
	var at := player.global_position
	var travel := velocity
	if turnover:
		at = kick_winner.global_position
		travel = Vector3(kick_winner.speed_x, 0, kick_winner.speed_z)
	elif loose:
		travel = Vector3.ZERO
		if phase == Phase.FLIGHT and is_instance_valid(incoming_receiver):
			at = incoming_receiver.global_position + incoming_receiver.last_motion * maxf(0.0, time_to_catch_height())
		elif phase == Phase.KICK_CHASE and kick_chaser:
			at = kick_intercept()
		else:
			at = ball.position + ball.linear_velocity.slide(Vector3.UP) * maxf(0.0, time_to_catch_height())
	if defending:
		if not is_instance_valid(tutorial_defense.selected):
			player_switch.clear()
			return
		player_switch.preview_guards(dt, phase, tutorial_defense.selected, course.dummies, at, travel)
	else:
		player_switch.preview_runners(dt, phase, player, velocity, supports, at, travel, incoming_receiver if phase == Phase.FLIGHT else null)

func switch_loose_ball_runner() -> void:
	switch_player(false)

func switch_player(defending: bool) -> void:
	refresh_switch_preview(0.0, defending)
	var chosen := player_switch.take()
	if not chosen: return
	if defending:
		for guard in course.dummies:
			if guard.athlete == chosen:
				loose_y_device = -2
				toe_runner = null
				toe_reach = 0.0
				tutorial_defense.select_guard(guard)
				break
	else:
		var old_player := player
		var preferred := support
		for member in supports:
			if member.runner == chosen:
				support = member
				change_control()
				# Keep the booked catch or kick chase alive when controlling someone else.
				if incoming_receiver == old_player and phase == Phase.FLIGHT:
					support.flight_left = maxf(0.0, incoming_deadline - phase_time)
					support.flight_pace = -support.motion.z
				elif preferred and preferred != member and old_player != kick_chaser:
					support = preferred
				break
	refresh_switch_preview(0.0, defending)

func change_control() -> void:
	down_line.clear()
	var receiver := support.runner
	var incoming_motion := support.motion
	var stick_was_neutral := receiving_input() and stick_move == StickMove.READY
	clear_carrier_controls()
	if stick_was_neutral: stick_move = StickMove.READY
	var receiving_channel := support.lane_x
	support.offer_return(player, receiver, velocity)
	if course.use_channels or tutorial.chapter == tutorial.PASSING:
		support.lane_x = carrier_channel
		carrier_channel = receiving_channel
	player = receiver
	update_stamina_meter()
	velocity = incoming_motion
	running = velocity.length() >= RUN_ENTER_SPEED
	retreat_time = 0.0
	possession.reset_pickup()
	fend_age = INF
	loose_y_device = -2
	toe_reach = 0.0
	toe_cooldown = 0.0
	track_carrier_colliders()

func secure_ball() -> void:
	if phase == Phase.FLIGHT and not ball.landed and not interception.tipper and player != released_by:
		overlap_pass.caught_by(player)
		if seven_on_five: seven_on_five.caught(player.position)
	else:
		overlap_pass.clear()
		if seven_on_five: seven_on_five = SevenOnFiveRead.new()
	if course.open_freeplay() and phase == Phase.KICK_CHASE and released_by == player:
		if kick_kind == Runner.Kick.GRUBBER: course.sideline.comment(course.sideline.Event.GRUBBER)
		elif kick_kind == Runner.Kick.CHIP: course.sideline.comment(course.sideline.Event.CHIP)
	if tutorial.chapter == tutorial.PASSING and phase == Phase.FLIGHT:
		var width := absf(player.position.x - released_by.position.x)
		var channels := roundi(width / SupportRun.WIDTH) if player == incoming_receiver and width > 0.8 else 0
		tutorial.received_pass(pass_side, channels)
		if tutorial.finished: clear_incoming_pass()
		present_tutorial()
	if phase != Phase.FLIGHT or ball.landed or player != incoming_receiver:
		clear_incoming_pass()
	possession.capture(player, Phase.SECURE)
	landing_marker.hide()

func play_ground_ball(runner: Runner, motion: Vector3, dt: float) -> bool:
	# Test the segment travelled this tick against the boot's striking zone.
	var boot_zone := runner.to_global(Vector3(0, 0.32, -0.48))
	var contact := ball.contact_near(boot_zone, dt)
	var local := runner.to_local(contact)
	if local.y > TOE_CONTACT_HEIGHT or local.z > 0.12 or local.z < -1.04 or absf(local.x) > 0.63:
		toe_reach = 0.0
		return false
	if toe_reach == 0.0:
		toe_leg = 0 if local.x >= 0 else 1
	toe_reach = move_toward(toe_reach, 1.0, dt * 20.0)
	if runner.toe_loose_ball(local, toe_leg, toe_reach) > 0.22:
		return false
	var forward := -runner.global_basis.z
	var input := move_input()
	var desired := Vector3(input.x, 0, input.y).dot(forward) * Runner.MAX_SPEED
	var pace := move_toward(maxf(0.0, motion.dot(forward)), maxf(0.0, desired), 2.8)
	var speed := clampf(pace + 3.8, 3.8, 10.0)
	ball.landed = false
	ball.release(forward * speed + Vector3.UP * 0.75, 0.0, ball.TurfResponse.TOE_TOUCH)
	ball.angular_velocity = -runner.global_basis.x * 18.0
	landing_marker.mark_grubber(ball.position + forward * speed / ball.roll_drag())
	kick_kind = Runner.Kick.GRUBBER
	clear_incoming_pass()
	assign_kick_chase(landing_marker.position, runner)
	pitch_audio.kick(ball.global_position, 0.15)
	goal_pending = false
	possession.enter(Phase.KICK_CHASE, 0.31)
	toe_finish = local
	toe_cooldown = 0.34
	toe_reach = 0.0
	return true

func launch() -> void:
	if course.duel == Course.Duel.READY: course.start_live_play()
	overlap_pass.clear()
	if course.duel == Course.Duel.LIVE and course.duel_supports == 2 and not duel_pass_released and course.defense.carrier == player and not course.defense.beaten:
		overlap_pass.watch_release(course.defense.pressure, player, velocity)
	if course.duel != Course.Duel.OFF: duel_pass_released = true
	released_by = player
	interception.begin(ball.global_position, course.dummies)
	possession.enter(Phase.FLIGHT)
	$HUD/PowerBar.hide()
	var delivery := Passing.plan(player, velocity, ball.position, supports, support, pass_side, held_time, power, GRAVITY, course.use_channels)
	launch_velocity = delivery.velocity
	if seven_on_five: seven_on_five.released(player.position, launch_velocity.x, course.dummies)
	support = delivery.preferred
	incoming_receiver = support.runner if support else null
	incoming_targeted = delivery.targeted
	incoming_deadline = delivery.arrival_deadline
	ball.release(launch_velocity, pass_side * lerpf(3.0, 21.0, power))
	landing_marker.track(ball, GRAVITY)

func update_camera(weight: float) -> void:
	var framing := camera_settings.follow_framing()
	camera_blend = lerpf(camera_blend, framing, weight)
	var frame_return := phase == Phase.DEFENDER_GATHER and course.duel == Course.Duel.LIVE and not supports.is_empty()
	var anchor := kick_winner.position if phase == Phase.DEFENDER_GATHER else player.position
	if frame_return: anchor = anchor.lerp(player.position, 0.35)
	if (tutorial.chapter == tutorial.TACKLING or (sevens and sevens.defending())) and is_instance_valid(tutorial_defense.selected) and not tackle:
		anchor = tutorial_defense.selected.position.lerp(player.position, 0.30)
	if support and phase == Phase.FLIGHT and not ball.landed:
		anchor += (ball.position - anchor).slide(Vector3.UP).limit_length(SupportRun.WIDTH) * 0.55
	var focus := anchor + Vector3(0, 1.52, -2.4).lerp(Vector3(0, 0.8, -5.0), camera_blend)
	var camera: Camera3D = $Camera
	var offset := Vector3(0.85, 3.79, 6.3).lerp(Vector3(0, 10.5, 14.0), framing)
	offset.y = camera_settings.camera_height()
	var moving_camera := camera_settings.motion.button_pressed and not camera_settings.visible
	if moving_camera:
		# Frame the opening on a cut. A few centimetres of rise suggest the stride.
		focus.x += camera_lead
		offset.y += 0.035 * sin(camera_stride) * smoothstep(2.0, RUN_SPEED, velocity.length())
	camera.fov = lerpf(camera.fov, camera_settings.camera_fov(), weight)
	var eye := anchor + offset
	# Keep the passing option or a high kick in frame at the selected camera angle.
	var frame_support := support != null and phase in [Phase.CARRY, Phase.GATHER, Phase.THROW, Phase.FLIGHT, Phase.SECURE]
	var frame_tackler := (tutorial.chapter == tutorial.TACKLING or (sevens and sevens.defending())) and is_instance_valid(tutorial_defense.selected) and not tackle
	if frame_return or frame_tackler or frame_support or phase in [Phase.KICK_CHARGE, Phase.KICK_DROP_BALL, Phase.KICK_SET, Phase.DROP_BOUNCE, Phase.KICK_CHASE]:
		var axes := Basis.looking_at(focus - eye)
		var extent := tan(deg_to_rad(camera.fov * 0.5)) * 0.84
		var viewport_size := get_viewport().get_visible_rect().size
		var aspect := viewport_size.aspect()
		var points: Array[Vector3] = []
		if frame_return:
			points.append(player.position + Vector3.UP)
			points.append(kick_winner.position + Vector3.UP)
		elif frame_tackler:
			points.append(player.position + Vector3.UP)
			points.append(tutorial_defense.selected.position + Vector3.UP)
		elif frame_support:
			for member in supports:
				if not course.use_channels or absf(member.runner.position.x - player.position.x) <= SupportRun.WIDTH * 1.5 or (phase == Phase.FLIGHT and member == support):
					points.append(member.runner.position + Vector3.UP)
		elif kick_kind == Runner.Kick.GRUBBER:
			if phase == Phase.KICK_CHASE:
				if landing_marker.visible:
					points.append(landing_marker.global_position)
			elif kick_arc.visible:
				points.append(kick_arc.landing.global_position)
		elif phase == Phase.KICK_CHASE:
			if not ball.landed and ball.global_position.y >= 0.0:
				points.append(ball.global_position + ball.linear_velocity * 0.11)
		else:
			var foot := player.to_global(Runner.kick_contact(kick_kind))
			var travel := kick_velocity(foot, velocity)
			var t := maxf(0.0, travel.y / GRAVITY)
			points.append(foot + travel * t + Vector3.DOWN * GRAVITY * t*t*0.5)
			var landing_time := (travel.y + sqrt(travel.y*travel.y + 2.0*GRAVITY*foot.y)) / GRAVITY
			points.append(foot + travel.slide(Vector3.UP) * landing_time)
		if tutorial.chapter == tutorial.KICKING: points.append(Vector3(Pitch.HALF_WIDTH, 0, 12))
		var pullback := 0.0
		for point in points:
			var local := axes.inverse() * (point - eye)
			var distance_needed := maxf(absf(local.y), absf(local.x) / aspect) / extent
			pullback = maxf(pullback, distance_needed + local.z)
		eye += axes.z * pullback
	camera.position = camera.position.lerp(eye, weight)
	camera_focus = camera_focus.lerp(focus, weight)
	camera.look_at(camera_focus, Vector3.UP)
	if moving_camera:
		camera.rotate_object_local(Vector3.BACK, camera_roll)

func controlled_runner() -> Runner:
	if tutorial.chapter == tutorial.TACKLING or (sevens and sevens.defending()):
		return tutorial_defense.selected.athlete if is_instance_valid(tutorial_defense.selected) else null
	if tutorial.chapter == tutorial.LINEOUTS and tutorial.activity:
		return tutorial.activity.selected_runner(player)
	if sevens and (sevens.attack != 0 or sevens.stage not in [sevens.Stage.LIVE, sevens.Stage.RESTART, sevens.Stage.CONVERSION]):
		return null
	return player

func update_player_marker(delta: float) -> void:
	var marker: Polygon2D = $HUD/PlayerMarker
	var runner := controlled_runner()
	if not runner:
		marked_runner = null
		marker.hide()
		return
	var camera: Camera3D = $Camera
	var head_offset := runner.skeleton.to_global(runner.joint_position(runner.head)) - runner.global_position
	if runner != marked_runner:
		marked_runner = runner
		marker_head_offset = head_offset
	else:
		marker_head_offset = marker_head_offset.lerp(head_offset, 1.0 - exp(-8.0 * delta))
	var above_head := runner.global_position + marker_head_offset + Vector3.UP * 0.24
	marker.visible = camera.is_position_in_frustum(above_head)
	if marker.visible:
		marker.position = camera.unproject_position(above_head) + Vector2.UP * 5.0
