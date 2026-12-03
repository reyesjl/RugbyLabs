shader_type spatial;
render_mode cull_disabled;

uniform sampler2D print_texture : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 shirt : source_color = vec4(0.17, 0.175, 0.18, 1.0);

void fragment() {
	// The supplied back panels have cream lettering on red fabric.
	vec3 print_color = texture(print_texture, UV).rgb;
	float lettering = smoothstep(0.08, 0.80, print_color.g);
	ALBEDO = mix(shirt.rgb, print_color, lettering);
	ROUGHNESS = 0.94;
}
