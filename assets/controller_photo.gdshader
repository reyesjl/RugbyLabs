shader_type canvas_item;

void fragment() {
	vec4 photo = texture(TEXTURE, UV);
	float white = min(photo.r, min(photo.g, photo.b));
	COLOR = vec4(photo.rgb, 1.0 - smoothstep(0.95, 0.995, white));
}
