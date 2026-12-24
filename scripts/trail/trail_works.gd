class_name TrailWorks
extends Node3D
## 沿線的石階、木棧橋、岩壁、鐵鍊、鋼棚與建物。位置來自路線資料,只影響畫面。

const NATURE := "res://assets/nature/"
const RED := Color(0.30, 0.04, 0.045)
const LOG_WOOD := Color(0.55, 0.47, 0.38)
const STEEL := Color(0.20, 0.24, 0.24)
## 岩石貼圖偏棕,以偏藍的色調還原成灰色板岩。
const SLATE := Color(0.46, 0.55, 0.68)
const SEE := 260.0
## 涼亭長椅的高度。
const BENCH := 0.47
## 走進涼亭坐下的路徑(建物座標,正面為 -Z),最後一點是座位;坐著時面向 -X。
const SEAT_PATHS := {
	"pavilion": [Vector3(0.5, 0.12, -2.5), Vector3(0.7, 0.12, -0.4), Vector3(1.32, 0.12, -0.3)],
	"pavilion_deck": [Vector3(1.9, 0.25, -4.3), Vector3(2.1, 0.27, 0.7), Vector3(2.92, 0.27, 1.1)],
}

var terrain: TerrainData

var _view: TrailView
var _random := RandomNumberGenerator.new()
var _materials := {}
var _beams := {}          ## [40 m 格, 材質] → 圓桿的位置,最後合併成一批


func build(view: TrailView) -> void:
	_view = view
	terrain = view.terrain
	_random.seed = 77
	_prepare_materials()
	for trail: Journey in view.trails.values():
		_build_steps(trail)
	for feature: Dictionary in view.journey.route.features:
		var trail: Journey = view.trails[feature["line"]]
		var from := trail._distance_of_km(feature["from"])
		var to := trail._distance_of_km(feature["to"])
		match feature["kind"]:
			"bridge": _build_bridge(trail, from, to)
			"cliff": _build_cliff(trail, from, to)
			"chain": _build_chain(trail, from, to)
			"shelter": _build_shelter(trail, from, to)
	for building: Dictionary in view.journey.route.buildings:
		var node := Node3D.new()
		node.name = building["kind"]
		add_child(node)
		var facing := Vector3(building["facing"][0], 0, building["facing"][1])
		node.transform = Transform3D(Basis.looking_at(facing), Vector3(building["x"], building["y"], building["z"]))
		match building["kind"]:
			"pavilion": _pavilion(node)
			"pavilion_deck": _pavilion_deck(node)
			"lodge": _lodge(node)
	_place_beams()


## 不可長植物的圓形範圍:Vector3(x, z, 半徑)。
func pads() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for building: Dictionary in _view.journey.route.buildings:
		result.append(Vector3(building["x"], building["z"], building["radius"]))
	return result


## 涼亭的座位:{points: 由亭前到座位的路徑, facing: 坐著時的面向, front: 亭子正面的方向}。
func seat(kind: String) -> Dictionary:
	var node: Node3D = get_node(kind)
	return {"points": PackedVector3Array(SEAT_PATHS[kind].map(func(p: Vector3) -> Vector3: return node.transform * p)),
			"facing": -node.basis.x, "front": -node.basis.z}


## 上坡側:1 為前進方向的右側,-1 為左側。
func uphill(trail: Journey, distance: float) -> float:
	var right := TrailView.beside(trail, distance, 5.0)
	var left := TrailView.beside(trail, distance, -5.0)
	return 1.0 if terrain.height_at(right.x, right.z) > terrain.height_at(left.x, left.z) else -1.0


func _on_bridge(trail: Journey, km: float) -> bool:
	return _view.journey.route.features.any(func(f: Dictionary) -> bool:
		return f["kind"] == "bridge" and f["line"] == trail.line and km >= f["from"] and km <= f["to"])


