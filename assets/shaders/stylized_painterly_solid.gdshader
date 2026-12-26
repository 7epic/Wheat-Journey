shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

// 《麦穗之旅》V4 统一手绘彩铅绘本实体 Shader
// 1) 暖褐绘本阴影（不再偏冷蓝发硬）+ 暖纸白受光边缘
// 2) 轻微棕墨轮廓描边与双层水粉纸纹颗粒，与手绘背包/人物贴纸画风无缝统一
// 3) 兼容原有全部 uniform 与顶点色开关
uniform sampler2D detail_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;

uniform vec3 base_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shadow_tint : source_color = vec3(0.58, 0.59, 0.72);
uniform vec3 warm_lit_tint : source_color = vec3(1.08, 1.04, 0.94);
uniform float triplanar_scale : hint_range(0.005, 4.0) = 0.65;
uniform float detail_strength : hint_range(0.0, 0.6) = 0.32;
uniform float normal_depth : hint_range(0.0, 0.6) = 0.18;
uniform float roughness_val : hint_range(0.3, 1.0) = 0.93;
uniform float use_vertex_color : hint_range(0.0, 1.0) = 1.0;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 snow_color : source_color = vec3(0.95, 0.96, 0.99);
uniform float is_cloud : hint_range(0.0, 1.0) = 0.0;
uniform float is_horizon : hint_range(0.0, 1.0) = 0.0;
uniform float horizon_fade : hint_range(0.0, 1.0) = 0.0;
uniform vec3 horizon_haze_col : source_color = vec3(0.80, 0.87, 0.95);
uniform float ink_edge_strength : hint_range(0.0, 0.6) = 0.18;

varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec3 v_col;
varying float v_brush;
varying float v_dab_hue;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_col = COLOR.rgb;
}

void fragment() {
	vec3 nabs = abs(v_wnrm);
	vec2 uv_p = (nabs.y > 0.62) ? v_wpos.xz : ((nabs.x > nabs.z) ? v_wpos.zy : v_wpos.xy);
	vec4 d = texture(detail_tex, uv_p * triplanar_scale);
	vec4 d2 = texture(detail_tex, uv_p * triplanar_scale * 0.37 + vec2(0.41, 0.23));
	v_brush = d.r * 0.62 + d2.r * 0.38;
	v_dab_hue = d2.b;

	vec3 vc = mix(vec3(1.0), v_col, use_vertex_color);
	vec3 col = vc * base_tint;
	col *= 1.0 + (v_brush - 0.5) * detail_strength + (d.a - 0.5) * 0.06;

	// 非远山/非云实体增加温和的彩铅纸面斑驳与微弱暖褐变化
	if (is_cloud < 0.5 && is_horizon < 0.5) {
		float pigment = (d2.g - 0.5) * 0.08;
		col *= vec3(1.0 + pigment * 0.8, 1.0 + pigment * 0.3, 1.0 - pigment * 0.6);
		// 细腻手绘棕墨轮廓晕边（呼应 UI 背包细棕描边）
		float fres_ink = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 4.2);
		col = mix(col, vec3(0.28, 0.20, 0.14), fres_ink * ink_edge_strength);
	}

	float top_snow = smoothstep(0.34, 0.70, v_wnrm.y + (d.r - 0.5) * 0.22) * snow_amount;
	col = mix(col, snow_color, top_snow);

	// 远山：增加斜向水彩山脊折面笔触与林线分阶，告别光滑圆润“大馒头”感
	if (is_horizon > 0.5) {
		float ridge_facet = sin(v_wpos.x * 0.085 + v_wpos.y * 0.16 + v_brush * 2.4) * 0.5 + 0.5;
		float facet_step = smoothstep(0.32, 0.64, ridge_facet);
		float treeline = smoothstep(10.0, 22.0, v_wpos.y + (v_dab_hue - 0.5) * 6.0);
		vec3 mtn_warm = mix(col * vec3(1.08, 1.04, 0.92), col * vec3(1.12, 1.10, 1.02), treeline);
		vec3 mtn_cool = mix(col, shadow_tint * 1.16, 0.38);
		col = mix(mtn_cool, mtn_warm, smoothstep(0.28, 0.70, v_dab_hue * 0.55 + facet_step * 0.45));
		float valley_mist = smoothstep(22.0, -1.0, v_wpos.y) * 0.56;
		float total_fade = clamp(horizon_fade + valley_mist * (1.0 - horizon_fade), 0.0, 0.93);
		vec3 paper_haze = mix(horizon_haze_col, vec3(0.95, 0.97, 1.00), clamp(horizon_fade * 0.52, 0.0, 0.42));
		col = mix(col, paper_haze, total_fade);
	}

	ALBEDO = col;
	if (normal_depth > 0.01 && is_cloud < 0.5 && is_horizon < 0.5) {
		NORMAL_MAP = texture(normal_tex, uv_p * triplanar_scale * 1.05).rgb;
		NORMAL_MAP_DEPTH = normal_depth;
	}
	METALLIC = 0.0;
	ROUGHNESS = roughness_val;
	SPECULAR = mix(0.06, 0.02, max(is_cloud, is_horizon));
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		float ndl_local = max(dot(NORMAL, LIGHT), 0.0);
		float local_lit = smoothstep(0.0, 0.55, ndl_local) * ATTENUATION;
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * local_lit * 0.85;
	} else {
		float ndl = dot(NORMAL, LIGHT);
		float brush_mod = (v_brush - 0.5) * 0.24;
		if (is_cloud > 0.5) {
			float c_lit = smoothstep(-0.22, 0.38, ndl + brush_mod * 0.5);
			vec3 c_sh = mix(shadow_tint * 1.24, vec3(0.76, 0.81, 0.92), 0.50);
			vec3 c_hi = vec3(1.08, 1.05, 0.98);
			float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.3) * smoothstep(-0.2, 0.5, ndl);
			DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * (mix(c_sh, c_hi, c_lit) * 0.74 + vec3(0.22, 0.20, 0.16) * rim);
		} else {
			float att = (is_horizon > 0.5) ? 1.0 : mix(0.36, 1.0, ATTENUATION);
			float lit_t = smoothstep(-0.14, 0.26, ndl + brush_mod) * att;
			float wrap = clamp(ndl * 0.42 + 0.58, 0.0, 1.0);

			// 实体表面保留轻手绘彩铅排线肌理，叠加柔润暖褐-灰蓝阴影
			float obj_hatch = sin((v_wpos.x + v_wpos.y * 1.35 + v_wpos.z * 0.7) * 24.0 + v_brush * 4.0) * 0.5 + 0.5;
			float sh_stroke = mix(0.91, 1.07, obj_hatch);
			float al_luma = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
			vec3 hue_sh = mix(ALBEDO * shadow_tint * 1.18, shadow_tint * (0.44 + al_luma * 0.72), (is_horizon > 0.5) ? 0.42 : 0.32);
			vec3 sh_col = mix(hue_sh * 0.88, hue_sh * 1.10, wrap) * sh_stroke;

			vec3 lit_col = ALBEDO * warm_lit_tint;
			float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * lit_t * (1.0 - is_horizon);
			vec3 rim_add = vec3(1.00, 0.95, 0.82) * rim * 0.12;

			DIFFUSE_LIGHT += (mix(sh_col, lit_col, lit_t) * 0.72 + rim_add) * LIGHT_COLOR;
		}
	}
}
