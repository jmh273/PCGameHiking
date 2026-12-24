shader_type spatial;
// 瀑布的水:一條條往下流的白色水絲,邊緣散開。UV.x 橫向 0 到 1,UV.y 為離頂端的公尺數。
render_mode cull_disabled, depth_draw_never, specular_disabled, shadows_disabled;

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform float width = 2.0;

void fragment() {
	float fall = TIME * 0.55;
	float strand = texture(noise_map, vec2(UV.x * width * 0.55, UV.y * 0.035 - fall)).r;
	float fine = texture(noise_map, vec2(UV.x * width * 1.7 + 0.3, UV.y * 0.09 - fall * 1.7)).r;
	float side = 1.0 - pow(abs(UV.x * 2.0 - 1.0), 2.5);
	float body = strand * 0.6 + fine * 0.4;
	ALPHA = clamp(smoothstep(0.28, 0.62, body + side * 0.35 - 0.22) * side * 1.15, 0.0, 0.92);
	ALBEDO = mix(vec3(0.50, 0.58, 0.62), vec3(0.86, 0.90, 0.92), smoothstep(0.35, 0.7, body));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 0.7;
}
