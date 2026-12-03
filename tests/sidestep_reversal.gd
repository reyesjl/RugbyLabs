extends SceneTree

const Drill = preload("res://gameplay/drill.gd")
const PAD := 4

func axis(which: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = PAD
	event.axis = which
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _initialize() -> void:
	replay.call_deferred()

func replay() -> void:
	var drill := preload("res://gameplay/drill.tscn").instantiate() as Drill
	root.add_child(drill)
	drill.enter_pitch()
	drill.pad = PAD
	drill.set_physics_process(false)
	var failed := false
	for side in [-1, 1]:
		drill.reset_drill()
		drill.player.position.x = -18.0
		axis(JOY_AXIS_LEFT_X, 0.0)
		axis(JOY_AXIS_LEFT_Y, -0.805)
		axis(JOY_AXIS_RIGHT_X, 0.0)
		for i in 60:
			drill._physics_process(1.0 / 60.0)
		axis(JOY_AXIS_RIGHT_X, float(side))
		for i in 7:
			drill._physics_process(1.0 / 60.0)
		if drill.step_side != side or drill.step_elapsed >= drill.STEP_TIME:
			push_error("Expected an active cut before reversing steering")
			failed = true
		var start_x := drill.player.position.x
		axis(JOY_AXIS_LEFT_Y, 0.0)
		axis(JOY_AXIS_LEFT_X, -float(side))
		for frame in 50:
			drill._physics_process(1.0 / 60.0)
			var facing := -drill.player.basis.z
			var coasting_backwards := drill.velocity.length() > 1.0 and facing.dot(drill.velocity.normalized()) < -0.05
			if side * (drill.player.position.x - start_x) > 1.4 or coasting_backwards or (frame >= 25 and drill.velocity.x * side >= 0.0):
				push_error("Sidestep reversal slid on frame %d (side %d)" % [frame, side])
				failed = true
				break
	quit(1 if failed else 0)
