extends Node3D

const Physics = preload("res://gameplay/field/training_physics.gd")
const Runner = preload("res://gameplay/characters/player.gd")
const Bag = preload("res://practice/equipment/tackle_bag.gd")
const Dummy = preload("res://practice/equipment/playground_dummy.gd")
const MASK := Physics.Layer.BAG | Physics.Layer.POST_PAD | Physics.Layer.POLE | Physics.Layer.DUMMY
const BRACED_MASS := 34.0
const SHOVE_SPEED := 3.6

var search := ShapeCast3D.new()
var palm_sweep := ShapeCast3D.new()
var target: CollisionObject3D
var pushed: CollisionObject3D
var palm_anchor := Vector3.ZERO
var previous_palms: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]

func _ready() -> void:
	for cast: ShapeCast3D in [search, palm_sweep]:
		var sphere := SphereShape3D.new()
		sphere.radius = 1.45 if cast == search else 0.055
		cast.shape = sphere
		cast.collision_mask = MASK
		cast.enabled = false
		cast.target_position = Vector3.ZERO
		add_child(cast)

func aim(actor: Runner, active: bool, manual_side: int, dt: float) -> void:
	var previous := target
	var last_side := actor.fend_target_side
	target = null
	actor.fend_target_side = 0
	if active:
		search.global_position = actor.skeleton.to_global(actor.joint_position(actor.chest))
		search.force_shapecast_update()
		var best := INF
		var right := actor.skeleton.to_global(actor.joint_position(actor.right_arm[0]))
		var left := actor.skeleton.to_global(actor.joint_position(actor.left_arm[0]))
		for i in search.get_collision_count():
			var at := search.get_collision_point(i)
			var local := actor.to_local(at)
			var offset := at - search.global_position
			if local.z > 0.10 or absf(offset.y) > 0.48:
				continue
			var body := search.get_collider(i) as CollisionObject3D
			var side := manual_side
			var difference := left.distance_to(at) - right.distance_to(at)
			if absf(local.x) > 0.22:
				side = 1 if local.x > 0.0 else -1
			elif absf(difference) > 0.07:
				side = 1 if difference > 0.0 else -1
			elif body == previous and last_side != 0:
				side = last_side
			var distance := at.distance_to(right if side > 0 else left)
			if body == previous:
				distance -= 0.10
			if distance < best:
				best = distance
				target = body
				actor.fend_target = at
				actor.fend_target_side = side
	if target != pushed:
		pushed = null
	var support := Vector3.ZERO
	if pushed and actor.fend_target_side == last_side:
		# Keep the planted hand on its original patch as the bag tips or slides.
		actor.fend_target = pushed.to_global(palm_anchor)
		var arm := actor.right_arm if last_side > 0 else actor.left_arm
		var shoulder := actor.to_local(actor.skeleton.to_global(actor.joint_position(arm[0])))
		var away := shoulder - actor.to_local(actor.fend_target)
		var compression := clampf(0.60 - away.length(), 0.0, 0.15)
		support = away.slide(Vector3.UP).normalized() * compression
	actor.fend_support = actor.fend_support.move_toward(support, dt * 2.5)
	var side := actor.fend_target_side if target else manual_side
	var wanted := float(side) if active else 0.0
	if active:
		if wanted * actor.fend <= 0.0: actor.fend_windup_time = 0.0
		actor.fend_windup_time = minf(actor.fend_windup_time + dt, Runner.FEND_PLANT_TIME)
	actor.fend = move_toward(actor.fend, wanted, dt * (12.0 if target or not active else 7.0))

func update_palms(actor: Runner, dt: float) -> Vector3:
	var recoil := Vector3.ZERO
	for i in 2:
		var side := 1 if i == 0 else -1
		var arm := actor.right_arm if i == 0 else actor.left_arm
		var palm := actor.skeleton.to_global(actor.joint_position(arm[2]).lerp(actor.joint_position(arm[3]), 0.73))
		var previous := previous_palms[i]
		previous_palms[i] = palm
		if dt <= 0.0 or not target or actor.fend_target_side != side or actor.fend * side < 0.60:
			continue
		palm_sweep.global_position = previous
		palm_sweep.target_position = palm - previous
		palm_sweep.force_shapecast_update()
		for hit in palm_sweep.get_collision_count():
			if palm_sweep.get_collider(hit) != target:
				continue
			var normal := palm_sweep.get_collision_normal(hit).normalized()
			var point := palm_sweep.get_collision_point(hit)
			var effective_mass := BRACED_MASS
			var closing := maxf(0.0, -actor.last_motion.dot(normal))
			if target == pushed:
				# A held arm resists compression only while the palm still touches.
				effective_mass *= 1.0 - exp(-14.0 * dt)
				closing += actor.fend_support.length() * 12.0
			else:
				var palm_speed := -(palm - previous).dot(normal) / dt
				closing = minf(9.0, maxf(closing, palm_speed) + SHOVE_SPEED * absf(actor.fend))
			var impulse := effective_mass * closing
			if target is Dummy:
				impulse = (target as Dummy).fend_at(point, -normal, closing, effective_mass, actor)
			elif target is Bag and not (target as Bag).freeze:
				impulse = (target as Bag).push_from_carrier(point, -normal, -normal * closing, effective_mass)
			elif target is RigidBody3D and not (target as RigidBody3D).freeze:
				var rigid := target as RigidBody3D
				var surface_velocity := rigid.linear_velocity + rigid.angular_velocity.cross(point - rigid.to_global(rigid.center_of_mass))
				impulse = maxf(0.0, closing + surface_velocity.dot(normal)) / (1.0 / effective_mass + 1.0 / rigid.mass)
				rigid.apply_impulse(-normal * impulse, point - rigid.global_position)
			if impulse > 0.0:
				recoil = normal.slide(Vector3.UP) * impulse / Bag.CARRIER_MASS
				if target != pushed:
					palm_anchor = target.to_local(point)
					pushed = target
			break
	return recoil