## 陡處的亂石階:每升高約 20 公分一塊。
func _build_steps(trail: Journey) -> void:
	var groups := {}
	var at := 1.0
	while at < trail.total_length - 1.0:
		var here := trail.sample(at)
		var grade := absf(trail.sample(at + 1.0)["position"].y - trail.sample(at - 1.0)["position"].y) / 2.0
		var surface := _view.journey.route.surface_at(trail.line, here["km"])
		if grade < (0.30 if surface == "forest" else 0.2) or _on_bridge(trail, here["km"]):
			at += 1.0
			continue
		var turn := _random.randf_range(-0.25, 0.25)
		var basis := Basis.looking_at(TrailView.direction(trail, at)).rotated(Vector3.UP, turn).rotated(Vector3.RIGHT, _random.randf_range(-0.06, 0.06))
		var size := Vector3(_random.randf_range(0.75, 1.25), _random.randf_range(0.9, 1.3), _random.randf_range(0.8, 1.2))
		var key := int(at / 60.0)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(Transform3D(basis.scaled_local(size), here["position"] + TrailView.direction(trail, at).cross(Vector3.UP) * _random.randf_range(-0.12, 0.12) + Vector3.UP * 0.02))
		at += clampf(0.2 / grade, 0.32, 0.9)
	var slabs := [shard(3, 0.52, 0.10, 0.62), shard(8, 0.55, 0.12, 0.7), shard(21, 0.5, 0.09, 0.55)]
	for key: int in groups:
		var places: Array = groups[key]
		for kind in 3:
			var picked := []
			for i in range(kind, places.size(), 3):
				picked.append(places[i])
			_multi(slabs[kind], picked, _materials["slate"], 130.0)


func _build_bridge(trail: Journey, from: float, to: float) -> void:
	var planks := []
	var rails := []
	var outer := -uphill(trail, (from + to) / 2.0)
	var at := from
	while at < to:
		var way := (trail.sample(at + 0.5)["position"] as Vector3) - (trail.sample(at - 0.5)["position"] as Vector3)
		var center: Vector3 = trail.sample(at)["position"] + Vector3.UP * 0.12
		var basis := Basis.looking_at(way.normalized())
		planks.append(Transform3D(basis.rotated(way.normalized(), _random.randf_range(-0.012, 0.012)), center))
		at += 0.185
	var plank := BoxMesh.new()
	plank.size = Vector3(1.35, 0.05, 0.17)
	_multi(plank, planks, _materials["wood"], SEE)
	var count := ceili((to - from) / 1.9)
	for side: float in [-1.0, 1.0]:
		var previous := Vector3.ZERO
		for i in count + 1:
			var base := TrailView.beside(trail, lerpf(from, to, i / float(count)), side * 0.66) + Vector3.UP * 0.1
			var tall := 1.05 if side == outer else 0.16
			if side == outer:
				_beam(base - Vector3.UP * 3.0, base + Vector3.UP * tall, 0.07, "log")
			if i > 0:
				_beam(previous + Vector3.UP * tall, base + Vector3.UP * tall, 0.06 if side == outer else 0.045, "red" if side == outer else "wood")
				if side == outer:
					_beam(previous + Vector3.UP * 0.55, base + Vector3.UP * 0.55, 0.035, "log")
			previous = base


## 上坡側緊貼步道的岩壁;兩端與換邊處漸低。
func _build_cliff(trail: Journey, from: float, to: float) -> void:
	for part: Array in _by_side(trail, from, to):
		_build_wall(trail, part[0], part[1], part[2])


## 步道轉彎時上坡側會換邊,分段處理:[[起, 迄, 側]]。
func _by_side(trail: Journey, from: float, to: float) -> Array:
	var parts := []
	var at := from
	while at < to:
		var side := uphill(trail, at)
		if parts.is_empty() or parts[-1][2] != side:
			parts.append([at, at, side])
		parts[-1][1] = minf(at + 2.0, to)
		at += 2.0
	return parts.filter(func(p: Array) -> bool: return p[1] - p[0] > 7.0)


