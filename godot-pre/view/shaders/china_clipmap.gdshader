shader_type spatial;
// V4.0 7-Ring Terrain Clipmap Shader (mineral matte stone/water wash, zero hint_depth_texture).

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D dem_tex : filter_linear, repeat_disable;
uniform sampler2D flow_tex : filter_linear, repeat_disable;
uniform float height_scale = 28.0;
uniform float world_span_x = 400.0;
uniform float world_span_z = 200.0;
uniform float season_phase : hint_range(0.0, 1.0) = 0.0;
uniform vec3 col_plain = vec3(0.66, 0.53, 0.35);
uniform vec3 col_highland = vec3(0.32, 0.40, 0.38);
uniform vec3 col_snow = vec3(0.86, 0.87, 0.84);
uniform vec3 col_river = vec3(0.29, 0.49, 0.51);

varying float v_elev;
varying vec2 v_uv_map;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 map_uv = clamp(vec2(world_pos.x / world_span_x + 0.5, world_pos.z / world_span_z + 0.5), vec2(0.0), vec2(1.0));
	float h = texture(dem_tex, map_uv).r;
	float eps_x = 1.0 / 512.0;
	float eps_z = 1.0 / 256.0;
	float hx_p = texture(dem_tex, clamp(map_uv + vec2(eps_x, 0.0), vec2(0.0), vec2(1.0))).r;
	float hx_n = texture(dem_tex, clamp(map_uv - vec2(eps_x, 0.0), vec2(0.0), vec2(1.0))).r;
	float hz_p = texture(dem_tex, clamp(map_uv + vec2(0.0, eps_z), vec2(0.0), vec2(1.0))).r;
	float hz_n = texture(dem_tex, clamp(map_uv - vec2(0.0, eps_z), vec2(0.0), vec2(1.0))).r;
	float dx = (hx_p - hx_n) * height_scale;
	float dz = (hz_p - hz_n) * height_scale;
	float step_x = 2.0 * eps_x * world_span_x;
	float step_z = 2.0 * eps_z * world_span_z;
	NORMAL = normalize(vec3(-dx * step_z, step_x * step_z, -dz * step_x));
	VERTEX.y += h * height_scale;
	v_elev = h;
	v_uv_map = map_uv;
}

void fragment() {
	vec4 fl = texture(flow_tex, v_uv_map);
	float slope = 1.0 - clamp(NORMAL.y, 0.0, 1.0);
	vec3 base = mix(col_plain, col_highland, smoothstep(0.18, 0.62, v_elev + slope * 0.45));
	float snow_mask = smoothstep(0.68 - season_phase * 0.16, 0.85 - season_phase * 0.10, v_elev);
	base = mix(base, col_snow, snow_mask);
	float water = smoothstep(0.30, 0.72, fl.b);
	base = mix(base, col_river, water * 0.85);
	ALBEDO = base;
	// Strictly matte mineral roughness band [0.72, 0.96]
	ROUGHNESS = mix(0.90, 0.74, water);
	METALLIC = 0.0;
	SPECULAR = mix(0.08, 0.25, water);
}
