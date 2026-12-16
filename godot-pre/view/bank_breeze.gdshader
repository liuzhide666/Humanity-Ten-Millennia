shader_type spatial;
render_mode cull_disabled;
uniform vec4 natural_tint:source_color=vec4(1.0);
uniform vec4 tint:source_color=vec4(1.0);
uniform float breeze_clock=0.0;
uniform float flex=0.04;
void vertex(){
    float phase=dot(MODEL_MATRIX[3].xz,vec2(0.43,0.19));
    float wave=sin(breeze_clock*1.56+phase)+0.33*sin(phase*1.31+breeze_clock*2.27);
    VERTEX.x+=max(VERTEX.y,0.)*flex*wave;
}
void fragment(){
    ALBEDO=natural_tint.rgb*tint.rgb;
    ROUGHNESS=0.86;
}
