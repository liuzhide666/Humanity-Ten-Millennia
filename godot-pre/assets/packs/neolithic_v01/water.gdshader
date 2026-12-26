shader_type spatial;
render_mode cull_disabled, unshaded;

uniform vec4 water_tint : source_color = vec4(0.23, 0.40, 0.43, 1.0);
uniform vec4 bank_tint : source_color = vec4(0.44, 0.58, 0.48, 1.0);
uniform float flow_time = 0.0;
uniform float motion = 1.0;
uniform bool valley_ink=true;
uniform float richness = 0.7;
uniform bool cruise_mode = false;
uniform float decade_water_level = 0.0;

void fragment() {
	// Slow braided shallows shade the depositional (inside) bank of bends.
	float across = UV.x - 0.5;
	float bend = sin((UV.y*99.0-49.0)*0.099+0.38);
	float level_shift = clamp(decade_water_level, -1.0, 1.0) * 0.06;
	float edge= smoothstep(0.13 + level_shift, 0.5, abs(across));
	float shoal=smoothstep(0.22 + level_shift, 0.47, abs(across)-across*bend*0.26+0.018*sin(UV.y*98.0));
	float current=0.54+0.46*(1.0-edge);
	float effective_motion = motion * (cruise_mode ? 0.35 : 1.0);
	float wander = sin(UV.y * 99.0 + UV.x * 18.0 - flow_time * 0.9 * effective_motion * current);
	float riffle = sin(UV.x * 78.0 + UV.y * 209.0 + wander * 0.7 - flow_time * 1.0 * effective_motion);
	float light = smoothstep(0.66, 0.97, 0.60 * riffle + 0.40 * wander) * (1.0 - edge * 0.7);
	float sand = smoothstep(0.403,0.499,abs(UV.x-0.5)+0.009*riffle);
	vec3 reflected = mix(water_tint.rgb*vec3(0.45,0.72,0.78), bank_tint.rgb, edge * 0.76);
	reflected=mix(reflected,vec3(0.18,0.38,0.33),shoal*0.72);
	reflected=mix(reflected,vec3(0.54,0.49,0.29),sand*(0.44+0.18*shoal));
	float eddy = sin(311.0*UV.y + 18.0*UV.x + 2.1*wander - flow_time*motion*1.42);
	float foam = smoothstep(0.74,0.99,eddy*0.6+riffle*0.4)*edge*(1.0-sand);
	ALBEDO = reflected + vec3(0.21,0.24,0.20)*foam + vec3(0.10, 0.15, 0.15) * light * richness;

	if (valley_ink) {
		float t=flow_time*motion;
		float z=UV.y*99.0;
		float ox=across+.052*bend+.021*sin(z*.69+sin(z*.38));
		float depth=1.0-smoothstep(.09,.5,abs(ox));
		float thread=sin(ox*140.0+sin(ox*72.0+z*1.86-t*1.25)+z*.52-t*.7);
		float streak=smoothstep(.90,.999,thread)*smoothstep(-.2,.88,eddy);
		float lip=smoothstep(.31,.46,abs(across)+.02*riffle);
		vec3 pools=mix(vec3(.29,.48,.44),vec3(.086,.25,.27),depth);
		pools=mix(pools,vec3(.52,.57,.38),shoal*.56);
		pools=mix(pools,vec3(.62,.56,.36),lip*.48);
		ALBEDO=mix(pools,reflected,.27)+vec3(.19,.21,.18)*(foam+.70*streak+.47*light);
	}
}
