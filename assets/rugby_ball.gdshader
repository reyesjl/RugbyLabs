shader_type spatial;
uniform vec4 leather : source_color = vec4(0.97, 0.94, 0.82, 1.0);
uniform vec4 panel : source_color = vec4(0.08, 0.18, 0.23, 1.0);

void fragment() {
	// The UV poles follow the long axis. Curved stripes taper towards each tip.
	float angle = TAU * UV.x;
	float band = abs(UV.y - 0.5 - 0.25 * sin(angle * 2.0));
	float seam = abs(sin(angle * 2.0)) * sin(PI * UV.y);
	float ink = max(1.0 - smoothstep(0.021,0.032,band), 1.0 - smoothstep(0.009,0.016,seam));
	ALBEDO = mix(leather.rgb, panel.rgb, ink);
	ROUGHNESS = 0.77;
}
