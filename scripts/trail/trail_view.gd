class_name TrailView
extends Node3D
## 所有線的路面、岔路指標牌、解說牌與里程樁。橋、岩壁與建物見 TrailWorks。

const HALF_WIDTH := 0.55
const STEP := 2.0
## 路面每幾步切成一塊,看不到的不畫。
const PIECE := 60
## 路面橫斷面各點離中線的公尺數。
const ACROSS := [-1.5, -0.55, -0.2, 0.2, 0.55, 1.5]
## 林道比步道寬,每側多出的公尺數;路面橫斷面整個放寬。
const ROAD_EXTRA := 1.5
## 路面種類 → 每側比步道多出的公尺數。柏油(asphalt)與水泥路另外鋪上自己的路面(TrailWorks),公路(highway)由地形的著色器畫。
const PAVED := {"road": ROAD_EXTRA, "asphalt": 2.3, "concrete": 0.9, "highway": ROAD_EXTRA}
const ROUGH := {"road": 2.0, "highway": 3.0, "forest": 0.0, "grass": 0.0, "rubble": 0.55, "scree": 1.0, "rock": 1.0}
const SIGN_FONT_SIZE := 48
const SIGN_PIXEL := 0.0044
const BOULDER := [Vector2(-0.50, 0.0), Vector2(-0.52, 0.36), Vector2(-0.38, 0.70), Vector2(-0.12, 0.90), Vector2(0.20, 0.94), Vector2(0.42, 0.72), Vector2(0.50, 0.30), Vector2(0.44, 0.0)]
const PLANK := Color(0.30, 0.10, 0.05)
const ARROWS := ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]

## 玩家目前的行程,只用來算角色面向。
var journey: Journey
var terrain: TerrainData
## 線 id → 走完整條線的行程,只用來取樣位置。
var trails := {}
## 與地形共用的材質。
var material: ShaderMaterial

var _bumps := FastNoiseLite.new()
## 線 id → 吊橋的範圍 [Vector2(起, 迄)]。
var _spans := {}
## 線 id → 要拉繩的岩壁 [Vector2(起, 迄)]。
var _walls := {}


## ground:與地形共用的材質,路面邊緣才能和兩側交融。
func build(trip: Journey, data: TerrainData, ground: Material) -> void:
	journey = trip
	terrain = data
	material = ground
	_bumps.frequency = 0.35
	for line: Dictionary in journey.route.lines:
		trails[line["id"]] = Journey.new(journey.route, journey.route.line_plan(line["id"]))
		var trail: Journey = trails[line["id"]]
		_spans[trail.line] = journey.route.features.filter(func(f: Dictionary) -> bool: return f["kind"] in ["suspension", "steel_bridge"] and f["line"] == trail.line) \
				.map(func(f: Dictionary) -> Vector2: return Vector2(trail._distance_of_km(f["from"]), trail._distance_of_km(f["to"])))
		_walls[trail.line] = []
		for feature: Dictionary in journey.route.features:
			if feature["kind"] == "rope" and feature["line"] == trail.line:
				for wall: Array in feature["walls"]:
					_walls[trail.line].append(Vector2(trail._distance_of_km(wall[0]), trail._distance_of_km(wall[1])))
		_build_path(trail, ground)
	for place: Dictionary in journey.route.places:
		var trail: Journey = trails[RouteNetwork.line_of(place)]
		var distance: float = trail.place_distances()[place["id"]]
		if place["fork"]:
			_build_sign(place, distance)
		if place.has("height"):
			_build_peak(place, trail)
		elif journey.route.buildings.any(func(b: Dictionary) -> bool: return b["at"] == place["id"] and b.get("named", false)):
			pass   # 建物上就寫著地名
		elif not place["fork"] and not journey.route.buildings.any(func(b: Dictionary) -> bool: return b["at"] == place["id"] and b["kind"] == "plaza"):   # 廣場的石碑就寫著地名
			_build_board(place["name"], beside(trail, distance, 1.35 + extra_width(trail, distance)), direction(trail, distance))
	for trail: Journey in trails.values():
		_build_stakes(trail)


