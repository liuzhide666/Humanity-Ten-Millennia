shader_type canvas_item;
// Only the ID raster decides picking and realm boundaries. The painted plate
// is a visual proxy. Never interpolate an ID or perturb its UV with noise.
uniform sampler2D province_id_tex : filter_nearest, repeat_disable;
uniform sampler2D relief_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D lut_fill_tex : filter_nearest, repeat_disable;
uniform sampler2D lut_state_tex : filter_nearest, repeat_disable;
uniform vec2 tex_size = vec2(4096.0, 2048.0);
uniform sampler2D paper_tex : filter_linear_mipmap, repeat_enable;
uniform float lens_mix = 0.3;
uniform float season_tint = 0.0;
uniform int detail = 1;
uniform float time_sec = 0.0;
uniform float zoom_scale = 1.0;
uniform vec2 pan_uv = vec2(0.0);
uniform vec3 gold = vec3(1.0,0.81,0.43);

int decode_pid(vec2 uv) {
	ivec2 px = clamp(ivec2(floor(uv * tex_size)), ivec2(0), ivec2(tex_size)-ivec2(1));
	vec2 c=texelFetch(province_id_tex,px,0).rg*255.0;
	return int(round(c.r))+256*int(round(c.g));
}

vec4 district(int id) {
	return texelFetch(lut_fill_tex,ivec2(id%256,id/256),0);
}

void fragment(){
	vec2 p=(UV-vec2(.5))/zoom_scale+vec2(.5)-pan_uv;
	vec2 step_uv=max(fwidth(p)*.72,1.0/tex_size);
	vec3 raw=texture(relief_tex,p).rgb;
	float weave=texture(paper_tex,p*vec2(28.0,14.0)).g-.39;
	int pid=decode_pid(p);
	vec3 ink=vec3(.105,.16,.15);
	if(min(p.x,p.y)<0.0 || max(p.x,p.y)>=1.0){
		COLOR=vec4(ink+weave*.07,1.0);
	}else if(pid==0){
		float ripples=sin(628.0*p.y+sin(140.0*p.x+time_sec*.31)*2.5+time_sec*.85);
		float sun=smoothstep(.91,1.0,ripples)*smoothstep(.18,.95,sin(481.0*p.x+41.0*p.y+time_sec*.4));
		COLOR=vec4(raw+sun*.058+ripples*.009,1.0);
	}else{
		vec4 tint=district(pid);
		vec4 state=texelFetch(lut_state_tex,ivec2(pid%256,pid/256),0);
		float near_view=smoothstep(1.15,4.6,zoom_scale);
		float value=dot(raw,vec3(.26,.62,.12));
		float water=smoothstep(.021,.104,raw.b-raw.r)*smoothstep(.02,.11,raw.g-raw.r);
		float frost=(1.0-smoothstep(.08,.68,p.y))*season_tint;
		vec3 paint=mix(raw,vec3(.82,.84,.82)*(.7+value*.6),frost*.50);
		paint=mix(paint,paint*vec3(1.13,.98,.79),season_tint*.28);
		if(detail>0){paint+=weave*(.035+near_view*.12);}
		float density=(lens_mix>.5)?lens_mix:lens_mix*(1.0-.72*near_view);
		vec3 base=mix(paint,tint.rgb*(.57+value*.91),density*(1.0-.87*water));
		base+=water*.04*sin(466.0*p.x+173.0*p.y-time_sec*1.65);
		vec2 dx=vec2(step_uv.x,0.);
		vec2 dy=vec2(0.,step_uv.y);
		int a=decode_pid(p-dx);
		int b=decode_pid(p+dx);
		int c=decode_pid(p-dy);
		int d=decode_pid(p+dy);
		bool line=(a!=pid || b!=pid || c!=pid || d!=pid);
		bool coast=(a==0 || b==0 || c==0 || d==0);
		if(lens_mix>0.0 && line){
			bool outer=(district(a).a!=tint.a || district(b).a!=tint.a || district(c).a!=tint.a || district(d).a!=tint.a);
			float strength=outer?.79:(lens_mix>.50?.35:.12+.17*near_view);
			base=mix(base,ink,strength);
		}
		if(coast){base=mix(base,vec3(.96,.87,.65),.77);}
		if(state.r>.5 || state.g>.5){
			base=mix(base,gold,state.r>.5?.095:.17);
			if(line){base=state.r>.5?gold:vec3(1.,.98,.84);}
		}
		COLOR=vec4(base,1.);
	}
}
