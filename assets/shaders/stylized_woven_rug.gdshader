shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx;

// 《麦穗与爱情》手绘厚织羊毛营地地毯 Shader
// 1) 完整保留手绘麦穗刺绣与波西米亚织纹，叠加真实经纬羊毛凹凸法线与绒面边缘柔光
// 2) alpha_scissor 清晰裁剪手工流苏穗边，完整接收角色/长凳/三脚架/茶壶真实投影零排序穿帮
// 3) 响应篝火局部暖光摇曳（近火塘微暖烤烘、冬日外缘轻覆一层细霜而内圈融暖！）

uniform sampler2D rug_albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D rug_normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;

uniform vec3 tint_color     : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shadow_tint    : source_color = vec3(0.44, 0.50, 0.82);
uniform vec3 warm_lit_tint  : source_color = vec3(1.10, 1.04, 0.92);
uniform float normal_depth  : hint_range(0.0, 1.0) = 0.48;
uniform float snow_amount   : hint_range(0.0, 1.0) = 0.0;
uniform float is_circular_hearth : hint_range(0.0, 1.0) = 1.0;

varying vec2 v_uv;
varying vec3 v_wpos;

void vertex() {
	v_uv = UV;
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 tex = texture(rug_albedo_tex, v_uv);
	if (tex.a < 0.44) {
		discard;
	}

	vec3 col = tex.rgb * tint_color;

	// 柔软厚羊毛微绒感（低角度柔和提亮，呈现温暖手织毛绒触感而非硬塑料面）
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float wool_fuzz = pow(1.0 - ndv, 2.2) * 0.14;
	col = mix(col, col * 1.18 + vec3(0.08, 0.06, 0.04), wool_fuzz);

	// 圆形篝火环毯：内圈受炭火微烤带极柔暖暗焦韵，冬日则仅外缘流苏轻落白霜、内圈暖融如春！
	if (is_circular_hearth > 0.5) {
		float r_uv = length((v_uv - vec2(0.5)) * 2.0);
		float hearth_warm_ao = smoothstep(0.46, 0.36, r_uv);
		col *= mix(1.0, 0.84, hearth_warm_ao);

		if (snow_amount > 0.01) {
			float frost_rim = smoothstep(0.76, 0.96, r_uv) * snow_amount * 0.65;
			col = mix(col, vec3(0.90, 0.94, 1.00), frost_rim);
		}
	} else if (snow_amount > 0.01) {
		float edge_d = max(abs(v_uv.x - 0.5), abs(v_uv.y - 0.5)) * 2.0;
		float frost_rim = smoothstep(0.78, 0.98, edge_d) * snow_amount * 0.42;
		col = mix(col, vec3(0.90, 0.94, 1.00), frost_rim);
	}

	ALBEDO = col;
	NORMAL_MAP = texture(rug_normal_tex, v_uv).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	METALLIC = 0.0;
	ROUGHNESS = 0.96;
	SPECULAR = 0.04;
	ALPHA = 1.0;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		// 强烈响应篝火与马灯暖光，在毛线织纹上投出灵动温暖的火光摇曳！
		float ndl_l = clamp(dot(NORMAL, LIGHT) * 0.68 + 0.32, 0.0, 1.0);
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ndl_l * ATTENUATION * 0.92;
	} else {
		float ndl = dot(NORMAL, LIGHT);
		float lit_t = smoothstep(-0.18, 0.30, ndl) * mix(0.32, 1.0, ATTENUATION);
		float wrap = clamp(ndl * 0.42 + 0.58, 0.0, 1.0);

		float al_luma = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
		vec3 hue_sh = mix(ALBEDO * shadow_tint * 1.15, shadow_tint * (0.36 + al_luma * 0.72), 0.34);
		vec3 sh_col = mix(hue_sh * 0.86, hue_sh * 1.10, wrap);
		vec3 lit_col = ALBEDO * warm_lit_tint * 0.94;

		DIFFUSE_LIGHT += mix(sh_col, lit_col, lit_t) * LIGHT_COLOR * 0.72;
	}
}
