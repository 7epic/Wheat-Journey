shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never;

// 《麦穗与爱情》V3 平衡印象派 + 钢笔水彩全屏后处理 Shader
// 1) 结构张量各向异性 Kuwahara 笔触块面合并（远中景油画笔触化，近处主角五官与路边拾取物自动清晰保护）
// 2) 8fps 轻呼吸手绘钢笔色线（勾勒建筑凹窗/屋檐/木桥/石阶 + 远山淡蓝紫水彩轮廓线，参考图3精髓）
// 3) 通透纸白高光柔升 + 薰衣草钴蓝冷影轻润 + 细腻水彩纸纹

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_rough_tex : hint_normal_roughness_texture, filter_nearest;

uniform vec3 ink_warm_col : source_color = vec3(0.24, 0.16, 0.13);
uniform vec3 ink_cool_col : source_color = vec3(0.18, 0.22, 0.42);
uniform vec3 hatch_shadow_tint : source_color = vec3(0.32, 0.38, 0.68);
uniform vec3 paper_tint : source_color = vec3(1.00, 0.98, 0.94);

uniform float outline_strength : hint_range(0.0, 1.0) = 0.72;
uniform float outline_thickness : hint_range(0.5, 2.0) = 1.05;
uniform float wobble_strength : hint_range(0.0, 1.0) = 0.36;
uniform float hatch_strength : hint_range(0.0, 1.0) = 0.26;
uniform float paper_grain_strength : hint_range(0.0, 0.25) = 0.085;
uniform float vibrance : hint_range(0.0, 0.6) = 0.26;
uniform float highlight_rolloff : hint_range(0.0, 1.0) = 0.25;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float paper_fiber(vec2 p_px) {
	float n_fine = vnoise(p_px * 0.46);
	float n_med = vnoise(p_px * 0.16 + vec2(11.3, 5.7));
	float n_broad = vnoise(p_px * 0.042 + vec2(3.1, 19.4));
	return n_fine * 0.46 + n_med * 0.34 + n_broad * 0.20;
}

float organic_pencil_stroke(vec2 p_px, float angle_rad, float scale) {
	float cs = cos(angle_rad);
	float sn = sin(angle_rad);
	vec2 rp = vec2(p_px.x * cs - p_px.y * sn, p_px.x * sn + p_px.y * cs);
	float bend = (vnoise(rp * 0.025) - 0.5) * 9.0;
	float s1 = vnoise(vec2((rp.x + bend) * 0.42 * scale, rp.y * 0.065 * scale));
	float s2 = vnoise(vec2((rp.x - bend * 0.6) * 0.78 * scale + 13.7, rp.y * 0.11 * scale + 4.2));
	return s1 * 0.62 + s2 * 0.38;
}

float get_linear_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	if (d <= 0.00001) {
		return 1000.0;
	}
	vec4 ndc = vec4(uv * 2.0 - 1.0, d, 1.0);
	vec4 vp = inv_proj * ndc;
	return -vp.z / max(abs(vp.w), 1e-5);
}

vec3 get_view_normal(vec2 uv) {
	vec3 n = texture(normal_rough_tex, uv).rgb * 2.0 - 1.0;
	float len = length(n);
	return (len > 1e-4) ? (n / len) : vec3(0.0, 1.0, 0.0);
}

