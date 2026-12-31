shader_type canvas_item;
// 5-Pass Relative-Offset R8G8 Jump Flood Algorithm (JFA) Border Shader.
// Encodes signed (dx, dy) + 128 bias in R8G8 to eliminate 8px staircasing on gl_compatibility.

uniform sampler2D prev_jfa_tex : filter_nearest, repeat_disable;
uniform vec2 inv_resolution = vec2(0.0009765625, 0.001953125);
uniform float step_px = 16.0;
uniform bool is_final_composite = false;
uniform vec3 frontier_ink = vec3(0.118, 0.102, 0.086);
uniform vec3 frontier_gold = vec3(0.906, 0.749, 0.451);
uniform float band_px = 18.0;

vec2 decode_offset(vec2 encoded) {
	return encoded * 255.0 - vec2(128.0);
}

vec2 encode_offset(vec2 ofs) {
	return clamp((ofs + vec2(128.0)) / 255.0, vec2(0.0), vec2(1.0));
}

void fragment() {
	vec2 best_ofs = decode_offset(texture(prev_jfa_tex, UV).rg);
	float best_d2 = dot(best_ofs, best_ofs);
	if (is_final_composite) {
		float dist = sqrt(best_d2);
		float edge_ink = 1.0 - smoothstep(0.5, 2.2, dist);
		float glow = (1.0 - smoothstep(2.0, band_px, dist)) * 0.28;
		vec3 col = mix(frontier_gold, frontier_ink, edge_ink);
		COLOR = vec4(col, clamp(edge_ink * 0.85 + glow, 0.0, 1.0));
	} else {
		for (int oy = -1; oy <= 1; oy++) {
			for (int ox = -1; ox <= 1; ox++) {
				if (ox == 0 && oy == 0) {
					continue;
				}
				vec2 delta = vec2(float(ox), float(oy)) * step_px;
				vec2 s_uv = UV + delta * inv_resolution;
				if (s_uv.x < 0.0 || s_uv.x > 1.0 || s_uv.y < 0.0 || s_uv.y > 1.0) {
					continue;
				}
				vec2 cand = decode_offset(texture(prev_jfa_tex, s_uv).rg) + delta;
				float d2 = dot(cand, cand);
				if (d2 < best_d2) {
					best_d2 = d2;
					best_ofs = cand;
				}
			}
		}
		COLOR = vec4(encode_offset(best_ofs), 0.0, 1.0);
	}
}