## 所有線上每 step 公尺的位置。
func path_points(step: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for trail: Journey in trails.values():
		for i in int(trail.total_length / step):
			var point: Vector3 = trail.sample(i * step)["position"]
			if not terrain.in_tunnel(point, -4.0):   # 隧道上方的山照常長樹
				points.append(point)
	return points


## 4 m 格 → 路面碎石程度。
func roughness() -> Dictionary:
	var result := {}
	for trail: Journey in trails.values():
		for i in int(trail.total_length / 2.0):
			var here := trail.sample(i * 2.0)
			var at: Vector3 = here["position"]
			var surface := journey.route.surface_at(trail.line, here["km"])
			result[Vector2i(floori(at.x / 4.0), floori(at.z / 4.0))] = 0.0 if surface in ["highway", "asphalt", "concrete"] else 0.2 if PAVED.has(surface) else 0.25 + 0.75 * ROUGH.get(surface, 0.0)
	return result


## 路面比步道多出的半寬(公尺)。
static func extra_width(trail: Journey, distance: float) -> float:
	return PAVED.get(trail.route.surface_at(trail.line, trail.sample(distance)["km"]), 0.0)


## 4 m 格 → 林道多出的半寬,供植被讓開。
func extra_widths() -> Dictionary:
	var result := {}
	for trail: Journey in trails.values():
		for i in int(trail.total_length / 2.0):
			var extra := extra_width(trail, i * 2.0)
			if extra > 0.0:
				var at: Vector3 = trail.sample(i * 2.0)["position"]
				result[Vector2i(floori(at.x / 4.0), floori(at.z / 4.0))] = extra
	return result


## 角色目前位置沿線的水平方向(朝這條線的終點)。
func direction_at(distance: float) -> Vector3:
	return direction(journey, distance)


## 往高處走的水平方向。
func uphill_at(distance: float) -> Vector3:
	var way := direction_at(distance)
	return way if journey.sample(distance + 1.5)["position"].y >= journey.sample(distance - 1.5)["position"].y else -way


static func direction(trail: Journey, distance: float) -> Vector3:
	var a: Vector3 = trail.sample(distance - 1.5)["position"]
	var b: Vector3 = trail.sample(distance + 1.5)["position"]
	return (b - a).slide(Vector3.UP).normalized()


## 拉繩攀爬的程度:岩壁上為 1,岩壁前後漸變為 0。
func climbing(trail: Journey, distance: float) -> float:
	var best := 0.0
	for wall: Vector2 in _walls.get(trail.line, []):
		best = maxf(best, 1.0 - smoothstep(0.0, 1.1, maxf(wall.x - distance, distance - wall.y)))
	return best


## 標示的位置,供植被避開。
func marker_spots() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	for trail: Journey in trails.values():
		for distance: float in trail.place_distances().values():
			spots.append(beside(trail, distance, 1.6))
	return spots


func _build_path(trail: Journey, ground: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous := []
	var count := int(trail.total_length / STEP)
	var last := ACROSS.size() - 1
	var rough := 0.0
	for i in count + 1:
		var distance := trail.total_length * i / count
		var here := trail.sample(distance)
		var center: Vector3 = here["position"]
		var side := direction(trail, distance).cross(Vector3.UP)
		var before := rough
		rough = ROUGH.get(journey.route.surface_at(trail.line, here["km"]), 0.0)
		var row := []
		var wide := 1.0 + extra_width(trail, distance) / HALF_WIDTH
		for k in last + 1:
			var point: Vector3 = center + side * ACROSS[k] * wide
			if k == 0 or k == last:   # 路肩往下接到地形,避免髮夾彎處懸空
				point = _ground(point)
			else:
				point.y += _bumps.get_noise_2d(point.x * 3.0, point.z * 3.0) * lerpf(0.05, 0.12, minf(rough, 1.0) if rough < 1.5 else 0.3) - 0.02
			point.y -= 0.6 * climbing(trail, distance)   # 岩壁有自己的岩面
			if wide > 1.0 and journey.route.surface_at(trail.line, here["km"]) in ["asphalt", "concrete"]:   # 柏油與水泥鋪在上面
				point.y -= 0.12
			row.append(point)
		if i > 0 and not _on_suspension(trail, distance):   # 吊橋下是空的
			for k in last:
				for corner: Vector2i in [Vector2i(0, k), Vector2i(1, k), Vector2i(1, k + 1), Vector2i(0, k), Vector2i(1, k + 1), Vector2i(0, k + 1)]:
					tool.set_uv(Vector2(ACROSS[corner.y] + 10.0, rough if corner.x else before))
					tool.add_vertex(row[corner.y] if corner.x else previous[corner.y])
		previous = row
		if i > 0 and (i % PIECE == 0 or i == count):
			tool.generate_normals()
			var instance := MeshInstance3D.new()
			instance.mesh = tool.commit()
			instance.material_override = ground
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.visibility_range_end = 900.0
			add_child(instance)
			tool.clear()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)


func _on_suspension(trail: Journey, distance: float) -> bool:
	return _spans.get(trail.line, []).any(func(span: Vector2) -> bool: return distance > span.x and distance < span.y + STEP)


func _ground(point: Vector3) -> Vector3:
	return Vector3(point.x, minf(point.y + 0.5, terrain.height_at(point.x, point.z)) - 0.1, point.z)


## 每 0.5K 一支木樁;離地標太近的省略。
func _build_stakes(trail: Journey) -> void:
	var total: float = trail.sample(trail.total_length)["km"]
	var places := journey.route.places.filter(func(p: Dictionary) -> bool: return RouteNetwork.line_of(p) == trail.line)
	for i in range(1, int(total / 0.5) + 1):
		var km := i * 0.5
		if places.any(func(p: Dictionary) -> bool: return absf(p["km"] - km) < 0.02):
			continue
		var distance := trail._distance_of_km(km)
		var way := direction(trail, distance)
		var base := beside(trail, distance, -0.95 - extra_width(trail, distance))
		var post := BoxMesh.new()
		post.size = Vector3(0.15, 1.1, 0.09)
		var facing := Basis.looking_at(way)
		_add_mesh(post, Color(0.30, 0.25, 0.19), Transform3D(facing, base + Vector3.UP * 0.35))
		for side: float in [1.0, -1.0]:
			var label := _label("%.1fK" % journey.route.shown_km(trail.line, km), 36, 0.0032)
			label.transform = Transform3D(Basis.looking_at(way * side), base + Vector3.UP * 0.68 - way * side * 0.05)
			label.add_to_group("stakes")
			add_child(label)


## 綠框解說牌,寫場景名稱。
func _build_board(text: String, base: Vector3, way: Vector3) -> void:
	var facing := Basis.looking_at(way)
	var width := 0.4 + text.length() * 0.24
	for k: float in [-0.5, 0.5]:
		var post := BoxMesh.new()
		post.size = Vector3(0.07, 1.8, 0.07)
		_add_mesh(post, Color(0.05, 0.17, 0.13), Transform3D(facing, base + facing.x * k * width + Vector3.UP * 0.3))
	var panel := BoxMesh.new()
	panel.size = Vector3(width, 0.42, 0.05)
	_add_mesh(panel, Color(0.06, 0.20, 0.16), Transform3D(facing, base + Vector3.UP * 0.98))
	for side: float in [1.0, -1.0]:
		var label := _label(text, 52, 0.0046)
		label.transform = Transform3D(Basis.looking_at(way * side), base + Vector3.UP * 0.98 - way * side * 0.035)
		label.add_to_group("boards")
		add_child(label)


## 山頂石碑。
func _build_peak(place: Dictionary, trail: Journey) -> void:
	var distance: float = trail.place_distances()[place["id"]]
	var way := direction(trail, distance)
	var base: Vector3 = trail.sample(distance)["position"] + way * 1.5
	if place.get("slant_frame", false):
		if distance < trail.total_length - 0.5:   # 步道由山頂旁經過,牌子立在路旁、面向步道
			way = way.cross(Vector3.UP)
			base = trail.sample(distance)["position"] + way * 1.9
		_build_slant_frame(place, Basis.looking_at(way), base + way * 0.6)
		return
	if journey.route.has_choice(place["id"]):   # 山頂還有路往前走時,石碑立在路旁
		base = beside(trail, distance, -1.7)
	if place.get("trig", false) and not place.get("green", false):
		_build_trig(place, Basis.looking_at(way), base - way * 0.3)
		return
	if place.get("plate", false):
		_build_plate(place, Basis.looking_at(way), base)
		return
	if place.has("english"):
		if place.get("green", false):
			_build_green_frame(place, Basis.looking_at(way), base + way * 0.6)
			return
		_build_name_frame(place, Basis.looking_at(way), base + way * 0.6)
		return
	if place.get("boulder", false):
		_build_boulder(place, Basis.looking_at(way), base + way * 0.9 - Vector3.UP * 0.15)
		return
	var stone := BoxMesh.new()
	stone.size = Vector3(0.62, 1.7, 0.3)
	_add_mesh(stone, Color(0.50, 0.49, 0.47), Transform3D(Basis.looking_at(way), base + Vector3.UP * 0.55))
	var plinth := BoxMesh.new()
	plinth.size = Vector3(1.3, 0.9, 0.9)
	_add_mesh(plinth, Color(0.33, 0.32, 0.31), Transform3D(Basis.looking_at(way), base - Vector3.UP * 0.35))
	var label := _label("\n".join(place["name"].split("")) + "\n%d" % place["height"], 44, 0.0046)
	label.modulate = Color(0.62, 0.08, 0.05)
	label.outline_size = 0
	label.transform = Transform3D(Basis.looking_at(way), base + Vector3.UP * 0.78 - way * 0.16)
	label.add_to_group("peaks")
	add_child(label)


## 奇萊主峰與北峰:深色木架上的白牌,寫中英文山名與標高,旁邊是矮方柱基石。
func _build_name_frame(place: Dictionary, facing: Basis, base: Vector3) -> void:
	base.y = terrain.height_at(base.x, base.z)
	var wood := Color(0.10, 0.075, 0.06)
	for part: Array in [[Vector3(0.12, 1.25, 0.12), Vector3(-0.72, 0.45, 0)], [Vector3(0.12, 1.25, 0.12), Vector3(0.72, 0.45, 0)],
			[Vector3(1.75, 0.13, 0.17), Vector3(0, 1.02, 0)], [Vector3(1.6, 0.09, 0.10), Vector3(0, 0.30, 0)]]:
		var beam := BoxMesh.new()
		beam.size = part[0]
		_add_mesh(beam, wood, Transform3D(facing, base + facing * part[1]))
	var board := BoxMesh.new()
	board.size = Vector3(1.22, 0.60, 0.03)
	_add_mesh(board, Color(0.80, 0.80, 0.78), Transform3D(facing, base + facing * Vector3(0, 0.66, 0.05)))
	var stone := BoxMesh.new()
	stone.size = Vector3(0.18, 0.62, 0.18)
	_add_mesh(stone, Color(0.55, 0.54, 0.50), Transform3D(facing, base + facing * Vector3(1.35, 0.1, 0.1)))
	var label := _label("%s\n%s\n%dM" % [place["name"], place["english"], place["height"]], 34, 0.0046)
	label.modulate = Color(0.04, 0.04, 0.04)
	label.outline_size = 0
	label.transform = Transform3D(facing, base + facing * Vector3(0, 0.66, 0.075))
	label.add_to_group("peaks")
	add_child(label)


## 合歡群峰的山頂牌:往後斜的墨綠木框,橫條之間釘著銀色金屬牌;三角點在牌子前面一側。
func _build_slant_frame(place: Dictionary, facing: Basis, base: Vector3) -> void:
	base.y = terrain.height_at(base.x, base.z)
	var green := Color(0.045, 0.19, 0.14)
	var lean := Transform3D(facing * Basis(Vector3.RIGHT, -0.36), base)
	var parts := [[Vector3(0.12, 1.75, 0.09), Vector3(-0.66, 0.47, 0)], [Vector3(0.12, 1.75, 0.09), Vector3(0.66, 0.47, 0)], [Vector3(1.5, 0.14, 0.13), Vector3(0, 1.33, 0)]]
	for i in 6:
		parts.append([Vector3(1.24, 0.055, 0.04), Vector3(0, 0.28 + i * 0.165, 0)])
	for part: Array in parts:
		var beam := BoxMesh.new()
		beam.size = part[0]
		_add_mesh(beam, green, lean * Transform3D(Basis.IDENTITY, part[1]))
	var plate := BoxMesh.new()
	plate.size = Vector3(0.80, 0.46, 0.012)
	_add_mesh(plate, Color(0.74, 0.77, 0.80), lean * Transform3D(Basis.IDENTITY, Vector3(0, 0.86, 0.045)))
	var label := _label("%s\n%s\n%dM" % [place["name"], place["english"], place["height"]], 30, 0.0036)
	label.modulate = Color(0.05, 0.06, 0.10)
	label.outline_size = 0
	label.transform = lean * Transform3D(Basis.IDENTITY, Vector3(0, 0.86, 0.056))
	label.add_to_group("peaks")
	add_child(label)
	for i in 9:   # 框腳壓著石片
		var rock := _add_mesh(TrailWorks.shard(70 + i, 0.2, 0.07, 0.3), Color.WHITE, Transform3D(facing * Basis(Vector3.UP, i * 1.3), base + facing * Vector3(-0.56 + i * 0.14, 0.06 + 0.1 * (i % 2), 0.02)))
		rock.material_override = TrailWorks.stone_material(Color(0.58, 0.67, 0.78), 1.2)
	var trig := base + facing * Vector3(1.35, 0, 1.0)
	trig.y = terrain.height_at(trig.x, trig.z)
	var stone := BoxMesh.new()
	stone.size = Vector3(0.18, 0.9, 0.18)
	_add_mesh(stone, Color(0.60, 0.59, 0.55), Transform3D(facing, trig - Vector3.UP * 0.07))


## 向陽山、三叉山與嘉明湖:白色鐵牌釘在白桿上,牌子下緣畫著山形,旁邊是三角點基石。
func _build_plate(place: Dictionary, facing: Basis, base: Vector3) -> void:
	base.y = terrain.height_at(base.x, base.z)
	var white := Color(0.72, 0.73, 0.71)
	var post := BoxMesh.new()
	post.size = Vector3(0.07, 1.5, 0.05)
	_add_mesh(post, white, Transform3D(facing, base + Vector3.UP * 0.35))
	var plate := BoxMesh.new()
	plate.size = Vector3(0.86, 0.62, 0.02)
	_add_mesh(plate, white, Transform3D(facing, base + facing * Vector3(0, 1.12, 0.04)))
	for part: Array in [[Vector3(0.60, 0.10, 0.02), Vector3(0.1, 0.87, 0.045), 0.0], [Vector3(0.30, 0.09, 0.02), Vector3(-0.12, 0.90, 0.045), 0.25], [Vector3(0.34, 0.09, 0.02), Vector3(0.24, 0.91, 0.045), -0.22]]:
		var ridge := BoxMesh.new()
		ridge.size = part[0]
		_add_mesh(ridge, Color(0.05, 0.055, 0.05), Transform3D(facing * Basis(Vector3.BACK, part[2]), base + facing * part[1]))
	var label := _label("%s\n%s\n%dm" % [place["name"], place["english"], place["height"]], 30, 0.0046)
	label.modulate = Color(0.04, 0.04, 0.04)
	label.outline_size = 0
	label.line_spacing = -8.0
	label.transform = Transform3D(facing, base + facing * Vector3(0, 1.17, 0.06))
	label.add_to_group("peaks")
	add_child(label)
	var stones := [[Vector3(0.2, 0.75, 0.2), Vector3(-0.95, 0.25, 0.1)], [Vector3(0.36, 0.2, 0.36), Vector3(-0.95, 0.04, 0.1)]] if place.get("peak", false) else []
	for part: Array in stones:
		var block := BoxMesh.new()
		block.size = part[0]
		_add_mesh(block, Color(0.46, 0.46, 0.43), Transform3D(facing, base + facing * part[1]))
	for i in 9:   # 牌子腳下堆著石頭
		var turn := TAU * i / 9.0
		var spot := base + Vector3(cos(turn), 0, sin(turn)) * (0.42 + 0.22 * (i % 3))
		spot.y = terrain.height_at(spot.x, spot.z) + 0.04
		var rock := _add_mesh(TrailWorks.shard(200 + i, 0.2, 0.1, 0.42), Color.WHITE, Transform3D(Basis(Vector3.UP, turn * 1.7).rotated(Vector3.RIGHT, 0.2), spot))
		rock.material_override = TrailWorks.stone_material(TrailWorks.SLATE, 1.2)


## 合歡山主峰的山頂:直立的墨綠寬木框,中間橫條上釘著白牌,前面一排方石。
func _build_green_frame(place: Dictionary, facing: Basis, base: Vector3) -> void:
	base.y = terrain.height_at(base.x, base.z)
	var paint := Color(0.03, 0.12, 0.115)
	var parts := [[Vector3(1.62, 0.17, 0.13), Vector3(0, 1.10, 0)]]
	for side: float in [-1.0, 1.0]:
		parts.append([Vector3(0.18, 1.5, 0.13), Vector3(side * 0.74, 0.42, 0)])
	for i in 7:
		parts.append([Vector3(1.36, 0.06, 0.05), Vector3(0, 0.24 + i * 0.125, -0.01)])
	for part: Array in parts:
		var beam := BoxMesh.new()
		beam.size = part[0]
		_add_mesh(beam, paint, Transform3D(facing, base + facing * part[1]))
	var board := BoxMesh.new()
	board.size = Vector3(0.96, 0.56, 0.03)
	_add_mesh(board, Color(0.72, 0.74, 0.74), Transform3D(facing, base + facing * Vector3(0, 0.62, 0.05)))
	for i in 7:   # 前面一排方石
		var block := BoxMesh.new()
		block.size = Vector3(0.27, 0.34, 0.27)
		var at := base + facing * Vector3(-0.87 + i * 0.29, 0, 0.62)
		at.y = terrain.height_at(at.x, at.z) + 0.06
		_add_mesh(block, Color(0.47, 0.43, 0.36), Transform3D(facing, at))
	if place.get("trig", false):
		var stone := BoxMesh.new()
		stone.size = Vector3(0.18, 0.7, 0.18)
		var at := base + facing * Vector3(1.7, 0, 0.3)
		at.y = terrain.height_at(at.x, at.z)
		_add_mesh(stone, Color(0.55, 0.53, 0.47), Transform3D(facing, at + Vector3.UP * 0.02))
	var label := _label("%s\n%s\n%dM" % [place["name"], place["english"], place["height"]], 28, 0.0046)
	label.modulate = Color(0.04, 0.04, 0.04)
	label.outline_size = 0
	label.transform = Transform3D(facing, base + facing * Vector3(0, 0.62, 0.075))
	label.add_to_group("peaks")
	add_child(label)


## 只有三角點的山頂:地上一塊花崗岩方石,旁邊靠著山名牌。
func _build_trig(place: Dictionary, facing: Basis, base: Vector3) -> void:
	base.y = terrain.height_at(base.x, base.z)
	var stone := BoxMesh.new()
	stone.size = Vector3(0.17, 0.7, 0.17)
	_add_mesh(stone, Color(0.62, 0.61, 0.57), Transform3D(facing, base + Vector3.UP * 0.05))
	for spot: Vector3 in [Vector3(-0.28, 0.05, 0.05), Vector3(0.2, 0.04, -0.2), Vector3(0.3, 0.05, 0.1)]:
		var rock := _add_mesh(TrailWorks.shard(int(spot.x * 90.0) + 60, 0.16, 0.1, 0.2), Color.WHITE, Transform3D(facing, base + facing * spot))
		rock.material_override = TrailWorks.stone_material(TrailWorks.FRESH_SLATE, 1.4)
	var plate := BoxMesh.new()
	plate.size = Vector3(0.62, 0.36, 0.03)
	var lean := Transform3D(facing * Basis(Vector3.RIGHT, -0.35), base + facing * Vector3(-0.55, 0.2, 0.1))
	_add_mesh(plate, Color(0.66, 0.66, 0.62), lean)
	var label := _label("%s\n%d" % [place["name"], place["height"]], 26, 0.0046)
	label.modulate = Color(0.05, 0.06, 0.05)
	label.outline_size = 0
	label.transform = lean * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.02))
	label.add_to_group("peaks")
	add_child(label)