func _build_wall(trail: Journey, from: float, to: float, side: float) -> void:
	const LAYERS := 12
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.16
	noise.fractal_octaves = 4
	noise.seed = int(from)
	var count := ceili((to - from) / 0.7)
	var previous := []
	for i in count + 1:
		var at := lerpf(from, to, i / float(count))
		var center: Vector3 = trail.sample(at)["position"]
		var out := TrailView.direction(trail, at).cross(Vector3.UP) * side
		var tall := (4.4 + noise.get_noise_1d(at * 0.8) * 2.6) * smoothstep(0.0, 9.0, minf(at - from, to - at)) + 0.1
		var row := []
		for k in LAYERS + 2:
			var t := k / float(LAYERS)
			# 層理向上斜,每層前後錯開,像層層疊起的板岩。
			var jag := noise.get_noise_2d(at * 3.0, k * 7.0 + at * 1.2)
			var ledge := 0.16 * float((k + int(at * 0.45)) % 3)
			var point := center + out * (0.95 + (jag * 0.5 + 0.5) * 0.55 + ledge * t + t * 0.7) + Vector3.UP * (tall * t - 0.4)
			if k > LAYERS:   # 頂面往後接進山坡
				point = center + out * 5.5
				point.y = minf(center.y + tall, terrain.height_at(point.x, point.z)) - 0.2
			row.append(point)
		if i > 0:
			for k in LAYERS + 1:
				for corner: Vector2i in [Vector2i(0, k), Vector2i(1, k), Vector2i(1, k + 1), Vector2i(0, k), Vector2i(1, k + 1), Vector2i(0, k + 1)]:
					tool.add_vertex(row[corner.y] if corner.x else previous[corner.y])
		previous = row
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = _materials["cliff"]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_to_group("cliffs")
	add_child(node)


func _build_chain(trail: Journey, from: float, to: float) -> void:
	for part: Array in _by_side(trail, from, to):
		_hang_chain(trail, part[0], part[1], part[2])


func _hang_chain(trail: Journey, from: float, to: float, side: float) -> void:
	var count := ceili((to - from) / 2.4)
	var previous := Vector3.ZERO
	for i in count + 1:
		var peg := TrailView.beside(trail, lerpf(from, to, i / float(count)), side * 0.86) + Vector3.UP * 0.95
		_beam(peg - Vector3.UP * 1.3, peg, 0.03, "steel")
		if i > 0:   # 中間下垂
			var middle := (previous + peg) / 2.0 - Vector3.UP * 0.16
			_beam(previous, middle, 0.018, "chain")
			_beam(middle, peg, 0.018, "chain")
		previous = peg


## 風口的防落石鋼棚:外側立柱與橫欄,頂上是一根根鋼條。
func _build_shelter(trail: Journey, from: float, to: float) -> void:
	for part: Array in _by_side(trail, from, to):
		_build_wall(trail, part[0], part[1], part[2])
		_build_roof(trail, part[0], part[1], part[2])


func _build_roof(trail: Journey, from: float, to: float, inner: float) -> void:
	var count := ceili((to - from) / 2.4)
	var last := {}
	for i in count + 1:
		var at := lerpf(from, to, i / float(count))
		var foot := TrailView.beside(trail, at, -inner * 0.95)
		var wall := TrailView.beside(trail, at, inner * 1.5) + Vector3.UP * 3.1
		var top := foot + Vector3.UP * 2.45
		_beam(foot - Vector3.UP * 1.5, top, 0.07, "steel")
		_beam(top, wall, 0.06, "steel")
		if i > 0:
			for h: float in [0.45, 0.95, 2.45]:
				_beam(last["foot"] + Vector3.UP * h, foot + Vector3.UP * h, 0.045, "steel")
			_beam(last["wall"], wall, 0.05, "steel")
			for k in 7:
				var t := (k + 0.5) / 7.0
				_beam((last["top"] as Vector3).lerp(last["wall"], t), top.lerp(wall, t), 0.028, "steel")
		last = {"foot": foot, "wall": wall, "top": top}


