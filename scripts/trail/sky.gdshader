shader_type sky;
// 漸層天空、太陽與雲。顏色與雲量由 WeatherView 依時刻與天氣設定。

uniform vec3 top_color : source_color;
uniform vec3 haze_color : source_color;
uniform vec3 sun_color : source_color;
uniform float cloud = 0.3;
uniform float light = 1.0;
uniform float drift = 0.0;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;

float layers(vec2 p) {
	return texture(noise_map, p).r * 0.55 + texture(noise_map, p * 2.7 + 0.3).r * 0.28 + texture(noise_map, p * 7.1).r * 0.17;
}

void sky() {
	float up = max(EYEDIR.y, 0.0);
	vec3 color = mix(haze_color, top_color, 1.0 - exp(-up * 4.5));
	float toward = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0) * float(LIGHT0_ENABLED);
	float clear = 1.0 - smoothstep(0.6, 1.0, cloud);
	color += sun_color * (pow(toward, 9.0) * 0.16 + pow(toward, 160.0) * 0.35) * clear;
	color += sun_color * smoothstep(0.99985, 0.99995, toward) * 6.0 * clear;
	if (light < 0.5) {
		vec2 grid = EYEDIR.xz / (0.3 + up) * 90.0;
		float star = fract(sin(dot(floor(grid), vec2(12.9898, 78.233))) * 43758.5453);
		color += vec3(smoothstep(0.996, 1.0, star) * smoothstep(0.35, 0.0, length(fract(grid) - 0.5))) * (1.0 - light * 2.0) * (1.0 - cloud) * smoothstep(0.02, 0.2, up);
	}
	vec2 p = EYEDIR.xz / (up + 0.12) * 0.11 + vec2(drift, drift * 0.4);
	float shape = layers(p);
	float cover = smoothstep(0.60 - cloud * 0.35, 0.78 - cloud * 0.30, shape) * smoothstep(0.0, 0.12, up);
	float thick = layers(p + LIGHT0_DIRECTION.xz * 0.02) - shape;
	vec3 lit = mix(haze_color, sun_color * light, 0.45 * clear) + thick * 0.8 * light;
	vec3 shade = haze_color * 0.82;
	color = mix(color, mix(lit, shade, smoothstep(0.55, 0.85, shape)), cover * mix(0.75, 0.95, cloud));
	COLOR = max(color, vec3(0.0));
}
