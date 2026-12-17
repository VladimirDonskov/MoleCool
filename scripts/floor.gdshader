shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 line_color : source_color = vec4(0.42, 0.5, 0.56, 1.0);
uniform vec4 accent_color : source_color = vec4(0.31, 0.75, 0.68, 1.0);
uniform float cell = 1.0;
uniform float pulse = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid(vec2 p) {
	vec2 w = fwidth(p);
	vec2 g = abs(fract(p - 0.5) - 0.5) / w;
	float line = 1.0 - min(min(g.x, g.y), 1.0);
	return line * (1.0 - smoothstep(0.12, 0.5, max(w.x, w.y)));
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float fade = smoothstep(0.7, 0.0, r);
	float l1 = grid(wpos.xz / cell);
	float l2 = grid(wpos.xz / (cell * 5.0));
	vec3 col = line_color.rgb * (l1 * 0.035 + l2 * 0.09) * fade;
	col += accent_color.rgb * pulse * fade * (l1 * 0.35 + l2 * 0.5);
	ALBEDO = col;
}
