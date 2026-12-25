shader_type spatial;
// 大霸這類岩塔:近水平的厚層砂岩夾暗色薄層,直的節理,平緩處積著碎屑與矮灌叢。
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D rock_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;

varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
}

void fragment() {
	vec3 weight = pow(abs(face), vec3(4.0));
	weight /= weight.x + weight.y + weight.z;
	float away = distance(world, CAMERA_POSITION_WORLD);
	vec3 close = texture(rock_map, world.zy / 4.0).rgb * weight.x + texture(rock_map, world.xz / 4.0).rgb * weight.y + texture(rock_map, world.xy / 4.0).rgb * weight.z;
	vec3 wide = texture(rock_map, world.zy / 37.0).rgb * weight.x + texture(rock_map, world.xz / 37.0).rgb * weight.y + texture(rock_map, world.xy / 37.0).rgb * weight.z;
	vec3 rock = mix(close, wide, 0.2 + 0.6 * smoothstep(20.0, 160.0, away));
	rock = mix(rock, vec3(dot(rock, vec3(0.3, 0.6, 0.1))), 0.75) * vec3(0.62, 0.61, 0.61);
	float along = world.x + world.z;
	float middle = texture(noise_map, vec2(along, world.y) / 140.0).r;
	float bed = world.y + (middle - 0.5) * 5.0;
	float layers = texture(noise_map, vec2(along * 0.35, bed * 9.0) / 700.0).r * 0.6 + texture(noise_map, vec2(along * 0.3, bed * 12.0) / 300.0).r * 0.4;
	rock *= mix(1.14, 0.66, smoothstep(0.56, 0.40, layers));
	// 直的水痕與節理。
	rock *= mix(0.88, 1.04, smoothstep(0.34, 0.52, texture(noise_map, vec2(along * 6.0, world.y * 0.45) / 260.0).r));
	rock = mix(rock, rock * vec3(1.18, 1.02, 0.84), 0.4 * smoothstep(0.52, 0.66, texture(noise_map, vec2(along, world.y * 1.6) / 210.0).r));
	float small = texture(noise_map, world.xz / 17.0).r;
	float ledge = smoothstep(0.62, 0.85, abs(face.y) + (small - 0.5) * 0.4);
	vec3 green = vec3(0.060, 0.080, 0.040) * (0.7 + small * 0.9);
	ALBEDO = mix(rock, mix(rock * 0.9, green, smoothstep(0.42, 0.55, small)), ledge);
	vec2 bump = (texture(rock_normal, world.zy / 4.0).xy * weight.x + texture(rock_normal, world.xz / 4.0).xy * weight.y + texture(rock_normal, world.xy / 4.0).xy * weight.z) * 2.0 - 1.0;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump.x, bump.y, bump.x, 0.0)).xyz * 0.6 * (1.0 - smoothstep(30.0, 140.0, away)));
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
