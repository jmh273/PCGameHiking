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
## 山頂的大型建物從遠處也看得到。
const FAR := 4000.0
## 氣象站的太陽能板:[建物座標的中心, 排數, 清出植物的半徑]。
const SOLAR := [[Vector3(3.0, 0, -31.3), 3, 8.0], [Vector3(-3.7, 0, 14.5), 1, 8.0]]
## 百葉箱(建物座標)。
const SCREEN := Vector3(-28.5, 0, 26.0)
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
			"suspension": _build_suspension(trail, from, to)
			"cliff": _build_cliff(trail, from, to)
			"chain": _build_chain(trail, from, to)
			"shelter": _build_shelter(trail, from, to)
			"poles": _build_poles(trail, from, to)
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
			"station": _station(node)
			"shrine": _shrine(node)
			"temple": _temple(node)
			"depot": _depot(node)
			"tianchi": _tianchi(node)
			"monument": _monument(node)
	_place_beams()


## 不可長植物的圓形範圍:Vector3(x, z, 半徑)。
func pads() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for building: Dictionary in _view.journey.route.buildings:
		result.append(Vector3(building["x"], building["z"], building["radius"]))
		if building["kind"] == "station":
			var node: Node3D = get_node("station")
			for solar: Array in SOLAR:
				var at: Vector3 = node.transform * solar[0]
				result.append(Vector3(at.x, at.z, solar[2]))
	return result


## 沒有大樹的開闊處:Vector3(x, z, 半徑)。
func clearings() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for building: Dictionary in _view.journey.route.buildings:
		if building.has("clear"):
			result.append(Vector3(building["x"], building["z"], building["clear"]))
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
		return f["kind"] in ["bridge", "suspension"] and f["line"] == trail.line and km >= f["from"] and km <= f["to"])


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


## 吊橋:兩端門形橋塔,主索往中間下垂,以吊索拉住縱向木板的橋面。
func _build_suspension(trail: Journey, from: float, to: float) -> void:
	const WIDE := 0.62
	const TOWER := 2.7
	var a: Vector3 = trail.sample(from)["position"] + Vector3.UP * 0.14
	var b: Vector3 = trail.sample(to)["position"] + Vector3.UP * 0.14
	var way := (b - a).normalized()
	var side := way.cross(Vector3.UP).normalized()
	var length := a.distance_to(b)
	var deck := Node3D.new()
	deck.add_to_group("suspensions")
	add_child(deck)
	deck.transform = Transform3D(Basis.looking_at(way), a)
	var count := ceili(length / 3.0)
	for i in count:
		for k in 5:
			_box(deck, Vector3(0.225, 0.05, length / count - 0.02), Vector3(-0.47 + k * 0.235, _random.randf_range(-0.008, 0.008), -(i + 0.5) * length / count), "wood")
	for i in ceili(length / 1.2) + 1:
		_box(deck, Vector3(1.7, 0.08, 0.1), Vector3(0, -0.07, -minf(i * 1.2, length)), "log")
	for end: float in [0.0, -length]:
		for k: float in [-0.85, 0.85]:
			_box(deck, Vector3(0.36, TOWER + 2.0, 0.4), Vector3(k, TOWER / 2.0 - 1.0, end), "pale")
		_box(deck, Vector3(2.06, 0.34, 0.4), Vector3(0, TOWER, end), "pale")
	for k: float in [-1.0, 1.0]:
		var previous := Vector3.ZERO
		var steps := ceili(length / 1.2)
		for i in steps + 1:
			var t := i / float(steps)
			var foot := a.lerp(b, t) + side * k * WIDE
			var cable := foot + side * k * 0.14 + Vector3.UP * lerpf(0.95, TOWER - 0.25, pow(absf(t * 2.0 - 1.0), 2.0))
			_beam(foot, cable, 0.012, "steel")
			if i > 0:
				_beam(previous, cable, 0.028, "steel")
			previous = cable
		for end: Array in [[a, -way], [b, way]]:   # 往岸上錨定
			_beam(end[0] + side * k * 0.76 + Vector3.UP * (TOWER - 0.25), end[0] + side * k * 0.95 + end[1] * 4.0 - Vector3.UP * 0.4, 0.028, "steel")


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