## 紅色四角攢尖頂的木涼亭,正面(-Z)朝步道。
func _pavilion(node: Node3D, lift := 0.0) -> void:
	if lift == 0.0:
		_box(node, Vector3(4.2, 0.9, 4.2), Vector3(0, -0.33, 0), "cliff")
	const R := 1.65
	for x: float in [-R, R]:
		for z: float in [-R, R]:
			_box(node, Vector3(0.34, 0.4, 0.34), Vector3(x, lift + 0.28, z), "slate")
			_box(node, Vector3(0.17, 2.3, 0.17), Vector3(x, lift + 1.4, z), "log")
	for k: float in [-R, R]:
		_box(node, Vector3(R * 2 + 0.3, 0.16, 0.12), Vector3(0, lift + 2.45, k), "wood")
		_box(node, Vector3(0.12, 0.16, R * 2 + 0.3), Vector3(k, lift + 2.45, 0), "wood")
	for bench: Array in [[Vector3(R * 2, 0.07, 0.42), Vector3(0, BENCH, R - 0.1)], [Vector3(0.42, 0.07, R * 2), Vector3(-R + 0.1, BENCH, 0)], [Vector3(0.42, 0.07, R * 2), Vector3(R - 0.1, BENCH, 0)]]:
		_box(node, bench[0], bench[1] + Vector3.UP * lift, "wood")
	_box(node, Vector3(1.0, 0.8, 0.05), Vector3(0.2, lift + 1.55, R - 0.05), "board")
	var roof := CylinderMesh.new()
	roof.top_radius = 0.06
	roof.bottom_radius = 3.35
	roof.height = 1.15
	roof.radial_segments = 4
	roof.rings = 1
	_mesh(node, roof, Transform3D(Basis(Vector3.UP, PI / 4.0), Vector3(0, lift + 3.05, 0)), "roof")
	_box(node, Vector3(4.78, 0.12, 4.78), Vector3(0, lift + 2.5, 0), "red")


## 大型木平台,後方是涼亭。
func _pavilion_deck(node: Node3D) -> void:
	for i in 34:
		_box(node, Vector3(8.4, 0.06, 0.2), Vector3(0, 0.22, -4.0 + i * 0.225), "wood")
	for x: float in [-4.1, 4.1]:
		for z: float in [-3.9, -1.3, 1.3, 3.6]:
			_box(node, Vector3(0.13, 3.2, 0.13), Vector3(x, -0.3, z), "log")
		for h: float in [0.75, 1.25]:
			_box(node, Vector3(0.09, 0.09, 7.6), Vector3(x, h, -0.15), "log")
	for i in 5:
		_box(node, Vector3(0.13, 3.2, 0.13), Vector3(-4.1 + i * 2.05, -0.3, 3.6), "log")
	for h: float in [0.75, 1.25]:
		_box(node, Vector3(8.3, 0.09, 0.09), Vector3(0, h, 3.6), "log")
	var hut := Node3D.new()
	hut.position = Vector3(1.6, 0, 1.4)
	node.add_child(hut)
	_pavilion(hut, 0.25)


## 排雲山莊:兩層木造外牆、深色斜屋頂,門前有木平台。
func _lodge(node: Node3D) -> void:
	_box(node, Vector3(17.0, 3.0, 10.0), Vector3(0, -1.35, 1.5), "cliff")
	_box(node, Vector3(15.0, 5.4, 7.0), Vector3(0, 2.85, 2.6), "wall")
	for i in 44:   # 牆板接縫
		_box(node, Vector3(0.03, 5.4, 0.04), Vector3(-7.4 + i * 0.344, 2.85, -0.91), "seam")
	var roof := PrismMesh.new()
	roof.size = Vector3(9.4, 2.3, 16.6)
	_mesh(node, roof, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 6.7, 2.6)), "metal")
	for floor_y: float in [1.75, 4.3]:
		for i in 6:
			var x := -6.2 + i * 2.48
			if floor_y < 2.0 and i == 2:
				_box(node, Vector3(1.5, 2.2, 0.1), Vector3(x, 1.3, -0.96), "log")
				continue
			_box(node, Vector3(1.35, 1.15, 0.08), Vector3(x, floor_y, -0.94), "log")
			_box(node, Vector3(1.15, 0.95, 0.1), Vector3(x, floor_y, -0.96), "glass")
	_box(node, Vector3(16.0, 0.2, 3.4), Vector3(0, 0.1, -2.6), "wood")
	var plate := _view._label("排\n雲\n山\n莊", 96, 0.0055)
	_box(node, Vector3(0.75, 2.6, 0.08), Vector3(0.05, 1.75, -1.0), "metal")
	plate.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.05, 1.75, -1.06))
	plate.add_to_group("boards")
	node.add_child(plate)


