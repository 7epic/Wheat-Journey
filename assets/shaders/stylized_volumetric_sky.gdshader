shader_type sky;

// 《麦穗与爱情》V3 平衡印象派绘画天空 Shader
// 1) 顺风向大笔触水粉天空刷痕（呼应参考图1/3天穹笔触）
// 2) 手绘同心圆笔触太阳光环 + 柔美放射光束（控曝平衡版，温暖不刺眼）
// 3) 3 阶水粉立体蓬松云团（奶油纸白顶缘 + 薰衣草钴蓝云腹）
uniform vec3 sky_top_color : source_color = vec3(0.14, 0.48, 0.86);
uniform vec3 sky_horizon_color : source_color = vec3(0.74, 0.89, 0.97);
uniform vec3 ground_bottom_color : source_color = vec3(0.28, 0.39, 0.28);
uniform vec3 ground_horizon_color : source_color = vec3(0.78, 0.87, 0.86);
uniform float sky_curve : hint_range(0.05, 1.0) = 0.16;

uniform vec3 cloud_lit_color : source_color = vec3(1.22, 1.18, 1.10);
uniform vec3 cloud_shadow_color : source_color = vec3(0.50, 0.58, 0.86);
uniform vec3 sun_glow_color : source_color = vec3(1.12, 0.98, 0.74);

uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.56;
uniform float cloud_density : hint_range(0.1, 4.0) = 2.35;
uniform float cloud_softness : hint_range(0.1, 1.0) = 0.28;
uniform float cirrus_amount : hint_range(0.0, 1.0) = 0.42;
uniform float cloud_scale : hint_range(0.2, 3.0) = 1.0;
uniform vec2 wind_velocity = vec2(0.008, 0.004);

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);

	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

float cloud_fbm(vec3 p) {
	float v = 0.0;
	float amp = 0.52;
	float n1 = value_noise3(p);
	float b1 = 1.0 - abs(n1 * 2.0 - 1.0);
	v += amp * mix(n1, b1 * b1, 0.48);

	p = p * 2.05 + vec3(13.7, 7.3, 19.1);
	amp *= 0.50;
	float n2 = value_noise3(p);
	float b2 = 1.0 - abs(n2 * 2.0 - 1.0);
	v += amp * mix(n2, b2, 0.60);

	p = p * 2.11 + vec3(5.2, 11.4, 3.8);
	amp *= 0.46;
	float n3 = value_noise3(p);
	float b3 = 1.0 - abs(n3 * 2.0 - 1.0);
	v += amp * mix(n3, b3, 0.52);

	return clamp((v - 0.16) * 1.72, 0.0, 1.0);
}

float cloud_fbm_fast(vec3 p) {
	float n1 = value_noise3(p);
	float b1 = 1.0 - abs(n1 * 2.0 - 1.0);
	float v = 0.58 * mix(n1, b1 * b1, 0.48);

	p = p * 2.05 + vec3(13.7, 7.3, 19.1);
	float n2 = value_noise3(p);
	float b2 = 1.0 - abs(n2 * 2.0 - 1.0);
	v += 0.32 * mix(n2, b2, 0.60);
	return clamp((v - 0.16) * 1.75, 0.0, 1.0);
}

float ray_sphere_dist(float R_earth, float dir_y, float alt) {
	float R_target = R_earth + alt;
	float b = R_earth * dir_y;
	float c = R_target * R_target - R_earth * R_earth;
	return -b + sqrt(max(b * b + c, 0.0));
}

