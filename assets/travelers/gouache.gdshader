shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D fabric_brush_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float use_albedo_tex = 0.0;
uniform vec4 albedo_tint : source_color = vec4(1.);
uniform float base_roughness = 0.86;
uniform float base_metallic = 0.0;
uniform float is_skin = 0.0;
uniform float silver = 0.0;
uniform float fabric_grain_strength = .18;
uniform float rim_strength = .14;
uniform float rim_power = 3.4;
uniform float fade_alpha = 1.;
uniform vec3 rim_color=vec3(1.,.84,.62);
uniform vec3 warm_lit_tint = vec3(.86,.80,.74);
uniform vec3 shadow_tint = vec3(.4,.48,.65);
uniform vec3 skin_shadow_tint = vec3(.72,.55,.48);

varying vec3 local_pos;
varying vec3 local_normal;
varying float fleck;
void vertex(){
	local_pos=VERTEX;
	local_normal=NORMAL;
}
void fragment(){
	if (fade_alpha < .995) {
		int x = int(FRAGCOORD.x) & 3;
		int y = int(FRAGCOORD.y) & 3;
		int b = ((x ^ y) & 1)*8 + (y & 1)*4 + (((x>>1) ^ (y>>1))&1)*2 + ((y>>1)&1);
		if (fade_alpha < (float(b)+.5)/16.) {discard;}
	}
	vec3 axis=pow(abs(local_normal),vec3(4.));
	axis/=max(.0001,dot(axis,vec3(1.)));
	vec3 p=local_pos*1.67;
	vec3 pulp=texture(fabric_brush_tex,p.xy).rgb*axis.z+texture(fabric_brush_tex,p.xz).rgb*axis.y+texture(fabric_brush_tex,p.zy).rgb*axis.x;
	fleck=dot(pulp,vec3(.5,.4,.1))-.5;
	vec3 wash=COLOR.rgb*mix(vec3(1.),texture(albedo_tex,UV).rgb,use_albedo_tex)*albedo_tint.rgb;
	float value=dot(COLOR.rgb,vec3(.42,.47,.11));
	wash=mix(wash,vec3(.87,.83,.79)*clamp(.27+2.7*value,.27,.98),silver);
	vec3 warm=vec3(1.036,.997,.947);
	vec3 cool=vec3(.87,.929,1.02);
	vec3 ink=wash*mix(cool,warm,.55+fleck*.72);
	ALBEDO=ink*max(.58,1.+fleck*fabric_grain_strength*1.33);
	ROUGHNESS=base_roughness;
	SPECULAR=.08;
	METALLIC=base_metallic;
}
void light(){
	float angle=dot(NORMAL,LIGHT);
	float v=clamp(.50+.5*angle,0.,1.);
	float s=smoothstep(-.19,.46,angle+fleck*.18);
	vec3 reflected=mix(shadow_tint,skin_shadow_tint,is_skin);
	vec3 paint=mix(reflected*.36,warm_lit_tint*(.60+.27*v),s);
	float edge=pow(1.-clamp(dot(VIEW,NORMAL),0.,1.),rim_power);
	float damp=LIGHT_IS_DIRECTIONAL ? .53 : .4;
	DIFFUSE_LIGHT+=paint*LIGHT_COLOR*damp*(LIGHT_IS_DIRECTIONAL ? .24+.76*ATTENUATION : ATTENUATION);
	SPECULAR_LIGHT+=LIGHT_COLOR*rim_color*edge*rim_strength*.23*ATTENUATION*(.22+.64*v);
}
