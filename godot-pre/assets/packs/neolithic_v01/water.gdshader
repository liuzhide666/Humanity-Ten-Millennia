shader_type spatial;
render_mode cull_disabled, unshaded;

uniform vec4 water_tint : source_color = vec4(0.23, 0.40, 0.43, 1.0);
uniform vec4 bank_tint : source_color = vec4(0.44, 0.58, 0.48, 1.0);
uniform float motion = 1.0;
uniform float richness = 0.7;

void fragment() {
	float edge = smoothstep(0.17, 0.48, abs(UV.x - 0.5));
	float wander = sin(UV.y * 99.0 + UV.x * 24.0 - TIME * 0.9 * motion);
	float riffle = sin(UV.x * 78.0 + UV.y * 209.0 + wander * 0.7 - TIME * 1.0 * motion);
	float light = smoothstep(0.66, 0.97, 0.60 * riffle + 0.40 * wander) * (1.0 - edge * 0.7);
	vec3 reflected = mix(water_tint.rgb, bank_tint.rgb, edge * 0.72);
	ALBEDO = reflected + vec3(0.10, 0.15, 0.15) * light * richness;
}
