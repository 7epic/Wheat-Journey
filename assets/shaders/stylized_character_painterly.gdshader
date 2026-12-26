shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

// 《麦穗与爱情》V3 平衡印象派旅人 Shader（清透桃润面部 + 钴蓝紫影衣褶 + 耀眼金色轮廓光）
uniform sampler2D fabric_brush_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float use_albedo_tex : hint_range(0.0, 1.0) = 0.0;

uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float base_roughness : hint_range(0.05, 1.0) = 0.88;
uniform float base_metallic : hint_range(0.0, 1.0) = 0.0;
uniform float fabric_grain_strength : hint_range(0.0, 0.35) = 0.22;
uniform float is_skin : hint_range(0.0, 1.0) = 0.0;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.56;
uniform float rim_power : hint_range(1.0, 6.0) = 2.4;

uniform vec3 shadow_tint : source_color = vec3(0.46, 0.52, 0.82);
uniform vec3 skin_shadow_tint : source_color = vec3(0.95, 0.75, 0.69);
uniform vec3 warm_lit_tint : source_color = vec3(1.10, 1.05, 0.94);
uniform vec3 rim_color : source_color = vec3(1.0, 0.94, 0.74);
uniform float toon_softness : hint_range(0.08, 0.65) = 0.32;
uniform float fade_alpha : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_obj_pos;
varying vec3 v_obj_nrm;
varying float v_brush_dab;

void vertex() {
	v_obj_pos = VERTEX;
	v_obj_nrm = NORMAL;
}

void fragment() {
	if (fade_alpha < 0.995) {
		if (fade_alpha <= 0.005) {
			discard;
		}
		int px = int(FRAGCOORD.x) & 3;
		int py = int(FRAGCOORD.y) & 3;
		int b = ((px ^ py) & 1) * 8 + (py & 1) * 4 + (((px >> 1) ^ (py >> 1)) & 1) * 2 + ((py >> 1) & 1);
		if (fade_alpha < (float(b) + 0.5) / 16.0) {
			discard;
		}
	}
	vec3 nabs = abs(v_obj_nrm);
	vec2 uv_p = (nabs.y > 0.65) ? v_obj_pos.xz : ((nabs.x > nabs.z) ? v_obj_pos.zy : v_obj_pos.xy);
	vec3 fb = texture(fabric_brush_tex, uv_p * 1.9).rgb;
	v_brush_dab = fb.r;

	float brush_mod = (fb.r - 0.5) * 0.78 + (fb.g - 0.5) * 0.22;
	float grain = 1.0 + brush_mod * mix(fabric_grain_strength, fabric_grain_strength * 0.28, is_skin);

	vec3 tex_col = mix(vec3(1.0), texture(albedo_tex, UV).rgb, use_albedo_tex);
	vec3 col = albedo_tint.rgb * tex_col * COLOR.rgb * grain;
	ALBEDO = col;
	ROUGHNESS = clamp(base_roughness + (fb.r - 0.5) * 0.06, 0.18, 0.98);
	METALLIC = base_metallic;
	SPECULAR = mix(0.11, 0.46, base_metallic);
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		float ndl_local = max(dot(NORMAL, LIGHT), 0.0);
		float local_lit = smoothstep(0.0, 0.55, ndl_local) * ATTENUATION;
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * local_lit * 0.88;
		float fresnel_local = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
		SPECULAR_LIGHT += LIGHT_COLOR * rim_color * fresnel_local * local_lit * (rim_strength * 0.65);
	} else {
		float ndl = dot(NORMAL, LIGHT);
		float brush_edge = (v_brush_dab - 0.5) * mix(0.24, 0.05, is_skin);
		float lit_band = smoothstep(mix(-0.12, -0.24, is_skin), toon_softness * 0.82, ndl + brush_edge) * mix(mix(0.36, 0.62, is_skin), 1.0, ATTENUATION);
		float soft_wrap = clamp(ndl * 0.44 + 0.56, 0.0, 1.0);

		vec3 sh_target = mix(shadow_tint, skin_shadow_tint, is_skin);
		float cloth_hatch = mix(0.90, 1.06, sin((v_obj_pos.y * 40.0 + v_obj_pos.x * 26.0) + v_brush_dab * 3.0) * 0.5 + 0.5);
		float al_luma = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
		// 衣物暗部走通透钴蓝/薰衣草紫阴影，皮肤严格保留桃润暖阴影不发青
		vec3 cloth_hue_sh = mix(ALBEDO * sh_target * 1.18, sh_target * (0.38 + al_luma * 0.72), 0.34);
		vec3 skin_sh = ALBEDO * mix(sh_target * 0.88, sh_target * 1.06, soft_wrap);
		vec3 shadow_bounce = mix(mix(cloth_hue_sh * 0.84, cloth_hue_sh * 1.12, soft_wrap) * cloth_hatch, skin_sh, is_skin);

		float sky_hemi = clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0);
		shadow_bounce += vec3(0.06, 0.08, 0.12) * sky_hemi * (1.0 - lit_band) * (1.0 - is_skin * 0.5);

		vec3 lit_col = ALBEDO * warm_lit_tint;
		DIFFUSE_LIGHT += mix(shadow_bounce, lit_col, lit_band) * LIGHT_COLOR * 0.70;

		// 突出主角剪影的温暖日光轮廓光（呼应参考图1太阳背光金边）
		float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
		float sun_rim = smoothstep(-0.30, 0.38, ndl) * (0.50 + 0.50 * ATTENUATION);
		float metal_spec = 0.0;
		if (METALLIC > 0.25 || ROUGHNESS < 0.45) {
			vec3 h = normalize(LIGHT + VIEW);
			float ndh = max(dot(NORMAL, h), 0.0);
			metal_spec = pow(ndh, mix(14.0, 42.0, 1.0 - ROUGHNESS)) * (0.22 + 0.45 * METALLIC) * ATTENUATION;
		}
		SPECULAR_LIGHT += LIGHT_COLOR * (rim_color * fresnel * sun_rim * (rim_strength * 1.15) + ALBEDO * metal_spec);
	}
}
