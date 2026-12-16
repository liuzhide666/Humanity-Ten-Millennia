shader_type spatial;
render_mode cull_disabled, unshaded;

uniform vec4 water_tint : source_color = vec4(0.23, 0.40, 0.43, 1.0);
uniform vec4 bank_tint : source_color = vec4(0.44, 0.58, 0.48, 1.0);
uniform float flow_time = 0.0;
uniform float motion = 1.0;
uniform float richness = 0.7;

void fragment() {
	float edge = smoothstep(0.17, 0.48, abs(UV.x - 0.5));
	float wander = sin(UV.y * 99.0 + UV.x * 24.0 - flow_time * 0.9 * motion);
	float riffle = sin(UV.x * 78.0 + UV.y * 209.0 + wander * 0.7 - flow_time * 1.0 * motion);
	float light = smoothstep(0.66, 0.97, 0.60 * riffle + 0.40 * wander) * (1.0 - edge * 0.7);
	float sand = smoothstep(0.403,0.499,abs(UV.x-0.5)+0.009*riffle);
	vec3 reflected = mix(water_tint.rgb*vec3(0.45,0.72,0.78), bank_tint.rgb, edge * 0.76);
	reflected=mix(reflected,vec3(0.62,0.63,0.46),sand*0.64);
	float eddy = sin(311.0*UV.y + 18.0*UV.x + 2.1*wander - flow_time*motion*1.42);
	float foam = smoothstep(0.74,0.99,eddy*0.6+riffle*0.4)*edge*(1.0-sand);
	ALBEDO = reflected + vec3(0.21,0.24,0.20)*foam + vec3(0.10, 0.15, 0.15) * light * richness;
}