float calc_luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec2 screen_px = uv * VIEWPORT_SIZE;

	float d_c = get_linear_depth(uv, INV_PROJECTION_MATRIX);
	bool is_sky = (d_c > 395.0);

	// 1. 8fps 轻盈手绘线条呼吸抖动（有原画活气而不晃眼）
	float boil_t = floor(TIME * 8.0) * 0.71;
	vec2 wobble = vec2(
		vnoise(screen_px * 0.052 + vec2(boil_t, 2.1)) - 0.5,
		vnoise(screen_px * 0.052 + vec2(7.4, boil_t + 5.9)) - 0.5
	);
	vec2 ink_uv = clamp(uv + wobble * px * wobble_strength * 1.25, px, vec2(1.0) - px);

	vec3 c0 = texture(screen_tex, uv).rgb;
	vec3 col = c0;

	// 2. 结构张量各向异性 4 扇区 Kuwahara 笔触块合并（近景保护主角/笔触 -> 中景绘画化 -> 近山保持笔触清晰 -> 极远山转为柔和水彩大气柔焦！）
	if (!is_sky) {
		float hero_open = smoothstep(6.8, 15.5, d_c);
		float far_sharp = mix(1.0, 0.16, smoothstep(64.0, 128.0, d_c));
		float kuw_blend = mix(0.06, 0.78, hero_open) * far_sharp;
		float r_along = mix(1.4, 3.0, hero_open) * mix(1.0, 0.48, smoothstep(42.0, 125.0, d_c));
		float r_across = r_along * 0.44;

		// 用 4 个对角采样估算局部结构切线方向
		vec2 g_off = px * 1.45;
		float l_tl = calc_luma(texture(screen_tex, clamp(uv + vec2(-g_off.x, -g_off.y), px, vec2(1.0) - px)).rgb);
		float l_tr = calc_luma(texture(screen_tex, clamp(uv + vec2( g_off.x, -g_off.y), px, vec2(1.0) - px)).rgb);
		float l_bl = calc_luma(texture(screen_tex, clamp(uv + vec2(-g_off.x,  g_off.y), px, vec2(1.0) - px)).rgb);
		float l_br = calc_luma(texture(screen_tex, clamp(uv + vec2( g_off.x,  g_off.y), px, vec2(1.0) - px)).rgb);

		float gx = (l_tr + l_br) - (l_tl + l_bl);
		float gy = (l_bl + l_br) - (l_tl + l_tr);
		float g_len = length(vec2(gx, gy));
		vec2 tang = (g_len > 0.015) ? normalize(vec2(-gy, gx)) : normalize(vec2(0.82, 0.57));
		vec2 nrm = vec2(-tang.y, tang.x);

		float depth_tol = max(d_c * 0.085, 0.24);
		vec3 kuw_sum = vec3(0.0);
		float kuw_wsum = 0.0;

		for (int q = 0; q < 4; q++) {
			float sx = (q == 0 || q == 2) ? 1.0 : -1.0;
			float sy = (q < 2) ? 1.0 : -1.0;
			vec2 step_dir = (tang * (sx * r_along) + nrm * (sy * r_across)) * px;

			vec2 uv1 = clamp(uv + step_dir * 0.48, px, vec2(1.0) - px);
			vec2 uv2 = clamp(uv + step_dir * 1.00, px, vec2(1.0) - px);
			vec3 c1 = texture(screen_tex, uv1).rgb;
			vec3 c2 = texture(screen_tex, uv2).rgb;
			float d1 = get_linear_depth(uv1, INV_PROJECTION_MATRIX);
			float d2 = get_linear_depth(uv2, INV_PROJECTION_MATRIX);

			// 深度防护：跨前景物体边缘自动退回本色，杜绝树干/人物向背景渗色
			float wd1 = exp(-abs(d1 - d_c) / depth_tol);
			float wd2 = exp(-abs(d2 - d_c) / depth_tol);
			vec3 s1 = mix(c0, c1, wd1);
			vec3 s2 = mix(c0, c2, wd2);

			vec3 mean_q = (c0 + s1 + s2) / 3.0;
			vec3 diff0 = c0 - mean_q;
			vec3 diff1 = s1 - mean_q;
			vec3 diff2 = s2 - mean_q;
			float var_q = dot(diff0, diff0) + dot(diff1, diff1) + dot(diff2, diff2);

			float w_q = exp(-var_q * 26.0);
			kuw_sum += mean_q * w_q;
			kuw_wsum += w_q;
		}

		vec3 kuw_col = kuw_sum / max(kuw_wsum, 0.0001);
		col = mix(c0, kuw_col, kuw_blend);

		// 远景大气水彩柔焦（185m~390m 极远山脉边界轻柔湿画法化开，绝不出现硬塑料多边形贴纸边缘，前景物体深度隔离零渗色！）
		if (d_c > 180.0) {
			float atm_soft = smoothstep(180.0, 270.0, d_c) * 0.56;
			vec2 b_off = px * mix(1.1, 2.0, smoothstep(180.0, 300.0, d_c));
			vec3 acc = c0 * 2.0;
			float w_acc = 2.0;
			vec2 dirs[4] = vec2[4](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0));
			for (int k = 0; k < 4; k++) {
				vec2 suv = clamp(uv + dirs[k] * b_off, px, vec2(1.0) - px);
				float sd = get_linear_depth(suv, INV_PROJECTION_MATRIX);
				// 仅与同层极远山体或天空柔融，严禁近景树冠/风车/人物颜色渗入！
				float ok = smoothstep(145.0, 178.0, sd);
				acc += texture(screen_tex, suv).rgb * ok;
				w_acc += ok;
			}
			col = mix(col, acc / max(w_acc, 0.001), atm_soft);
		}
	}

	float paper = paper_fiber(screen_px);

	// 3. 手绘钢笔/彩铅色线（前景建筑/树木/石桥结构线 + 远山淡蓝紫水彩山脊线，参考图3！）
	float ink_mask = 0.0;
	float mtn_ink_mask = 0.0;
	if (!is_sky && outline_strength > 0.01) {
		float dist_thin = mix(1.05, 0.62, smoothstep(10.0, 72.0, d_c));
		vec2 off = px * outline_thickness * dist_thin;

		float d_tl = get_linear_depth(ink_uv + vec2(-off.x, -off.y), INV_PROJECTION_MATRIX);
		float d_br = get_linear_depth(ink_uv + vec2( off.x,  off.y), INV_PROJECTION_MATRIX);
		float d_tr = get_linear_depth(ink_uv + vec2( off.x, -off.y), INV_PROJECTION_MATRIX);
		float d_bl = get_linear_depth(ink_uv + vec2(-off.x,  off.y), INV_PROJECTION_MATRIX);

		float d_min = min(min(d_tl, d_br), min(d_tr, d_bl));
		float d_max = max(max(d_tl, d_br), max(d_tr, d_bl));
		float d_rel = (d_max - d_min) / max(d_min, 1.0);
		float depth_edge = smoothstep(0.11, 0.30, d_rel);

		// 建筑凹窗、百叶、檐口、木桥与石阶的精致钢笔折痕线
		vec3 n_tl = get_view_normal(ink_uv + vec2(-off.x, -off.y));
		vec3 n_br = get_view_normal(ink_uv + vec2( off.x,  off.y));
		vec3 n_tr = get_view_normal(ink_uv + vec2( off.x, -off.y));
		vec3 n_bl = get_view_normal(ink_uv + vec2(-off.x,  off.y));
		float n_grad = length(n_tl - n_br) + length(n_tr - n_bl);
		float normal_fade = smoothstep(66.0, 9.0, d_c);
		float normal_edge = smoothstep(0.46, 0.98, n_grad) * normal_fade * 0.78;

		float near_mid_fade = smoothstep(82.0, 28.0, d_c);
		float raw_edge = max(depth_edge * 0.90, normal_edge) * near_mid_fade;
		ink_mask = clamp(raw_edge * mix(0.74, 1.16, paper) * outline_strength, 0.0, 0.80);

		// 彻底移除极远山脉生硬暗蓝卡通描边（避免远山像硬边纸板贴纸！仅保留近景建筑与树木手绘色线）
		mtn_ink_mask = 0.0;
	}

	// 4. 印象派通透色域 + 温和纸白高光柔升（告别死压灰白，同时控曝不刺眼）
	float luma = calc_luma(col);
	float max_c = max(col.r, max(col.g, col.b));
	float min_c = min(col.r, min(col.g, col.b));
	float sat = (max_c - min_c) / max(max_c, 0.001);
	float vib_boost = 1.0 + vibrance * (1.0 - sat * 0.68);
	col = mix(vec3(luma), col, vib_boost);

	// 仅在极亮过曝段(>1.05)做柔和滚降，而在明亮日光段(0.76..1.05)保留清新纸白通透感
	if (luma > 0.76 && !is_sky) {
		float paper_lift = smoothstep(0.76, 1.05, luma) * 0.10;
		col = mix(col, paper_tint * max(luma, 0.96), paper_lift);
	}
	luma = calc_luma(col);
	if (luma > 1.02) {
		float excess = luma - 1.02;
		float compressed = 1.02 + excess / (1.0 + excess * (1.15 + highlight_rolloff * 1.10));
		col *= compressed / max(luma, 0.001);
	}
	luma = calc_luma(col);

	// 5. 暗部轻排线 + 通透薰衣草紫蓝暗影微润（严禁发灰发黑！）
	if (!is_sky && hatch_strength > 0.01) {
		float s1 = organic_pencil_stroke(screen_px, 0.64, 1.0);
		float s2 = organic_pencil_stroke(screen_px, -0.78, 1.05);

		float mid_w = smoothstep(0.10, 0.36, luma) * smoothstep(0.90, 0.56, luma);
		col *= 1.0 + (s1 - 0.5) * 0.11 * hatch_strength * mid_w;

		// 暗部轻微转向通透薰衣草钴蓝，同时加细腻手绘交叉排线
		float sh_lift_w = smoothstep(0.32, 0.07, luma);
		vec3 cool_shadow_glow = mix(col, max(col, hatch_shadow_tint * (0.48 + luma * 0.85)), sh_lift_w * 0.22);
		col = cool_shadow_glow;

		float deep_w = smoothstep(0.18, 0.04, luma);
		float h_line = clamp((smoothstep(0.56, 0.26, s1) * sh_lift_w * 0.52 + smoothstep(0.58, 0.28, s2) * deep_w * 0.42) * hatch_strength, 0.0, 0.28);
		vec3 tinted_sh = mix(col * 0.78, hatch_shadow_tint * 0.68, 0.36);
		col = mix(col, tinted_sh, h_line);

		float hi_paper = smoothstep(0.72, 0.98, luma) * smoothstep(0.48, 0.86, paper) * 0.11;
		col = mix(col, paper_tint * mix(0.96, 1.03, paper), hi_paper);
	}

	// 6. 冷压水彩纸肌理
	col *= mix(1.0 - paper_grain_strength * 0.48, 1.0 + paper_grain_strength * 0.48, paper);
	col = mix(col, col * paper_tint, 0.07);

	// 7. 叠加手绘色线（近中景暖褐/深靛钢笔色线 + 远山淡紫蓝水彩轮廓线）
	vec3 pencil_lead = mix(ink_cool_col, ink_warm_col, smoothstep(0.18, 0.62, luma));
	vec3 colored_ink = mix(col * 0.36, pencil_lead, 0.48);
	col = mix(col, colored_ink, ink_mask);

	vec3 mtn_ink = mix(ink_cool_col * 1.45, vec3(0.42, 0.48, 0.78), 0.52);
	col = mix(col, mtn_ink, mtn_ink_mask);

	// 8. 极轻画幅聚焦
	vec2 vig_p = uv * 2.0 - 1.0;
	float vig = 1.0 - dot(vig_p * vec2(0.84, 1.0), vig_p * vec2(0.84, 1.0)) * 0.05;
	col *= clamp(vig, 0.92, 1.0);

	ALBEDO = max(col, vec3(0.0));
}
