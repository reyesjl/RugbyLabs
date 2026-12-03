shader_type spatial;

uniform float half_width = 35.0;
uniform float half_length = 50.0;
uniform float dead_ball = 60.0;
uniform vec4 grass : source_color = vec4(0.10, 0.27, 0.145, 1.0);
uniform vec4 chalk : source_color = vec4(0.94, 0.96, 0.88, 1.0);
varying vec2 pitch_position;
const float HALF_PAINT = 0.05;

void vertex() {
	pitch_position = VERTEX.xz;
}

// Pixel coverage keeps distant paint visible without raising it above the turf.
float paint_line(float distance_m, float footprint) {
	return clamp((HALF_PAINT + footprint * 0.5 - abs(distance_m)) / footprint,
		0.0, min(1.0, 2.0 * HALF_PAINT / footprint));
}

void fragment() {
	vec2 p = abs(pitch_position);
	vec2 pixel = max(fwidth(pitch_position), vec2(0.001));
	float mowing = mod(floor((pitch_position.y + half_length) / 5.0), 2.0);
	vec3 turf = grass.rgb * mix(0.91, 1.04, mowing);
	if (p.y > half_length) { turf = grass.rgb * 0.81; }
	if (p.x > half_width || p.y > dead_ball) { turf = grass.rgb * 0.65; }

	// The touch and try paint sits outside the measured field of play.
	float touch = half_width + HALF_PAINT;
	float try_line = half_length + HALF_PAINT;
	float dead_line = dead_ball + HALF_PAINT;
	float twenty_two = half_length - 22.0 + HALF_PAINT;
	float ten = 10.0 + HALF_PAINT;
	float five = half_length - 5.0;
	float side_marks = min(abs(p.x - (half_width - 5.0)), abs(p.x - (half_width - 15.0)));
	float paint = 0.0;
	if (p.x <= touch + HALF_PAINT) {
		float solid = min(min(p.y, abs(p.y - twenty_two)), min(abs(p.y - try_line), abs(p.y - dead_line)));
		paint = paint_line(solid, pixel.y);
		// Seven dashes across each 10 m line. Six across each try-line approach.
		if (min(side_marks, min(p.x, abs(p.x - 10.0))) <= 2.5) {
			paint = max(paint, paint_line(p.y - ten, pixel.y));
		}
		if (min(side_marks, abs(p.x - 5.0)) <= 2.5) {
			paint = max(paint, paint_line(p.y - five, pixel.y));
		}
	}
	if (p.y <= dead_line + HALF_PAINT) { paint = max(paint, paint_line(p.x - touch, pixel.x)); }
	// Cross halfway, the 10s and the 22s. At each end form a T pointing infield.
	float along_touch = min(min(p.y, abs(p.y - ten)), min(abs(p.y - twenty_two), abs(p.y - (five - 2.5))));
	if (along_touch <= 2.5) { paint = max(paint, paint_line(side_marks, pixel.x)); }
	if (p.y <= 0.25) { paint = max(paint, paint_line(p.x, pixel.x)); }

	// Both 10 x 3 m technical zones share one touchline, set back 2 m.
	float zone_x = -pitch_position.x - (half_width + 3.5);
	float zone_z = p.y - 15.0;
	if (abs(zone_z) <= 5.0 + HALF_PAINT) {
		paint = max(paint, paint_line(abs(zone_x) - 1.5, pixel.x));
	}
	if (abs(zone_x) <= 1.5 + HALF_PAINT) {
		paint = max(paint, paint_line(abs(zone_z) - 5.0, pixel.y));
	}
	ALBEDO = mix(turf, chalk.rgb, paint);
	ROUGHNESS = 1.0;
}