## 玉山主峰:刻字的大石立在石砌的兩層基座上。
func _build_boulder(place: Dictionary, facing: Basis, base: Vector3) -> void:
	var masonry := TrailWorks.stone_material(Color(0.78, 0.88, 1.0), 0.8)
	var top := 0.0
	for step: Array in [[Vector3(2.5, 3.2, 2.1), 0.0], [Vector3(1.6, 0.32, 1.1), 0.3]]:
		var block := BoxMesh.new()
		block.size = step[0]
		top = 0.65 if step[1] == 0.0 else 0.97
		var node := _add_mesh(block, Color.WHITE, Transform3D(facing, base + Vector3.UP * (top - step[0].y / 2.0) - facing.z * step[1]))
		node.material_override = masonry
	var plate := BoxMesh.new()
	plate.size = Vector3(1.35, 0.06, 0.36)
	_add_mesh(plate, Color(0.62, 0.52, 0.45), Transform3D(facing * Basis(Vector3.RIGHT, 0.5), base + Vector3.UP * 0.78 + facing.z * 0.46))
	var rock := _add_mesh(standing_stone(BOULDER, 0.2, 0.45), Color.WHITE, Transform3D(facing, base + Vector3.UP * (top - 0.06) - facing.z * 0.3))
	rock.material_override = TrailWorks.stone_material(Color(0.76, 0.90, 0.86), 0.9)
	rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	var label := _label("\n".join(place["name"].split("")), 30, 0.0046)
	label.modulate = Color(0.02, 0.03, 0.02)
	label.outline_size = 0
	label.transform = Transform3D(facing, base + Vector3.UP * (top + 0.42) - facing.z * 0.3 + facing.z * 0.235)
	label.add_to_group("peaks")
	add_child(label)


