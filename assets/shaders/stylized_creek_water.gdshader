shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_schlick_ggx;

// 《麦穗与爱情》V5.1 真实流体动感手绘溪流 Shader
// 1) 彻底消灭固定僵硬直岸线：精确解析有符号水深 + 深度缓冲双源融合，多层行进水波驱动岸边水缘持续自然“呼吸”拍岸、进退与蕾丝白沫消长！
// 2) 真实泊肃叶流速场 + 旋度涡流 + 双相位 Flow-Map 平流：河心快流、近岸慢流卷涡，顺弯道奔流丝滑无拉伸！
// 3) 防串色折射 + 水底流动阳光焦散 + 自定义手绘光影：绝不二次照亮河床，彻底告别僵硬大块死白塑料反光斑！
// 4) 岩石/芦苇/桥桩遇水自动生起动态水花泡沫领圈（精准避开深层游鱼不盖白斑）；冬季平滑冻结为冰蓝裂纹霜河。

uniform sampler2D water_horiz_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D DEPTH_TEXTURE : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;

uniform vec3 deep_slate_col  : source_color = vec3(0.10, 0.34, 0.72); // 浓郁群青深水河心
uniform vec3 teal_wash_col   : source_color = vec3(0.18, 0.62, 0.78); // 通透天青流动波带
uniform vec3 shallow_col     : source_color = vec3(0.28, 0.72, 0.70); // 浅滩翡翠青绿
uniform vec3 sky_reflect_col : source_color = vec3(0.76, 0.89, 0.99); // 天光画纸倒影
uniform vec3 ripple_col      : source_color = vec3(0.99, 0.97, 0.90); // 暖奶油流动浪花与拍岸白沫
uniform vec3 bank_shade_col  : source_color = vec3(0.14, 0.25, 0.48); // 近岸湿润靛青暗影
uniform vec3 ice_col         : source_color = vec3(0.78, 0.88, 0.97);
uniform float flow_speed     : hint_range(0.0, 3.0) = 0.72;
uniform float freeze_amount  : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_wpos;
varying vec2 v_uv;          // x: [0..1] across stream (0.5=center), y: continuous stream arc-length
varying float v_depth_geo;  // exact signed water depth (m): >0 submerged, <0 draped swash skirt on bank
varying float v_creek_pres; // smooth creek presence [0..1]
varying vec2 v_flow_dir;    // world XZ downstream flow unit vector

