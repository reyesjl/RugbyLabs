shader_type spatial;
render_mode cull_disabled;

uniform sampler2D kit_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 shirt_tint : source_color = vec4(0.17, 0.175, 0.18, 1.0);
uniform bool jersey_back = false;

void fragment() {
	// The separate back panel has its own full-square UVs. Sample plain shirt
	// fabric below the neckline so the practice strip has an unnumbered back.
	vec2 uv = jersey_back ? vec2(0.02, 0.66) + UV * vec2(0.96, 0.33) : UV;
	vec3 cloth = texture(kit_atlas, uv).rgb;
	// In kit0 the shorts occupy the second quarter, between socks and shirt.
	bool shorts = !jersey_back && uv.y >= 0.25 && uv.y < 0.5;
	ALBEDO = shorts ? cloth : cloth * shirt_tint.rgb;
	ROUGHNESS = 0.94;
}