## 橫式招牌,正面朝 -Z。
func _plate(node: Node3D, text: String, at: Vector3, size := 72, color := Color(1, 0.97, 0.88)) -> void:
	var plate := _view._label(text, size, 0.006)
	plate.modulate = color
	plate.transform = Transform3D(Basis(Vector3.UP, PI), at)
	plate.add_to_group("boards")
	node.add_child(plate)


## 天池山莊:紅褐木牆,一樓前有灰綠瓦的簷廊,二樓退縮並有露台。
func _tianchi(node: Node3D) -> void:
	_box(node, Vector3(20.0, 3.0, 11.6), Vector3(0, -1.4, 1.6), "cliff")
	_box(node, Vector3(19.0, 3.0, 7.0), Vector3(0, 1.6, 3.2), "redwood")
	_box(node, Vector3(19.6, 0.24, 3.6), Vector3(0, 0.12, -2.0), "wood")
	for i in 2:
		_box(node, Vector3(5.0, 0.12, 0.5), Vector3(-2.0, 0.02 - i * 0.12, -4.0 - i * 0.4), "wood")
	for i in 8:
		var x := -9.0 + i * 18.0 / 7.0
		_box(node, Vector3(0.24, 2.7, 0.24), Vector3(x, 1.5, -3.4), "redwood")
		if i < 7:
			_box(node, Vector3(1.9, 1.7, 0.08), Vector3(x + 1.28, 1.55, -0.32), "log")
			_box(node, Vector3(1.7, 1.5, 0.1), Vector3(x + 1.28, 1.55, -0.34), "glass")
	var eave := BoxMesh.new()
	eave.size = Vector3(20.4, 0.14, 4.6)
	_mesh(node, eave, Transform3D(Basis(Vector3.RIGHT, -0.24), Vector3(0, 3.35, -2.0)), "tile")
	for i in 34:   # 瓦壟
		_mesh(node, _beam_box(Vector3(0.1, 0.1, 4.6)), Transform3D(Basis(Vector3.RIGHT, -0.24), Vector3(-9.9 + i * 0.6, 3.45, -2.0)), "tile", 140.0)
	_box(node, Vector3(20.0, 0.3, 7.2), Vector3(0, 3.7, 3.4), "white")
	for h: float in [0.55, 1.0]:
		_box(node, Vector3(19.8, 0.1, 0.1), Vector3(0, 3.85 + h, 0.1), "log")
	for i in 40:
		_box(node, Vector3(0.07, 1.0, 0.07), Vector3(-9.8 + i * 0.5, 4.35, 0.1), "log")
	_box(node, Vector3(17.0, 2.6, 5.0), Vector3(0, 5.1, 4.3), "brick")
	for i in 6:
		_box(node, Vector3(1.5, 0.9, 0.1), Vector3(-6.9 + i * 2.76, 5.3, 1.78), "glass")
	var roof := BoxMesh.new()
	roof.size = Vector3(18.4, 0.22, 7.0)
	_mesh(node, roof, Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0, 6.75, 3.9)), "tile")
	_box(node, Vector3(2.6, 0.62, 0.08), Vector3(-2.0, 2.55, -3.56), "door")
	_plate(node, "天池山莊", Vector3(-2.0, 2.55, -3.62), 72, Color(0.85, 0.62, 0.22))