// 无方格 2D Simplex 连续流体噪声（零像素网格！）
vec3 _m289_3(vec3 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec2 _m289_2(vec2 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec3 _perm3(vec3 x)  { return _m289_3(((x * 34.0) + 1.0) * x); }

float snoise2(vec2 v) {
	const vec4 C = vec4(0.211324865405187, 0.366025403784439, -0.577350269189626, 0.024390243902439);
	vec2 i = floor(v + dot(v, C.yy));
	vec2 x0 = v - i + dot(i, C.xx);
	vec2 i1 = (x0.x > x0.y) ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	vec4 x12 = x0.xyxy + C.xxzz;
	x12.xy -= i1;
	i = _m289_2(i);
	vec3 p = _perm3(_perm3(i.y + vec3(0.0, i1.y, 1.0)) + i.x + vec3(0.0, i1.x, 1.0));
	vec3 m = max(0.5 - vec3(dot(x0, x0), dot(x12.xy, x12.xy), dot(x12.zw, x12.zw)), 0.0);
	m = m * m;
	m = m * m;
	vec3 x = 2.0 * fract(p * C.www) - 1.0;
	vec3 h = abs(x) - 0.5;
	vec3 ox = floor(x + 0.5);
	vec3 a0 = x - ox;
	m *= 1.79284291400159 - 0.85373472095314 * (a0 * a0 + h * h);
	vec3 g;
	g.x = a0.x * x0.x + h.x * x0.y;
	g.yz = a0.yz * x12.xz + h.yz * x12.yw;
	return clamp(0.5 + 65.0 * dot(m, g), 0.0, 1.0);
}

// 流体波高场：随流向平流叠加交叉行波（顶点真实微动 + 像素解析波面法线同源！）
float fluid_wave_height(vec2 p, vec2 fdir, float t) {
	vec2 fperp = vec2(-fdir.y, fdir.x);
	float along = dot(p, fdir);
	float across = dot(p, fperp);

	float n_warp = snoise2(p * 0.48 - fdir * t * 0.65);
	float w1 = sin(along * 2.35 - t * 3.15 + n_warp * 3.8);
	float w2 = sin(along * 4.60 + across * 2.35 - t * 4.25 + snoise2(p * 1.05 - fdir * t * 1.15) * 2.5);
	float w3 = (snoise2(vec2(across * 1.75, along * 0.95 - t * 1.45)) - 0.5) * 2.0;
	return (w1 * 0.44 + w2 * 0.30 + w3 * 0.26);
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_uv = UV;
	v_depth_geo = COLOR.r * 1.25 - 0.25;
	v_creek_pres = COLOR.g;
	vec2 fd = vec2(COLOR.b * 2.0 - 1.0, COLOR.a * 2.0 - 1.0);
	v_flow_dir = (length(fd) > 0.01) ? normalize(fd) : vec2(0.0, -1.0);

	float live = 1.0 - freeze_amount;
	float t = TIME * max(flow_speed, 0.35) * 1.35 * live;
	// 深水中心流畅起伏 2.8cm，紧贴浅岸坡面收敛至 2mm 液面张力贴合（彻底消除陡岸翘起凸角，岸缘进退全由精细片元波浪驱动！）
	float wave_amp = mix(0.002, 0.028, smoothstep(0.02, 0.36, v_depth_geo));
	float wh = fluid_wave_height(v_wpos.xz, v_flow_dir, t);
	VERTEX.y += wh * wave_amp * live;
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float live = 1.0 - freeze_amount;
	float spd = max(flow_speed, 0.35) * 1.35;
	float t = TIME * spd * live;

	vec2 fdir = normalize(v_flow_dir);
	vec2 fperp = vec2(-fdir.y, fdir.x);
	float across_center = abs(v_uv.x - 0.5) * 2.0; // 0=河心, 1=岸外缘

	// -------------------------------------------------------------------------
	// 1) 真实泊肃叶流速场 + 旋度涡流（河心流得快，近岸流得慢并卷起自然回旋涟漪！）
	// -------------------------------------------------------------------------
	float center_vel = mix(1.22, 0.40, smoothstep(0.15, 0.90, across_center));
	float eddy_a = snoise2(v_wpos.xz * 0.55 - fdir * t * 0.44);
	float eddy_b = snoise2(v_wpos.xz * 1.30 - fdir * t * 0.90 + vec2(4.7, 2.3));
	vec2 swirl_vel = fdir * center_vel + fperp * ((eddy_a - 0.5) * 0.68 + (eddy_b - 0.5) * 0.36);

	// -------------------------------------------------------------------------
	// 2) 双源水深：精确解析有符号水深 + GPU 深度缓冲障碍物检测（石块/芦苇/桥桩自动起浪圈！）
	// -------------------------------------------------------------------------
	float raw_depth = texture(DEPTH_TEXTURE, SCREEN_UV).r;
	vec4 upos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	float scene_view_z = -(upos.z / max(upos.w, 0.0001));
	float water_view_z = -VERTEX.z;
	float depth_buf_diff = max(0.0, scene_view_z - water_view_z);

	// -------------------------------------------------------------------------
	// 3) 活生生的呼吸拍岸动态水缘（彻底消除固定直边！水缘沿坡持续有机吞吐、拍岸、退涌！）
	// -------------------------------------------------------------------------
	float along = dot(v_wpos.xz, fdir);
	float across = dot(v_wpos.xz, fperp);

	// 顺岸行进的拍岸浪涌（不同河段交替上涌与退回，清晰呈现真正流体进退感！）
	float surge_wave = sin(along * 1.42 - t * 2.35 + eddy_a * 5.2);
	float lap_swell  = surge_wave * 0.072;
	float lap_tongue = (snoise2(vec2(across * 1.10, along * 0.78 - t * 0.76)) - 0.46) * 0.135;
	float lap_micro  = (snoise2(vec2(across * 2.95 + t * 0.32, along * 1.95 - t * 1.38)) - 0.50) * 0.055;
	float lap_wave = (lap_swell + lap_tongue + lap_micro) * live;

	// 有机弯曲水岸线（彻底打破几何直线尺，每处河岸都是柔和自然的蜿蜒水湾与小舌！）
	float organic_bank = (snoise2(v_wpos.xz * 0.82 + vec2(3.1, 7.4)) - 0.5) * 0.135
	                   + (snoise2(v_wpos.xz * 2.25 + vec2(8.6, 1.9)) - 0.5) * 0.052;

	float d_dyn = v_depth_geo + lap_wave + organic_bank;

	// -------------------------------------------------------------------------
	// 4) 双相位 Flow-Map 流体平流采样（丝滑连续流动，沿弯曲河道奔涌不拉伸！）
	// -------------------------------------------------------------------------
	float flow_cyc = t * 0.36;
	float ph0 = fract(flow_cyc);
	float ph1 = fract(flow_cyc + 0.5);
	float flow_blend = abs(2.0 * ph0 - 1.0);

	vec2 base_stream_uv = vec2(across * 0.22, along * 0.16);
	vec2 uv0 = base_stream_uv - vec2(dot(swirl_vel, fperp), dot(swirl_vel, fdir)) * ph0 * 0.62;
	vec2 uv1 = base_stream_uv - vec2(dot(swirl_vel, fperp), dot(swirl_vel, fdir)) * ph1 * 0.62 + vec2(0.37, 0.61);

	vec3 w_a = texture(water_horiz_tex, uv0).rgb;
	vec3 w_b = texture(water_horiz_tex, uv1).rgb;
	vec3 w_flow = mix(w_a, w_b, flow_blend);

	// 二层高频流动水丝（沿流向拉长的丝绸状清流纹理）
	float streak_n1 = snoise2(vec2(across * 2.45 + (eddy_a - 0.5) * 1.45, along * 0.66 - t * 1.52 * center_vel));
	float streak_n2 = snoise2(vec2(across * 4.40 - (eddy_b - 0.5) * 1.25, along * 1.22 - t * 2.25 * center_vel));
	float flow_streaks = streak_n1 * 0.58 + streak_n2 * 0.42;

	// -------------------------------------------------------------------------
	// 5) 真实解析流体波面法线（彻底打破大片僵硬白光斑，碎作灵动跳耀的液态水波鳞光！）
	// -------------------------------------------------------------------------
	float eps = 0.08;
	float h_c = fluid_wave_height(v_wpos.xz, fdir, t);
	float h_x = fluid_wave_height(v_wpos.xz + vec2(eps, 0.0), fdir, t);
	float h_z = fluid_wave_height(v_wpos.xz + vec2(0.0, eps), fdir, t);
	float ripple_slope_x = (h_c - h_x) / eps * 0.24 + (streak_n2 - 0.5) * 0.16;
	float ripple_slope_z = (h_c - h_z) / eps * 0.24 + (w_flow.g - 0.5) * 0.14;
	vec3 world_n = normalize(vec3(ripple_slope_x * live, 1.0, ripple_slope_z * live));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 2.3);

	// -------------------------------------------------------------------------
	// 6) 防前景串色的水下折射 + 阳光流动焦散（清澈透出随波轻晃的河床鹅卵石与游鱼！）
	// -------------------------------------------------------------------------
	float refract_str = clamp(d_dyn * 0.030, 0.0, 0.015) * live;
	vec2 cand_uv = clamp(SCREEN_UV + vec2(ripple_slope_x, ripple_slope_z) * refract_str, vec2(0.002), vec2(0.998));
	float raw_depth_refr = texture(DEPTH_TEXTURE, cand_uv).r;
	vec4 upos_r = INV_PROJECTION_MATRIX * vec4(cand_uv * 2.0 - 1.0, raw_depth_refr, 1.0);
	float refr_view_z = -(upos_r.z / max(upos_r.w, 0.0001));
	// 若折射偏移采样到了水面之上/前方的物体（如芦苇/角色腿部/桥栏），自动退回 SCREEN_UV 零串色！
	vec2 safe_uv = (refr_view_z > water_view_z - 0.02) ? cand_uv : SCREEN_UV;
	vec3 under_col = texture(SCREEN_TEXTURE, safe_uv).rgb;

	// 浅滩晃动的暖金阳光焦散网纹（让河底与草岸在水下真正活起来！）
	float caust_a = snoise2(vec2(across * 3.0 + h_c * 0.38, along * 2.0 - t * 1.18));
	float caust_b = snoise2(vec2(across * 3.5 - h_c * 0.32 + 3.2, along * 2.4 - t * 0.88));
	float caust_net = pow(clamp(1.0 - abs(caust_a - caust_b) * 3.2, 0.0, 1.0), 2.3);
	float shallow_vis = smoothstep(0.005, 0.09, d_dyn) * (1.0 - smoothstep(0.24, 0.62, d_dyn));
	under_col = under_col * mix(vec3(1.0), vec3(0.84, 0.94, 0.98), smoothstep(0.0, 0.22, d_dyn))
	          + vec3(0.42, 0.46, 0.34) * caust_net * shallow_vis * 0.60 * live;

	// -------------------------------------------------------------------------
	// 7) 莫奈/吉卜力水粉多层水色（浅滩翡翠清透 -> 流动天青 -> 河心浓郁群青）
	// -------------------------------------------------------------------------
	float depth_t = smoothstep(0.04, 0.56, d_dyn);
	float stroke_t = smoothstep(0.22, 0.78, w_flow.r * 0.50 + flow_streaks * 0.50);
	vec3 mid_water = mix(deep_slate_col, teal_wash_col, stroke_t * 0.72 + (1.0 - depth_t) * 0.28);
	vec3 water_c = mix(shallow_col, mid_water, smoothstep(0.02, 0.28, d_dyn));

	// 旋涡冷靛青暗部
	float deep_swirl = smoothstep(0.55, 0.20, w_flow.b * 0.6 + eddy_a * 0.4) * smoothstep(0.14, 0.42, d_dyn);
	water_c = mix(water_c, bank_shade_col, deep_swirl * 0.30);

	// 柔和流动天光倒影（跟随波面碎动，绝不成块反白！）
	float sky_band = smoothstep(0.42, 0.78, w_flow.r * 0.55 + (h_c * 0.5 + 0.5) * 0.45) * (0.14 + 0.36 * fresnel) * smoothstep(0.06, 0.24, d_dyn);
	water_c = mix(water_c, sky_reflect_col, sky_band * 0.66);

	// -------------------------------------------------------------------------
	// 8) 严格锚定真实河岸的呼吸拍岸泡沫带 + 轻盈推岸水纹 + 遇石浪圈 + 顺流丝绸水纹！
	//    通过 bank_proximity 严格限制拍岸泡沫只生于左右真实水岸，彻底杜绝浅滩河心出现斑马环！
	// -------------------------------------------------------------------------
	float bank_proximity = smoothstep(0.30, 0.68, across_center);
	float surge_boost = clamp(surge_wave * 0.52 + 0.76, 0.34, 1.24);
	float lace_pattern = snoise2(vec2(across * 5.6 + eddy_b * 1.5, along * 3.6 - t * 1.45));
	float fine_bubble  = snoise2(vec2(across * 10.5 - t * 0.4, along * 8.2 - t * 2.10));

	// a) 紧贴水缘的半透呼吸拍岸蕾丝水沫（只沿左右真实岸线随浪涌优雅吞吐、破碎、消散）
	float shore_foam_band = smoothstep(0.006, 0.028, d_dyn) * (1.0 - smoothstep(0.044, 0.125 * surge_boost, d_dyn)) * bank_proximity;
	float shore_foam = shore_foam_band * smoothstep(0.32, 0.78, lace_pattern * 0.70 + fine_bubble * 0.30 + surge_boost * 0.14);

	// b) 轻盈顺流推岸细波线（沿岸边微距荡开的柔细手绘白丝，绝不成块不画等高线斑马圈！）
	float rip_phase = sin(across_center * 14.0 - t * 3.4 + eddy_a * 4.2 + along * 0.85) * 0.5 + 0.5;
	float shore_ripple = smoothstep(0.76, 0.96, rip_phase) * smoothstep(0.035, 0.095, d_dyn) * (1.0 - smoothstep(0.11, 0.24, d_dyn)) * bank_proximity * smoothstep(0.38, 0.76, lace_pattern);

	// c) 河中石块/桥桩/芦苇遇阻白沫领圈（严控 depth_buf_diff < 0.085，仅在真实穿水障碍物处轻起水花）
	float obs_ring = (1.0 - smoothstep(0.012, 0.085, depth_buf_diff)) * smoothstep(0.16, 0.32, v_depth_geo);
	float obs_foam = obs_ring * smoothstep(0.36, 0.76, lace_pattern + 0.14);

	// d) 河心顺流拉长的丝绸状清流白纹（纤细优雅的流动水丝，赋予充沛流动速度感而不抢戏！）
	float ribbon_mask = smoothstep(0.68, 0.90, flow_streaks) * smoothstep(0.50, 0.84, w_flow.g + 0.14) * smoothstep(0.10, 0.28, d_dyn);
	float center_ribbon = ribbon_mask * mix(0.42, 0.18, bank_proximity);

	float total_foam = clamp(max(max(shore_foam * 0.76, shore_ripple * 0.44), max(obs_foam * 0.68, center_ribbon)), 0.0, 0.82) * live;
	water_c = mix(water_c, ripple_col, total_foam);

	// e) 碎银跳动阳光水波星点（彻底取代大块模糊白高光！）
	float glint_n = smoothstep(0.74, 0.94, streak_n2 * 0.58 + (h_c * 0.5 + 0.5) * 0.42);
	float sparkle = glint_n * (0.32 + 0.68 * fresnel) * smoothstep(0.07, 0.22, d_dyn) * live;

	// 冬季冻结冰河：纤细晶莹冰裂纹线 + 岸缘轻霜（彻底消除白色圆斑！）
	float ice_n1 = abs(snoise2(v_wpos.xz * 0.85 + vec2(1.7, 3.2)) - 0.5);
	float ice_n2 = abs(snoise2(v_wpos.xz * 1.95 + vec2(6.4, 2.1)) - 0.5);
	float ice_crack_line = (1.0 - smoothstep(0.008, 0.036, ice_n1)) * 0.75 + (1.0 - smoothstep(0.006, 0.028, ice_n2)) * 0.45;
	float frost_rim = smoothstep(0.48, 0.86, across_center + (eddy_a - 0.5) * 0.28) * 0.52;
	vec3 ice_base = mix(ice_col * 0.82, vec3(0.66, 0.80, 0.95), smoothstep(0.25, 0.75, eddy_a));
	vec3 frozen_c = mix(ice_base, ripple_col, clamp(frost_rim + ice_crack_line * 0.42 + w_flow.r * 0.12, 0.0, 0.88));

	// 水体吸收系数：紧贴水边仅 12% 吸收（88% 透出湿润折射鹅卵石与草岸！），向河心平滑渐深至 74%，白沫处提升覆盖
	float absorb = clamp(0.10 + smoothstep(0.01, 0.52, d_dyn) * 0.62 + fresnel * 0.14 + total_foam * 0.38, 0.10, 0.94);
	absorb = mix(absorb, 0.84, freeze_amount);

	// 关键架构：仅水体自身颜色进入 ALBEDO 接受手绘太阳受光；已经完成光照的折射河床(under_col)通过 EMISSION 透传绝不二次过曝！
	vec3 water_body_lit_col = mix(water_c, frozen_c, freeze_amount);
	ALBEDO = water_body_lit_col * absorb;
	EMISSION = under_col * (1.0 - absorb)
	         + water_body_lit_col * absorb * mix(0.14, 0.12, freeze_amount)
	         + vec3(1.04, 0.96, 0.74) * sparkle * 0.58;

	METALLIC = 0.0;
	// 通过内置 ROUGHNESS 安全向 light() 传递泡沫/结冰抑制权重（绝不跨阶段读写未初始化 varying！）
	ROUGHNESS = clamp(0.18 + total_foam * 0.78 + freeze_amount * 0.78, 0.18, 0.98);
	SPECULAR = 0.0;

	// 极柔顺流体湿润边缘透明羽化：外缘 5.5cm 清透湿润渐显（绝无硬边白皮感！）
	float edge_feather = smoothstep(-0.010, 0.062, d_dyn);
	float presence_alpha = smoothstep(0.10, 0.32, v_creek_pres);
	ALPHA = clamp(edge_feather * presence_alpha, 0.0, 0.98);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// 受控手绘水粉水面受光 + 仅沿波峰碎裂的暖金细鳞高光（彻底杜绝大块惨白玻璃反光斑！）
		float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
		float soft_lit = mix(0.68, 1.04, smoothstep(0.10, 0.78, ndl));
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * soft_lit * 0.62;

		vec3 h_vec = normalize(LIGHT + VIEW);
		float ndh = max(dot(NORMAL, h_vec), 0.0);
		float spec_mask = clamp(1.0 - (ROUGHNESS - 0.18) / 0.75, 0.0, 1.0);
		float micro_spec = clamp(pow(ndh, 110.0) * spec_mask, 0.0, 1.0);
		SPECULAR_LIGHT += vec3(1.0, 0.96, 0.82) * LIGHT_COLOR * micro_spec * 0.42;
	}
}
