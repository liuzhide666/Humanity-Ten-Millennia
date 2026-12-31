shader_type canvas_item;
// V4.0 China 216-Node RG8 Province ID + Dual 1D LUT Map Shader (gl_compatibility safe).
// Strictly nearest-neighbor integer ID decode without mipmaps or linear blending.

uniform sampler2D province_id_tex : filter_nearest, repeat_disable;
uniform sampler2D dem_height_tex : filter_linear, repeat_disable;
uniform sampler2D flow_bathymetry_tex : filter_linear, repeat_disable;
uniform sampler2D lut_fill_tex : filter_nearest, repeat_disable;
uniform sampler2D lut_state_tex : filter_nearest, repeat_disable;
uniform vec2 tex_size = vec2(4096.0, 2048.0);
uniform float lens_mix : hint_range(0.0, 1.0) = 0.0;
uniform float season_tint : hint_range(0.0, 1.0) = 0.0;
uniform int detail = 1;
uniform float time_sec = 0.0;
uniform float zoom_scale = 1.0;
uniform vec2 pan_uv = vec2(0.0, 0.0);
uniform vec3 color_sea = vec3(0.20, 0.36, 0.39);
uniform vec3 color_ink = vec3(0.118, 0.102, 0.086);
uniform vec3 color_gold = vec3(0.906, 0.749, 0.451);
uniform vec3 color_cinnabar = vec3(0.761, 0.286, 0.220);

int decode_pid(vec2 uv) {
	ivec2 px = clamp(ivec2(floor(uv * tex_size)), ivec2(0), ivec2(tex_size) - ivec2(1));
	vec4 c = texelFetch(province_id_tex, px, 0);
	int r = int(round(c.r * 255.0));
	int g = int(round(c.g * 255.0));
	return r + g * 256;
}

void fragment() {
	vec2 map_uv = (UV - vec2(0.5)) / max(zoom_scale, 0.1) + vec2(0.5) - pan_uv;
	if (map_uv.x < 0.0 || map_uv.x >= 1.0 || map_uv.y < 0.0 || map_uv.y >= 1.0) {
		COLOR = vec4(color_sea * 0.72, 1.0);
	} else {
		int pid = decode_pid(map_uv);
		vec4 flow = texture(flow_bathymetry_tex, map_uv);
		float elev = texture(dem_height_tex, map_uv).r;

		if (pid == 0) {
			float wave = sin(map_uv.x * 160.0 + time_sec * 0.8 + flow.r * 6.28) * 0.02;
			vec3 sea = mix(color_sea * 1.15, color_sea * 0.72, flow.b);
			COLOR = vec4(sea + vec3(wave), 1.0);
		} else {
			float lut_u = (float(pid % 256) + 0.5) / 256.0;
			float lut_v = (float(pid / 256) + 0.5) / 16.0;
			vec4 fill_col = texture(lut_fill_tex, vec2(lut_u, lut_v));
			vec4 state_col = texture(lut_state_tex, vec2(lut_u, lut_v));

			// Hillshade relief modulation (mineral matte stone/water wash aesthetic)
			vec2 dx = vec2(1.0 / tex_size.x, 0.0);
			vec2 dy = vec2(0.0, 1.0 / tex_size.y);
			float shade = 0.92;
			if (detail > 0) {
			float h_x = texture(dem_height_tex, map_uv + dx).r - texture(dem_height_tex, map_uv - dx).r;
			float h_y = texture(dem_height_tex, map_uv + dy).r - texture(dem_height_tex, map_uv - dy).r;
			shade = clamp(0.88 + (-h_x * 9.0 + -h_y * 6.0), 0.58, 1.12);

			if (detail == 2) {
				float contour = abs(fract(elev * 24.0) - 0.5);
				shade *= 0.92 + 0.08 * smoothstep(0.0, 0.09, contour);
			}
			}
			// Subtle seasonal wash (GLSL ES 3.0 safe edge0 < edge1)
			float north_frost = (1.0 - smoothstep(0.15, 0.62, map_uv.y)) * season_tint * 0.24;
			vec3 base = mix(vec3(0.659, 0.529, 0.353), fill_col.rgb, clamp(0.55 + lens_mix * 0.45, 0.0, 1.0));
			base *= shade;
			base = mix(base, vec3(0.84, 0.87, 0.89), north_frost);
			base = mix(base, vec3(0.76, 0.72, 0.65), elev * 0.08);

			// River floodplain & active river channel highlight
			float river_line = smoothstep(0.32, 0.78, flow.b);
			base = mix(base, vec3(0.32, 0.51, 0.53), river_line * 0.75);
			base = mix(base, vec3(0.73, 0.59, 0.40), flow.a * 0.18);

			// 4-neighbor exact hairline border inside fragment shader
			int p_r = decode_pid(map_uv + dx);
			int p_l = detail > 0 ? decode_pid(map_uv - dx) : pid;
			int p_u = decode_pid(map_uv - dy);
			int p_d = detail > 0 ? decode_pid(map_uv + dy) : pid;
			float is_edge = (p_r != pid || p_l != pid || p_u != pid || p_d != pid) ? 1.0 : 0.0;
			base = mix(base, color_ink, is_edge * 0.65);

			// State highlights: R=selected, G=hovered, B=crisis alert
			base = mix(base, color_gold, state_col.r * 0.42);
			base = mix(base, vec3(0.95, 0.90, 0.78), state_col.g * 0.25);
			base = mix(base, color_cinnabar, state_col.b * 0.45);

			COLOR = vec4(base, 1.0);
		}
	}
}