## 雲海保線所:日治駐在所留下的木造平房,深色木牆與屋頂,前有空地。
func _depot(node: Node3D) -> void:
	_box(node, Vector3(14.0, 2.6, 8.6), Vector3(0, -1.22, 0.6), "cliff")
	_box(node, Vector3(12.0, 2.7, 5.6), Vector3(0, 1.4, 1.4), "cypress")
	var roof := PrismMesh.new()
	roof.size = Vector3(7.4, 1.7, 13.4)
	_mesh(node, roof, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 3.55, 1.4)), "copper")
	for i in 5:
		var x := -4.8 + i * 2.4
		if i == 2:
			_box(node, Vector3(1.2, 2.1, 0.12), Vector3(x, 1.1, -1.42), "cypress")
			continue
		_box(node, Vector3(1.5, 1.05, 0.08), Vector3(x, 1.65, -1.42), "wood")
		_box(node, Vector3(1.3, 0.85, 0.12), Vector3(x, 1.65, -1.43), "glass")
	_box(node, Vector3(2.4, 0.5, 0.06), Vector3(0, 2.5, -1.46), "cypress")
	_plate(node, "雲海保線所", Vector3(0, 2.5, -1.51), 56)
	_box(node, Vector3(3.0, 0.08, 0.4), Vector3(4.0, 0.5, -3.0), "wood")
	for x: float in [2.8, 5.2]:
		_box(node, Vector3(0.12, 0.5, 0.36), Vector3(x, 0.25, -3.0), "log")


## 雲天宮:紅柱、橘瓦、屋脊兩端上翹的小廟。
func _temple(node: Node3D) -> void:
	_box(node, Vector3(12.0, 5.0, 14.0), Vector3(0, -2.4, 0), "cliff")
	_box(node, Vector3(9.0, 3.6, 7.5), Vector3(0, 1.9, 1.6), "white")
	_box(node, Vector3(2.0, 2.6, 0.12), Vector3(0, 1.4, -2.2), "door")
	for x: float in [-4.2, -1.6, 1.6, 4.2]:
		_box(node, Vector3(0.36, 3.6, 0.36), Vector3(x, 1.9, -4.4), "signal")
	_box(node, Vector3(9.4, 0.5, 0.3), Vector3(0, 3.5, -4.4), "signal")
	var roof := PrismMesh.new()
	roof.size = Vector3(11.6, 2.4, 10.6)
	_mesh(node, roof, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 4.9, 0.2)), "orange")
	_box(node, Vector3(9.6, 0.3, 0.4), Vector3(0, 6.1, 0.2), "signal")
	for side: float in [-1.0, 1.0]:
		_mesh(node, _beam_box(Vector3(1.6, 0.24, 0.36)), Transform3D(Basis(Vector3.BACK, side * 0.5), Vector3(side * 5.2, 6.4, 0.2)), "signal")
	_box(node, Vector3(2.4, 0.7, 0.08), Vector3(0, 3.4, -4.6), "door")
	_plate(node, "雲天宮", Vector3(0, 3.4, -4.66), 72, Color(0.85, 0.62, 0.22))


## 光被八表碑的現況:兩層石座上只剩刻著「表」字的下段,其餘碑石散落在旁。
func _monument(node: Node3D) -> void:
	_box(node, Vector3(4.4, 1.6, 4.4), Vector3(0, -0.6, 0), "slate")
	_box(node, Vector3(3.3, 0.5, 3.3), Vector3(0, 0.45, 0), "slate")
	var random := RandomNumberGenerator.new()
	random.seed = 53
	for row in 6:   # 往上漸收的砌石,最上面一層殘缺
		var wide := 1.7 - row * 0.03
		for k in 4:
			for m in 2:
				if row == 5 and random.randf() < 0.55:
					continue
				var tall := 0.29 if row < 5 else random.randf_range(0.12, 0.3)
				_box(node, Vector3(wide / 4.0 - 0.015, tall, wide / 2.0 - 0.015),
						Vector3((k - 1.5) * wide / 4.0, 0.7 + row * 0.3 + tall / 2.0, (m - 0.5) * wide / 2.0), "masonry")
	_box(node, Vector3(0.68, 0.68, 0.06), Vector3(0, 1.62, -0.85), "granite")
	_plate(node, "表", Vector3(0, 1.62, -0.89), 92, Color(0.85, 0.62, 0.16))
	for i in 26:
		var angle := random.randf_range(0.35, TAU - 0.35) - PI / 2.0   # 正面留出通道
		var out := random.randf_range(1.9, 4.3)
		var at := _on_ground(node, Vector3(cos(angle) * out, 0, sin(angle) * out))
		if out < 2.3:
			at.y = 0.2
		var size := Vector3(random.randf_range(0.25, 0.55), random.randf_range(0.18, 0.32), random.randf_range(0.25, 0.8))
		var turn := Basis(Vector3.UP, random.randf() * TAU) * Basis(Vector3.RIGHT, random.randf_range(-0.5, 0.5))
		_mesh(node, _beam_box(size), Transform3D(turn, at + Vector3.UP * size.y * 0.35), "granite" if i % 8 == 0 else "masonry")


