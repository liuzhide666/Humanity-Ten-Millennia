shader_type canvas_item;
// V4.0 Dual-Scale Ink-Wash Mist Transition (macro China map <-> origin-reset 3D wharf diorama).

uniform float mist_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 ink_mist_color = vec3(0.918, 0.878, 0.784);
uniform vec3 ink_dark_color = vec3(0.086, 0.145, 0.149);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	float n = noise2(UV * 6.0) * 0.65 + noise2(UV * 14.0) * 0.35;
	float edge = smoothstep(0.0, 0.6, mist_amount * 1.4 - n * 0.45);
	float rim = smoothstep(0.18, 0.45, edge) * (1.0 - smoothstep(0.55, 0.92, edge));
	vec3 col = mix(ink_mist_color, ink_dark_color, rim * 0.35);
	COLOR = vec4(col, clamp(edge * mist_amount, 0.0, 0.96));
}
