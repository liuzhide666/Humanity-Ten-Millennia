shader_type spatial;
render_mode cull_disabled;
uniform sampler2D rocks : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D silt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D meadow : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D forest : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bank : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 season : source_color = vec4(1.0);
uniform bool valley_ink=true;
uniform float close_view=0.0;
uniform bool cruise_mode=false;
uniform float decade_aridity=0.0;
uniform float soil_salinity=0.0;
varying vec3 land;
varying float grade;
void vertex() {
    land = VERTEX;
    grade = 1.0 - NORMAL.y;
}
void fragment() {
    vec2 p = land.xz;
    // Rotate the close texture grain independently of the continental pattern.
    vec2 cross_angle = mat2(vec2(0.8,0.6),vec2(-0.6,0.8))*p;
    vec3 soil_grain = texture(bank, cross_angle*0.35).rgb;
    vec3 grass = mix(texture(meadow, p * 0.028).rgb, texture(meadow,cross_angle*0.19).rgb,0.32*close_view);
    vec3 leaf = texture(forest, p * 0.118).rgb;
    vec3 mud = texture(bank, p * 0.069).rgb;
    float channel = 8.5*sin(p.y*0.099+0.38)+0.12*p.y+1.5;
    float width = 2.4+1.1*smoothstep(3.0,46.0,p.y)+0.4*sin(p.y*0.33+0.4);
    float riparian = (1.0-smoothstep(1.0,4.8,abs(p.x-channel)-width))*(1.0-smoothstep(0.25,2.1,land.y));
    float steep = smoothstep(0.09,0.46,grade);
    float shadow = smoothstep(0.14,0.48,grass.g + leaf.g*0.15);
    vec3 surface=mix(grass, leaf, 0.24 + shadow*0.22);
    surface=mix(surface,mud,clamp(steep*0.68+0.83*riparian,0.0,1.0));
    float detail = dot(surface,vec3(0.24,0.65,0.11));
    vec3 color = COLOR.rgb * clamp(0.58 + 2.3*detail,0.46,1.44);
    color=mix(color,vec3(0.49,0.45,0.37)*(0.50+detail),steep*0.64);
    color=mix(color,vec3(0.55,0.49,0.30),riparian*0.57);
	vec3 stone = texture(rocks,p * 0.041).rgb;
	vec3 earth = texture(silt,p * 0.095).rgb;
	color = mix(color*vec3(0.83,0.94,1.05),grass*vec3(0.75,1.1,0.95),0.23);
	color = mix(color,earth*vec3(0.91,0.84,0.72),riparian*0.44);
	color = mix(color,stone*vec3(0.9,0.93,0.95),max(steep,smoothstep(3.0,10.0,land.y))*0.78);
    float bed_distance=abs(p.x-channel)-width;
    float bank_damp=(1.0-smoothstep(1.1,3.6,bed_distance))*(1.0-smoothstep(-0.5,1.9,land.y));
    float splay=1.0-smoothstep(4.0,14.0,length((p-vec2(-28.0,26.0))*vec2(0.78,1.32)));
    float fan=0.5+0.5*sin(18.0*atan(p.y-26.0,p.x+42.001)+5.0*soil_grain.g);
    float marsh=(1.0-smoothstep(3.0,13.0,length((p-vec2(18.0,21.0))*vec2(1.12,0.77))))*smoothstep(0.05,0.39,leaf.g);
    color=mix(color,color*vec3(1.25,1.08,0.80),splay*(0.42+0.44*fan));
    color=mix(color,color*vec3(0.55,0.91,0.95),marsh);
    color=mix(color,soil_grain*vec3(0.84,0.96,0.82),bank_damp*0.33);
    float grit=dot(soil_grain,vec3(0.32,0.5,0.18));
    float relief=close_view*0.52*(1.0-bank_damp*0.5);
    NORMAL=normalize(NORMAL + vec3(-dFdx(grit),-dFdy(grit),0.0)*relief);
    vec3 effective_season = cruise_mode ? vec3(1.03, 0.99, 0.91) : season.rgb;
    float aridity = clamp(decade_aridity, 0.0, 1.0);
    float salt = clamp(soil_salinity, 0.0, 1.0);
    ALBEDO = mix(color,color*vec3(0.62,0.72,0.81),riparian) * effective_season;
    // Mineral wash. Light grazes the ridges, a cooler inner bank remains dark.
    if (valley_ink) {
        float gleam=dot(color,vec3(.26,.64,.10));
        float ledge=smoothstep(3.7,12.0,land.y+grit*2.9);
        float bank_strip=1.0-smoothstep(.12,1.65,abs(land.y+.6)+grit*.36);
        float foothill=smoothstep(.035,.26,grade);
        float strata=sin(4.1*land.y+3.2*soil_grain.g+dot(p,vec2(.41,.16)));
        float slate=clamp(ledge*.56+foothill*.4,.0,.94);
        vec3 chalk=mix(vec3(.27,.31,.30),vec3(.59,.59,.49),gleam);
        vec3 base=mix(color,vec3(gleam),.17)*vec3(.91,.94,1.02);
        base=mix(base,base*.38+chalk*(.55+.055*strata),slate);
        base=mix(base,vec3(.35,.39,.24)*(.82+soil_grain.r),bank_damp*.31);
        base=mix(base,vec3(.60,.51,.32)*(.87+earth.g),bank_strip*.55);
        float patches=smoothstep(.09,.44,grass.g+leaf.r*.24);
        base*=1.0+.23*(patches-.47)*(1.0-slate);
        float cut=abs(fract((land.y+.15*grit)*.5)-.5);
        float pen=1.0-smoothstep(.0,.038+fwidth(cut),cut);
        base*=1.0-.145*pen*foothill*(1.0-close_view);
        ALBEDO=base*effective_season;
    }
    ALBEDO = mix(ALBEDO, ALBEDO * vec3(1.12, 0.96, 0.74), aridity * 0.45);
    float alkali_mask = smoothstep(0.35, 0.75, soil_grain.r + 0.35 * sin(p.x * 0.25 + p.y * 0.19)) * (1.0 - steep);
    ALBEDO = mix(ALBEDO, vec3(0.76, 0.74, 0.66), salt * alkali_mask * 0.55);
    ROUGHNESS = clamp(0.91-0.24*riparian-0.16*bank_damp-0.18*marsh+grit*0.1+salt*0.08,0.3,1.0);
}
