shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Color in the miniature is presentation only, not a hydrology simulation.
uniform float visual_time = 0.0;
uniform float motion = 0.0;

void fragment() {
	float band = smoothstep(0.63, 1.0, 0.5 + 0.5 * sin(UV.y * 24.0 - visual_time * 2.6 + 1.4 * UV.x));
	ALBEDO = mix(vec3(0.155, 0.264, 0.225), vec3(0.34, 0.42, 0.30), band * 0.24 * motion);
	ROUGHNESS = 0.61;
	SPECULAR = 0.26;
}