float sample_far_cloud(vec3 p_rel, float h_norm, vec3 drift, float cur_time) {
	float height_grad = smoothstep(0.0, 0.15, h_norm) * smoothstep(1.0, 0.44, h_norm);
	if (height_grad <= 0.001) {
		return 0.0;
	}

	vec3 q = (p_rel + drift) * (0.00048 * cloud_scale);
	q.xz += h_norm * vec2(0.22, 0.11);

	float wx = value_noise3(q * 0.55 + vec3(2.1, 7.4, 1.3)) - 0.5;
	float wz = value_noise3(q * 0.55 + vec3(9.8, 3.2, 6.7)) - 0.5;
	q.xz += vec2(wx, wz) * 0.35;

	float base_shape = cloud_fbm(q);
	float cov = mix(cloud_coverage, cloud_coverage * 0.64, h_norm);
	float thresh = 1.0 - clamp(cov, 0.12, 0.88);
	float edge_w = 0.07 + 0.16 * cloud_softness;
	float d = smoothstep(thresh, thresh + edge_w, base_shape);

	float detail = value_noise3(q * 3.6 + vec3(0.0, cur_time * 0.015, 0.0));
	d = clamp(d - (1.0 - detail) * 0.18 * (1.0 - d * 0.60), 0.0, 1.0);
	return d * height_grad;
}

float sample_far_cloud_shadow(vec3 p_rel, float h_norm, vec3 drift) {
	float height_grad = smoothstep(0.0, 0.15, h_norm) * smoothstep(1.0, 0.44, h_norm);
	if (height_grad <= 0.001) {
		return 0.0;
	}
	vec3 q = (p_rel + drift) * (0.00048 * cloud_scale);
	q.xz += h_norm * vec2(0.22, 0.11);
	float base_shape = cloud_fbm_fast(q);
	float cov = mix(cloud_coverage, cloud_coverage * 0.64, h_norm);
	float thresh = 1.0 - clamp(cov, 0.12, 0.88);
	float edge_w = 0.07 + 0.16 * cloud_softness;
	return smoothstep(thresh, thresh + edge_w, base_shape) * height_grad;
}

float hg_phase(float cos_theta, float g) {
	float g2 = g * g;
	return (1.0 - g2) / (4.0 * 3.14159265 * pow(max(0.05, 1.0 + g2 - 2.0 * g * cos_theta), 1.5));
}

