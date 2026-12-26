shader_type canvas_item;
render_mode unshaded, blend_disabled;

// 在项目的 SDR 画布中处理已经过 AgX 映射的颜色，所有色标均为显示空间数值。
uniform sampler2D frame : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength : hint_range(0.0, 1.0);
uniform float brushwork : hint_range(0.0, 1.0);
uniform float foliage : hint_range(0.0, 1.0);
uniform float skylight : hint_range(0.0, 1.0);
uniform bool winter;

float value_of(vec3 paint) {
	return dot(paint, vec3(0.24, 0.66, 0.10));
}

// 笔锋选取同一色块里的邻色，遇到人物外轮廓、花梗和墨线时收住。
vec4 load_paint(vec3 core, vec2 sample_uv) {
	vec3 c = textureLod(frame, sample_uv, 0.0).rgb;
	vec3 d = c - core;
	float w = 1.0 / (1.0 + 22.0 * dot(d, d));
	return vec4(c, 1.0) * w * w;
}

vec3 stroke(vec2 uv, vec2 step_uv, vec3 center, out float relief) {
	vec3 a = textureLod(frame, uv - step_uv, 0.0).rgb;
	vec3 b = textureLod(frame, uv + vec2(step_uv.x, -step_uv.y), 0.0).rgb;
	vec3 c = textureLod(frame, uv + vec2(-step_uv.x, step_uv.y), 0.0).rgb;
	vec3 d = textureLod(frame, uv + step_uv, 0.0).rgb;
	float diagonal = value_of(a - d);
	float crosswise = value_of(b - c);
	vec2 tangent = vec2(diagonal + crosswise, crosswise - diagonal);
	tangent /= max(length(tangent), 0.018);
	vec2 offset = step_uv * tangent * 1.68;
	vec4 wet = vec4(center, 1.0);
	wet += load_paint(center, uv + offset);
	wet += load_paint(center, uv - offset);
	wet += load_paint(center, uv + offset * 0.46);
	wet += load_paint(center, uv - offset * 0.46);
	relief = clamp(value_of(center - (a + b + c + d) * 0.25), -0.08, 0.08);
	return mix(center, wet.rgb / wet.w, brushwork);
}

// 同一片草用孔雀蓝、翡翠绿、柠檬黄三种颜料。偏黄端保留麦田和秋叶。
vec3 meadow(vec3 c, float y) {
	float cool = smoothstep(0.01, 0.23, c.g - c.r);
	float warm = smoothstep(-0.17, 0.045, c.r - c.g);
	float sun = y + 0.14 * warm - 0.18 * cool - 0.26 * c.b;
	vec3 shade = mix(vec3(0.045, 0.105, 0.285), vec3(0.015, 0.465, 0.405),
			smoothstep(0.11, 0.47, y));
	vec3 leaf = mix(vec3(0.02, 0.64, 0.355), vec3(0.46, 0.834, 0.27),
			smoothstep(0.40, 0.85, sun));
	vec3 field = mix(shade, leaf, smoothstep(0.35, 0.73, y));
	field = mix(field, vec3(1.0, 0.90, 0.28), smoothstep(0.72, 0.99, sun));
	return field + (c - vec3(y)) * 0.14 + (y - value_of(field)) * 0.24;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 src = textureLod(frame, uv, 0.0).rgb;
	vec2 px = SCREEN_PIXEL_SIZE * clamp(1.0 / (SCREEN_PIXEL_SIZE.y * 860.0), 0.78, 2.1);
	float relief;
	vec3 c = stroke(uv, px * 1.7, src, relief);
	float y = value_of(c);
	float light = smoothstep(0.38, 0.86, y);
	float shadow = 1.0 - smoothstep(0.14, 0.49, y);
	float yellow = c.g - c.b;
	float green = c.g - c.r;
	float blue = c.b - c.r;
	float field = smoothstep(-0.048, 0.057, green) * smoothstep(0.005, 0.145, yellow);
	float cool = smoothstep(0.045, 0.28, blue) * smoothstep(0.015, 0.16, c.b - c.g);
	float gold = smoothstep(0.21, 0.46, yellow) * smoothstep(0.08, 0.21, -green);
	float warm = smoothstep(0.04, 0.17, -green) * (1.0 - smoothstep(0.17, 0.32, yellow));

	// 靛蓝暗部，保留红棕发丝与肤色。亮部用颜料本身的互补色形成对照。
	vec3 col = mix(vec3(y), c, 1.18);
	col += vec3(0.043, 0.036, -0.017) * light;
	col = mix(col, col * vec3(0.70, 0.84, 1.08) + vec3(0.008, 0.001, 0.076), shadow * 0.76);
	col = mix(col, meadow(c, y), field * foliage * 0.795);
	col += vec3(0.042, 0.128, -0.126) * gold * light;
	col += vec3(0.047, 0.041, 0.034) * warm * smoothstep(0.2, 0.50, y);
	// 水影保留明暗波纹。高光越亮，越偏向天青。
	vec3 water = mix(vec3(0.045, 0.16, 0.64), vec3(0.015, 0.60, 0.98), smoothstep(0.30, 0.69, y));
	water = mix(water, vec3(0.72, 0.96, 1.0), smoothstep(0.57, 0.88, y));
	col = mix(col, water, cool * smoothstep(0.18, 0.52, y) * 0.48 * skylight);
	float clear = smoothstep(0.09, 0.29, blue) * smoothstep(0.28, 0.56, c.g);
	col += vec3(-0.116, 0.064, 0.095) * clear * skylight;
	if (winter) {
		float frost = smoothstep(0.53, 0.79, y) * (1.0 - smoothstep(0.08, 0.24, abs(yellow)));
		vec3 snow = mix(vec3(0.35, 0.48, 0.97), vec3(1.0, 0.996, 0.99), smoothstep(0.66, 0.927, y - blue * 0.42));
		col = mix(col, snow, frost * 0.72);
	}

	// 高明度的暖白反光留出纸色。
	col += vec3(0.047, 0.046, 0.066) * smoothstep(0.815, 0.94, y) * (winter ? 0.32 : 1.0)
			* (1.0 - smoothstep(0.08, 0.24, abs(blue)));
	col += relief * vec3(0.50, 0.39, 0.24) * brushwork;
	COLOR = vec4(mix(src, clamp(col, vec3(0.0), vec3(1.0)), strength), 1.0);
}