## 玉山氣象站:淡色長屋、斜屋頂、東側白色矮牆,旁邊有太陽能板、風力塔與百葉箱。
func _station(node: Node3D) -> void:
	_box(node, Vector3(23.0, 5.0, 10.5), Vector3(0, -2.42, 0), "cliff")
	_box(node, Vector3(19.0, 3.2, 7.6), Vector3(0, 1.65, 0), "pale")
	var roof := PrismMesh.new()
	roof.size = Vector3(8.8, 1.7, 20.0)
	_mesh(node, roof, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 4.1, 0)), "sheet")
	for i in 7:
		var x := -7.8 + i * 2.6
		for z: float in [-3.8, 3.8]:
			if i == 3 and z < 0.0:
				_box(node, Vector3(1.3, 2.2, 0.12), Vector3(x, 1.15, z), "log")
				continue
			_box(node, Vector3(1.5, 1.1, 0.08), Vector3(x, 1.9, z), "white")
			_box(node, Vector3(1.3, 0.9, 0.12), Vector3(x, 1.9, z), "glass")
	for wall: Array in [[Vector3(0.25, 1.2, 9.0), Vector3(-11.3, 0.6, 0)], [Vector3(2.0, 1.2, 0.25), Vector3(-10.4, 0.6, -4.5)]]:
		_box(node, wall[0], wall[1], "white")
	var plate := _view._label("玉山氣象站", 72, 0.006)
	_box(node, Vector3(2.9, 0.6, 0.08), Vector3(0, 2.75, -3.86), "metal")
	plate.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 2.75, -3.92))
	plate.add_to_group("boards")
	node.add_child(plate)
	for mast: Array in [[Vector3(7.5, 0, 5.2), 9.5], [Vector3(-3.0, 3.4, 1.0), 6.5]]:
		var foot: Vector3 = node.transform * mast[0]
		var top: Vector3 = foot + Vector3.UP * mast[1]
		_beam(foot, top, 0.07, "white")
		for drop: float in [0.3, 1.5]:
			_beam(top - Vector3.UP * drop - node.basis.x * 0.9, top - Vector3.UP * drop + node.basis.x * 0.9, 0.035, "steel")
	for solar: Array in SOLAR:
		for row: int in solar[1]:
			for column in 3:
				var at: Vector3 = solar[0] + Vector3((column - 1) * 4.2, 0, (row - (solar[1] - 1) / 2.0) * 3.4)
				_solar_panel(node, at)
	var box := _on_ground(node, SCREEN)
	_box(node, Vector3(0.9, 0.8, 0.8), box + Vector3.UP * 1.5, "white")
	for x: float in [-0.35, 0.35]:
		for z: float in [-0.3, 0.3]:
			_box(node, Vector3(0.08, 1.6, 0.08), box + Vector3(x, 0.5, z), "white")
	for part: Node in node.get_children():
		if part is MeshInstance3D and part.visibility_range_end > 500.0:
			part.visibility_range_end = FAR


