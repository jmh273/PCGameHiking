shader_type spatial;
// 埡口的雲海:緩慢翻動的雲面。與山坡相接處、離鏡頭近處與外緣淡掉。
render_mode cull_disabled, depth_draw_never, diffuse_lambert_wrap, specular_disabled, shadows_disabled;

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec2 center;
uniform float reach = 4000.0;

varying vec3 world;

float billow(vec2 p) {
	vec2 drift = vec2(TIME * 0.00035, TIME * 0.0002);
	return texture(noise_map, p / 2600.0 + drift).r * 0.6 + texture(noise_map, p / 830.0 - drift * 1.7).r * 0.4;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float high = (billow(world.xz) - 0.5) * 260.0;
	VERTEX.y += high;
	world.y += high;
}

void fragment() {
	float here = billow(world.xz);
	float e = 45.0;
	vec3 normal = normalize(vec3(here - billow(world.xz + vec2(e, 0.0)), e / 330.0, here - billow(world.xz + vec2(0.0, e))));
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	float small = texture(noise_map, world.xz / 190.0 + vec2(TIME * 0.0008)).r;
	float depth = texture(depth_map, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 behind = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, depth) * 2.0 - 1.0, 1.0);
#else
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
#endif
	float gap = VERTEX.z - behind.z / behind.w;
	float edge = 1.0 - smoothstep(reach * 0.62, reach * 0.98, distance(world.xz, center) + (small - 0.5) * 500.0);
	float near = smoothstep(120.0, 500.0, length(VERTEX));
	ALPHA = clamp(gap / 170.0, 0.0, 1.0) * edge * near * smoothstep(0.24, 0.42, here + (small - 0.5) * 0.12);
	ALBEDO = vec3(0.86, 0.88, 0.91) * (0.86 + 0.28 * small);
	BACKLIGHT = vec3(0.25);
	ROUGHNESS = 1.0;
}
