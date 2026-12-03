shader_type spatial;
render_mode cull_disabled;

uniform sampler2D skin_texture : source_color, filter_linear_mipmap;
uniform vec4 sock : source_color = vec4(0.172, 0.556, 0.634, 1.0);

void fragment() {
	float height = UV2.y;
	float cuff = 1.0 - smoothstep(0.004, 0.006, abs(height - 0.454));
	vec3 knit = mix(sock.rgb, vec3(0.78, 0.86, 0.78), cuff);
	ALBEDO = mix(knit, texture(skin_texture, UV).rgb, smoothstep(0.469, 0.471, height));
	ROUGHNESS = 0.85;
}
