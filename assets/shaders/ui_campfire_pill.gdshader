shader_type canvas_item;

// 篝火环绕胶囊按钮着色器：半透明琉璃渐变底色 + 顶部微光高光 + 渐变鎏金细描边 + 柔和悬浮微晕
uniform vec2 rect_size = vec2(114.0, 42.0);
uniform vec4 col_top_left : source_color = vec4(1.00, 0.96, 0.86, 0.66);
uniform vec4 col_bottom_right : source_color = vec4(0.91, 0.68, 0.36, 0.48);
uniform vec4 border_bright : source_color = vec4(1.00, 0.91, 0.68, 0.92);
uniform vec4 border_warm : source_color = vec4(0.74, 0.48, 0.24, 0.68);
uniform float hover_mix : hint_range(0.0, 1.0) = 0.0;
uniform float active_mix : hint_range(0.0, 1.0) = 0.0;
uniform float disabled_mix : hint_range(0.0, 1.0) = 0.0;

float sd_capsule(vec2 p, vec2 half_sz, float r) {
	vec2 q = abs(p) - (half_sz - vec2(r));
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 px = UV * rect_size;
	vec2 half_sz = rect_size * 0.5;
	// 留出 3px 外晕空间，防止柔和阴影被裁边
	vec2 inner_half = max(half_sz - vec2(3.0), vec2(4.0));
	float radius = min(inner_half.x, inner_half.y);
	float d = sd_capsule(px - half_sz, inner_half, radius);

	// 1. 柔和外投影微晕
	float shadow_a = (1.0 - smoothstep(0.0, 3.6, d)) * 0.24 * (1.0 - disabled_mix * 0.5);
	vec4 out_col = vec4(0.16, 0.09, 0.04, shadow_a);

	// 2. 胶囊内部半透明对角渐变（左上通透浅暖 -> 右下温润渐深）
	float fill_mask = 1.0 - smoothstep(-0.7, 0.7, d);
	if (fill_mask > 0.001) {
		float grad_t = clamp(UV.x * 0.58 + UV.y * 0.62, 0.0, 1.0);
		vec4 base_fill = mix(col_top_left, col_bottom_right, grad_t);

		// 悬停 / 选中时泛起柔和琥珀流光并略提通透亮度
		float lit = clamp(hover_mix * 0.75 + active_mix * 0.95, 0.0, 1.0);
		vec3 glow_tint = vec3(1.00, 0.94, 0.78);
		base_fill.rgb = mix(base_fill.rgb, glow_tint, lit * 0.28);
		base_fill.a = clamp(base_fill.a + lit * 0.16, 0.0, 0.86);

		// 顶部弧面玻璃高光反射带（增强透明琉璃质感）
		float top_sheen = smoothstep(0.56, 0.08, UV.y) * smoothstep(0.04, 0.24, UV.x) * smoothstep(0.96, 0.76, UV.x);
		base_fill.rgb += vec3(1.0, 0.98, 0.92) * top_sheen * (0.20 + lit * 0.12);

		// 内部边缘微微加厚（菲涅尔琉璃边感）
		float inner_rim = smoothstep(-7.0, -1.0, d);
		base_fill.a = clamp(base_fill.a + inner_rim * 0.08, 0.0, 0.90);

		// 禁用态降饱和雾化
		if (disabled_mix > 0.01) {
			float luma = dot(base_fill.rgb, vec3(0.299, 0.587, 0.114));
			base_fill.rgb = mix(base_fill.rgb, vec3(luma * 0.96), disabled_mix * 0.75);
			base_fill.a *= mix(1.0, 0.56, disabled_mix);
		}

		out_col = mix(out_col, base_fill, fill_mask);
	}

	// 3. 1.6px 渐变鎏金细边框（左上亮金 -> 右下暖铜，悬停/激活点亮）
	float border_mask = smoothstep(-2.1, -1.0, d) * (1.0 - smoothstep(-0.3, 0.8, d));
	if (border_mask > 0.001) {
		float b_grad = clamp(UV.x * 0.45 + UV.y * 0.75, 0.0, 1.0);
		vec4 b_col = mix(border_bright, border_warm, b_grad);
		float lit = clamp(hover_mix * 0.85 + active_mix, 0.0, 1.0);
		b_col = mix(b_col, vec4(1.0, 0.93, 0.72, 0.98), lit * 0.65);
		b_col.a *= mix(1.0, 0.42, disabled_mix);
		out_col = mix(out_col, b_col, border_mask * b_col.a);
	}

	COLOR = out_col;
}
