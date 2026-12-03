shader_type spatial;
varying vec2 pitch;
void vertex() {
	pitch = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	float stripe = step(0.5, fract(pitch.y / 5.0));
	float mark = 1.0 - smoothstep(0.008, 0.022, abs(fract(pitch.y / 5.0 + 0.5) - 0.5));
	ALBEDO = mix(mix(vec3(0.040, 0.107, 0.067), vec3(0.047, 0.12, 0.075), stripe), vec3(0.19,0.28,0.21), mark);
	ROUGHNESS = 1.0;
}