## 西山祠(山神祠):石砌平台、木欄杆,檜木本殿架高在台階上,屋頂前坡較長。
func _shrine(node: Node3D) -> void:
	const TOP := 0.75
	_box(node, Vector3(5.0, 2.2, 4.6), Vector3(0, TOP - 1.1, 0.3), "slate")
	for i in 3:   # 平台前的石階
		_box(node, Vector3(1.5, TOP * (3 - i) / 3.0 + 0.8, 0.36), Vector3(0, TOP * (3 - i) / 6.0 - 0.4, -2.15 - i * 0.34), "cliff")
	_box(node, Vector3(1.9, 0.25, 2.6), Vector3(0, TOP + 0.12, 0.6), "slate")
	# 欄杆:正面留出入口,左右與後方圍住
	for side: float in [-1.0, 1.0]:
		for x: float in [0.85, 1.5, 2.3]:
			_box(node, Vector3(0.17, 1.15 if x < 1.0 else 0.95, 0.17), Vector3(side * x, TOP + 0.5, -1.85), "cypress")
		for y: float in [0.12, 0.4, 0.75]:
			_box(node, Vector3(1.45, 0.11, 0.09), Vector3(side * 1.58, TOP + y, -1.85), "cypress")
			_box(node, Vector3(0.09, 0.11, 4.2), Vector3(side * 2.3, TOP + y, 0.3), "cypress")
		for z: float in [-0.5, 0.9, 2.4]:
			_box(node, Vector3(0.15, 0.95, 0.15), Vector3(side * 2.3, TOP + 0.45, z), "cypress")
	for y: float in [0.12, 0.4, 0.75]:
		_box(node, Vector3(4.6, 0.11, 0.09), Vector3(0, TOP + y, 2.4), "cypress")
	# 本殿:架高的小屋,門前有木階與兩根向拜柱
	const FLOOR := TOP + 0.85
	_box(node, Vector3(1.5, 0.12, 1.7), Vector3(0, FLOOR, 0.85), "cypress")
	for x: float in [-0.55, 0.55]:
		for z: float in [0.55, 1.55]:
			_box(node, Vector3(0.14, 0.7, 0.14), Vector3(x, TOP + 0.5, z), "cypress")
	_box(node, Vector3(1.25, 1.2, 1.2), Vector3(0, FLOOR + 0.62, 1.05), "cypress")
	_box(node, Vector3(1.25, 0.7, 0.95), Vector3(0, TOP + 2.35, 1.05), "cypress")   # 屋頂下的山牆
	_box(node, Vector3(1.25, 0.45, 0.35), Vector3(0, TOP + 2.85, 1.05), "cypress")
	_box(node, Vector3(0.9, 1.0, 0.05), Vector3(0, FLOOR + 0.55, 0.43), "door")
	_box(node, Vector3(0.03, 1.0, 0.07), Vector3(0, FLOOR + 0.55, 0.42), "cypress")
	for i in 4:
		_box(node, Vector3(0.85, 0.07, 0.2), Vector3(0, TOP + 0.36 + i * 0.16, -0.55 + i * 0.18), "cypress")
	for x: float in [-0.78, 0.78]:
		_box(node, Vector3(0.14, 1.95, 0.14), Vector3(x, TOP + 1.2, -0.6), "cypress")
	_box(node, Vector3(2.0, 0.16, 0.13), Vector3(0, TOP + 1.95, -0.6), "cypress")
	_mesh(node, _nagare_roof(), Transform3D(Basis.IDENTITY, Vector3(0, TOP, 0)), "copper", FAR)
	_box(node, Vector3(2.75, 0.16, 0.24), Vector3(0, TOP + 3.3, 1.05), "copper")
	for side: float in [-1.0, 1.0]:   # 屋脊兩端上翹
		_mesh(node, _beam_box(Vector3(0.42, 0.13, 0.22)), Transform3D(Basis(Vector3.BACK, side * 0.45), Vector3(side * 1.5, TOP + 3.38, 1.05)), "copper")


static func _beam_box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


