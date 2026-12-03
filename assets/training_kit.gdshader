shader_type spatial;
render_mode cull_disabled;

uniform sampler2D fabric_shading : source_color, filter_linear_mipmap;
uniform vec4 jersey : source_color = vec4(0.035, 0.45, 0.59, 1.0);
uniform vec4 trim : source_color = vec4(0.88, 0.94, 0.88, 1.0);

void fragment() {
	// UV2 follows the shirt's rest-pose dimensions as the skeleton moves.
	float chest = UV2.y - (1.32 + 0.13 * min(abs(UV2.x), 0.25));
	float stripe = 1.0 - smoothstep(0.008, 0.011, abs(chest));
	float fabric = texture(fabric_shading, UV).r;
	ALBEDO = mix(jersey.rgb, trim.rgb, stripe) * mix(0.60, 1.0, fabric);
	ROUGHNESS = 0.9;
}