vec3 eval_base_sky(vec3 dir, vec3 sun_dir, float boil_t) {
	if (dir.y >= 0.0) {
		float t = pow(clamp(dir.y, 0.0, 1.0), sky_curve * 2.0);
		vec3 col = mix(sky_horizon_color, sky_top_color, t);

		// 1) 清晰利落的斜向水粉天穹大笔触刷痕（呼应参考图3青白扫笔与图1印象派天空动势）
		vec2 dome_uv = dir.xz / (dir.y + 0.24);
		vec2 brush_p = vec2(dome_uv.x * 0.78 - dome_uv.y * 0.62, dome_uv.x * 0.62 + dome_uv.y * 0.78);
		float s_broad = value_noise3(vec3(brush_p.x * 2.4 + boil_t * 0.02, brush_p.y * 8.5, 2.3));
		float s_fine = value_noise3(vec3(brush_p.x * 5.0, brush_p.y * 18.0 + s_broad * 1.5, 7.1));
		float sky_stroke = smoothstep(0.38, 0.70, s_broad * 0.56 + s_fine * 0.44);
		float stroke_vis = smoothstep(0.03, 0.20, dir.y) * smoothstep(0.98, 0.26, dir.y);
		vec3 bright_stroke_col = mix(sky_horizon_color * 1.16, vec3(0.98, 0.99, 1.00), 0.64);
		vec3 cyan_accent = mix(sky_top_color, vec3(0.16, 0.74, 0.92), 0.35);
		col = mix(col, cyan_accent, smoothstep(0.55, 0.22, s_broad) * stroke_vis * 0.22);
		col = mix(col, bright_stroke_col, sky_stroke * stroke_vis * 0.44);
		col *= mix(0.93, 1.06, s_fine);

		// 2) 平衡版手绘同心圆太阳光环 + 柔和绘画放射光束（参考图1/2精髓，控曝不晃眼）
		float cos_s = max(dot(dir, sun_dir), 0.0);
		float ang_s = acos(clamp(cos_s, -1.0, 1.0));
		vec3 up_ref = (abs(sun_dir.y) > 0.92) ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
		vec3 s_right = normalize(cross(up_ref, sun_dir));
		vec3 s_up = normalize(cross(sun_dir, s_right));
		float theta = atan(dot(dir, s_up), dot(dir, s_right));

		float ray_n = value_noise3(vec3(cos(theta * 6.0), sin(theta * 6.0), ang_s * 5.0 + boil_t * 0.04));
		float ring_break = value_noise3(vec3(theta * 4.2 + boil_t * 0.03, ang_s * 20.0, 4.2));
		float ring1 = exp(-pow((ang_s - 0.110) / 0.022, 2.0)) * smoothstep(0.24, 0.68, ring_break);
		float ring2 = exp(-pow((ang_s - 0.188) / 0.028, 2.0)) * smoothstep(0.30, 0.72, 1.0 - ring_break * 0.75);
		float ring3 = exp(-pow((ang_s - 0.275) / 0.034, 2.0)) * smoothstep(0.36, 0.76, ray_n);
		float painted_rays = exp(-ang_s * 3.2) * smoothstep(0.36, 0.78, ray_n) * 0.34;

		float halo = pow(cos_s, 6.5) * 0.26 + pow(cos_s, 38.0) * 0.40;
		float disc = smoothstep(0.9955, 0.9988, cos_s) * 1.05;
		float rings_sum = (ring1 * 0.48 + ring2 * 0.34 + ring3 * 0.22 + painted_rays) * smoothstep(0.0, 0.10, dir.y + 0.05);

		col += sun_glow_color * (halo + disc + rings_sum);
		// 地平线微暖奶油色空气晕染
		float hor_warm = pow(1.0 - clamp(dir.y, 0.0, 1.0), 4.5) * (0.14 + 0.18 * pow(cos_s, 2.0));
		col = mix(col, mix(sky_horizon_color, sun_glow_color, 0.45), hor_warm);
		return col;
	} else {
		float t = pow(clamp(-dir.y, 0.0, 1.0), 0.55);
		vec3 below_hor = mix(sky_horizon_color, ground_horizon_color, smoothstep(0.0, 0.08, -dir.y));
		return mix(below_hor, ground_bottom_color, t);
	}
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : normalize(vec3(0.45, 0.52, -0.72));
	float boil_t = floor(TIME * 8.0) / 8.0;
	vec3 base_sky = eval_base_sky(dir, sun_dir, boil_t);

	if (AT_CUBEMAP_PASS) {
		COLOR = base_sky;
	} else {
		vec3 final_col = base_sky;

		if (dir.y > 0.008 && cloud_coverage > 0.01) {
			if (cirrus_amount > 0.01) {
				float t_cirrus = 4600.0 / max(dir.y, 0.08);
				vec2 cp = dir.xz * t_cirrus * 0.00018 + wind_velocity * TIME * 0.45;
				float c1 = value_noise3(vec3(cp * vec2(1.0, 2.4), 1.3));
				float c2 = value_noise3(vec3(cp * vec2(2.6, 5.2) + vec2(c1 * 1.2), 4.7));
				float cirrus = smoothstep(0.50, 0.80, c1 * 0.62 + c2 * 0.38) * cirrus_amount;
				cirrus *= smoothstep(0.16, 0.30, dir.y) * smoothstep(0.95, 0.38, dir.y);
				vec3 cirrus_col = mix(sky_horizon_color * 1.08, cloud_lit_color, 0.82);
				final_col = mix(final_col, cirrus_col, cirrus * 0.42);
			}

			float R_earth = 60000.0;
			float layer_bot = 1150.0;
			float layer_top = 2900.0;
			float layer_h = layer_top - layer_bot;

			float t_start = ray_sphere_dist(R_earth, dir.y, layer_bot);
			float t_end = ray_sphere_dist(R_earth, dir.y, layer_top);
			float march_dist = clamp(t_end - t_start, 200.0, 11000.0);

			const int STEPS = 28;
			float step_len = march_dist / float(STEPS);
			vec3 cloud_drift = vec3(wind_velocity.x, 0.0, wind_velocity.y) * TIME * 900.0;

			// Interleaved Gradient Noise (IGN)：彻底消除水平分层条纹，同时丝滑细腻无雪花颗粒！
			vec2 pix = SCREEN_UV * vec2(2560.0, 1440.0);
			float ign = fract(52.9829189 * fract(dot(pix, vec2(0.06711056, 0.00583715))));
			float t = t_start + step_len * (0.10 + 0.85 * ign);

			float cos_theta = dot(dir, sun_dir);
			float forward_scatter = mix(hg_phase(cos_theta, 0.58), hg_phase(cos_theta, -0.18), 0.35);
			float silver_lining = clamp(forward_scatter * 2.1, 0.0, 1.30);

			vec3 accum_light = vec3(0.0);
			float transmittance = 1.0;

			for (int i = 0; i < STEPS; i++) {
				if (transmittance < 0.025) {
					break;
				}
				vec3 p_rel = dir * t;
				vec3 p_sphere = vec3(0.0, R_earth, 0.0) + p_rel;
				float alt = length(p_sphere) - R_earth;
				float h_norm = clamp((alt - layer_bot) / layer_h, 0.0, 1.0);
				float dens = sample_far_cloud(p_rel, h_norm, cloud_drift, TIME);

				if (dens > 0.005) {
					float sun_occ = 0.0;
					for (int j = 1; j <= 2; j++) {
						vec3 sp_rel = p_rel + sun_dir * (285.0 * float(j));
						float salt = length(vec3(0.0, R_earth, 0.0) + sp_rel) - R_earth;
						float sh_norm = clamp((salt - layer_bot) / layer_h, 0.0, 1.0);
						if (sh_norm < 1.0) {
							sun_occ += sample_far_cloud_shadow(sp_rel, sh_norm, cloud_drift) * 1.48;
						}
					}

					float beer_direct = exp(-sun_occ * 1.05 * cloud_density);
					float beer_multi = exp(-sun_occ * 0.34 * cloud_density);
					float beer = max(beer_direct, beer_multi * 0.52);
					float powder = 1.0 - exp(-dens * 2.8);
					float light_e = clamp(beer * mix(0.74, 1.24, powder), 0.0, 1.25);

					// 3 阶水粉立体云块（清晰薰衣草钴蓝腹影 + 柔暖中调 + 纸白受光冠）
					float height_lit = smoothstep(0.04, 0.72, h_norm);
					float lit_fac = clamp(light_e * 0.60 + height_lit * 0.46, 0.0, 1.0);
					float q_step = smoothstep(0.18, 0.36, lit_fac) * 0.48 + smoothstep(0.54, 0.74, lit_fac) * 0.52;
					vec3 mid_warm = mix(cloud_shadow_color, cloud_lit_color, 0.58) + vec3(0.045, 0.02, -0.01);
					vec3 sample_col = mix(cloud_shadow_color, mid_warm, smoothstep(0.06, 0.48, q_step));
					sample_col = mix(sample_col, cloud_lit_color, smoothstep(0.46, 0.86, q_step));
					sample_col += sun_glow_color * silver_lining * beer_direct * 0.28;

					float step_alpha = 1.0 - exp(-dens * step_len * 0.0038 * cloud_density);
					accum_light += sample_col * step_alpha * transmittance;
					transmittance *= (1.0 - step_alpha);
				}
				t += step_len;
			}

			float cloud_alpha = clamp(1.0 - transmittance, 0.0, 1.0);
			// 抬高天空云层起始仰角至远山雪冠之上，留出纯净通透的晴空画布衬托雪峰剪影！
			float horizon_fade = smoothstep(0.18, 0.30, dir.y);
			vec3 cloud_col = (cloud_alpha > 0.001) ? (accum_light / cloud_alpha) : cloud_lit_color;
			cloud_col = mix(sky_horizon_color, cloud_col, mix(0.76, 1.0, horizon_fade));

			final_col = mix(final_col, cloud_col, cloud_alpha * horizon_fade);
		}

		COLOR = final_col;
	}
}