## 輪廓不規則的立石,前後兩面大致平整好刻字。half 為半厚,middle 為正面中心的高度。
static func standing_stone(outline: Array, half: float, middle: float) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for i in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		for side: float in [1.0, -1.0]:
			for point: Vector3 in [Vector3(0, middle, side * half * 1.1), Vector3(a.x * 0.86, a.y * 0.94, side * half), Vector3(b.x * 0.86, b.y * 0.94, side * half)]:
				tool.add_vertex(point)
			for point: Vector2 in [a, b]:
				var other: Vector2 = b if point == a else a
				tool.add_vertex(Vector3(point.x, point.y, 0))
				tool.add_vertex(Vector3(point.x * 0.86, point.y * 0.94, side * half))
				tool.add_vertex(Vector3(other.x * 0.86, other.y * 0.94, side * half) if point == a else Vector3(other.x, other.y, 0))
	tool.generate_normals()
	return tool.commit()


func _build_sign(place: Dictionary, distance: float) -> void:
	var trail: Journey = trails[RouteNetwork.line_of(place)]
	var forward := direction(trail, distance)
	var base := beside(trail, distance, 1.35 + extra_width(trail, distance))
	var lines := sign_lines(place, forward)
	var font := ThemeDB.get_project_theme().default_font
	var pitch := font.get_height(SIGN_FONT_SIZE) * SIGN_PIXEL
	var width := 0.0
	for line in lines:
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, SIGN_FONT_SIZE).x * SIGN_PIXEL)
	base += forward.cross(Vector3.UP) * (width / 2.0 - 0.7)
	var top := base + Vector3.UP * 2.45
	var facing := Basis.looking_at(forward)
	var post := BoxMesh.new()
	post.size = Vector3(0.14, 4.6, 0.10)
	# 牌子可能伸出路面外,柱子往下多留 2 m 才不會懸空。
	_add_mesh(post, PLANK * 1.15, Transform3D(facing, top - Vector3.UP * 2.15))
	for i in lines.size():
		var plank := BoxMesh.new()
		plank.size = Vector3(width + 0.24, pitch * 0.9, 0.16)
		_add_mesh(plank, PLANK, Transform3D(facing, top - Vector3.UP * pitch * (i + 0.5)))
	for way: Vector3 in [forward, -forward]:
		var label := _label("\n".join(sign_lines(place, way)), SIGN_FONT_SIZE, SIGN_PIXEL)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.offset = Vector2(-width / 2.0 / SIGN_PIXEL, 0)
		# 文字朝向走近的人:人往 way 走,看到的是牌子朝 -way 的那一面。
		label.transform = Transform3D(Basis.looking_at(way), top - Vector3.UP * pitch * lines.size() / 2.0 - way * 0.09)
		label.add_to_group("sign_labels")
		add_child(label)


