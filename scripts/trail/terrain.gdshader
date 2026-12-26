shader_type spatial;
// 地表與步道共用:依高度、坡度混合草坡、林地、岩壁與碎石。
// UV.x 是離步道中線的公尺數加 10;地形網格沒有 UV,等於遠離步道。UV.y 是路面的碎石程度。
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D slope_map : filter_linear_mipmap, repeat_disable;
uniform vec2 map_size;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D forest_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scree_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scree_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// 崩壁裸露(r)、淺色碎石(g)與高山灌叢(b)的範圍,每格 10 m。
uniform sampler2D ground_map : filter_linear, repeat_disable, hint_default_black;
uniform vec2 ground_size = vec2(1.0);
uniform float wetness = 0.0;
// 林線的高程;玉山為 3330。
uniform float treeline = 3330.0;
// 1:岩壁是近水平的厚層砂岩,一層層疊上去(大霸);0:不分層。
uniform float strata = 0.0;
// 高山湖的乾湖岸:xz 為湖心,y 為水面高程,w 為範圍的半徑;0 代表沒有。
uniform vec4 lake = vec4(0.0);
uniform vec3 shore_tint = vec3(1.0);   // 湖岸的顏色;泥水小池的泥灘較暗

// 穿過山體的隧道兩端(路面高程);半寬為 0 時沒有隧道。尺寸見 TerrainData。
uniform vec3 tunnel_from = vec3(0.0);
uniform vec3 tunnel_to = vec3(0.0);
uniform float tunnel_half = 0.0;
uniform float tunnel_crown = 0.0;
uniform float tunnel_mouth = 0.0;

varying vec3 world;
varying vec3 smooth_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	smooth_normal = NORMAL;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

vec3 gray(vec3 c, float amount) {
	return mix(c, vec3(dot(c, vec3(0.3, 0.6, 0.1))), amount);
}

