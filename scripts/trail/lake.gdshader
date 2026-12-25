shader_type spatial;
// 高山湖的水面:淺處帶青綠,中央深藍,映著天空。UV.x 由湖心 0 到水邊 1。
render_mode cull_disabled, specular_schlick_ggx, shadows_disabled;

uniform vec3 shallow_color = vec3(0.120, 0.250, 0.230);
uniform vec3 deep_color = vec3(0.030, 0.160, 0.230);
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float swell(vec2 at) {
	return texture(noise_map, at / 9.0 + vec2(TIME * 0.012, TIME * 0.007)).r + texture(noise_map, at / 3.7 - vec2(TIME * 0.016, TIME * -0.011)).r * 0.6;
}

void fragment() {
	float away = distance(world, CAMERA_POSITION_WORLD);
	vec2 e = vec2(0.35, 0.0);
	float here = swell(world.xz);
	vec2 tilt = vec2(swell(world.xz + e.xy) - here, swell(world.xz + e.yx) - here) * 0.35 * (1.0 - smoothstep(25.0, 160.0, away));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-tilt.x, 1.0, -tilt.y)), 0.0)).xyz);
	float broad = texture(noise_map, world.xz / 170.0).r;
	float deep = 1.0 - smoothstep(0.55, 1.0, UV.x + (broad - 0.5) * 0.25);
	ALBEDO = mix(shallow_color, deep_color, deep);
	// 陽光照進水裡的顏色,不受水面方向影響。
	EMISSION = ALBEDO * 0.10;
	ROUGHNESS = 0.10;
	SPECULAR = 0.55;
}
