shader_type spatial;
render_mode cull_disabled;
uniform sampler2D rocks : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D silt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D meadow : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D forest : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bank : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 season : source_color = vec4(1.0);
varying vec3 land;
varying float grade;
void vertex() {
    land = VERTEX;
    grade = 1.0 - NORMAL.y;
}
void fragment() {
    vec2 p = land.xz;
    vec3 grass = texture(meadow, p * 0.028).rgb;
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
    ALBEDO = mix(color,color*vec3(0.55,0.65,0.68),riparian) * season.rgb;
    ROUGHNESS=0.96-0.44*riparian;
}