func _box(parent: Node3D, size: Vector3, at: Vector3, material: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var sides := [size.x, size.y, size.z]
	sides.sort()
	# 細長的零件遠看不到。
	_mesh(parent, mesh, Transform3D(Basis.IDENTITY, at), material, 900.0 if sides[1] > 0.5 else 110.0)


func _mesh(parent: Node3D, mesh: Mesh, at: Transform3D, material: String, reach := 900.0) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = at
	node.material_override = _materials[material]
	node.visibility_range_end = reach
	parent.add_child(node)


## 兩點間的圓桿,先記下來,由 _place_beams 合併。
func _beam(a: Vector3, b: Vector3, radius: float, material: String) -> void:
	var up := (b - a).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP).normalized()
	var basis := Basis(side * radius, up * a.distance_to(b), side.cross(up) * radius)
	var key := [Vector2i(floori(a.x / 40.0), floori(a.z / 40.0)), material]
	if not _beams.has(key):
		_beams[key] = []
	_beams[key].append(Transform3D(basis, (a + b) / 2.0))


func _place_beams() -> void:
	var rod := CylinderMesh.new()
	rod.top_radius = 1.0
	rod.bottom_radius = 1.0
	rod.height = 1.0
	rod.radial_segments = 6
	rod.rings = 1
	for key: Array in _beams:
		_multi(rod, _beams[key], _materials[key[1]], SEE)
	_beams.clear()


func _multi(mesh: Mesh, places: Array, material: Material, reach: float) -> void:
	if places.is_empty():
		return
	var origin: Vector3 = places[places.size() / 2].origin
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = places.size()
	for i in places.size():
		multi.set_instance_transform(i, Transform3D(places[i].basis, places[i].origin - origin))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.position = origin
	node.visibility_range_end = reach
	add_child(node)


## 有稜角的扁石片:寬 width×2、厚 height×2、深 depth。
static func shard(random_seed: int, width: float, height: float, depth: float) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = random_seed
	var top := []
	var bottom := []
	for i in 6:
		var angle := TAU * (i + random.randf_range(-0.3, 0.3)) / 6.0
		var out := Vector3(cos(angle) * width, 0, sin(angle) * depth * 0.5) * random.randf_range(0.82, 1.12)
		top.append(out * 0.9 + Vector3.UP * height * random.randf_range(0.8, 1.15))
		bottom.append(out * 1.05 - Vector3.UP * height)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for i in 6:
		var next := (i + 1) % 6
		if i > 0 and next > 0:
			for point: Vector3 in [top[0], top[i], top[next]]:
				tool.add_vertex(point)
		for point: Vector3 in [top[i], bottom[i], bottom[next], top[i], bottom[next], top[next]]:
			tool.add_vertex(point)
	tool.generate_normals()
	return tool.commit()


func _prepare_materials() -> void:
	_materials["slate"] = stone_material(SLATE, 0.9)
	_materials["cliff"] = stone_material(SLATE * 0.92, 0.42)
	_materials["wood"] = _wood(Color(0.78, 0.72, 0.65), 0.7)
	_materials["log"] = _wood(LOG_WOOD, 0.6)
	_materials["wall"] = _plain(Color(0.60, 0.27, 0.13), 0.9)
	_materials["seam"] = _plain(Color(0.40, 0.17, 0.08), 0.9)
	_materials["red"] = _plain(RED, 0.8)
	_materials["roof"] = _plain(Color(0.30, 0.035, 0.05), 0.8)
	_materials["board"] = _plain(Color(0.42, 0.48, 0.42), 0.9)
	_materials["steel"] = _plain(STEEL, 0.55)
	_materials["chain"] = _plain(Color(0.42, 0.42, 0.40), 0.5)
	_materials["metal"] = _plain(Color(0.16, 0.22, 0.20), 0.6)
	_materials["glass"] = _plain(Color(0.10, 0.13, 0.15), 0.2)


static func stone_material(tint: Color, scale: float) -> StandardMaterial3D:
	var material := _plain(tint, 1.0)
	material.albedo_texture = load(NATURE + "rock.jpg")
	material.normal_enabled = true
	material.normal_texture = load(NATURE + "rock_normal.jpg")
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * scale
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _wood(tint: Color, scale: float) -> StandardMaterial3D:
	var material := _plain(tint, 0.95)
	material.albedo_texture = load(NATURE + "bark.png")
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * scale
	return material


static func _plain(tint: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = roughness
	return material
