extends MeshInstance3D

const Ball = preload("res://gameplay/ball/rugby_ball.gd")
# The centre height at first turf contact varies with the rotating oval.
const CONTACT_HEIGHT := Ball.ROLL_RADIUS
var display := ShaderMaterial.new()
var segment_time := 0.0
var previous_vy := 0.0
var animate := true

static func time_to_turf(origin: Vector3, travel: Vector3, gravity: float) -> float:
	# Semi-implicit integration advances velocity before position each physics tick.
	var vy := travel.y - 0.5 * gravity / Engine.physics_ticks_per_second
	return maxf(0.0, (vy + sqrt(vy*vy + 2.0*gravity*maxf(0.0, origin.y-CONTACT_HEIGHT))) / gravity)

func _ready() -> void:
	var patch := PlaneMesh.new()
	patch.size = Vector2(2.8, 2.8)
	display.shader = preload("res://assets/landing_marker.gdshader")
	patch.material = display
	mesh = patch
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()

func track(ball: Ball, gravity: float) -> void:
	var travel := ball.linear_velocity
	var origin := ball.global_position
	var remaining := time_to_turf(origin, travel, gravity)
	# Suppress contact chatter and tiny grass-level hops once the ball is rolling.
	var airborne := not ball.landed or origin.y > 0.22 or travel.y > 1.4
	if not airborne or remaining < 0.012 or origin.y < 0.0:
		hide()
	else:
		if not visible or travel.y > previous_vy + 1.0:
			segment_time = remaining
		var fraction := clampf(remaining / maxf(segment_time, 0.01), 0.0, 1.0)
		var largest := lerpf(0.54, 1.25, smoothstep(0.18, 1.8, segment_time))
		display.set_shader_parameter("radius", lerpf(0.16, largest, fraction) if animate else 0.48)
		var target := origin + travel * remaining
		global_position = Vector3(target.x, 0.022, target.z)
		show()
	previous_vy = travel.y

func mark_grubber(target: Vector3) -> void:
	global_position = Vector3(target.x, 0.022, target.z)
	display.set_shader_parameter("radius", 0.48)
	show()

func track_grubber(ball: Ball, elapsed: float, dt: float, gravity: float) -> void:
	var horizontal := ball.linear_velocity.slide(Vector3.UP)
	if ball.landed and horizontal.length() < 0.65 and ball.position.y < 0.22:
		hide()
		return
	if not ball.landed:
		return
	# Settle onto the observed rollout as the early, irregular skips subside.
	# For exponential rolling drag the remaining distance is speed / drag.
	var remaining := time_to_turf(ball.position, ball.linear_velocity, gravity) + 1.0 / ball.roll_drag()
	var estimate := ball.position + horizontal * remaining
	var response := smoothstep(0.15, 1.15, elapsed) * (1.0 - exp(-6.0 * dt))
	mark_grubber(global_position.lerp(estimate, response))
