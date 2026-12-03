shader_type spatial;

varying vec3 local_pos;
uniform vec3 impact_point;
uniform vec3 inward;
uniform float depth = 0.0;

void vertex() {
	local_pos = VERTEX;
	vec3 metric = vec3(1.0, 0.72, 1.0);
	vec3 offset = (VERTEX - impact_point) * metric;
	float dent = depth * exp(-dot(offset, offset) / 0.037);
	vec3 gradient = (-2.0 / 0.037) * dent * offset * metric;
	// Transform the original normal by the slope of the compressed cover.
	NORMAL = normalize((1.0 + dot(inward, gradient)) * NORMAL - gradient * dot(inward, NORMAL));
	VERTEX += inward * dent;
}

void fragment() {
	float h = local_pos.y + 0.69;
	vec3 cover = vec3(0.025, 0.19, 0.28);
	float band = 1.0 - smoothstep(0.046, 0.052, abs(h - 0.57));
	cover = mix(cover, vec3(0.90, 0.50, 0.055), band);
	float seam = min(abs(h - 0.045), abs(h - 1.335));
	cover *= mix(0.48, 1.0, smoothstep(0.003, 0.009, seam));
	ALBEDO = cover;
	ROUGHNESS = 0.42;
}
