extends RefCounted

enum Layer { GROUND = 1, BAG = 2, CONE = 4, POLE = 8, BALL = 16, FOOT = 32, TORSO = 64, POST_PAD = 128, PALM = 256, PIN = 512, DUMMY = 1024 }

static func collider(body: CollisionObject3D, shape: Shape3D, at := Vector3.ZERO) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = at
	body.add_child(collision)

static func material(friction: float, bounce: float) -> PhysicsMaterial:
	var surface := PhysicsMaterial.new()
	surface.friction = friction
	surface.bounce = bounce
	return surface

static func mesh_piece(body: Node3D, mesh: Mesh, at := Vector3.ZERO) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = at
	body.add_child(visual)
	return visual
