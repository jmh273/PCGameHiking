shader_type spatial;
// 植物貼片:透明裁切、背光透亮、隨風擺動。COLOR.r 為明暗,COLOR.a 為擺動幅度。
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float cut = 0.4;
// 從正上方看交叉貼片會像星形,俯視時淡出。
uniform float fade_above = 0.0;
global uniform float wind_force;

varying float shade;
varying float vary;

void vertex() {
	shade = COLOR.r;
	vec3 at = MODEL_MATRIX[3].xyz;
	vary = fract(sin(dot(at.xz, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * (1.4 + wind_force * 2.5) + place.x * 0.35 + place.z * 0.2 + vary * 2.0) * 0.6
			+ sin(TIME * 3.7 + place.x * 1.3 + place.y) * 0.3 + wind_force;
	float size = length(MODEL_MATRIX[0].xyz);
	VERTEX.x += sway * COLOR.a * (0.05 + wind_force * 0.22) / max(size, 0.01);
}

void fragment() {
	vec4 texel = texture(picture, UV);
	// 縮小後平均的透明度會變低,依縮小程度補回,遠處的樹才不會變稀。
	vec2 step_size = fwidth(UV) * vec2(textureSize(picture, 0));
	float level = max(0.0, log2(max(step_size.x, step_size.y)));
	float above = abs((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).y);
	ALPHA = texel.a * (1.0 + max(level - 0.5, 0.0) * 0.18) * (1.0 - fade_above * smoothstep(0.65, 0.95, above));
	ALPHA_SCISSOR_THRESHOLD = cut;
	ALBEDO = texel.rgb * tint * shade * 1.2 * mix(vec3(0.72, 0.80, 0.74), vec3(1.12, 1.08, 0.92), vary);
	BACKLIGHT = ALBEDO * 0.3;
	ROUGHNESS = 0.9;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
