shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float radius = 1.0;

void fragment() {
	float d = length((UV - 0.5) * 2.8);
	float aa = max(fwidth(d), 0.003);
	float band = abs(d - radius);
	float ink = 1.0 - smoothstep(0.025, 0.025 + aa, band);
	float rim = 1.0 - smoothstep(0.048, 0.048 + aa, band);
	float center = 1.0 - smoothstep(0.052, 0.052 + aa, d);
	ALBEDO = mix(vec3(0.065, 0.09, 0.075), vec3(0.98), max(ink, center));
	ALPHA = max(max(rim * 0.42, ink * 0.77), center * 0.79);
}
