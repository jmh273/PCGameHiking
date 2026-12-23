shader_type spatial;
// 低多邊形地表:每個三角形一個面法線,依高度與坡度決定顏色。
render_mode cull_back, diffuse_lambert, specular_disabled;

varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 normal = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(normal, VIEW) < 0.0) {
		normal = -normal;
	}
	NORMAL = normal;
	float up = (INV_VIEW_MATRIX * vec4(normal, 0.0)).y;
	float patchy = hash(world.xz / 20.0) - 0.5;
	float height = world.y + patchy * 160.0;
	vec3 forest = mix(vec3(0.15, 0.28, 0.17), vec3(0.24, 0.37, 0.21), hash(world.xz / 47.0));
	vec3 juniper = vec3(0.33, 0.40, 0.24);
	vec3 rock = vec3(0.48, 0.47, 0.43) + patchy * 0.05;
	vec3 color = mix(forest, juniper, smoothstep(3350.0, 3560.0, height));
	color = mix(color, rock, smoothstep(3560.0, 3760.0, height));
	color = mix(rock, color, smoothstep(0.50, 0.66, up + patchy * 0.08));
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
