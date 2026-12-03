shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2DArray current_sheet : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray next_sheet : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float slide : hint_range(0.0, 1.0) = 0.0;

varying flat float row;
varying vec2 board_uv;

void vertex() {
	// Each rectangular board has its own four vertices, inset within one atlas row.
	row = floor(UV.y * 3.0);
	board_uv.y = round(fract(UV.y * 3.0));
	// The 6:1 board is twice as wide as the logo. Extend the background at the ends.
	board_uv.x = (UV.x - 0.5) * 2.0 + 0.5;
}

void fragment() {
	float y = board_uv.y + slide;
	// Use continuous board gradients even at the moving edge between adverts.
	vec2 dx = dFdx(board_uv);
	vec2 dy = dFdy(board_uv);
	vec3 ink;
	if (slide == 0.0 || y < 1.0) {
		ink = textureGrad(current_sheet, vec3(board_uv.x, y, row), dx, dy).rgb;
	} else {
		ink = textureGrad(next_sheet, vec3(board_uv.x, y - 1.0, row), dx, dy).rgb;
	}
	ALBEDO = ink * COLOR.rgb;
}