void fragment() {
	vec2 flat_at = world.xz;
	vec3 base = normalize(texture(slope_map, (flat_at / 20.0 + 0.5) / map_size).xyz * 2.0 - 1.0);
	// 路肩與擋土側牆用實際的面法線,材質才不會被拉長。
	float across = abs(UV.x - 10.0);
	if (tunnel_half > 0.0 && across > 5.0) {   // 隧道口:裁掉擋在洞裡的山坡
		vec2 way = tunnel_to.xz - tunnel_from.xz;
		float along = dot(flat_at - tunnel_from.xz, way) / dot(way, way);
		float off = length(flat_at - tunnel_from.xz - way * along);
		float beyond = max(-along, along - 1.0) * length(way);
		if (beyond < tunnel_mouth && off < tunnel_half && world.y < mix(tunnel_from.y, tunnel_to.y, along) + tunnel_crown) {
			discard;
		}
	}
	vec3 face = cross(dFdx(world), dFdy(world));
	face = face / max(length(face), 1e-9);
	face *= face.y < 0.0 ? -1.0 : 1.0;
	base = normalize(mix(base, face, smoothstep(0.6, 0.85, across) * (1.0 - step(5.0, across))) + vec3(0.0, 1e-4, 0.0));
	float away = distance(world, CAMERA_POSITION_WORLD);
	// 修路切出的陡坡不在 20 m 法線圖上,改用細地形的平滑法線;其餘地形的這個值朝上。
	vec3 slope = normalize(smooth_normal);
	float cut = smoothstep(0.10, 0.30, 1.0 - slope.y) * step(5.0, across) * (1.0 - smoothstep(120.0, 220.0, away));
	base = normalize(mix(base, slope, cut));
	float broad = texture(noise_map, flat_at / 900.0).r;
	float middle = texture(noise_map, flat_at / 140.0).r;
	float small = texture(noise_map, flat_at / 17.0).r;

	// 大尺度起伏:20 m 網格沒有的溝與稜,用雜訊補在法線上。
	vec2 e = vec2(0.012, 0.0);
	vec2 at = flat_at / 260.0 + vec2(world.y / 330.0);
	float n0 = texture(noise_map, at).r;
	vec2 bump = vec2(texture(noise_map, at + e.xy).r - n0, texture(noise_map, at + e.yx).r - n0);
	float steep = 1.0 - base.y;
	vec3 normal = normalize(base - vec3(bump.x, 0.0, bump.y) * (1.6 + steep * 7.0 * (1.0 - 0.75 * strata)));

	// 岩壁用三個方向投影,避免在陡坡上拉長。
	vec3 weight = pow(abs(base), vec3(4.0));
	weight /= weight.x + weight.y + weight.z;
	float scale = 1.0 / 5.0;
	vec3 rock = texture(rock_map, world.zy * scale).rgb * weight.x + texture(rock_map, world.xz * scale).rgb * weight.y
			+ texture(rock_map, world.xy * scale).rgb * weight.z;
	vec3 rock_far = texture(rock_map, world.zy / 43.0).rgb * weight.x + texture(rock_map, world.xz / 43.0).rgb * weight.y
			+ texture(rock_map, world.xy / 43.0).rgb * weight.z;
	rock = gray(mix(rock, rock_far, smoothstep(15.0, 160.0, away) * 0.8 + 0.1), 0.72) * vec3(0.50, 0.52, 0.54);
	rock *= 0.75 + 0.5 * middle;
	// 岩層略微傾斜;厚層之間夾著凹進去的暗色薄層。
	float bed = world.y + flat_at.x * 0.05 + (middle - 0.5) * 7.0;
	float layers = texture(noise_map, vec2(flat_at.x + flat_at.y, bed * 9.0) / 900.0).r * 0.6 + texture(noise_map, vec2(flat_at.y - flat_at.x, bed * 11.0) / 330.0).r * 0.4;
	float seam = smoothstep(0.43, 0.37, layers);
	rock *= mix(1.0, mix(1.35, 0.62, seam), strata);
	rock = mix(rock, rock * vec3(1.22, 1.03, 0.78), strata * smoothstep(0.58, 0.70, broad * 0.4 + small * 0.6));
	vec2 rock_bump = (texture(rock_normal, world.zy * scale).xy * weight.x + texture(rock_normal, world.xz * scale).xy * weight.y
			+ texture(rock_normal, world.xy * scale).xy * weight.z) * 2.0 - 1.0;

	vec3 forest = texture(forest_map, flat_at / 3.1).rgb * vec3(0.40, 0.37, 0.30);
	vec3 grass = gray(texture(grass_map, flat_at / 6.0).rgb, 0.35);
	grass = mix(grass * vec3(0.31, 0.42, 0.25), grass * vec3(0.46, 0.48, 0.32), smoothstep(0.35, 0.65, middle));
	vec3 scree = gray(texture(scree_map, flat_at / 3.3).rgb, 0.6) * 0.62;
	vec3 scree_far = gray(texture(scree_map, flat_at / 31.0).rgb, 0.6) * 0.58;
	scree = mix(scree, scree_far, smoothstep(20.0, 150.0, away) * 0.7);

	float height = world.y + (broad - 0.5) * 260.0 + (middle - 0.5) * 90.0;
	float wooded = smoothstep(0.40, 0.52, broad * 0.65 + middle * 0.35) * (1.0 - smoothstep(treeline + 50.0, treeline + 190.0, height));
	vec3 color = mix(grass, forest, wooded * 0.8);
	vec2 detail = (texture(forest_normal, flat_at / 3.1).xy * 2.0 - 1.0) * 0.8;
	// 沒有種樹的遠處,以樹冠的顏色代替林地。
	float canopy = wooded * smoothstep(350.0, 800.0, away);
	color = mix(color, vec3(0.045, 0.075, 0.032) * (0.6 + small * 0.9), canopy);
	float stony = smoothstep(3480.0, 3720.0, height + (small - 0.5) * 120.0);
	color = mix(color, scree, stony);
	detail = mix(detail, texture(scree_normal, flat_at / 3.3).xy * 2.0 - 1.0, stony);
	// 高山灌叢:碎石地上一片片深綠,遠處以顏色代替沒有種出來的灌木。
	vec3 cover = texture(ground_map, (flat_at / 10.0 + 0.5) / ground_size).rgb;
	float bushes = smoothstep(0.35, 0.65, cover.b + (small - 0.5) * 0.5) * smoothstep(0.30, 0.42, small * 0.6 + middle * 0.4);
	color = mix(color, vec3(0.055, 0.080, 0.036) * (0.7 + small * 0.8), bushes * mix(0.75, 0.92, smoothstep(30.0, 60.0, away)));
	float cliff = smoothstep(0.24, 0.36, steep + (small - 0.5) * 0.16 + (middle - 0.5) * 0.12);
	cliff *= 1.0 - bushes * 0.6;
	cliff *= 1.0 - 0.8 * step(across, 5.0);   // 路肩多半是土,不是岩壁
	color = mix(color, rock, cliff);
	detail = mix(detail, rock_bump, cliff);

	// 崩壁:灰色的板岩碎屑,成片的地方露出銀灰岩盤;有些崩壁顏色較淺。
	vec2 bared = cover.rg;
	float slide = bared.r;
	slide = smoothstep(0.35, 0.60, slide + (small - 0.5) * 0.35 * (1.0 - slide));
	float bedrock = smoothstep(0.50, 0.58, texture(noise_map, vec2(flat_at.x + flat_at.y * 0.4, world.y) / 75.0).r + (steep - 0.25) * 0.35);
	bedrock *= mix(1.0, 0.35, strata);   // 砂岩崩坡多半是均勻的碎屑
	vec3 debris = gray(mix(scree, texture(scree_map, flat_at / 1.3).rgb * 0.5, 0.4), 0.8) * mix(vec3(0.74, 0.78, 0.84), vec3(1.25, 1.18, 1.08), bared.g);
	vec3 slate = mix(debris * (0.7 + 0.6 * small), rock * mix(vec3(1.0, 1.07, 1.16), vec3(1.35, 1.28, 1.18), bared.g), bedrock);
	color = mix(color, slate, slide);
	detail = mix(detail, mix(texture(scree_normal, flat_at / 1.3).xy * 2.0 - 1.0, rock_bump, bedrock) * 1.2, slide);

	// 湖岸:水退後露出的淺色碎石與細沙,靠水的一圈是濕的。
	float shore = step(1.0, lake.w) * (1.0 - smoothstep(lake.w * 0.92, lake.w, distance(flat_at, lake.xz)));
	float above = world.y - lake.y;
	shore *= 1.0 - smoothstep(1.05, 1.75, above + (small - 0.5) * 1.1);
	vec3 sand = mix(gray(mix(texture(scree_map, flat_at / 2.1).rgb, texture(scree_map, flat_at.yx / 7.3).rgb, 0.6), 0.6) * vec3(0.92, 0.86, 0.76), vec3(0.50, 0.45, 0.37), 0.45 + 0.3 * (small - 0.5));
	sand *= mix(0.45, 1.0, smoothstep(0.0, 0.22, above)) * shore_tint;
	color = mix(color, sand, shore);
	detail = mix(detail, texture(scree_normal, flat_at / 2.1).xy * 2.0 - 1.0, shore);

	// 路面:邊緣以雜訊打散,和兩側地面交融。
	float ragged = texture(noise_map, flat_at / 11.0).r + texture(noise_map, flat_at / 2.3).r - 1.0;
	float edge = across + ragged * 0.8;
	float trodden = (1.0 - smoothstep(0.30, 0.70, edge)) * (1.0 - smoothstep(0.60, 0.95, across));
	vec3 path = gray(texture(path_map, flat_at / 2.4).rgb, mix(0.1, 0.5, stony)) * mix(vec3(0.40, 0.38, 0.35), vec3(0.62), stony);
	vec3 rubble = gray(texture(scree_map, flat_at / 1.7).rgb, 0.45) * 0.60;
	path = mix(path, rubble, clamp(UV.y, 0.0, 1.0) * step(across, 5.0) * 0.9);
	// 林道(UV.y 為 2):灰色碎石路,兩道車轍之間長草。
	float road = smoothstep(1.4, 1.7, UV.y) * step(across, 5.0);
	path = mix(path, mix(rubble, path, small) * 0.95, road);
	path = mix(path, grass * 0.9, road * (1.0 - smoothstep(0.05, 0.16, across + ragged * 0.10)) * smoothstep(0.35, 0.55, middle));
	path = mix(path, debris * 1.35, slide * 0.9 * (1.0 - road));   // 崩壁上的路是踩平的碎屑
	// 公路 highway(UV.y 為 3):深灰路面鋪滿到兩側的白線,路面平整沒有車轍。
	float asphalt = smoothstep(2.4, 2.7, UV.y) * step(across, 5.0);
	vec3 tar = vec3(0.105, 0.107, 0.110) * (0.80 + 0.45 * small) * (0.92 + 0.16 * texture(scree_map, flat_at / 0.9).r);
	tar = mix(tar, vec3(0.62), smoothstep(0.455, 0.465, across) * (1.0 - smoothstep(0.495, 0.505, across)) * mix(0.45, 1.0, smoothstep(0.20, 0.45, small)));
	path = mix(path, tar, asphalt);
	trodden = mix(trodden, 1.0 - smoothstep(0.56, 0.60, across + ragged * 0.02), asphalt);
	color = mix(color, path, trodden * (1.0 - shore * 0.85));
	vec2 path_bump = mix(texture(path_normal, flat_at / 2.4).xy, texture(scree_normal, flat_at / 1.7).xy, clamp(UV.y, 0.0, 1.0));
	detail = mix(detail, (path_bump * 2.0 - 1.0) * mix(1.3, 0.12, asphalt), trodden);

	normal = normalize(normal + vec3(detail.x, 0.0, -detail.y) * (1.0 - smoothstep(30.0, 140.0, away)));
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	ALBEDO = color * mix(1.0, 0.62, wetness);
	ROUGHNESS = mix(0.95, 0.45, wetness);
	SPECULAR = mix(0.2, 0.5, wetness);
}
