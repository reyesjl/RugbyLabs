extends RefCounted

const SHARED_ACTIONS := "res://assets/animations/rugby08.res"
const IMPORTED_RIG := ^"Armature/Skeleton3D"

static func skeleton_of(model: Node3D) -> Skeleton3D:
	var rig := model.get_node_or_null(IMPORTED_RIG) as Skeleton3D
	if rig: return rig
	if model is Skeleton3D: return model as Skeleton3D
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	assert(rigs.size() == 1, "A playable character needs one compatible Skeleton3D")
	return rigs[0] as Skeleton3D

# A persona may supply extra named libraries and overrides through an
# AnimationPlayer on its scene root. Each actor owns its own playback clock.
static func instantiate(appearance: PackedScene) -> Node3D:
	var model := appearance.instantiate() as Node3D
	var rig := skeleton_of(model)
	var animator := model.get_node_or_null(^"AnimationPlayer") as AnimationPlayer
	if not animator:
		animator = AnimationPlayer.new()
		animator.name = "AnimationPlayer"
		model.add_child(animator)
	var overrides: AnimationLibrary
	if animator.has_animation_library(&""):
		overrides = animator.get_animation_library(&"")
		animator.remove_animation_library(&"")
	animator.root_node = ^".."
	if model.get_path_to(rig) != IMPORTED_RIG:
		animator.root_node = animator.get_path_to(rig)
		for slot in animator.get_animation_library_list():
			var library := animator.get_animation_library(slot)
			animator.remove_animation_library(slot)
			add_library(animator, slot, library)
	var shared: AnimationLibrary = load(SHARED_ACTIONS)
	var base := library_for(animator, shared)
	# Keep the source and its cached alternate binding alive while this actor plays.
	if base != shared or overrides: animator.set_meta(&"_rugby_shared_actions", shared)
	if overrides and not overrides.get_animation_list().is_empty():
		overrides = library_for(animator, overrides)
		var merged := AnimationLibrary.new()
		for name in base.get_animation_list():
			if not overrides.has_animation(name):
				merged.add_animation(name, base.get_animation(name))
		for name in overrides.get_animation_list():
			merged.add_animation(name, overrides.get_animation(name))
		base = merged
	animator.add_animation_library(&"", base)
	return model

static func add_library(animator: AnimationPlayer, slot: StringName, source: AnimationLibrary) -> void:
	animator.add_animation_library(slot, library_for(animator, source))

static func library_for(animator: AnimationPlayer, source: AnimationLibrary) -> AnimationLibrary:
	if not animator.get_node(animator.root_node) is Skeleton3D: return source
	# Alternate scene layouts share one skeleton-relative binding per source
	# bank. Only the address of a track changes, never its keys or timing.
	const CACHE := &"_rugby_skeleton_relative"
	if not source.has_meta(CACHE):
		var bound := AnimationLibrary.new()
		for name in source.get_animation_list():
			var clip := source.get_animation(name).duplicate() as Animation
			for i in clip.get_track_count():
				var path := clip.track_get_path(i)
				if path.get_subname_count() == 1 and clip.track_get_type(i) in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
					clip.track_set_path(i, NodePath(".:" + path.get_concatenated_subnames()))
			bound.add_animation(name, clip)
		source.set_meta(CACHE, bound)
	return source.get_meta(CACHE) as AnimationLibrary

static func bone_track(clip: Animation, bone: String, type: Animation.TrackType) -> int:
	var track := clip.find_track(NodePath("Armature/Skeleton3D:" + bone), type)
	return track if track >= 0 else clip.find_track(NodePath(".:" + bone), type)
