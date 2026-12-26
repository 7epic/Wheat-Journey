shader_type canvas_item;

// 低生存属性四周极窄边缘柔和泛红呼吸着色器（紧贴屏幕最外缘，画面主体完全通透不抢戏）
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float edge_reach : hint_range(0.04, 0.22) = 0.09;
uniform vec4 inner_color : source_color = vec4(0.86, 0.14, 0.11, 1.0);
uniform vec4 outer_color : source_color = vec4(0.56, 0.04, 0.05, 1.0);

void fragment() {
	vec2 uv = UV;
	// 到四条屏幕边缘的归一化距离（0=紧贴边缘，0.5=屏幕中心）
	float dist_x = min(uv.x, 1.0 - uv.x);
	float dist_y = min(uv.y, 1.0 - uv.y);

	// 仅贴合四边极窄外缘，随呼吸极轻微收放
	float reach = edge_reach * mix(0.86, 1.08, pulse);
	float edge_x = 1.0 - smoothstep(0.0, reach * 0.72, dist_x);
	float edge_y = 1.0 - smoothstep(0.0, reach, dist_y);
	float rect_mask = 1.0 - (1.0 - edge_x) * (1.0 - edge_y);

	// 仅在极远四角做轻微圆角补柔，绝不向画面中部侵入
	vec2 centered = (uv - vec2(0.5)) * vec2(1.05, 1.0);
	float corner_soft = smoothstep(0.62, 0.88, length(centered));

	// 轻微低频边缘柔化，避免机械直边
	float angle = atan(uv.y - 0.5, uv.x - 0.5);
	float organic = 1.0 + 0.05 * sin(angle * 6.0 + pulse * 0.9);

	float mask = clamp((rect_mask * 0.90 + corner_soft * 0.16) * organic, 0.0, 1.0);
	mask = pow(mask, 1.85);

	vec3 col = mix(inner_color.rgb, outer_color.rgb, clamp(mask * 1.1, 0.0, 1.0));
	float alpha = mask * intensity * mix(0.18, 0.72, pulse);
	COLOR = vec4(col, clamp(alpha, 0.0, 0.38));
}