## 流造屋頂:剖面沿 Z,前坡(-Z)長而微翹,後坡短。
static func _nagare_roof() -> ArrayMesh:
	const HALF := 1.4
	const THICK := 0.13
	var profile: Array[Vector2] = [Vector2(-1.35, 2.18), Vector2(-0.8, 2.32), Vector2(-0.1, 2.58), Vector2(0.55, 2.92), Vector2(1.05, 3.28), Vector2(1.5, 2.88), Vector2(2.05, 2.55)]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		var corners: Array[Vector3] = []
		for drop: float in [0.0, THICK]:
			for x: float in [-HALF, HALF]:
				corners.append(Vector3(x, a.y - drop, a.x))
				corners.append(Vector3(x, b.y - drop, b.x))
		# 上、下、左、右、前、後
		for quad: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
			for k: int in [0, 1, 2, 0, 2, 3]:
				tool.add_vertex(corners[quad[k]])
	tool.generate_normals()
	return tool.commit()


## 朝南傾斜的太陽能板,中心離地約 1 公尺。
func _solar_panel(node: Node3D, at: Vector3) -> void:
	var center := _on_ground(node, at) + Vector3.UP * 1.1
	var frame := BoxMesh.new()
	frame.size = Vector3(4.0, 0.08, 2.6)
	_mesh(node, frame, Transform3D(Basis(Vector3.RIGHT, -0.4), center), "solar")
	for x: float in [-1.6, 1.6]:
		_box(node, Vector3(0.09, 2.6, 0.09), center + Vector3(x, -1.3, 0), "steel")


## 建物座標的一點放到地面上。
func _on_ground(node: Node3D, at: Vector3) -> Vector3:
	var there := node.transform * at
	return Vector3(at.x, terrain.height_at(there.x, there.z) - node.position.y, at.z)


## 引路的紅白桿,每 7 公尺一支,立在下坡側。
func _build_poles(trail: Journey, from: float, to: float) -> void:
	var at := from
	while at <= to:
		var base := TrailView.beside(trail, at, -uphill(trail, at) * 0.95)
		_beam(base - Vector3.UP * 0.8, base, 0.035, "white")
		for i in 5:
			_beam(base + Vector3.UP * 0.4 * i, base + Vector3.UP * 0.4 * (i + 1), 0.035, "signal" if i % 2 == 0 else "white")
		at += 7.0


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
	_materials["redwood"] = _plain(Color(0.24, 0.075, 0.045), 0.9)
	_materials["brick"] = _plain(Color(0.40, 0.10, 0.05), 0.85)
	_materials["tile"] = _plain(Color(0.17, 0.21, 0.20), 0.75)
	_materials["orange"] = _plain(Color(0.62, 0.22, 0.05), 0.7)
	_materials["granite"] = _plain(Color(0.34, 0.35, 0.36), 0.8)
	_materials["masonry"] = stone_material(SLATE * 0.62, 1.4)
	_materials["seam"] = _plain(Color(0.40, 0.17, 0.08), 0.9)
	_materials["red"] = _plain(RED, 0.8)
	_materials["roof"] = _plain(Color(0.30, 0.035, 0.05), 0.8)
	_materials["board"] = _plain(Color(0.42, 0.48, 0.42), 0.9)
	_materials["steel"] = _plain(STEEL, 0.55)
	_materials["chain"] = _plain(Color(0.42, 0.42, 0.40), 0.5)
	_materials["metal"] = _plain(Color(0.16, 0.22, 0.20), 0.6)
	_materials["cypress"] = _wood(Color(0.42, 0.25, 0.15), 0.8)
	_materials["door"] = _plain(Color(0.10, 0.055, 0.035), 0.8)
	_materials["copper"] = _plain(Color(0.13, 0.12, 0.12), 0.6)
	_materials["copper"].cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials["pale"] = _plain(Color(0.48, 0.52, 0.50), 0.85)
	_materials["sheet"] = _plain(Color(0.40, 0.48, 0.48), 0.5)
	_materials["white"] = _plain(Color(0.58, 0.59, 0.57), 0.8)
	_materials["signal"] = _plain(Color(0.70, 0.06, 0.05), 0.7)
	_materials["solar"] = _plain(Color(0.06, 0.09, 0.17), 0.25)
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
