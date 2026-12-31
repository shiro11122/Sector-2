shader_type spatial;
render_mode blend_mix, depth_draw_never;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
 float t=sin(local.x*1050.0+sin(local.y*830.0)*2.0)+cos(local.z*970.0+local.y*670.0);
 ALBEDO=mix(vec3(.15,.16,.07),vec3(.62,.47,.25),step(.15,t));
 ALPHA=.22;
}
