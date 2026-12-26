shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;

// 与铅笔层共用相机四边形。反向 Z 的零深度是天空，几何体按实际距离分层。
uniform sampler2D z_buffer : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D pigment : repeat_enable, filter_linear_mipmap;
uniform sampler2D normals : hint_normal_roughness_texture, filter_nearest;
uniform float intensity;
uniform vec3 sun_direction;
uniform float twilight;
uniform float brushwork;
uniform bool winter;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec3 paint_sky(vec3 ray, vec3 base) {
	float yaw = atan(ray.x, -ray.z);
	float altitude = asin(clamp(ray.y, -1.0, 1.0));
	// 以天球经纬落笔。横跨经线的重复次数取整数，冬天的扫笔更斜更长。
	float curl = sin(yaw * 3.0 + altitude * 2.1) * 0.075
			+ sin(yaw * 6.0 - altitude * 1.8) * 0.018;
	vec2 p = vec2(yaw / TAU, (altitude + curl) * 1.68);
	if (winter) {
		p.y += p.x * 7.0;
	}
	vec4 broad = textureLod(pigment, p * vec2(4.0, 1.0), 0.35);
	vec4 fine = textureLod(pigment, p * vec2(9.0, 2.0) + vec2(0.33, 0.45), 1.05);
	float bristle = (broad.r - 0.5) * 0.8 + (fine.g - 0.5) * 0.46;
	float paint = bristle * brushwork;
	float t = altitude + (base.b - base.r) * 0.09 - 0.12 * paint;
	vec3 horizon = winter ? vec3(0.36, 0.84, 2.10) : vec3(0.32, 1.58, 2.35);
	vec3 cyan = winter ? vec3(0.028, 0.058, 1.40) : vec3(0.0, 0.68, 2.4);
	vec3 top = winter ? vec3(0.040, 0.002, 0.83) : vec3(0.0, 0.063, 1.3);
	vec3 wash = mix(horizon, cyan, smoothstep(0.02, 0.32, t));
	wash = mix(wash, top, smoothstep(0.22, 0.48, t));
	wash *= exp2(paint * vec3(1.6, 2.25, 1.05));
	// 保留原体积云的体积、太阳光晕和暮色，明部有奶白刷痕，背光面偏紫。
	float mist = smoothstep(-0.28, 0.09, base.r - base.b * 0.88 + paint * 0.18);
	vec3 cloud = mix(vec3(0.26, 0.43, 1.05), vec3(1.94, 1.78, 1.49),
			smoothstep(0.34, 0.96, base.r + paint * 0.28));
	vec3 color = mix(wash, cloud, mist);
	color += max(base - vec3(1.0), vec3(0.0));
	float dash = smoothstep(0.15, 0.305, bristle) * brushwork;
	color = mix(color, vec3(1.43, 1.75, 2.0), dash * (0.64 + 0.32 * fine.a));
	// 太阳方位跟随场景日光。暮色只扩散到朝阳方向，背光天空仍保留蓝色。
	float facing = max(0.0, dot(sun_direction, ray));
	float glow = pow(facing, 7.0) * (0.21 + 0.60 * twilight);
	vec3 rim = mix(vec3(1.67, 1.61, 1.28), vec3(2.23, 1.30, 0.53), twilight);
	color = mix(color, rim, glow * (0.89 + paint * 0.28));
	color += (pow(facing, 58.0) * 0.56 + smoothstep(0.998, 0.999, facing)) * rim;
	return color;
}

void fragment() {
	float z = textureLod(z_buffer, SCREEN_UV, 0.0).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 world_ray = mat3(INV_VIEW_MATRIX) * (view.xyz / view.w);
	vec3 ray = normalize(world_ray);
	vec3 base = textureLod(scene, SCREEN_UV, 0.0).rgb;
	if (z <= 0.0) {
		ALBEDO = paint_sky(ray, base);
		ALPHA = intensity * smoothstep(-0.025, 0.10, ray.y);
	} else {
		// 岩壁、山坡和远山共用世界坐标的厚涂纹理，近处保留原来的细节。
		float distance_m = length(world_ray);
		vec3 world = INV_VIEW_MATRIX[3].xyz + world_ray;
		// 三向投影避免侧崖上拉出长条。随距离滤去比像素还细的纹理。
		vec3 n = textureLod(normals, SCREEN_UV, 0.0).xyz * 2.0 - 1.0;
		vec3 weights = abs(mat3(INV_VIEW_MATRIX) * n);
		weights *= weights;
		weights /= max(dot(weights, vec3(1.0)), 0.001);
		float lod = clamp(log2(max(1.0, distance_m * 0.155)), 0.0, 6.5);
		vec3 p = world * 0.073;
		vec3 strokes = vec3(textureLod(pigment, p.zy, lod).r,
				textureLod(pigment, p.xz, lod).g, textureLod(pigment, p.xy, lod).r);
		float bright = smoothstep(0.21, 0.82, dot(strokes, weights));
		vec3 tint = mix(vec3(0.46, 0.72, 0.96), vec3(1.52, 1.32, 1.02), bright);
		float air = smoothstep(42.0, 165.0, distance_m);
		vec3 haze = mix(vec3(0.39, 0.53, 0.95), vec3(1.0, 0.74, 0.74), twilight * 0.47);
		vec3 wash = base * mix(vec3(1.0), tint, brushwork);
		ALBEDO = mix(wash, haze, air * (0.39 + 0.14 * bright));
		ALPHA = intensity * smoothstep(7.0, 14.5, distance_m) * mix(0.46, 0.52, air);
	}
}
