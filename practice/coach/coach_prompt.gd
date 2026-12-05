extends Control

const Prompts = preload("res://ui/menus/menu_prompts.gd")

var in_range := false
var glyph: Texture2D
var bubble := StyleBoxFlat.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.bg_color = Color("#faf8f1")
	bubble.set_corner_radius_all(13)
	bubble.shadow_color = Color(0, 0, 0, 0.35)
	bubble.shadow_size = 3
	hide()

func present(camera: Camera3D, anchor: Vector3, nearby: bool, controller: bool, loose_ball := false) -> void:
	visible = not camera.is_position_behind(anchor)
	if not visible: return
	position = camera.unproject_position(anchor).round()
	var texture: Texture2D = Prompts.ENTER
	var binding := "Enter"
	if controller:
		texture = Prompts.XBOX["Left stick"] if loose_ball else Prompts.ACCEPT
		binding = "Press left stick" if loose_ball else "A"
	if nearby != in_range or texture != glyph:
		in_range = nearby
		glyph = texture
		accessibility_name = (binding + " to talk") if nearby else "Coach"
		queue_redraw()

func _draw() -> void:
	var ink := Color("#171819")
	var font := ThemeDB.fallback_font
	var width := 38.0 if not in_range else font.get_string_size("Talk", HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 50.0
	draw_colored_polygon(PackedVector2Array([Vector2(-6, -10), Vector2(6, -10), Vector2(0, -1)]), bubble.bg_color)
	draw_style_box(bubble, Rect2(-width * 0.5, -39, width, 31))
	if not in_range:
		for x: float in [-7.0, 0.0, 7.0]:
			draw_circle(Vector2(x, -23), 2.2, ink, true, -1, true)
	else:
		var baseline := -23.5 + (font.get_ascent(17) - font.get_descent(17)) * 0.5
		var left := -width * 0.5 + 6
		draw_texture_rect(glyph, Rect2(left, -38, 28, 28), false, Color.WHITE if glyph == Prompts.ACCEPT else ink)
		draw_string(font, Vector2(left + 32, baseline), "Talk", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