## 朝 facing 前進時看到的內容。
func sign_lines(place: Dictionary, facing: Vector3) -> PackedStringArray:
	var line := RouteNetwork.line_of(place)
	var trail: Journey = trails[line]
	var along := direction(trail, trail.place_distances()[place["id"]])
	var lines := PackedStringArray()
	# 這條線的兩端,前方在前。
	for ahead: bool in [true, false]:
		var target := journey.route.place(journey.route.end_of(trail.plan[-1]) if ahead else journey.route.start_of(trail.plan[0]))
		if target["id"] == place["id"]:
			continue
		var target_km: float = target["km"] if RouteNetwork.line_of(target) == line else 0.0
		lines.append("%s %s %.1fK" % [arrow(facing, along if ahead else -along), target["name"], absf(target_km - place["km"])])
	for branch: Dictionary in journey.route.branches:
		if branch["at"] == place["id"]:
			var way := Vector3(branch["direction"][0], 0, branch["direction"][1])
			var note := "(未開放)"
			if branch["open"]:
				var side: Journey = trails[branch["line"]]
				note = " %.1fK" % side.sample(side.total_length)["km"]
			lines.append("%s %s%s" % [arrow(facing, way), branch["name"], note])
	return lines


static func arrow(facing: Vector3, way: Vector3) -> String:
	var angle := -facing.signed_angle_to(way, Vector3.UP)
	return ARROWS[posmod(roundi(angle / (PI / 4.0)), 8)]


## 路旁 away 公尺處,正數為前進方向的右側。
static func beside(trail: Journey, distance: float, away: float) -> Vector3:
	return trail.sample(distance)["position"] + direction(trail, distance).cross(Vector3.UP) * away


func _label(text: String, font_size: int, pixel: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = ThemeDB.get_project_theme().default_font
	label.font_size = font_size
	label.pixel_size = pixel
	label.double_sided = false
	label.outline_size = 8
	label.outline_modulate = Color(0.10, 0.05, 0.03)
	label.modulate = Color(1, 0.97, 0.88)
	label.line_spacing = 0.0
	label.visibility_range_end = 120.0
	return label


func _add_mesh(mesh: Mesh, color: Color, at: Transform3D) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.transform = at
	instance.visibility_range_end = 220.0
	add_child(instance)
	return instance
