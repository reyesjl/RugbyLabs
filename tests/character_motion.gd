extends SceneTree

const Motion = preload("res://gameplay/characters/character_motion.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const PLAYER = preload("res://assets/rugby08_player.glb")
const COACH = preload("res://assets/coach_tama.glb")
const STEVE = preload("res://assets/coach_steve.glb")
const PERSONA = preload("res://assets/characters/coach_tama.tscn")
var failed := false

func _initialize() -> void:
	call_deferred("replay")

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true

func replay() -> void:
	for appearance: PackedScene in [PLAYER, COACH, STEVE]:
		var raw := appearance.instantiate()
		for player: AnimationPlayer in raw.find_children("*", "AnimationPlayer", true, false):
			check(player.get_animation_list().is_empty(), "Appearance still contains animation data")
		raw.free()

	var player := Motion.instantiate(PLAYER)
	var coach := Motion.instantiate(PERSONA)
	root.add_child(player)
	root.add_child(coach)
	var standard: AnimationPlayer = player.get_node("AnimationPlayer")
	var personal: AnimationPlayer = coach.get_node("AnimationPlayer")
	check(standard.get_animation_library(&"") == personal.get_animation_library(&""), "Coach needs the same shared action bank")
	check(personal.has_animation(&"Coach/Stand") and personal.has_animation(&"Gesture/Point"), "Coach needs his personal clips")
	check(not standard.has_animation(&"Gesture/Point"), "Coach gesture leaked to another player")

	var custom := alternative_scene()
	var runner := Runner.new()
	runner.athlete_scene = custom
	root.add_child(runner)
	runner.wear_practice_kit(true)
	var other := Motion.instantiate(custom)
	root.add_child(other)
	var alternate: AnimationPlayer = runner.model.get_node("AnimationPlayer")
	var second: AnimationPlayer = other.get_node("AnimationPlayer")
	check(runner.locomotion.get_node(runner.locomotion.root_node) == runner.skeleton, "Locomotion must animate the selected rig")
	check(alternate.get_animation(&"ClassicJog") == second.get_animation(&"ClassicJog"), "Alternate appearances should share bound clips")
	check(alternate.get_animation(&"Punt").length == 1.75 and standard.get_animation(&"Punt").length != 1.75, "Personal kick must only override that persona")
	check(alternate.has_animation(&"Signature") and not personal.has_animation(&"Signature"), "Extra personal action leaked")
	check(runner.action_clips[&"Punt"] == alternate.get_animation(&"Punt"), "Runner did not bind its personal action")

	standard.play(&"ClassicJog")
	standard.seek(0.17, true)
	runner.locomotion.active = false
	runner.skeleton.reset_bone_poses()
	alternate.play(&"ClassicJog")
	alternate.seek(0.17, true)
	second.play(&"ClassicJog")
	second.seek(0.04, true)
	check(not is_equal_approx(second.current_animation_position, alternate.current_animation_position), "Two instances shared a playback clock")
	var original := Motion.skeleton_of(player)
	for i in original.get_bone_count():
		check(original.get_bone_pose(i).is_equal_approx(runner.skeleton.get_bone_pose(i)), "Different pose on alternate rig at " + str(original.get_bone_name(i)))
	alternate.play(&"Punt")
	alternate.seek(0.2, true)
	var head := runner.skeleton.find_bone("Head")
	check(runner.skeleton.get_bone_pose_rotation(head).is_equal_approx(Quaternion(Vector3.RIGHT, 0.4)), "Personal kick did not animate the alternate skeleton")
	# A skeleton can itself be the character scene root.
	var bare := Skeleton3D.new()
	bare.add_bone("Head")
	var root_rig := PackedScene.new()
	check(root_rig.pack(bare) == OK, "Could not pack skeleton-root fixture")
	bare.free()
	var rig_model := Motion.instantiate(root_rig)
	var rig_animator: AnimationPlayer = rig_model.get_node("AnimationPlayer")
	check(rig_animator.get_animation(&"ClassicJog") == second.get_animation(&"ClassicJog"), "Skeleton-root appearance did not reuse the relative binding")
	rig_model.free()
	for instance: Node in [runner, other, player, coach]: instance.free()
	if not failed: print("Shared gameplay motion, per-persona actions, renamed rig and independent playback passed")
	quit(1 if failed else 0)

func alternative_scene() -> PackedScene:
	var model := COACH.instantiate() as Node3D
	# Flatten the imported scene ownership so the fixture retains local node renames.
	model.scene_file_path = ""
	var rig := Motion.skeleton_of(model)
	rig.name = "OtherSkeleton"
	rig.get_parent().name = "OtherArmature"
	var animator := AnimationPlayer.new()
	animator.name = "AnimationPlayer"
	model.add_child(animator)
	animator.owner = model
	var overrides := AnimationLibrary.new()
	var kick := Animation.new()
	kick.length = 1.75
	var track := kick.add_track(Animation.TYPE_ROTATION_3D)
	kick.track_set_path(track, ^"OtherArmature/OtherSkeleton:Head")
	kick.rotation_track_insert_key(track, 0.0, Quaternion(Vector3.RIGHT, 0.4))
	overrides.add_animation(&"Punt", kick)
	overrides.add_animation(&"Signature", Animation.new())
	animator.add_animation_library(&"", overrides)
	var scene := PackedScene.new()
	check(scene.pack(model) == OK, "Could not create alternate character fixture")
	model.free()
	return scene
