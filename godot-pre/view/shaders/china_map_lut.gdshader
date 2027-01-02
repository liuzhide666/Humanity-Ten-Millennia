shader_type canvas_item;
// V4.0 China 216-Node RG8 Province ID + Dual 1D LUT Map Shader (gl_compatibility safe).
// Strictly nearest-neighbor integer ID decode without mipmaps or linear blending.

uniform sampler2D province_id_tex : filter_nearest, repeat_disable;
uniform sampler2D dem_height_tex : filter_linear, repeat_disable;
uniform sampler2D flow_bathymetry_tex : filter_linear, repeat_disable;
uniform sampler2D lut_fill_tex : filter_nearest, repeat_disable;
uniform sampler2D lut_state_tex : filter_nearest, repeat_disable;
uniform vec2 tex_size = vec2(4096.0, 2048.0);
uniform sampler2D paper_tex : filter_linear, repeat_enable;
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
	vec2 footprint = max(fwidth(map_uv), vec2(0.000001));
	if (map_uv.x < 0.0 || map_uv.x >= 1.0 || map_uv.y < 0.0 || map_uv.y >= 1.0) {
		COLOR = vec4(color_sea * 0.72, 1.0);
	} else {
		int pid = decode_pid(map_uv);
		vec4 flow = texture(flow_bathymetry_tex, map_uv);
		float elev = texture(dem_height_tex, map_uv).r;

		if (pid == 0) {
			vec2 sea_uv = map_uv * vec2(1.9, 1.0);
			float phase = 145.0 * sea_uv.y + 1.4*sin(29.0*sea_uv.x+time_sec*0.34);
			float wave = 0.008 * sin(phase + time_sec*0.48);
			float glitter = smoothstep(0.92,1.0,sin(phase*2.4+sin(sea_uv.x*167.0)-time_sec*0.67));
			vec3 sea = mix(vec3(0.29,0.51,0.52),vec3(0.10,0.26,0.31),smoothstep(0.73,1.0,map_uv.x));
			if(detail>0){
				// Shallow water, anchored to the same shore as picking.
				vec2 d=footprint*4.0;
				bool coast=decode_pid(map_uv-vec2(d.x,0.0))>0 || decode_pid(map_uv+vec2(0.0,d.y))>0 || decode_pid(map_uv-vec2(0.0,d.y))>0 || decode_pid(map_uv+vec2(d.x,0.0))>0;
				sea=mix(sea,vec3(0.63,0.78,0.68),coast?0.40:0.0);
			}
			COLOR=vec4(sea+wave+glitter*0.018,1.0);
		} else {
			float lut_u = (float(pid % 256) + 0.5) / 256.0;
			float lut_v = (float(pid / 256) + 0.5) / 16.0;
			vec4 fill_col = texture(lut_fill_tex, vec2(lut_u, lut_v));
			vec4 state_col = texture(lut_state_tex, vec2(lut_u, lut_v));

			// Relief and parchment are independent of the categorical ID raster.
			vec2 dx = vec2(max(1.0 / tex_size.x,footprint.x*0.62), 0.0);
			vec2 dy = vec2(0.0,max(1.0 / tex_size.y,footprint.y*0.62));
			float shade = 0.98;
			if (detail > 0) {
				float hx = texture(dem_height_tex, map_uv + 1.8*dx).r - texture(dem_height_tex, map_uv - 1.8*dx).r;
				float hy = texture(dem_height_tex, map_uv + 1.8*dy).r - texture(dem_height_tex, map_uv - 1.8*dy).r;
				float grain = texture(paper_tex,map_uv*vec2(3.0,1.5)).r;
				shade = clamp(0.97-hx*4.6-hy*3.8 + (grain-0.38)*0.16,0.68,1.14);
				if(detail==2){
					float contour = abs(fract(elev * 19.0) - 0.5);
					shade *= 0.945+0.055*smoothstep(0.0,0.10,contour);
				}
			}
			// Subtle seasonal wash (GLSL ES 3.0 safe edge0 < edge1)
			float north_frost = (1.0 - smoothstep(0.15, 0.62, map_uv.y)) * season_tint * 0.24;
			vec3 base = mix(vec3(0.659, 0.529, 0.353), fill_col.rgb, clamp(0.55 + lens_mix * 0.45, 0.0, 1.0));
			base *= shade;
			base = mix(base, vec3(0.84, 0.87, 0.89), north_frost);
			base = mix(base, vec3(0.76, 0.72, 0.65), elev * 0.08);

			// Preserve the broad floodplain, add a narrower meandering channel.
			float river = flow.b + 0.018*sin(219.0*map_uv.x+36.0*map_uv.y) + 0.008*sin(391.0*map_uv.x);
			base = mix(base, vec3(0.82,0.74,0.51), 0.12*flow.a);
			float spring=smoothstep(0.245,0.345,map_uv.x);
			base = mix(base,vec3(0.25,0.48,0.49),0.32*spring*smoothstep(0.27,0.69,river));
			base=mix(base,vec3(0.43,0.70,0.74),0.80*spring*smoothstep(0.67,0.729,river));

			// Sample a screen-pixel footprint instead of dropping borders under minification.
			int pr = decode_pid(map_uv + dx);
			int pu = decode_pid(map_uv - dy);
			int pl = detail > 0 ? decode_pid(map_uv - dx) : pid;
			int pd = detail > 0 ? decode_pid(map_uv + dy) : pid;
			float edge = (pr!=pid || pu!=pid || pl!=pid || pd!=pid) ? 1.0:0.0;
			bool shore = pr==0 || pu==0 || pl==0 || pd==0;
			base = mix(base, shore ? vec3(0.91,0.83,0.61) : color_ink, edge*(shore ? 0.9:0.49));
			if(state_col.r>0.5 && edge>0.0){base=color_gold;}
			// State highlights: R=selected, G=hovered, B=crisis alert
			base = mix(base, color_gold, state_col.r * 0.23);
			base = mix(base, vec3(0.95, 0.90, 0.78), state_col.g * 0.25);
			base = mix(base, color_cinnabar, state_col.b * 0.45);

			COLOR = vec4(base, 1.0);
		}
	}
}
