shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float exposure=1.;
void fragment(){
 vec2 p=UV-.5;
 float r=dot(p,p);
 vec2 uv=.5+p*(.89+.21*r);
 vec2 d=p*r*.008;
 vec3 c=vec3(textureLod(screen,uv+d,0.).r,textureLod(screen,uv,0.).g,textureLod(screen,uv-d,0.).b);
 vec3 avg=textureLod(screen,vec2(.5),9.).rgb;
 float gain=clamp(.51/(.05+dot(avg,vec3(.21,.72,.07))),.82,1.42);
 COLOR=vec4(c*gain*(1.-smoothstep(.085,.56,r)*.7)*exposure,1.);
}
