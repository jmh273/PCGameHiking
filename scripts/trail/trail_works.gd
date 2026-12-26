class_name TrailWorks
extends Node3D
## 沿線的石階、木棧橋、岩壁、鐵鍊、鋼棚與建物。位置來自路線資料,只影響畫面。

const NATURE := "res://assets/nature/"
const RED := Color(0.30, 0.04, 0.045)
const LOG_WOOD := Color(0.55, 0.47, 0.38)
const STEEL := Color(0.20, 0.24, 0.24)
## 岩石貼圖偏棕,以偏藍的色調還原成灰色板岩。
## 拉繩段的繩子離地的高度。
const ROPE_HIGH := 0.6
const SLATE := Color(0.46, 0.55, 0.68)
## 崩壁新露出的板岩,比風化的岩壁深。
const FRESH_SLATE := Color(0.36, 0.43, 0.53)
const SEE := 260.0
## 公路與水泥車道的顏色(合歡群峰)。
const ASPHALT := Color(0.115, 0.118, 0.122)
const ROAD_RED := Color(0.60, 0.13, 0.08)
const ROAD_LINE := Color(0.50, 0.50, 0.47)
const CONCRETE_NEW := Color(0.30, 0.30, 0.285)
const CONCRETE_OLD := Color(0.22, 0.218, 0.205)
## 林道內側山壁離路中線的公尺數,里程樁要留在壁外。
const CUTTING := 2.95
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
## 繩子各段與排字石頭的位置。合併繪製後沒有畫面時讀不回來,另外記著供測試核對。
var rope_spots := PackedVector3Array()
## 木階梯欄杆的柱腳。
var handrail_spots := PackedVector3Array()
var stone_spots := PackedVector3Array()
var sleeper_spots := PackedVector3Array()
var bamboo_spots := PackedVector3Array()
var boulder_spots := PackedVector3Array()

var _view: TrailView
var _random := RandomNumberGenerator.new()
var _materials := {}
## 瀑布前方清出的視野與水潭範圍 Vector3(x, z, 半徑)。
var _openings: Array[Vector3] = []
var _pools: Array[Vector3] = []
## 地點 id → 長椅的位置與面向。
var _benches := {}
var _noise_picture: ImageTexture
var _track := {}          ## 線 id → 每 4 公尺的平面位置
var _beams := {}          ## [40 m 格, 材質] → 圓桿的位置,最後合併成一批
## 南橫三星的景物(隧道、便橋、木階、巨木、登山口)。
var nanheng: NanhengWorks


func build(view: TrailView) -> void:
	_view = view
	terrain = view.terrain
	_random.seed = 77
	_prepare_materials()
	nanheng = NanhengWorks.new(self)
	for trail: Journey in view.trails.values():
		_build_steps(trail)
		_build_pavement(trail)
	for feature: Dictionary in view.journey.route.features:
		var trail: Journey = view.trails[feature["line"]]
		var from := trail._distance_of_km(feature["from"])
		var to := trail._distance_of_km(feature["to"])
		match feature["kind"]:
			"bridge": _build_bridge(trail, from, to)
			"suspension": _build_suspension(trail, from, to, feature.get("red", false))
			"cliff": _build_cliff(trail, from, to)
			"tower": _build_tower(feature)
			"rope": _build_rope(trail, from, to, feature)
			"stones": _build_stones(feature)
			"lake": _build_lake(feature)
			"boulders": _build_boulders(trail, from, to, feature["reach"], feature.get("flat", false))
			"silverwood": _build_silverwood(trail, from, to)
			"chain": _build_chain(trail, from, to)
			"shelter": _build_shelter(trail, from, to)
			"poles": _build_poles(trail, from, to)
			"railing": _build_railing(trail, from, to)
			"guardrail": _build_guardrail(trail, from, to)
			"sleepers": _build_sleepers(trail, from, to, feature.get("rope", 0.0))
			"scarp": _build_scarp(trail, from, to, feature["side"])
			"bamboo": _build_bamboo(trail, from, to)
			"roadside": _build_roadside(feature)
			"waterfall": _build_waterfall(trail, (from + to) / 2.0, feature["drops"])
			"log_stairs": _build_log_stairs(trail, from, to, feature.get("railed", false))
			"maya_stairs": _build_maya_stairs(trail, from, to)
			"far_road": _build_far_road(feature)
			_: nanheng.feature(feature, trail, from, to)
	for part: Dictionary in view.journey.route.cuts:
		var trail: Journey = view.trails[part["line"]]
		_build_cutting(trail, trail._distance_of_km(part["from"]), trail._distance_of_km(part["to"]))
	for building: Dictionary in view.journey.route.buildings:
		var node := Node3D.new()
		node.name = building["kind"]
		add_child(node)
		var facing := Vector3(building["facing"][0], 0, building["facing"][1])
		node.transform = Transform3D(Basis.looking_at(facing), Vector3(building["x"], building["y"], building["z"]))
		match building["kind"]:
			"pavilion": _pavilion(node)
			"stone_gate": _stone_gate(node)
			"heishuitang": _heishuitang(node)
			"pond": _pond(node)
			"chenggong": _chenggong(node)
			"qilai_lodge": _qilai_lodge(node)
			"xiangyang_gate": _xiangyang_gate(node)
			"xiangyang_deck": _xiangyang_deck(node)
			"xiangyang_hut": _xiangyang_hut(node)
			"xiangyang_tree": _xiangyang_tree(node)
			"jiaming_rock": _jiaming_rock(node)
			"jiaming_hut": _jiaming_hut(node)
			"jiaming_view": _jiaming_view(node)
			"jiaming_welcome": _jiaming_welcome(node)
			"pavilion_deck": _pavilion_deck(node)
			"lodge": _lodge(node)
			"station": _station(node)
			"shrine": _shrine(node)
			"temple": _temple(node)
			"plaza": _plaza(node)
			"jiujiu": _jiujiu(node)
			"zhongba": _zhongba(node)
			"rack": _summit_rack(node)
			"panels": _summit_panels(node)
			"depot": _depot(node)
			"tianchi": _tianchi(node)
			"monument": _monument(node)
			"hehuan_north_gate": _hehuan_north_gate(node)
			"microwave_reflector": _microwave_reflector(node)
			"west_peak_notice": _west_peak_notice(node)
			"mud_pond": _mud_pond(node, building["radius"])
			"hehuan_park_stone": _hehuan_park_stone(node)
			"hehuan_kunyang": _hehuan_kunyang(node)
			"hehuan_pillar": _hehuan_pillar(node)
			"hehuan_gate": _hehuan_gate(node)
			"hehuan_wuling": _hehuan_wuling(node)
			"hehuan_wuling_frame": _hehuan_wuling_frame(node)
			"hehuan_wuling_top": _hehuan_wuling_top(node)
			"hehuan_forest_sign": _hehuan_forest_sign(node)
			"hehuan_songxue": _hehuan_songxue(node)
			"hehuan_ski_lodge": _hehuan_ski_lodge(node)
			"hehuan_visitor": _hehuan_visitor(node)
			"hehuan_post": _hehuan_post(node, building["text"])
			"hehuan_shutters": _hehuan_shutters(node)
			"hehuan_jian": _hehuan_jian(node)
			"hehuan_ledge": _hehuan_ledge(node)
			"hehuan_crag": _hehuan_crag(node)
			"hehuan_bunker": _hehuan_bunker(node, building.get("wall", false))
			"hehuan_deck": _hehuan_deck(node)
			"hehuan_lift": _hehuan_lift(node)
			"hehuan_barracks": _hehuan_barracks(node, building["blocks"])
			_: nanheng.building(building["kind"], node)
	_build_benches()
	_place_beams()


## 不可長植物的圓形範圍:Vector3(x, z, 半徑)。
func pads() -> Array[Vector3]:
	var result: Array[Vector3] = _pools.duplicate()
	for building: Dictionary in _view.journey.route.buildings:
		result.append(Vector3(building["x"], building["z"], building["radius"]))
		if building["kind"] == "station":
			var node: Node3D = get_node("station")
			for solar: Array in SOLAR:
				var at: Vector3 = node.transform * solar[0]
				result.append(Vector3(at.x, at.z, solar[2]))
	for feature: Dictionary in _view.journey.route.features:
		if feature["kind"] == "stones":
			result.append(Vector3(feature["at"][0], feature["at"][1], feature["radius"]))
		elif feature["kind"] == "roadside":
			for point: Array in feature["path"]:
				result.append(Vector3(point[0], point[2], feature["half"] + 0.9))
	for place: Dictionary in _view.journey.route.places:
		if place.get("slant_frame", false):   # 合歡群峰的山頂踩成一片裸土
			var trail: Journey = _view.trails[RouteNetwork.line_of(place)]
			var top: Vector3 = trail.sample(trail.place_distances()[place["id"]])["position"]
			result.append(Vector3(top.x, top.z, 3.6))
	for mouth in terrain.tunnel:
		result.append(Vector3(mouth.x, mouth.z, 7.0))
	return result


## 沒有大樹的開闊處:Vector3(x, z, 半徑)。
func clearings() -> Array[Vector3]:
	var result: Array[Vector3] = _openings.duplicate()
	for building: Dictionary in _view.journey.route.buildings:
		if building.has("clear"):
			result.append(Vector3(building["x"], building["z"], building["clear"]))
	return result


## 林線以上仍有森林的路段:Vector3(x, z, 半徑)。
func groves() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for part: Dictionary in _view.journey.route.groves:
		var trail: Journey = _view.trails[part["line"]]
		var end := trail._distance_of_km(part["to"])
		var at := trail._distance_of_km(part["from"])
		while at <= end:
			var here: Vector3 = trail.sample(at)["position"]
			result.append(Vector3(here.x, here.z, part["reach"]))
			at += 30.0
	return result


## 崩壁與高山灌叢的範圍。
func ground() -> GroundMap:
	var map := GroundMap.new(terrain)
	for feature: Dictionary in _view.journey.route.features:
		if feature["kind"] == "slide":
			var trail: Journey = _view.trails[feature["line"]]
			map.add_slide(trail, terrain, trail._distance_of_km(feature["from"]), trail._distance_of_km(feature["to"]), feature["up"], feature["down"], feature.get("pale", false), feature.get("side", 0.0))
		elif feature["kind"] == "tower":
			map.add_skirt(feature["ring"], Vector2(feature["top"][0], feature["top"][2]), 32.0)
	for area: Dictionary in _view.journey.route.screes:
		map.add_area(area["ring"], area.get("pale", false))
	for part: Dictionary in _view.journey.route.cuts:
		var trail: Journey = _view.trails[part["line"]]
		for bare: Vector2 in scars(trail, trail._distance_of_km(part["from"]), trail._distance_of_km(part["to"])):
			map.add_slide(trail, terrain, bare.x, bare.y, 9.0, 48.0)
	for part: Dictionary in _view.journey.route.scrub:
		var trail: Journey = _view.trails[part["line"]]
		map.add_scrub(trail, terrain, trail._distance_of_km(part["from"]), trail._distance_of_km(part["to"]), part["up"], part["down"])
	return map


## 各休息點放一張原木長椅;涼亭裡本來就有。
func _build_benches() -> void:
	var route := _view.journey.route
	var indoors := route.buildings.filter(func(b: Dictionary) -> bool: return b["kind"].begins_with("pavilion")).map(func(b: Dictionary) -> String: return b["at"])
	for place: Dictionary in route.places:
		if place["id"] in indoors or not Expedition.can_rest_at(route, place):
			continue
		var spot := _bench_spot(place)
		var node := Node3D.new()
		node.add_to_group("benches")
		add_child(node)
		node.transform = Transform3D(Basis.looking_at(spot["facing"]), spot["at"])
		_box(node, Vector3(1.5, 0.09, 0.42), Vector3(0, 0.42, 0.12), "wood")
		for x: float in [-0.55, 0.55]:
			_box(node, Vector3(0.24, 0.7, 0.34), Vector3(x, 0.04, 0.12), "log")
		_benches[place["id"]] = spot
	for spot: Dictionary in _benches.values():
		_pools.append(Vector3(spot["at"].x, spot["at"].z, 1.3))


## 長椅的位置:有建物時放在正面外側,否則放在步道旁;挑平坦、不擋路、不在水裡或屋裡的地方。
func _bench_spot(place: Dictionary) -> Dictionary:
	var route := _view.journey.route
	var trail: Journey = _view.trails[RouteNetwork.line_of(place)]
	var at: float = trail.place_distances()[place["id"]]
	var gate: Vector3 = trail.sample(at)["position"]
	var spots := []
	for building: Dictionary in route.buildings:
		if building["at"] != place["id"]:
			continue
		var center := Vector3(building["x"], gate.y, building["z"])
		var front := Vector3(building["facing"][0], 0, building["facing"][1]).normalized()
		for i in 24:
			var way := front.rotated(Vector3.UP, TAU * i / 24.0)
			spots.append([center + way * (building["radius"] + 1.2), way, front.angle_to(way)])
	for side: float in [-1.0, 1.0]:
		for far: float in [2.4, 3.2, 4.2, 5.5]:
			for along: float in [0.0, -4.0, 4.0, -8.0, 8.0]:
				var beside := TrailView.beside(trail, clampf(at + along, 0.0, trail.total_length), side * far)
				var way := (Vector3(beside.x, 0, beside.z) - Vector3(gate.x, 0, gate.z)).normalized()
				spots.append([beside, way if terrain.height_at(beside.x + way.x * 6.0, beside.z + way.z * 6.0) < beside.y else -way, 4.0 + absf(along) * 0.1])
	var best := {}
	var least := INF
	for spot: Array in spots:
		var here := Vector3(spot[0].x, terrain.height_at(spot[0].x, spot[0].z), spot[0].z)
		var cost: float = spot[2] + _bench_trouble(here, gate, trail)
		if cost < least:
			least = cost
			best = {"at": here, "facing": spot[1], "trouble": cost - spot[2]}
	return best


## 不適合放長椅的程度;50 以上代表不該放在這裡。
func _bench_trouble(at: Vector3, gate: Vector3, trail: Journey) -> float:
	var flat := Vector2(at.x, at.z)
	var from := Vector2(gate.x, gate.z)
	var trouble := absf(at.y - gate.y) * 1.5 + maxf(0.0, from.distance_to(flat) - 12.0) * 0.5
	for way: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		trouble += absf(terrain.height_at(flat.x + way.x * 0.8, flat.y + way.y * 0.8) - at.y) * 6.0
	for building: Dictionary in _view.journey.route.buildings:
		var center := Vector2(building["x"], building["z"])
		if center.distance_to(flat) < building["radius"] + 1.0:
			trouble += 100.0
		elif Geometry2D.get_closest_point_to_segment(center, from, flat).distance_to(center) < building["radius"] * 0.8 and center.distance_to(from) > building["radius"] * 0.8:
			trouble += 60.0
	for pool: Vector3 in _pools:
		if Vector2(pool.x, pool.y).distance_to(flat) < pool.z + 0.8:
			trouble += 100.0
	for feature: Dictionary in _view.journey.route.features:
		if feature["kind"] in ["roadside", "far_road"]:
			for point: Array in feature.get("path", []):
				if Vector2(point[0], point[2]).distance_to(flat) < feature.get("half", 3.0) + 2.0:
					trouble += 100.0
					break
	for line: String in _view.trails:
		var other: Journey = _view.trails[line]
		var near: Vector3 = other.sample(_nearest(line, flat))["position"]
		if Vector2(near.x, near.z).distance_to(flat) < 1.9:
			trouble += 100.0
	return trouble


## 休息點的座位,格式同 seat。
func rest_seat(place_id: String) -> Dictionary:
	for building: Dictionary in _view.journey.route.buildings:
		if building["at"] == place_id and building["kind"].begins_with("pavilion"):
			return seat(building["kind"])
	var spot: Dictionary = _benches[place_id]
	var facing: Vector3 = spot["facing"]
	var before: Vector3 = spot["at"] + facing * 0.7
	before.y = terrain.height_at(before.x, before.z)
	return {"points": PackedVector3Array([before, spot["at"]]), "facing": facing, "front": facing}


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
		return f["kind"] in ["bridge", "suspension", "steel_bridge", "plank_steps"] and f["line"] == trail.line and km >= f["from"] and km <= f["to"])


func _on_sleepers(trail: Journey, km: float) -> bool:
	return _view.journey.route.features.any(func(f: Dictionary) -> bool:
		return f["kind"] == "sleepers" and f["line"] == trail.line and km >= f["from"] and km <= f["to"])


## 已經有人工階梯的路段,不再放亂石。
func _has_stairs(trail: Journey, km: float) -> bool:
	return _view.journey.route.features.any(func(f: Dictionary) -> bool:
		return f["kind"] in ["log_stairs", "maya_stairs"] and f["line"] == trail.line and km >= f["from"] and km <= f["to"])


## 陡處的亂石階:每升高約 20 公分一塊。
func _build_steps(trail: Journey) -> void:
	var groups := {}
	var at := 1.0
	while at < trail.total_length - 1.0:
		var here := trail.sample(at)
		var grade := absf(trail.sample(at + 1.0)["position"].y - trail.sample(at - 1.0)["position"].y) / 2.0
		var surface := _view.journey.route.surface_at(trail.line, here["km"])
		if _view.climbing(trail, at) > 0.0 or TrailView.PAVED.has(surface) or _on_sleepers(trail, here["km"]) or _has_stairs(trail, here["km"]) \
				or grade < (0.30 if surface == "forest" else 0.2) or _on_bridge(trail, here["km"]):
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
func _build_suspension(trail: Journey, from: float, to: float, red: bool) -> void:
	var frame := "signal" if red else "pale"
	var cord := "signal" if red else "steel"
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
			_box(deck, Vector3(0.225, 0.05, length / count - 0.02), Vector3(-0.47 + k * 0.235, _random.randf_range(-0.008, 0.008), -(i + 0.5) * length / count), "sheet" if red else "wood")
	for i in ceili(length / 1.2) + 1:
		_box(deck, Vector3(1.7, 0.08, 0.1), Vector3(0, -0.07, -minf(i * 1.2, length)), "log")
	for end: float in [0.0, -length]:
		for k: float in [-0.85, 0.85]:
			_box(deck, Vector3(0.36, TOWER + 2.0, 0.4), Vector3(k, TOWER / 2.0 - 1.0, end), frame)
		_box(deck, Vector3(2.06, 0.34, 0.4), Vector3(0, TOWER, end), frame)
	for k: float in [-1.0, 1.0]:
		var previous := Vector3.ZERO
		var steps := ceili(length / 1.2)
		for i in steps + 1:
			var t := i / float(steps)
			var foot := a.lerp(b, t) + side * k * WIDE
			var cable := foot + side * k * 0.14 + Vector3.UP * lerpf(0.95, TOWER - 0.25, pow(absf(t * 2.0 - 1.0), 2.0))
			_beam(foot, cable, 0.012, cord)
			if i > 0:
				_beam(previous, cable, 0.028, cord)
			previous = cable
		for end: Array in [[a, -way], [b, way]]:   # 往岸上錨定
			_beam(end[0] + side * k * 0.76 + Vector3.UP * (TOWER - 0.25), end[0] + side * k * 0.95 + end[1] * 4.0 - Vector3.UP * 0.4, 0.028, cord)


## 上坡側的瀑布。drops:由低到高每一段的 [離步道公尺數, 高, 水寬]。
func _build_waterfall(trail: Journey, distance: float, drops: Array) -> void:
	var center: Vector3 = trail.sample(distance)["position"]
	var out := TrailView.direction(trail, distance).cross(Vector3.UP) * uphill(trail, distance)
	for drop: Array in drops:
		var foot := center + out * float(drop[0])
		foot.y = terrain.height_at(foot.x, foot.z)
		_waterfall_drop(foot, out, drop[1], drop[2])
		_pools.append(Vector3(foot.x, foot.z, drop[1] * 0.45))
	# 由步道到最高一段之間不種大樹,才看得到水。
	var away := 6.0
	while away < float(drops[-1][0]) + 6.0:
		var open := center + out * away
		_openings.append(Vector3(open.x, open.z, 7.0 + away * 0.12))
		away += 8.0


func _waterfall_drop(foot: Vector3, out: Vector3, height: float, width: float) -> void:
	var side := out.cross(Vector3.UP)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.11
	noise.fractal_octaves = 4
	noise.seed = int(foot.x)
	var half := height * 0.85 + width
	var across := ceili(half * 2.0 / 0.95)
	var layers := ceili(height / 1.1)
	var rough := clampf(height / 13.0, 1.0, 2.0)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var previous := []
	var lip := PackedVector3Array()   # 水流經過的岩面
	for i in across + 1:
		var u := lerpf(-half, half, i / float(across))
		var line := foot + side * u
		var ground := terrain.height_at(line.x, line.z)
		# 水道略為凹陷,兩旁的岩壁高低不齊,往外漸低接回山坡。
		var tall := height * (1.0 + noise.get_noise_1d(u * 2.0) * 0.3 * smoothstep(width * 0.5, width * 2.0, absf(u)))
		tall = lerpf(tall, ground - foot.y, smoothstep(half * 0.45, half, absf(u)))
		var hollow := 1.0 - smoothstep(width * 0.4, width * 1.6, absf(u))
		var row := []
		for k in layers + 1:
			var t := k / float(layers)
			var jag := (noise.get_noise_2d(u * 2.2 / rough, k * 6.0 / rough) * 2.0 + _random.randf_range(-0.12, 0.12)) * rough
			var point := line + out * (t * height * 0.16 + jag * (1.0 - hollow) + hollow * 0.9)
			point.y = lerpf(minf(ground, foot.y) - 1.5, foot.y + tall, t)
			row.append(point)
		var back: Vector3 = row[layers]
		for step in 60:   # 頂面往後接到同高的山坡
			if terrain.height_at(back.x, back.z) > back.y + 0.3:
				break
			back += out
		row.append(back)
		if i == across / 2:
			for k in layers + 1:
				lip.append(row[k])
		if i > 0:
			for k in layers + 1:
				for corner: Vector2i in [Vector2i(0, k), Vector2i(1, k), Vector2i(1, k + 1), Vector2i(0, k), Vector2i(1, k + 1), Vector2i(0, k + 1)]:
					tool.add_vertex(row[corner.y] if corner.x else previous[corner.y])
		previous = row
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = _materials["moss"]
	node.add_to_group("waterfalls")
	add_child(node)
	var pool_height := maxf(terrain.height_at(foot.x, foot.z), foot.y)
	for layer in 2:
		_water_sheet(lip, out, side, pool_height, width * (1.0 - layer * 0.35), 0.35 + layer * 0.3)
	_mist(foot - out * 0.6 + Vector3.UP * 0.4, width, height)
	for i in 26:   # 水潭邊的落石
		var spot := foot - out * _random.randf_range(-0.5, 3.2) + side * _random.randf_range(-1.0, 1.0) * (width + 2.0)
		spot.y = terrain.height_at(spot.x, spot.z)
		var stone := MeshInstance3D.new()
		stone.mesh = shard(40 + i % 6, 0.5, 0.3, 0.8)
		stone.material_override = _materials["moss"]
		stone.transform = Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * lerpf(0.25, 1.0, pow(_random.randf(), 2.5))), spot)
		stone.visibility_range_end = 120.0
		add_child(stone)


func _water_sheet(lip: PackedVector3Array, out: Vector3, side: Vector3, bottom: float, width: float, gap: float) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := lip[-1]
	var rows := []
	for i in lip.size():
		var point := lip[lip.size() - 1 - i]
		point.y = maxf(point.y, bottom + 0.05)
		var t := i / float(lip.size() - 1)
		rows.append([point - out * (gap + 0.25 * t), width * lerpf(0.35, 0.62, t), top.y - point.y])
	for i in rows.size() - 1:
		for corner: Vector2i in [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(0, 1)]:
			var row: Array = rows[i + corner.x]
			tool.set_uv(Vector2(corner.y * 0.5 + 0.5, row[2]))
			tool.add_vertex(row[0] + side * corner.y * row[1])
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/trail/water.gdshader")
	material.set_shader_parameter("noise_map", _water_noise())
	material.set_shader_parameter("width", width)
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _water_noise() -> ImageTexture:
	if not _noise_picture:
		var source := FastNoiseLite.new()
		source.frequency = 0.03
		var picture := source.get_seamless_image(128, 128)
		picture.generate_mipmaps()
		_noise_picture = ImageTexture.create_from_image(picture)
	return _noise_picture


## 落水處的水霧。
func _mist(at: Vector3, width: float, height: float) -> void:
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.22), Color(1, 1, 1, 0)])
	var round_spot := GradientTexture2D.new()
	round_spot.gradient = fade
	round_spot.fill = GradientTexture2D.FILL_RADIAL
	round_spot.fill_from = Vector2(0.5, 0.5)
	round_spot.fill_to = Vector2(1.0, 0.5)
	round_spot.width = 64
	round_spot.height = 64
	var material := StandardMaterial3D.new()
	material.albedo_texture = round_spot
	material.albedo_color = Color(0.85, 0.9, 0.92)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var puff := QuadMesh.new()
	puff.size = Vector2.ONE * (1.0 + height * 0.05)
	puff.material = material
	var mist := CPUParticles3D.new()
	mist.mesh = puff
	mist.amount = 24
	mist.lifetime = 2.2
	mist.preprocess = 2.2
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(width * 0.6, 0.2, width * 0.6)
	mist.direction = Vector3.UP
	mist.spread = 60.0
	mist.initial_velocity_min = 0.3
	mist.initial_velocity_max = 1.1
	mist.gravity = Vector3(0, -0.25, 0)
	mist.visibility_range_end = SEE
	mist.position = at
	add_child(mist)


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


## 林道外側崩落、沒有樹擋住視野的路段 [Vector2(起, 迄)]。位置是示意,不是實測。
static func scars(trail: Journey, from: float, to: float) -> Array[Vector2]:
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.006
	var result: Array[Vector2] = []
	var begin := -1.0
	var at := from
	while at <= to:
		var open := noise.get_noise_1d(at) > 0.05 and at < to - 10.0
		if open and begin < 0.0:
			begin = at
		elif not open and begin >= 0.0:
			if at - begin > 25.0:
				result.append(Vector2(begin, at))
			begin = -1.0
		at += 10.0
	return result


## 林道內側開鑿出來的山壁:高低不一,低的地方是長了草木的土坡。
func _build_cutting(trail: Journey, from: float, to: float) -> void:
	const LAYERS := 7
	const PIECE := 40
	const STRIDE := 1.4
	var noise := FastNoiseLite.new()
	noise.seed = 21
	noise.frequency = 0.16
	noise.fractal_octaves = 3
	for part: Array in _by_side(trail, from, to):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)
		var previous := []
		var filled := false
		var count := ceili((part[1] - part[0]) / STRIDE)
		for i in count + 1:
			var at := lerpf(part[0], part[1], i / float(count))
			var center: Vector3 = trail.sample(at)["position"]
			var out: Vector3 = TrailView.direction(trail, at).cross(Vector3.UP) * float(part[2])
			var rock := smoothstep(-0.35, 0.0, noise.get_noise_1d(at * 0.06))
			var tall := (5.4 + noise.get_noise_1d(at * 0.7) * 4.0) * rock * smoothstep(0.0, 9.0, minf(at - part[0], part[1] - at))
			var row := []
			for k in LAYERS + 2:
				var t := k / float(LAYERS)
				var jag := noise.get_noise_2d(at * 3.0, k * 8.0 + at)
				var point: Vector3 = center + out * (CUTTING + (jag * 0.5 + 0.5) * 0.7 + 0.18 * float((k + int(at * 0.4)) % 3) * t + t * tall * 0.24) + Vector3.UP * (tall * t - 0.5)
				if k > LAYERS:   # 頂面往後接進山坡
					point = center + out * (CUTTING + 1.0 + tall * 0.9)
					point.y = minf(center.y + tall, terrain.height_at(point.x, point.z)) - 0.3
				row.append(point)
			if i > 0 and tall > 0.6:
				filled = true
				for k in LAYERS + 1:
					for corner: Vector2i in [Vector2i(0, k), Vector2i(1, k), Vector2i(1, k + 1), Vector2i(0, k), Vector2i(1, k + 1), Vector2i(0, k + 1)]:
						tool.add_vertex(row[corner.y] if corner.x else previous[corner.y])
			previous = row
			if filled and (i % PIECE == 0 or i == count):
				tool.generate_normals()
				var node := MeshInstance3D.new()
				node.mesh = tool.commit()
				node.material_override = _materials["cutting"]
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				node.visibility_range_end = 500.0
				node.add_to_group("cuttings")
				add_child(node)
				tool.clear()
				tool.begin(Mesh.PRIMITIVE_TRIANGLES)
				tool.set_smooth_group(-1)
				filled = false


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


## 拉繩攀爬的陡坡:一階階斜層的板岩岩壁,米白色粗繩掛在彎頭鋼樁上,有的地方兩條並行。
func _build_rope(trail: Journey, from: float, to: float, feature: Dictionary) -> void:
	var side: float = feature["side"]
	var walls: Array = _view._walls[trail.line].filter(func(w: Vector2) -> bool: return w.x >= from - 0.1 and w.y <= to + 0.1)
	for wall: Vector2 in walls:
		_build_rock_step(trail, wall)
	# 岩壁上的繩子就在攀爬的人手邊,兩階之間沿路旁拉著。
	var pegs := [Vector2(from, 0.75)]   ## (沿線距離, 橫向)
	for wall: Vector2 in walls:
		pegs.append(Vector2(wall.x - 0.9, 0.14))
		pegs.append(Vector2(wall.y + 0.9, 0.14))
		if wall.y + 9.0 < to:
			pegs.append(Vector2(wall.y + 6.0, 0.75))
	pegs.append(Vector2(to, 0.75))
	for i in pegs.size():
		var foot := TrailView.beside(trail, pegs[i].x, pegs[i].y * side)
		var top := foot + Vector3.UP * ROPE_HIGH
		_beam(foot - Vector3.UP * 0.5, top, 0.016, "metal")   # 彎頭鋼樁
		_beam(top, top - TrailView.direction(trail, pegs[i].x) * 0.09 - Vector3.UP * 0.05, 0.016, "metal")
		if i > 0:
			var steep := _view.climbing(trail, (pegs[i - 1].x + pegs[i].x) / 2.0) > 0.5
			_rope(trail, pegs[i - 1], pegs[i], side, 0.0, 0.0 if steep else 0.2)
			if steep:   # 岩壁上有兩條
				_rope(trail, pegs[i - 1], pegs[i], side, 0.09, 0.03)
	var tail := TrailView.beside(trail, to, 0.75 * side) + Vector3.UP * ROPE_HIGH
	_beam(tail, tail + Vector3(0.1, -0.5, 0.05), 0.015, "rope")   # 垂下的繩尾


## 沿著步道拉的一段繩子,apart 為離主繩的距離,sag 為中間下垂。
func _rope(trail: Journey, from: Vector2, to: Vector2, side: float, apart: float, sag: float) -> void:
	var parts := maxi(3, ceili((to.x - from.x) / 0.8))
	var previous := Vector3.ZERO
	for i in parts + 1:
		var t := i / float(parts)
		var here := from.lerp(to, t)
		var at := TrailView.beside(trail, here.x, (here.y + apart) * side) + Vector3.UP * (ROPE_HIGH - sag * 4.0 * t * (1.0 - t))
		if i > 0:
			_beam(previous, at, 0.015, "rope")
			rope_spots.append((previous + at) / 2.0)
		previous = at


## 橫過步道的一階岩壁,兩側漸漸沒入山坡。
func _build_rock_step(trail: Journey, wall: Vector2) -> void:
	const HALF := 8.4
	const ACROSS := 0.6
	const ALONG := 0.22
	const LEAD := 1.6
	var noise := FastNoiseLite.new()
	noise.seed = 31
	noise.frequency = 0.22
	noise.fractal_octaves = 3
	var middle := (wall.x + wall.y) / 2.0
	var center: Vector3 = trail.sample(middle)["position"]
	var way := TrailView.direction(trail, middle)
	var right := way.cross(Vector3.UP)
	var rows := ceili((wall.y - wall.x + LEAD * 2.0) / ALONG)
	var count := ceili(HALF * 2.0 / ACROSS)
	var grid := []
	for k in rows + 1:
		var distance := wall.x - LEAD + k * ALONG
		var spine: Vector3 = trail.sample(distance)["position"]
		var row := []
		for i in count + 1:
			var x := -HALF + i * ACROSS
			var off := smoothstep(0.35, 1.3, absf(x))
			# 層理斜斜地切過岩壁,一片片前後錯開。
			var bed := spine.y * 1.9 + x * 1.1
			var plate := (fposmod(bed, 1.0) - 0.5) * 0.3
			var shift := (plate + noise.get_noise_2d(x * 3.0 + middle, spine.y * 3.0) * 0.6) * off
			var y: float = trail.sample(clampf(distance + shift, wall.x - LEAD, wall.y + LEAD))["position"].y
			var at := spine + right * x + way * shift * 0.5
			# 崖腳、崖頂與兩側都順著山坡接回去。
			var inside := smoothstep(wall.x - 0.3, wall.x + 0.9, distance) * (1.0 - smoothstep(wall.y - 0.2, wall.y + LEAD, distance))
			var edge := maxf(smoothstep(HALF * 0.45 + noise.get_noise_1d(spine.y * 6.0) * 3.0, HALF, absf(x)), (1.0 - inside) * smoothstep(0.7, 1.8, absf(x)))
			at.y = lerpf(y + 0.03 + absf(noise.get_noise_2d(x * 5.0, spine.y * 5.0)) * 0.22 * off, terrain.height_at(at.x, at.z) - 0.25, edge)
			if k == 0 or k == rows:   # 上下兩端埋進地面
				at.y -= 0.35
			row.append(at)
		grid.append(row)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for k in rows:
		for i in count:
			for point: Vector3 in [grid[k][i], grid[k + 1][i + 1], grid[k][i + 1], grid[k][i], grid[k + 1][i], grid[k + 1][i + 1]]:
				tool.add_vertex(point)
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = _materials["schist"]
	node.visibility_range_end = SEE
	node.add_to_group("rock_steps")
	add_child(node)
	# 崖頂與崖腳散著大塊板岩。
	for i in 7:
		var spot := TrailView.beside(trail, _random.randf_range(wall.x - 4.0, wall.x - 1.0) if i % 2 else _random.randf_range(wall.y + 1.0, wall.y + 4.0), _random.randf_range(1.6, 4.5) * (1.0 if i % 3 else -1.0))
		spot.y = terrain.height_at(spot.x, spot.z)
		var block := shard(40 + i, _random.randf_range(0.5, 1.1), _random.randf_range(0.14, 0.3), _random.randf_range(1.0, 2.2))
		_mesh(self, block, Transform3D(Basis(Vector3.UP, _random.randf() * TAU).rotated(right, _random.randf_range(0.1, 0.5)), spot), "schist", SEE)


## 山友在大小霸之間用石頭排的字:上排「大霸 ♥」,下排是今天的日期。
func _build_stones(feature: Dictionary) -> void:
	var up := Vector3(feature["up"][0], 0, feature["up"][1])
	var right := up.cross(Vector3.UP)
	var center := Vector3(feature["at"][0], 0, feature["at"][1])
	var random := RandomNumberGenerator.new()
	random.seed = 29
	var places := []
	for piece: Array in StoneWriting.lay_out(StoneWriting.today()):
		var a: Vector2 = piece[0]
		var b: Vector2 = piece[1]
		var length := a.distance_to(b)
		var count := maxi(1, roundi(length / piece[2]))
		for i in count:
			var spot := a.lerp(b, (i + 0.5) / count) + Vector2(random.randf_range(-0.02, 0.02), random.randf_range(-0.02, 0.02))
			var at := center + right * spot.x + up * spot.y
			at.y = terrain.height_at(at.x, at.z) + 0.05
			var along := (right * (b - a).x + up * (b - a).y).normalized().rotated(Vector3.UP, random.randf_range(-0.25, 0.25))
			var size := Vector3(random.randf_range(0.8, 1.25), random.randf_range(0.8, 1.3), length / count / 0.24 * random.randf_range(0.85, 1.05))
			stone_spots.append(at)
			places.append(Transform3D(Basis.looking_at(along).scaled_local(size), at))
	_multi(shard(5, 0.09, 0.08, 0.24), places, _materials["sandstone"], 160.0)
	get_child(-1).add_to_group("stone_writing")


## 四面近垂直的岩塔:外圍是一層層進退的岩壁,往上收成階狀的塔頂。只涵蓋地形,不改變高程。
func _build_tower(feature: Dictionary) -> void:
	const WALL_ROWS := 44
	const CAP_ROWS := 12
	const ACROSS := 4            ## 輪廓上兩點之間再分幾段
	var ring: Array = feature["ring"]
	var top := Vector3(feature["top"][0], feature["top"][1], feature["top"][2])
	var noise := FastNoiseLite.new()
	noise.seed = 12
	noise.frequency = 0.05
	noise.fractal_octaves = 3
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var count := ring.size() * ACROSS
	var columns := []
	for i in count:
		var corner := [ring[posmod(i / ACROSS - 1, ring.size())], ring[i / ACROSS], ring[(i / ACROSS + 1) % ring.size()], ring[(i / ACROSS + 2) % ring.size()]]
		var points := corner.map(func(p: Array) -> Vector3: return Vector3(p[0], p[2], p[1]))
		var edge: Vector3 = points[1].cubic_interpolate(points[2], points[0], points[3], float(i % ACROSS) / ACROSS)
		var inward := (top - edge).slide(Vector3.UP)
		var radius := inward.length()
		inward /= radius
		var foot := terrain.height_at(edge.x - inward.x * 2.0, edge.z - inward.z * 2.0) - 4.0
		# 直的節理:岩壁沿著輪廓一片片前後錯開。
		var joint := noise.get_noise_2d(edge.x * 1.6, edge.z * 1.6) * 2.0
		var column := []
		for k in WALL_ROWS + 1:
			var t := pow(k / float(WALL_ROWS), 1.25)   # 走在旁邊的下半部較細
			var y := lerpf(foot, edge.y, t)
			var bed := noise.get_noise_1d(y * 7.0 + 300.0)   # 同一層岩石全圈一起進退
			var rough := noise.get_noise_3d(edge.x * 2.0, y * 9.0, edge.z * 2.0)
			var high := smoothstep(3.0, 16.0, y - foot)
			var depth := t * 9.0 + absf(bed) * 3.4 * high + (joint + 1.0) * 1.3 * high + absf(rough) * lerpf(1.1, 2.4, high)
			column.append(Vector3(edge.x, y, edge.z) + inward * maxf(depth, 0.0))
		var rim: Vector3 = column[-1]
		for k in range(1, CAP_ROWS + 1):
			var t := k / float(CAP_ROWS)
			var at := rim.lerp(Vector3(top.x, rim.y, top.z), t)
			var stair := floorf(sqrt(t) * 5.0) / 5.0 * 0.7 + sqrt(t) * 0.3
			at.y = maxf(lerpf(rim.y, top.y, stair) + noise.get_noise_2d(at.x * 4.0, at.z * 4.0) * 2.0 * (1.0 - t), terrain.height_at(at.x, at.z) + 0.6)
			column.append(at)
		columns.append(column)
	for i in count:
		var near: Array = columns[i]
		var next: Array = columns[(i + 1) % count]
		for k in near.size() - 1:
			for point: Vector3 in [near[k], next[k + 1], next[k], near[k], near[k + 1], next[k + 1]]:
				tool.add_vertex(point)
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/trail/tower.gdshader")
	material.set_shader_parameter("rock_map", load(NATURE + "rock.jpg"))
	material.set_shader_parameter("rock_normal", load(NATURE + "rock_normal.jpg"))
	material.set_shader_parameter("noise_map", _view.material.get_shader_parameter("noise_map"))
	node.material_override = material
	node.add_to_group("towers")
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
## 塔塔加登山口:石板廣場上立著刻字的大石,步道由石碑左側出發。node 朝向走來的人(-Z)。
func _plaza(node: Node3D) -> void:
	const SLAB := Vector3(0.92, 0.9, 0.54)
	var trail: Journey = _view.trails[RouteNetwork.MAIN]
	var random := RandomNumberGenerator.new()
	random.seed = 31
	# 石板順著步道的高低鋪,人才不會陷進去。
	var level := func(ahead: float) -> float: return (trail.sample(maxf(ahead, 0.0))["position"] as Vector3).y + 0.03
	var places := []
	for row in 25:
		var ahead := -6.2 + row * (SLAB.z + 0.03)
		for column in 14:
			var side := (column - 6.5 + (0.5 if row % 2 else 0.0)) * (SLAB.x + 0.03)
			if Vector2(side, ahead - 0.4).length() > 6.6:
				continue
			var at := node.transform * Vector3(side, 0, ahead)
			at.y = level.call(ahead) - SLAB.y / 2.0 + random.randf_range(-0.012, 0.012)
			places.append(Transform3D(node.basis, at))
	var slab := BoxMesh.new()
	slab.size = SLAB
	_multi(slab, places, _materials["paving"], SEE)

	var ground: float = level.call(5.0) - node.position.y
	var stone := Node3D.new()
	stone.name = "Stone"
	stone.position = Vector3(-3.7, ground - 0.15, 4.6)
	node.add_child(stone)
	var outline := [Vector2(0.80, 0), Vector2(0.72, 1.3), Vector2(0.64, 2.3), Vector2(0.50, 2.95), Vector2(0.10, 3.4), Vector2(-0.32, 3.15), Vector2(-0.62, 2.75), Vector2(-0.70, 1.4), Vector2(-0.80, 0)]
	_mesh(stone, TrailView.standing_stone(outline, 0.42, 1.6), Transform3D.IDENTITY, "stele")
	_plate(stone, "\n".join("玉山登山口".split("")), Vector3(0.0, 2.0, -0.475), 48, Color(0.42, 0.07, 0.04))
	_box(stone, Vector3(0.82, 0.56, 0.04), Vector3(0.05, 0.62, -0.45), "white")
	_plate(stone, "Mt. Jade Trailhead", Vector3(0.05, 0.62, -0.475), 13, Color(0.08, 0.14, 0.24))

	# 石碑右後方的矮石牆與木欄杆,與實景相同。
	_box(node, Vector3(2.4, 1.3, 0.4), Vector3(-6.2, ground, 5.4), "masonry")
	_box(node, Vector3(0.36, 2.2, 0.36), Vector3(-5.1, ground + 0.4, 5.4), "granite")
	for i in 4:
		_box(node, Vector3(0.12, 1.5, 0.12), Vector3(-6.7, ground + 0.2, 3.6 - i * 1.7), "log")
	for k in 3:
		_box(node, Vector3(0.08, 0.1, 5.3), Vector3(-6.7, ground + 0.2 + k * 0.28, 1.05), "log")


## 九九山莊:木門牌後的泥土巷道,兩旁是鐵皮圓屋,底端是紅屋頂的廚房與淺綠色長屋。
## node 朝向步道(-Z),巷道往 +Z 延伸。
func _jiujiu(node: Node3D) -> void:
	for side: float in [-1.75, 1.75]:
		_box(node, Vector3(0.3, 3.9, 0.3), Vector3(side, 1.3, -15.0), "door")
	_box(node, Vector3(4.3, 0.95, 0.16), Vector3(0, 2.75, -15.0), "door")
	_plate(node, "九九山莊", Vector3(0, 2.8, -15.1), 96, Color(0.72, 0.72, 0.68))
	for spot: Vector2 in [Vector2(5.0, -10.5), Vector2(5.0, -4.0), Vector2(5.0, 2.5), Vector2(5.0, 9.0), Vector2(-5.0, -10.5), Vector2(-5.0, -4.0), Vector2(-5.0, 2.5)]:
		_round_hut(node, Vector3(spot.x, 0, spot.y))
	_long_house(node, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-6.2, 0, 14.5)), Vector3(15.0, 2.5, 5.0), "mint", "straw")
	_long_house(node, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(6.4, 0, 20.0)), Vector3(12.0, 2.7, 5.6), "log", "crimson")
	_long_house(node, Transform3D(Basis.IDENTITY, Vector3(-0.5, 0, 26.0)), Vector3(9.0, 2.7, 5.0), "log", "crimson")
	for spot: Vector3 in [Vector3(1.9, 0.35, -7.2), Vector3(-1.9, 0.35, -0.8), Vector3(1.9, 0.35, 5.8)]:
		_box(node, Vector3(0.14, 0.9, 0.14), spot, "door")
	_box(node, Vector3(1.3, 0.08, 0.35), Vector3(-2.2, 0.4, -7.3), "log")


func _round_hut(node: Node3D, at: Vector3) -> void:
	const SIDES := 14
	var wall := CylinderMesh.new()
	wall.top_radius = 2.35
	wall.bottom_radius = 2.35
	wall.height = 3.0
	wall.radial_segments = SIDES
	_mesh(node, wall, Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.7), "hut")
	var roof := CylinderMesh.new()
	roof.top_radius = 0.32
	roof.bottom_radius = 2.62
	roof.height = 0.85
	roof.radial_segments = SIDES
	_mesh(node, roof, Transform3D(Basis.IDENTITY, at + Vector3.UP * 2.62), "zinc")
	var cap := CylinderMesh.new()
	cap.top_radius = 0.1
	cap.bottom_radius = 0.48
	cap.height = 0.2
	_mesh(node, cap, Transform3D(Basis.IDENTITY, at + Vector3.UP * 3.12), "zinc")
	for i in SIDES:   # 牆板與屋頂的接縫,以及幾扇窗
		var turn := Basis(Vector3.UP, TAU * (i + 0.5) / SIDES)
		_mesh(node, _beam_box(Vector3(0.05, 2.2, 0.05)), Transform3D(turn, at + turn * Vector3(0, 1.1, 2.33)), "metal", 90.0)
		_mesh(node, _beam_box(Vector3(0.05, 0.05, 2.42)), Transform3D(turn * Basis(Vector3.RIGHT, 0.355), at + turn * Vector3(0, 2.66, 1.46)), "steel", 90.0)
		if i % 3 == 0:
			_mesh(node, _beam_box(Vector3(0.55, 0.5, 0.06)), Transform3D(turn, at + turn * Vector3(0, 1.45, 2.31)), "glass")
	var inward := -signf(at.x)
	_box(node, Vector3(0.08, 1.85, 0.85), at + Vector3(inward * 2.33, 0.95, 0), "hut_door")


## 長屋:size 為長、牆高、深。
func _long_house(node: Node3D, at: Transform3D, size: Vector3, wall: String, roof: String) -> void:
	_mesh(node, _beam_box(Vector3(size.x, size.y + 1.5, size.z)), at * Transform3D(Basis.IDENTITY, Vector3(0, size.y / 2.0 - 0.75, 0)), wall)
	var top := PrismMesh.new()
	top.size = Vector3(size.z + 1.0, 1.3, size.x + 0.8)
	_mesh(node, top, at * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, size.y + 0.62, 0)), roof)
	var count := int(size.x / 2.4)
	for i in count:
		var x := (i + 0.5) * size.x / count - size.x / 2.0
		for side: float in [-1.0, 1.0]:
			_mesh(node, _beam_box(Vector3(0.9, 0.75, 0.06)), at * Transform3D(Basis.IDENTITY, Vector3(x, 1.5, side * (size.z / 2.0 + 0.01))), "door")
			_mesh(node, _beam_box(Vector3(0.72, 0.57, 0.08)), at * Transform3D(Basis.IDENTITY, Vector3(x, 1.5, side * (size.z / 2.0 + 0.01))), "glass")


## 中霸山屋:深色木造小屋,正面有木平台與出簷。
func _zhongba(node: Node3D) -> void:
	_box(node, Vector3(7.6, 2.8, 4.6), Vector3(0, 1.55, 1.4), "cypress")
	for i in 9:
		_box(node, Vector3(7.62, 0.03, 0.02), Vector3(0, 0.45 + i * 0.28, -0.91), "door")
	_box(node, Vector3(7.9, 1.3, 1.9), Vector3(0, -0.42, -1.75), "log")
	_box(node, Vector3(7.9, 0.08, 1.95), Vector3(0, 0.25, -1.75), "wood")
	for x: float in [-3.8, 3.8]:
		_box(node, Vector3(0.18, 3.2, 0.18), Vector3(x, 1.5, -2.55), "door")
	for side: float in [-1.0, 1.0]:
		var slope := BoxMesh.new()
		slope.size = Vector3(8.8, 0.12, 4.1)
		_mesh(node, slope, Transform3D(Basis(Vector3.RIGHT, side * 0.42), Vector3(0, 3.55, 0.45 + side * 1.75)), "metal")
	var gable := PrismMesh.new()
	gable.size = Vector3(6.6, 1.45, 7.5)
	_mesh(node, gable, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 3.4, 0.45)), "cypress")
	_box(node, Vector3(0.95, 1.95, 0.08), Vector3(-0.6, 1.25, -0.93), "white")
	_box(node, Vector3(1.9, 0.62, 0.06), Vector3(1.6, 2.1, -0.94), "sign_green")
	_plate(node, "中霸山屋", Vector3(1.6, 2.1, -0.99), 58)
	_box(node, Vector3(1.8, 0.1, 0.4), Vector3(1.6, 0.68, -1.2), "log")


## 奇萊登山口的老石牆:中間嵌著石碑,兩側是砌石,前面有解說牌與長椅。
func _stone_gate(node: Node3D) -> void:
	_box(node, Vector3(5.6, 3.0, 0.8), Vector3(0, 1.1, 2.6), "masonry")
	_box(node, Vector3(1.0, 2.7, 0.2), Vector3(0, 1.3, 2.15), "granite")
	for side: float in [-1.0, 1.0]:
		for i in 4:
			_box(node, Vector3(0.7, 3.0 - i * 0.55, 1.0), Vector3(side * (2.9 + i * 0.18), 1.0 - i * 0.27, 2.2 - i * 0.85), "masonry")
	_box(node, Vector3(0.95, 1.15, 0.05), Vector3(2.5, 1.5, -1.6), "sheet")
	for x: float in [2.08, 2.92]:
		_box(node, Vector3(0.06, 2.1, 0.06), Vector3(x, 1.0, -1.6), "steel")
	_plate(node, "奇萊登山口", Vector3(2.5, 1.8, -1.64), 24, Color(0.1, 0.1, 0.1))
	_box(node, Vector3(1.7, 0.09, 0.45), Vector3(-2.3, 0.45, -1.2), "wood")
	for x: float in [-2.95, -1.65]:
		_box(node, Vector3(0.1, 0.45, 0.4), Vector3(x, 0.2, -1.2), "log")


## 黑水塘山屋:帶鏽痕的銀灰鐵皮長屋,低斜頂,門外有金屬長椅。
func _heishuitang(node: Node3D) -> void:
	_box(node, Vector3(6.4, 2.5, 3.0), Vector3(0, 1.0, 0.8), "zinc")
	for i in 16:
		_box(node, Vector3(0.05, 2.4, 0.03), Vector3(-3.1 + i * 0.413, 1.05, -0.71), "steel")
	for x: float in [-2.2, 0.4, 2.7]:
		_box(node, Vector3(0.5, 0.35, 0.012), Vector3(x, 0.2, -0.735), "rust")
	var roof := BoxMesh.new()
	roof.size = Vector3(6.9, 0.1, 3.7)
	_mesh(node, roof, Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0, 2.38, 0.75)), "metal")
	_box(node, Vector3(1.0, 1.85, 0.05), Vector3(1.6, 1.0, -0.75), "hut_door")
	_box(node, Vector3(1.8, 0.06, 0.4), Vector3(-1.4, 0.45, -1.15), "steel")
	for x: float in [-2.1, -0.7]:
		_box(node, Vector3(0.05, 0.45, 0.36), Vector3(x, 0.2, -1.15), "steel")
	_plate(node, "黑水塘山屋", Vector3(-1.2, 1.75, -0.78), 40, Color(0.12, 0.14, 0.13))


## 黑水塘:箭竹間一片咖啡色的淺水。
func _pond(node: Node3D) -> void:
	var water := CylinderMesh.new()
	water.top_radius = 1.0
	water.bottom_radius = 1.0
	water.height = 0.04
	water.radial_segments = 20
	_mesh(node, water, Transform3D(Basis().scaled(Vector3(8.0, 1.0, 5.4)), Vector3(0, 0.02, 0)), "pond")


## 成功山屋:米灰橫板牆,暗紅邊的大片單斜屋頂往外挑,架高在木邊階梯上。
func _chenggong(node: Node3D) -> void:
	_box(node, Vector3(11.0, 1.2, 6.2), Vector3(0, 0.0, 1.0), "granite")
	_box(node, Vector3(10.4, 2.9, 5.4), Vector3(0, 2.0, 1.2), "plaster")
	for i in 10:
		_box(node, Vector3(10.42, 0.025, 0.02), Vector3(0, 0.75 + i * 0.28, -1.51), "granite")
	var tilt := Basis(Vector3.RIGHT, -0.16)
	var roof := BoxMesh.new()
	roof.size = Vector3(12.4, 0.14, 8.4)
	_mesh(node, roof, Transform3D(tilt, Vector3(0, 3.95, 0.6)), "metal")
	var trim := BoxMesh.new()
	trim.size = Vector3(12.6, 0.26, 0.14)
	_mesh(node, trim, Transform3D(tilt, Vector3(0, 3.95, 0.6) + tilt * Vector3(0, 0, -4.2)), "redwood")
	for x: float in [-4.8, 0.0, 4.8]:
		_mesh_beam(node, Vector3(x, 1.6, -1.5), Vector3(x, 4.0, -2.9), 0.05, "steel")
	for x: float in [-3.2, 3.2]:
		_box(node, Vector3(1.3, 0.9, 0.05), Vector3(x, 2.3, -1.52), "glass")
	_box(node, Vector3(1.1, 2.0, 0.06), Vector3(0, 1.62, -1.53), "wood")
	_plate(node, "成功山屋", Vector3(0, 2.95, -1.6), 60, Color(0.20, 0.08, 0.05))
	for i in 3:
		_box(node, Vector3(2.4, 0.2, 0.4), Vector3(0, 0.5 - i * 0.2, -2.3 - i * 0.4), "log")


## 2026 年啟用的奇萊山屋:原木色直板牆、灰色浪板雙斜頂,旁邊有成排不鏽鋼水塔、小風機與太陽能板。
func _qilai_lodge(node: Node3D) -> void:
	_box(node, Vector3(12.6, 0.9, 6.6), Vector3(0, -0.1, 0.8), "granite")
	_box(node, Vector3(12.0, 2.8, 5.8), Vector3(0, 1.75, 0.9), "plank")
	for i in 40:
		_box(node, Vector3(0.03, 2.75, 0.02), Vector3(-5.85 + i * 0.3, 1.77, -2.01), "hut_door")
	for side: float in [-1.0, 1.0]:
		var slope := BoxMesh.new()
		slope.size = Vector3(13.2, 0.12, 4.1)
		_mesh(node, slope, Transform3D(Basis(Vector3.RIGHT, side * 0.42), Vector3(0, 3.95, 0.9 + side * 1.75)), "roof_gray")
	var gable := PrismMesh.new()
	gable.size = Vector3(5.8, 1.45, 11.9)
	_mesh(node, gable, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 3.85, 0.9)), "plank")
	for x: float in [-4.2, -1.9, 3.6]:
		_box(node, Vector3(1.2, 0.8, 0.05), Vector3(x, 1.95, -2.03), "glass")
	_box(node, Vector3(1.1, 2.0, 0.07), Vector3(1.0, 1.35, -2.04), "hut_door")
	_box(node, Vector3(1.9, 0.5, 0.06), Vector3(1.0, 2.75, -2.06), "sign_green")
	_plate(node, "奇萊山屋", Vector3(1.0, 2.75, -2.11), 50)
	for i in 4:
		var tank := CylinderMesh.new()
		tank.top_radius = 0.62
		tank.bottom_radius = 0.62
		tank.height = 1.9
		_mesh(node, tank, Transform3D(Basis.IDENTITY, Vector3(7.4, 0.9, -1.3 + i * 1.45)), "zinc")
	_mesh_beam(node, Vector3(-7.0, 0, 3.0), Vector3(-7.0, 5.4, 3.0), 0.045, "white")
	for i in 3:
		var turn := TAU * i / 3.0
		_mesh_beam(node, Vector3(-7.0, 5.4, 2.9), Vector3(-7.0 + cos(turn) * 0.7, 5.4 + sin(turn) * 0.7, 2.9), 0.03, "white")
	var panel := BoxMesh.new()
	panel.size = Vector3(3.4, 0.05, 1.5)
	_mesh(node, panel, Transform3D(Basis(Vector3.RIGHT, -0.42), Vector3(-2.6, 4.12, -0.85)), "solar")


## 枕木階梯:每升高約 20 公分一根方木,兩端用鋼筋釘住。rope:粗繩在哪一側(1 右、-1 左),0 為沒有。
func _build_sleepers(trail: Journey, from: float, to: float, rope: float) -> void:
	var logs := []
	var at := from
	while at < to:
		var way: Vector3 = (trail.sample(at + 0.5)["position"] as Vector3) - (trail.sample(at - 0.5)["position"] as Vector3)
		var grade := absf(way.y)
		if grade < 0.1:
			at += 0.5
			continue
		var facing := Basis.looking_at(way.slide(Vector3.UP)).rotated(Vector3.UP, _random.randf_range(-0.07, 0.07))
		var center: Vector3 = trail.sample(at)["position"]
		logs.append(Transform3D(facing, center + Vector3.UP * _random.randf_range(-0.01, 0.03)))
		sleeper_spots.append(center)
		for side: float in [-0.42, 0.42]:
			var pin := center + facing.x * side + facing.z * 0.09 * signf(way.y)
			_beam(pin - Vector3.UP * 0.25, pin + Vector3.UP * 0.12, 0.011, "rust")
		at += clampf(0.2 / grade, 0.38, 1.4)
	var timber := BoxMesh.new()
	timber.size = Vector3(1.12, 0.17, 0.14)
	_multi(timber, logs, _materials["sleeper"], SEE)
	if rope == 0.0:
		return
	var count := ceili((to - from) / 6.0)
	var previous := Vector2.ZERO
	for i in count + 1:
		var peg := Vector2(lerpf(from, to, i / float(count)), 0.82)
		var foot := TrailView.beside(trail, peg.x, peg.y * rope)
		_beam(foot - Vector3.UP * 0.5, foot + Vector3.UP * ROPE_HIGH, 0.016, "metal")
		if i > 0:
			_rope(trail, previous, peg, rope, 0.0, 0.16)
		previous = peg


## 崩壁頂的稜緣:步道一側是破碎、斜層的裸岩,越過邊緣就往下崩。
func _build_scarp(trail: Journey, from: float, to: float, side: float) -> void:
	const AWAY := [1.35, 1.8, 2.3, 2.9, 3.6, 4.4, 5.4, 6.8, 8.6]
	const BUMP := [0.0, 0.35, 0.8, 1.0, 0.85, 0.7, 0.5, 0.25, 0.0]
	const ALONG := 0.7
	var noise := FastNoiseLite.new()
	noise.seed = 47
	noise.frequency = 0.13
	noise.fractal_octaves = 3
	var count := ceili((to - from) / ALONG)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var previous := []
	for i in count + 1:
		var at := lerpf(from, to, i / float(count))
		var fade := smoothstep(0.0, 6.0, minf(at - from, to - at))
		var row := []
		for k in AWAY.size():
			var point := TrailView.beside(trail, at, side * AWAY[k])
			point.y = terrain.height_at(point.x, point.z)
			# 一片片往同一邊翹起的岩層,高低不齊,有的地方露出草坡。
			var bed: float = fposmod(at * 0.42 + AWAY[k] * 0.55 + noise.get_noise_1d(at) * 2.0, 1.0)
			var rough: float = maxf(0.0, 0.55 + noise.get_noise_2d(at * 1.6, AWAY[k] * 4.0) * 1.7)
			point.y += (BUMP[k] * rough * (0.45 + 0.75 * bed)) * fade - lerpf(0.3, 0.12, minf(1.0, BUMP[k] * 3.0) * fade)
			row.append(point)
		if i > 0:
			for k in AWAY.size() - 1:
				for corner: Vector2i in [Vector2i(0, k), Vector2i(1, k), Vector2i(1, k + 1), Vector2i(0, k), Vector2i(1, k + 1), Vector2i(0, k + 1)]:
					tool.add_vertex(row[corner.y] if corner.x else previous[corner.y])
		previous = row
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = _materials["outcrop"]
	node.visibility_range_end = 600.0
	node.add_to_group("scarps")
	add_child(node)
	var blocks := [[], []]
	for i in int((to - from) * 1.1):   # 稜緣上翹起的石板與落石
		var spot := TrailView.beside(trail, _random.randf_range(from, to), side * _random.randf_range(1.7, 7.0))
		spot.y = terrain.height_at(spot.x, spot.z) + 0.08
		var tilt := Basis(Vector3.UP, 0.6 + _random.randf_range(-0.35, 0.35)) * Basis(Vector3.RIGHT, _random.randf_range(0.35, 0.75))
		blocks[i % 2].append(Transform3D(tilt.scaled(Vector3.ONE * lerpf(0.35, 1.2, pow(_random.randf(), 2.0))), spot))
	for k in 2:
		_multi(shard(90 + k, 0.6, 0.2, 1.5), blocks[k], _materials["outcrop"], 200.0)


## 箭竹隧道:兩側高過人的箭竹往中間彎,路面上方留出通道。
func _build_bamboo(trail: Journey, from: float, to: float) -> void:
	const CHUNK := 16.0
	var high := Quality.is_high()
	var stride := 0.55 if high else 1.1
	var clumps := [_bamboo_clump(1), _bamboo_clump(2)]
	var begin := from
	while begin < to:
		var end := minf(begin + CHUNK, to)
		var places := [[], []]
		var at := begin
		while at < end:
			for side: float in [-1.0, 1.0]:
				for away: float in [1.25, 1.75, 2.4, 3.2]:
					var spot := TrailView.beside(trail, at + _random.randf_range(-0.3, 0.3), side * (away + _random.randf_range(-0.12, 0.25)))
					var ground := terrain.height_at(spot.x, spot.z)
					if absf(ground - spot.y) > 2.2:
						continue
					spot.y = ground - 0.05
					# 局部的 -Z 朝向步道,竹梢往那邊彎。
					var facing := Basis.looking_at(TrailView.direction(trail, at).cross(Vector3.UP) * -side).rotated(Vector3.UP, _random.randf_range(-0.5, 0.5))
					var tall := _random.randf_range(0.8, 1.15) * smoothstep(-1.0, 6.0, minf(at - from, to - at) + 1.5)
					places[_random.randi() % 2].append(Transform3D(facing.scaled_local(Vector3(1.0, maxf(tall, 0.3), 1.0)), spot))
					if side > 0.0 and away < 1.5:
						bamboo_spots.append(spot)
			at += stride
		for k in 2:
			_multi(clumps[k], places[k], _materials["bamboo"], 48.0 if high else 30.0)
			if places[k].size() > 0:
				get_child(-1).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				get_child(-1).add_to_group("bamboo")
		begin = end


## 一叢玉山箭竹:細稈與披針形的葉子,高約 2.4 公尺。
static func _bamboo_clump(random_seed: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = random_seed
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for i in 10:
		var foot := Vector3(random.randf_range(-0.34, 0.34), 0, random.randf_range(-0.2, 0.28))
		var tall := random.randf_range(1.9, 2.6)
		var bend := Vector3(random.randf_range(-0.25, 0.25), 0, random.randf_range(-0.42, 0.05))
		var point := func(t: float) -> Vector3: return foot + Vector3.UP * tall * t + bend * t * t
		tool.set_color(Color(0.34, 0.33, 0.16))
		for k in 3:
			var a: Vector3 = point.call(k / 3.0)
			var b: Vector3 = point.call((k + 1) / 3.0)
			var thick := Vector3(0.008, 0, 0.005)
			for corner: Vector3 in [a - thick, b - thick, b + thick, a - thick, b + thick, a + thick]:
				tool.add_vertex(corner)
		for k in 13:
			var root: Vector3 = point.call(random.randf_range(0.28, 1.0))
			var out := Vector3.RIGHT.rotated(Vector3.UP, random.randf() * TAU)
			var tip := root + out * random.randf_range(0.18, 0.30) + Vector3.UP * random.randf_range(-0.12, 0.08)
			var wide := out.cross(Vector3.UP) * 0.026
			var middle := root.lerp(tip, 0.4)
			tool.set_color(Color(0.16, 0.24, 0.10).lerp(Color(0.28, 0.33, 0.17), random.randf()))
			for corner: Vector3 in [root, middle - wide, tip, root, tip, middle + wide]:
				tool.add_vertex(corner)
	return tool.commit()


## 登山口旁的台 14 甲線:柏油路面、白色邊線與雙黃線。
func _build_roadside(feature: Dictionary) -> void:
	var points: Array = feature["path"].map(func(p: Array) -> Vector3: return Vector3(p[0], p[1], p[2]))
	var half: float = feature["half"]
	var edge: String = "road_red" if feature.get("red", false) else "road_white"
	var strips := [[-half, half, 0.02, "asphalt"], [-half + 0.2, -half + 0.32, 0.035, edge], [half - 0.32, half - 0.2, 0.035, edge]]
	if edge == "road_red":
		strips.append([-0.07, 0.07, 0.035, "road_white"])
	elif half > 3.0:
		strips.append_array([[-0.16, -0.06, 0.035, "road_yellow"], [0.06, 0.16, 0.035, "road_yellow"]])
	for strip: Array in strips:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		var previous := []
		for i in points.size():
			var way: Vector3 = points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
			var right := way.slide(Vector3.UP).normalized().cross(Vector3.UP)
			var row := [points[i] + right * strip[0] + Vector3.UP * strip[2], points[i] + right * strip[1] + Vector3.UP * strip[2]]
			if i > 0:
				for corner: Vector3 in [previous[0], row[0], row[1], previous[0], row[1], previous[1]]:
					tool.add_vertex(corner)
			previous = row
		var node := MeshInstance3D.new()
		node.mesh = tool.commit()
		node.material_override = _materials[strip[3]]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 900.0
		node.add_to_group("roadsides")
		add_child(node)


## 小牌子上的字:字級放大、像素縮小,走近看才清楚。high 為每個字的公尺數。
func _fine_plate(node: Node3D, text: String, at: Vector3, high: float, color := Color(1, 0.97, 0.88)) -> void:
	_plate(node, text, at, 48, color)
	(node.get_child(-1) as Label3D).pixel_size = high / 48.0
	(node.get_child(-1) as Label3D).outline_size = 0


## 黃底紅字的「敬告遊客」牌,立在鍍鋅鋼管上。
func _notice(node: Node3D, at: Vector3, lines: String) -> void:
	_mesh_beam(node, at - Vector3.UP * 0.6, at + Vector3.UP * 1.0, 0.035, "zinc")
	_box(node, Vector3(0.66, 0.92, 0.02), at + Vector3(0, 1.42, 0), "hut_door")
	_box(node, Vector3(0.64, 0.90, 0.03), at + Vector3(0, 1.42, -0.002), "notice")
	_fine_plate(node, "敬告遊客", at + Vector3(0, 1.75, -0.022), 0.13, Color(0.62, 0.05, 0.03))
	_fine_plate(node, lines, at + Vector3(0, 1.38, -0.022), 0.058, Color(0.06, 0.06, 0.05))


## 合歡北(西)峰登山口:橘色牌頭的墨綠解說牌立在疊石矮牆後,旁邊是黃色告示牌。
func _hehuan_north_gate(node: Node3D) -> void:
	for x: float in [-0.55, 0.55]:
		_box(node, Vector3(0.12, 3.0, 0.12), Vector3(x, 1.0, 0), "sign_green")
	_box(node, Vector3(1.0, 1.62, 0.05), Vector3(0, 1.22, 0), "white")
	_box(node, Vector3(1.0, 0.26, 0.06), Vector3(0, 2.2, 0), "orange")
	_box(node, Vector3(1.0, 0.24, 0.056), Vector3(0, 1.88, 0), "map_blue")
	_fine_plate(node, "合歡山北(西)峰登山口", Vector3(0, 2.2, -0.035), 0.088)
	_fine_plate(node, "合歡北峰 2.0K\n合歡西峰 6.7K", Vector3(0, 1.3, -0.03), 0.11, Color(0.10, 0.12, 0.13))
	for x: float in [-0.24, 0.24]:
		_box(node, Vector3(0.36, 0.26, 0.055), Vector3(x, 0.68, 0), "map_blue")
	_notice(node, Vector3(-1.3, 0, 0.1), "合歡西峰步道\n全長約 6.7 公里\n上下起伏劇烈\n去程約 5 小時\n回程約 7.5 小時")
	for i in 30:   # 疊石矮牆
		var layer := i % 3
		var x := -1.75 + (i / 3) * 0.37 + layer * 0.12
		_mesh(node, shard(30 + i % 7, 0.24, 0.07, 0.42), Transform3D(Basis(Vector3.UP, _random.randf_range(-0.4, 0.4)), Vector3(x, 0.02 + layer * 0.13, -0.62 - layer * 0.03)), "outcrop", 160.0)


## 往西峰的入口:箭竹叢下的褐色箭頭牌,旁邊是黃色告示牌。
func _west_peak_notice(node: Node3D) -> void:
	_box(node, Vector3(0.07, 0.8, 0.05), Vector3(0.55, 0.1, 0), "log")
	_box(node, Vector3(0.78, 0.17, 0.035), Vector3(0.55, 0.42, -0.03), "redwood")
	_fine_plate(node, "往西合歡山→", Vector3(0.55, 0.42, -0.052), 0.115, Color(0.85, 0.83, 0.78))
	_notice(node, Vector3(-0.45, 0, 0), "合歡西峰步道\n北峰再往西 4.7 公里\n上下起伏劇烈\n體力不支\n請即刻返程")


## 稜線上的積水:混濁的黃褐色。水窪已修進地形,這裡只鋪水面,輪廓由岸邊的地形遮出來。
func _mud_pond(node: Node3D, radius: float) -> void:
	const SIDES := 28
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for i in SIDES:
		for corner: Vector2 in [Vector2.ZERO, Vector2(i, 1), Vector2(i + 1, 1)]:
			tool.set_uv(Vector2(corner.y, 0))
			tool.add_vertex(Vector3(cos(corner.x * TAU / SIDES), 0, sin(corner.x * TAU / SIDES)) * corner.y * radius)
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/trail/lake.gdshader")
	material.set_shader_parameter("noise_map", _water_noise())
	material.set_shader_parameter("shallow_color", Vector3(0.27, 0.215, 0.14))
	material.set_shader_parameter("deep_color", Vector3(0.20, 0.155, 0.10))
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = tool.commit()
	water.material_override = material
	water.position.y = -0.3
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(water)


## 微波反射板:6 × 3 片鋁板拼成的大平面,下面是鏽褐色的鋼架;正面朝 -Z。尺寸由照片推估。
func _microwave_reflector(node: Node3D) -> void:
	const WIDE := 14.6
	const TALL := 9.1
	const FOOT := 3.0
	var face := QuadMesh.new()
	face.size = Vector2(WIDE, TALL)
	_mesh(node, face, Transform3D(Basis(Vector3.UP, PI), Vector3(0, FOOT + TALL / 2.0, -0.09)), "reflector", FAR)
	var slab := BoxMesh.new()
	slab.size = Vector3(WIDE, TALL, 0.16)
	_mesh(node, slab, Transform3D(Basis.IDENTITY, Vector3(0, FOOT + TALL / 2.0, 0)), "zinc", FAR)
	_box(node, Vector3(0.62, 0.17, 0.02), Vector3(-6.75, FOOT + 0.42, -0.1), "door")
	_fine_plate(node, "MICROFLECTOR", Vector3(-6.75, FOOT + 0.42, -0.115), 0.075, Color(0.72, 0.58, 0.22))
	var place := func(p: Vector3) -> Vector3: return node.transform * p
	var link := func(a: Vector3, b: Vector3, thick: float) -> void: _beam(place.call(a), place.call(b), thick, "girder")
	const BAY := WIDE / 6.0
	for i in 7:
		var x := -WIDE / 2.0 + i * BAY
		link.call(Vector3(x, FOOT, -0.05), Vector3(x, -0.4, -0.95), 0.075)
		link.call(Vector3(x, FOOT, 0.2), Vector3(x, -0.4, 1.9), 0.075)
		link.call(Vector3(x, FOOT + TALL * 0.8, 0.12), Vector3(x, -0.4, 1.9), 0.06)
		link.call(Vector3(x, 1.4, -0.52), Vector3(x, 1.4, 1.1), 0.04)
		if i < 6:
			for z: Vector2 in [Vector2(-0.05, -0.95), Vector2(0.2, 1.9)]:
				link.call(Vector3(x, FOOT, z.x), Vector3(x + BAY, -0.2, z.y), 0.045)
				link.call(Vector3(x + BAY, FOOT, z.x), Vector3(x, -0.2, z.y), 0.045)
	for z: float in [-0.95, 1.9]:
		_box(node, Vector3(WIDE + 0.8, 0.5, 0.6), Vector3(0, -0.12, z), "granite")
	for k in 4:
		link.call(Vector3(-WIDE / 2.0, FOOT + k * TALL / 3.0, 0.14), Vector3(WIDE / 2.0, FOOT + k * TALL / 3.0, 0.14), 0.07)
	# 板子前的疊石。
	var cairn := node.transform * Vector3(-1.0, 0, -7.6)
	cairn.y = terrain.height_at(cairn.x, cairn.z)
	var top := 0.0
	for i in 9:
		var size := lerpf(0.42, 0.07, i / 8.0)
		var thick := lerpf(0.07, 0.025, i / 8.0)
		_mesh(self, shard(50 + i, size, thick, size * 1.7), Transform3D(Basis(Vector3.UP, i * 1.9), cairn + Vector3(0, top + thick * 0.6, 0)), "outcrop", 160.0)
		top += thick * 1.75


## 解說牌的示意圖:淺色底上的等高線與一條紅色步道。
static func _map_picture() -> ImageTexture:
	const SIZE := Vector2i(256, 128)
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.012
	var picture := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGB8)
	for y in SIZE.y:
		for x in SIZE.x:
			var high := noise.get_noise_2d(x, y) * 14.0
			var color := Color(0.62, 0.74, 0.64).lerp(Color(0.80, 0.78, 0.62), clampf(high * 0.12 + 0.5, 0.0, 1.0))
			if absf(high - roundf(high)) < 0.07:
				color = Color(0.45, 0.50, 0.40)
			if absf(y - 64.0 - sin(x * 0.045) * 26.0 - sin(x * 0.13) * 6.0) < 1.6 and x > 18 and x < 236:
				color = Color(0.72, 0.10, 0.06)
			if x < 4 or y < 4 or x > SIZE.x - 5 or y > SIZE.y - 5:
				color = Color(0.85, 0.86, 0.82)
			picture.set_pixel(x, y, color)
	picture.generate_mipmaps()
	return ImageTexture.create_from_image(picture)


## 反射板的正面:一片片鉚釘鋁板,接縫下有黑色水痕。
static func _reflector_picture() -> ImageTexture:
	const PANEL := Vector2i(160, 200)
	var size := Vector2i(PANEL.x * 6, PANEL.y * 3)
	var source := FastNoiseLite.new()
	source.seed = 4
	source.frequency = 0.012
	source.domain_warp_enabled = false
	var picture := source.get_image(size.x, size.y)
	picture.convert(Image.FORMAT_RGB8)
	picture.adjust_bcs(0.72, 0.13, 1.0)
	var random := RandomNumberGenerator.new()
	random.seed = 12
	for column in 6:
		for row in 3:
			var corner := Vector2i(column * PANEL.x, row * PANEL.y)
			for y in range(9, PANEL.y, 12):
				for x in range(5, PANEL.x, 9):
					picture.fill_rect(Rect2i(corner + Vector2i(x, y), Vector2i(2, 2)), Color(0.44, 0.45, 0.46))
			picture.fill_rect(Rect2i(corner + Vector2i(0, PANEL.y / 2), Vector2i(PANEL.x, 1)), Color(0.36, 0.37, 0.38))
			picture.fill_rect(Rect2i(corner, Vector2i(PANEL.x, 3)), Color(0.20, 0.21, 0.22))
			picture.fill_rect(Rect2i(corner, Vector2i(3, PANEL.y)), Color(0.20, 0.21, 0.22))
			if row == 0:
				continue
			for streak in 4:   # 接點往下流的水痕,最下排最長
				var near := streak < 2
				var x := (streak % 2) * 7 - 4 if near else random.randi_range(30, PANEL.x - 30)
				var long := random.randi_range(60, 130) if near and row == 2 else random.randi_range(12, 40)
				for y in long:
					var wide := int(lerpf(11.0 if near else 6.0, 1.0, y / float(long)))
					var left := clampi(corner.x + x, 0, size.x - 12)
					picture.fill_rect(Rect2i(Vector2i(left, corner.y + y), Vector2i(wide, 1)), Color(0.10, 0.10, 0.10).lerp(Color(0.42, 0.43, 0.44), pow(y / float(long), 2.0)))
	picture.generate_mipmaps()
	return ImageTexture.create_from_image(picture)


## 高山湖:湖盆已修進地形,這裡只鋪水面;水面略大於水邊,由湖岸的地形遮出輪廓。
## muddy 為泥水的小池(天池):水邊是黃褐色、中央映著天空,只有靠步道的一側是泥灘,其餘箭竹長到水邊。
func _build_lake(feature: Dictionary) -> void:
	const RINGS := 6
	var ring: Array = feature["ring"]
	var level: float = feature["level"]
	var center := Vector2.ZERO
	for point: Array in ring:
		center += Vector2(point[0], point[1]) / ring.size()
	var reach := 0.0
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(i: int, k: int) -> void:
		var point: Array = ring[i % ring.size()]
		var out := (Vector2(point[0], point[1]) - center)
		var spot := out * (k / float(RINGS)) + (out.normalized() * 2.0 if k == RINGS else Vector2.ZERO)
		tool.set_uv(Vector2(k / float(RINGS), i / float(ring.size())))
		tool.set_normal(Vector3.UP)
		tool.add_vertex(Vector3(spot.x, 0, spot.y))
	for i in ring.size():
		reach = maxf(reach, center.distance_to(Vector2(ring[i][0], ring[i][1])))
		for k in RINGS:
			for corner: Vector2i in [Vector2i(i, k), Vector2i(i, k + 1), Vector2i(i + 1, k + 1), Vector2i(i, k), Vector2i(i + 1, k + 1), Vector2i(i + 1, k)]:
				at.call(corner.x, corner.y)
	var muddy: bool = feature.get("muddy", false)
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/trail/lake.gdshader")
	material.set_shader_parameter("noise_map", _water_noise())
	if muddy:
		material.set_shader_parameter("shallow_color", Vector3(0.17, 0.135, 0.085))
		material.set_shader_parameter("deep_color", Vector3(0.075, 0.13, 0.22))
	var water := MeshInstance3D.new()
	water.name = "Lake"
	water.mesh = tool.commit()
	water.material_override = material
	water.position = Vector3(center.x, level, center.y)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	if muddy:
		_build_mud_beach(feature["line"], ring, center, level, reach)
		return
	_view.material.set_shader_parameter("lake", Vector4(center.x, level, center.y, reach + 30.0))
	# 水裡、湖岸不長草也不種樹;湖四周只有草坡。
	_pools.append(Vector3(center.x, center.y, reach * 0.62))
	for i in range(0, ring.size(), 3):
		_pools.append(Vector3(ring[i][0], ring[i][1], 13.0))
	_openings.append(Vector3(center.x, center.y, feature.get("clear", reach + 40.0)))
	# 水邊散著石頭。
	var random := RandomNumberGenerator.new()
	random.seed = 41
	var places := []
	for i in 340:
		var angle := random.randi() % ring.size()
		var edge := Vector2(ring[angle][0], ring[angle][1])
		var spot := edge + (edge - center).normalized() * lerpf(-1.5, 9.0, pow(random.randf(), 1.6)) + Vector2(random.randf_range(-3.0, 3.0), random.randf_range(-3.0, 3.0))
		var size := lerpf(0.25, 1.5, pow(random.randf(), 4.0))
		if Vector2(_view.trails[feature["line"]].sample(_nearest(feature["line"], spot))["position"].x, _view.trails[feature["line"]].sample(_nearest(feature["line"], spot))["position"].z).distance_to(spot) < 1.6:
			continue
		places.append(Transform3D(Basis(Vector3.UP, random.randf() * TAU).rotated(Vector3.RIGHT, random.randf_range(-0.2, 0.2)).scaled(Vector3.ONE * size), Vector3(spot.x, terrain.height_at(spot.x, spot.y) + 0.02, spot.y)))
	_multi(shard(61, 0.32, 0.14, 0.7), places, _materials["lake_stone"], 200.0)


## 泥水小池靠步道的一側:緩緩的泥灘,散著碎石。水裡不長草,對岸的箭竹長到水邊。
func _build_mud_beach(line: String, ring: Array, center: Vector2, level: float, reach: float) -> void:
	var here: Vector3 = _view.trails[line].sample(_nearest(line, center))["position"]
	var gap := Vector2(here.x, here.z).distance_to(center)
	var toward := (Vector2(here.x, here.z) - center) / gap
	var beach := center + toward * reach * 0.25
	_view.material.set_shader_parameter("lake", Vector4(beach.x, level, beach.y, gap - reach * 0.25))   # 不漫過步道
	_view.material.set_shader_parameter("shore_tint", Vector3(0.52, 0.48, 0.41))
	_openings.append(Vector3(center.x, center.y, reach + 40.0))
	var random := RandomNumberGenerator.new()
	random.seed = 43
	var places := []
	for i in ring.size():
		var edge := Vector2(ring[i][0], ring[i][1])
		_pools.append(Vector3(edge.x, edge.y, 1.0))
		_pools.append(Vector3(center.lerp(edge, 0.5).x, center.lerp(edge, 0.5).y, center.distance_to(edge) * 0.5))
		var out := (edge - center).normalized()
		if (edge - center).dot(toward) < 3.0:
			continue
		_pools.append(Vector3(edge.x + toward.x * 3.0, edge.y + toward.y * 3.0, 3.5))
		for k in 22:
			var spot := edge + out * lerpf(-1.0, 7.0, random.randf()) + Vector2(random.randf_range(-1.5, 1.5), random.randf_range(-1.5, 1.5))
			var path: Vector3 = _view.trails[line].sample(_nearest(line, spot))["position"]
			if Vector2(path.x, path.z).distance_to(spot) < 1.6:
				continue
			var size := lerpf(0.05, 0.32, pow(random.randf(), 3.0))
			places.append(Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * size), Vector3(spot.x, terrain.height_at(spot.x, spot.y) + 0.01, spot.y)))
	_multi(shard(61, 0.32, 0.14, 0.7), places, _materials["lake_stone"], 80.0)


## 線上離 spot 最近處的沿線距離(每 4 公尺取樣)。
func _nearest(line: String, spot: Vector2) -> float:
	if not _track.has(line):
		var points := PackedVector2Array()
		for i in int(_view.trails[line].total_length / 4.0) + 1:
			var here: Vector3 = _view.trails[line].sample(i * 4.0)["position"]
			points.append(Vector2(here.x, here.z))
		_track[line] = points
	var best := 0
	for i in _track[line].size():
		if _track[line][i].distance_squared_to(spot) < _track[line][best].distance_squared_to(spot):
			best = i
	return best * 4.0


## 步道兩旁的亂石堆:一塊塊大岩塊疊著,路從中間繞過去。flat 為滿地的板岩碎片。
func _build_boulders(trail: Journey, from: float, to: float, reach: float, flat := false) -> void:
	for kind in 4:
		var places := []
		for i in ceili((to - from) * reach * (0.25 if flat else 0.035)):
			var at := _random.randf_range(from, to)
			var size := lerpf(0.12, 0.9, pow(_random.randf(), 3.2)) if flat else lerpf(0.35, 1.35, pow(_random.randf(), 1.8))
			var spot := TrailView.beside(trail, at, (1.0 if _random.randf() < 0.5 else -1.0) * lerpf(1.5 + size, reach, pow(_random.randf(), 1.4)))
			if _blocks_path(trail, at, spot, 1.3 + size, flat):
				continue
			spot.y = terrain.height_at(spot.x, spot.z)
			boulder_spots.append(spot)
			places.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).rotated(Vector3.RIGHT, _random.randf_range(-0.45, 0.45)).scaled(Vector3.ONE * size), spot))
		_multi(shard(240 + kind, 1.0, 0.16 if flat else 0.55, 1.6 if flat else 1.9), places, _materials["outcrop" if flat else "pale_rock"], 140.0 if flat else 500.0)


## 石頭會不會壓到路,含轉彎處的另一段。碎片數量多,只看前後 60 公尺。
func _blocks_path(trail: Journey, at: float, spot: Vector3, room: float, close_by: bool) -> bool:
	var near := [_nearest(trail.line, Vector2(spot.x, spot.z))] if not close_by else range(maxi(0, int(at) - 60), int(minf(trail.total_length, at + 60.0)), 3)
	return near.any(func(along: float) -> bool:
		var here: Vector3 = trail.sample(along)["position"]
		return Vector2(here.x - spot.x, here.z - spot.z).length() < room)


## 被風雪磨白的圓柏枯枝,散在稜線步道兩旁。
func _build_silverwood(trail: Journey, from: float, to: float) -> void:
	var at := from + 3.0
	var side := 1.0
	while at < to:
		var spot := TrailView.beside(trail, at, side * _random.randf_range(2.6, 8.0))
		spot.y = terrain.height_at(spot.x, spot.z) - 0.15
		_snag(spot, _random.randf_range(1.3, 2.6), _random)
		side = -side
		at += _random.randf_range(8.0, 15.0)


## 一株扭曲的枯木:樹幹分三節彎折,枝條多半偏向背風的西側。
func _snag(foot: Vector3, height: float, random: RandomNumberGenerator) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lean := Vector3(-random.randf_range(0.2, 0.6), 0, random.randf_range(-0.3, 0.3))
	var spine := [Vector3.ZERO]
	for i in 3:
		spine.append(spine[-1] + (Vector3.UP + lean * (i + 0.5) * 0.6 + Vector3(random.randf_range(-0.2, 0.2), 0, random.randf_range(-0.2, 0.2))) * height / 3.0)
		Scenery._limb(tool, spine[i], spine[i + 1], height * 0.055 * (1.0 - i * 0.27), height * 0.055 * (0.73 - i * 0.27) + 0.008, 6)
	for i in 7:
		var root: Vector3 = spine[1].lerp(spine[3], i / 7.0)
		var out := (lean * 1.4 + Vector3(random.randf_range(-0.9, 0.9), random.randf_range(-0.05, 0.9), random.randf_range(-0.9, 0.9))).normalized() * height * random.randf_range(0.2, 0.42)
		var bend := root + out * 0.6
		Scenery._limb(tool, root, bend, height * 0.02, height * 0.011, 4)
		Scenery._limb(tool, bend, bend + (out * 0.5).rotated(Vector3.UP, random.randf_range(-0.8, 0.8)) + Vector3.UP * height * 0.06, height * 0.011, 0.004, 4)
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = _materials["silver"]
	node.position = foot
	node.visibility_range_end = SEE
	node.add_to_group("silverwood")
	add_child(node)


## 向陽登山口:苔蘚砌石牆與石階,立著步道解說牌;牌前是「一人一公斤」的碎石堆與磅秤。
func _xiangyang_gate(node: Node3D) -> void:
	_box(node, Vector3(8.4, 3.2, 0.9), Vector3(-0.6, 1.1, 3.4), "moss")
	for i in 7:   # 右側往上的石階
		_box(node, Vector3(2.3, 0.6, 0.5), Vector3(4.7, -0.12 + i * 0.2, 2.6 + i * 0.42), "masonry")
	_box(node, Vector3(3.4, 1.5, 0.07), Vector3(-1.2, 1.85, 1.0), "map_board")
	_box(node, Vector3(3.4, 0.3, 0.08), Vector3(-1.2, 2.45, 0.99), "sign_brown")
	for x: float in [-2.7, 0.3]:
		_box(node, Vector3(0.12, 2.9, 0.12), Vector3(x, 1.1, 1.08), "sign_brown")
	_plate(node, "嘉明湖國家步道", Vector3(-1.2, 2.45, 0.93), 40)
	_box(node, Vector3(1.5, 0.75, 0.03), Vector3(2.0, 1.15, 1.3), "white")
	_plate(node, "一人一公斤", Vector3(2.0, 1.15, 1.27), 38, Color(0.10, 0.12, 0.12))
	for x: float in [1.28, 2.72]:
		_box(node, Vector3(0.05, 1.7, 0.05), Vector3(x, 0.75, 1.33), "steel")
	var random := RandomNumberGenerator.new()
	random.seed = 52
	var places := []
	for i in 260:
		var turn := random.randf() * TAU
		var far := sqrt(random.randf()) * 1.45
		var spot := Vector3(2.0 + cos(turn) * far, maxf(0.0, 0.72 * (1.0 - far / 1.5)), -0.3 + sin(turn) * far * 0.8)
		places.append(node.transform * Transform3D(Basis(Vector3.UP, turn * 3.0).rotated(Vector3.RIGHT, random.randf_range(-0.5, 0.5)).scaled(Vector3.ONE * random.randf_range(0.5, 1.5)), spot))
	_multi(shard(63, 0.12, 0.07, 0.24), places, _materials["schist"], 120.0)
	_box(node, Vector3(0.34, 0.5, 0.26), Vector3(0.1, 0.25, -0.4), "mint")   # 磅秤
	_box(node, Vector3(0.26, 0.26, 0.02), Vector3(0.1, 0.28, -0.54), "white")
	_box(node, Vector3(0.4, 0.04, 0.32), Vector3(0.1, 0.52, -0.4), "sheet")


## 1.5K 觀景台:木棧平台與深褐欄杆,面向關山大崩壁擺著斜放的解說牌。山谷在 +Z 側。
func _xiangyang_deck(node: Node3D) -> void:
	for i in 30:
		_box(node, Vector3(0.24, 0.07, 6.6), Vector3(-3.6 + i * 0.25, 0.12, 0.6), "deck")
	_box(node, Vector3(7.6, 3.4, 0.3), Vector3(0, -1.62, 3.7), "sign_brown")
	for x: float in [-3.7, 3.7]:
		_box(node, Vector3(0.3, 2.6, 6.4), Vector3(x, -1.25, 0.6), "sign_brown")
	var rail := func(a: Vector3, b: Vector3) -> void:
		var count := ceili(a.distance_to(b) / 1.85)
		for i in count + 1:
			var at := a.lerp(b, i / float(count))
			_box(node, Vector3(0.15, 1.2, 0.15), at + Vector3.UP * 0.7, "sign_brown")
		for high: float in [0.55, 0.85, 1.15]:
			_mesh_beam(node, a + Vector3.UP * high, b + Vector3.UP * high, 0.045, "sign_brown")
	rail.call(Vector3(-3.65, 0.1, 3.8), Vector3(3.65, 0.1, 3.8))
	rail.call(Vector3(-3.65, 0.1, 3.8), Vector3(-3.65, 0.1, -2.0))
	rail.call(Vector3(3.65, 0.1, 3.8), Vector3(3.65, 0.1, -2.0))
	var panel := BoxMesh.new()
	panel.size = Vector3(1.9, 0.05, 1.0)
	_mesh(node, panel, Transform3D(Basis(Vector3.RIGHT, -0.62), Vector3(1.4, 1.15, 3.2)), "map_board")
	for x: float in [0.4, 2.4]:
		_box(node, Vector3(0.14, 1.1, 0.14), Vector3(x, 0.6, 3.2), "sign_brown")
	for x: float in [-3.1]:   # 靠邊的長椅
		_box(node, Vector3(0.42, 0.08, 3.2), Vector3(x, 0.6, 1.4), "deck")
		for z: float in [0.1, 2.7]:
			_box(node, Vector3(0.36, 0.45, 0.12), Vector3(x, 0.36, z), "sign_brown")


## 向陽山屋:橫板木牆、紅褐鐵皮屋頂,蓋在有欄杆的架高木平台上;門前搭著透光浪板棚,棚下是木桌椅。
func _xiangyang_hut(node: Node3D) -> void:
	_box(node, Vector3(12.8, 1.8, 11.8), Vector3(0, -0.96, 0.4), "sign_brown")
	for i in 26:
		_box(node, Vector3(0.46, 0.08, 6.0), Vector3(-6.3 + i * 0.504, 0.03, -2.5), "deck")
	for side: float in [-1.0, 1.0]:   # 平台邊的欄杆,中間留給石階
		for i in 5:
			_box(node, Vector3(0.14, 1.05, 0.14), Vector3(side * (1.5 + i * 1.2), 0.55, -5.4), "log")
			_box(node, Vector3(0.14, 1.05, 0.14), Vector3(side * 6.3, 0.55, -5.4 + i * 1.4), "log")
		for high: float in [0.55, 0.98]:
			_box(node, Vector3(4.8, 0.09, 0.08), Vector3(side * 3.9, high, -5.4), "log")
			_box(node, Vector3(0.08, 0.09, 5.6), Vector3(side * 6.3, high, -2.6), "log")
	_box(node, Vector3(12.0, 2.9, 6.0), Vector3(0, 1.5, 3.4), "timber")
	for i in 11:
		_box(node, Vector3(12.02, 0.025, 0.02), Vector3(0, 0.32 + i * 0.26, 0.39), "sign_brown")
	for x: float in [-6.0, -2.0, 2.0, 6.0]:
		_box(node, Vector3(0.16, 2.9, 0.14), Vector3(x, 1.5, 0.36), "sign_brown")
	for side: float in [-1.0, 1.0]:
		var slope := BoxMesh.new()
		slope.size = Vector3(13.4, 0.12, 4.3)
		_mesh(node, slope, Transform3D(Basis(Vector3.RIGHT, side * 0.44), Vector3(0, 3.85, 3.4 + side * 1.85)), "roof_brown")
	var gable := PrismMesh.new()
	gable.size = Vector3(6.0, 1.5, 11.9)
	_mesh(node, gable, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 3.65, 3.4)), "timber")
	_box(node, Vector3(1.0, 2.05, 0.08), Vector3(-1.2, 1.12, 0.36), "plank")
	for side: float in [-0.24, 0.24]:   # 門上的春聯
		_box(node, Vector3(0.32, 0.5, 0.02), Vector3(-1.2 + side, 1.55, 0.31), "signal")
	_box(node, Vector3(1.75, 0.5, 0.05), Vector3(0.6, 2.2, 0.35), "plank")
	_plate(node, "向陽山屋", Vector3(0.6, 2.28, 0.31), 50, Color(0.86, 0.85, 0.80))
	_plate(node, "Siangyang Cabin", Vector3(0.6, 2.06, 0.31), 18, Color(0.86, 0.85, 0.80))
	_box(node, Vector3(1.6, 1.1, 0.04), Vector3(3.6, 1.55, 0.35), "map_board")
	# 前棚:木柱、格狀樑與半透明的浪板。
	for x: float in [-5.8, -1.95, 1.95, 5.8]:
		_box(node, Vector3(0.16, 2.6, 0.16), Vector3(x, 1.35, -4.7), "sign_brown")
		_mesh_beam(node, Vector3(x, 2.95, 0.4), Vector3(x, 2.6, -5.1), 0.07, "sign_brown")
	for i in 5:
		_mesh_beam(node, Vector3(-6.0, 2.62 + i * 0.07, -4.9 + i * 1.2), Vector3(6.0, 2.62 + i * 0.07, -4.9 + i * 1.2), 0.045, "sign_brown")
	var awning := BoxMesh.new()
	awning.size = Vector3(12.6, 0.04, 5.8)
	_mesh(node, awning, Transform3D(Basis(Vector3.RIGHT, -0.06), Vector3(0, 2.88, -2.3)), "awning")
	for x: float in [-4.2, 3.9]:
		_box(node, Vector3(2.2, 0.08, 0.8), Vector3(x, 0.8, -2.4), "deck")
		_box(node, Vector3(1.8, 0.7, 0.1), Vector3(x, 0.42, -2.4), "log")
		for z: float in [-3.1, -1.7]:
			_box(node, Vector3(2.2, 0.07, 0.28), Vector3(x, 0.48, z), "deck")
			_box(node, Vector3(1.9, 0.4, 0.08), Vector3(x, 0.26, z), "log")
	for i in 7:   # 由步道上來的石階
		_box(node, Vector3(2.4, 0.6, 0.5), Vector3(0, -0.36 - i * 0.2, -5.8 - i * 0.36), "masonry")


## 向陽名樹:長在白色岩盤上的老圓柏,銀白扭曲的樹幹,樹冠一層層往西飄。
func _xiangyang_tree(node: Node3D) -> void:
	var back := node.basis.inverse()
	var blown := back * Vector3(-1.0, 0, -0.15).normalized()   # 樹冠飄去的方向
	var other := Vector3.UP.cross(blown)
	for part: Array in [[211, Vector3(2.6, 0.8, 4.4), Vector3(0, -0.35, 0)], [212, Vector3(1.7, 0.6, 3.0), blown * 2.0 + Vector3.UP * -0.5], [213, Vector3(1.5, 0.55, 2.8), blown * -1.7 + other * 1.0 - Vector3.UP * 0.5], [214, Vector3(1.4, 0.5, 2.4), other * -2.0 - Vector3.UP * 0.55]]:
		_mesh(node, shard(part[0], part[1].x, part[1].y, part[1].z), Transform3D(Basis(Vector3.UP, part[0] * 1.3), part[2]), "pale_rock")
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spine := [Vector3.UP * 0.2, blown * -0.10 + Vector3.UP * 1.0, blown * 0.05 + other * 0.08 + Vector3.UP * 1.8, blown * 0.35 + Vector3.UP * 2.45]
	var thick := [0.52, 0.36, 0.29, 0.2]
	for i in 3:
		for twist in 3:   # 幾股扭在一起的樹幹
			var turn := func(k: int) -> Vector3: return (blown * cos(twist * TAU / 3.0 + k * 1.1) + other * sin(twist * TAU / 3.0 + k * 1.1)) * thick[k] * 0.45
			Scenery._limb(tool, spine[i] + turn.call(i), spine[i + 1] + turn.call(i + 1), thick[i] * 0.62, thick[i + 1] * 0.62, 7)
	Scenery._limb(tool, spine[0] + Vector3.UP * 0.35, spine[0] + blown * 1.5 + Vector3.UP * 0.75, 0.14, 0.09, 6)   # 左下的枯枝
	Scenery._limb(tool, spine[0] + blown * 1.5 + Vector3.UP * 0.75, spine[0] + blown * 2.7 + other * 0.2 + Vector3.UP * 0.35, 0.09, 0.02, 5)
	# 樹枝末端 [往飄去方向, 橫向, 高, 樹叢大小]
	var tufts := []
	for tip: Array in [[4.1, 0.1, 4.45, 0.42], [3.5, 0.3, 4.55, 0.5], [2.9, -0.4, 4.45, 0.58], [2.3, 0.5, 4.75, 0.62], [1.7, -0.5, 4.85, 0.66], [1.2, 0.6, 4.6, 0.62], [0.7, -0.5, 4.5, 0.66], [0.2, 0.4, 4.2, 0.6], [-0.4, -0.3, 3.85, 0.56], [-0.8, 0.4, 3.4, 0.5], [-1.15, 0.0, 2.95, 0.42], [2.0, 0.0, 4.3, 0.5], [0.3, 0.9, 3.7, 0.5]]:
		var top: Vector3 = blown * tip[0] + other * tip[1] + Vector3.UP * tip[2]
		var elbow: Vector3 = spine[3].lerp(top, 0.45) + Vector3.UP * 0.05 - blown * 0.1
		Scenery._limb(tool, spine[2].lerp(spine[3], 0.6), elbow, 0.12, 0.07, 5)
		Scenery._limb(tool, elbow, top, 0.07, 0.025, 5)
		tufts.append([top, tip[3]])
	tool.generate_normals()
	_mesh(node, tool.commit(), Transform3D.IDENTITY, "silver")
	var crown := Scenery._cards(_juniper(), 1.9, 0.95, 5, 0.12, 0.2)
	for i in tufts.size():
		for k in 2:
			var leaf := MeshInstance3D.new()
			leaf.mesh = crown
			leaf.transform = Transform3D(Basis(Vector3.UP, i * 1.7 + k * 0.9).scaled(Vector3(1.15, 0.62, 1.15) * tufts[i][1]), tufts[i][0] + blown * k * 0.4 - Vector3.UP * (0.30 + k * 0.08))
			leaf.visibility_range_end = 900.0
			node.add_child(leaf)
	for i in 8:   # 保護老樹的矮柵
		var turn := TAU * i / 8.0
		var spot := _on_ground(node, Vector3(cos(turn), 0, sin(turn)) * 3.6)
		_mesh_beam(node, spot - Vector3.UP * 0.3, spot + Vector3.UP * 0.65, 0.035, "log")
		var next := _on_ground(node, Vector3(cos(turn + TAU / 8.0), 0, sin(turn + TAU / 8.0)) * 3.6)
		_mesh_beam(node, spot + Vector3.UP * 0.55, next + Vector3.UP * 0.55, 0.012, "rope")


func _juniper() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/trail/foliage.gdshader")
	material.set_shader_parameter("picture", load(NATURE + "shrub.png"))
	material.set_shader_parameter("tint", Color(0.36, 0.46, 0.34))
	material.set_shader_parameter("cut", 0.42)
	return material


## 跳跳石:向陽山東側一塊將近 9 公尺寬、可以躺上去的大岩板,四周是亂石堆。
func _jiaming_rock(node: Node3D) -> void:
	_mesh(node, shard(231, 4.4, 1.25, 8.6), Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, 0.13), Vector3(0, 0.75, 0)), "pale_rock")
	_mesh(node, shard(232, 2.4, 0.9, 5.0), Transform3D(Basis(Vector3.UP, 1.9) * Basis(Vector3.RIGHT, -0.2), Vector3(2.8, -0.1, 2.4)), "pale_rock")


## 嘉明湖山屋:白色橫板牆、紅色大屋頂,山牆朝著步道,門廊上是金字屋名,前面一排藍色沙包。
func _jiaming_hut(node: Node3D) -> void:
	_box(node, Vector3(17.5, 1.6, 11.6), Vector3(0, -0.74, 2.6), "masonry")
	_box(node, Vector3(16.0, 2.9, 7.0), Vector3(0, 1.5, 4.8), "siding")
	var roof := PrismMesh.new()   # 大屋頂,山牆朝前
	roof.size = Vector3(16.0, 2.9, 7.0)
	_mesh(node, roof, Transform3D(Basis.IDENTITY, Vector3(0, 4.4, 4.8)), "roof_red_pale")
	for side: float in [-1.0, 1.0]:
		var slope := BoxMesh.new()
		slope.size = Vector3(9.3, 0.14, 8.6)
		_mesh(node, slope, Transform3D(Basis(Vector3.BACK, -side * 0.349), Vector3(side * 4.25, 4.42, 4.4)), "roof_red")
		var trim := BoxMesh.new()
		trim.size = Vector3(9.3, 0.26, 0.1)
		_mesh(node, trim, Transform3D(Basis(Vector3.BACK, -side * 0.349), Vector3(side * 4.25, 4.42, 0.08)), "white")
	# 門廊:較低的白色山牆、藍灰柱子。
	var porch := PrismMesh.new()
	porch.size = Vector3(11.4, 2.05, 0.16)
	_mesh(node, porch, Transform3D(Basis.IDENTITY, Vector3(0, 3.65, -1.7)), "siding")
	for i in 8:
		var wide := 11.2 * (1.0 - (i + 0.5) / 8.4)
		_box(node, Vector3(wide, 0.025, 0.02), Vector3(0, 2.78 + i * 0.24, -1.79), "pale")
	for side: float in [-1.0, 1.0]:
		var slope := BoxMesh.new()
		slope.size = Vector3(6.4, 0.12, 3.4)
		_mesh(node, slope, Transform3D(Basis(Vector3.BACK, -side * 0.346), Vector3(side * 2.95, 3.72, -0.2)), "roof_red")
		var trim := BoxMesh.new()
		trim.size = Vector3(6.4, 0.2, 0.08)
		_mesh(node, trim, Transform3D(Basis(Vector3.BACK, -side * 0.346), Vector3(side * 2.95, 3.72, -1.92)), "white")
	_box(node, Vector3(16.4, 0.2, 0.2), Vector3(0, 2.62, -1.7), "white")
	for i in 7:
		_box(node, Vector3(0.18, 2.6, 0.18), Vector3(-7.8 + i * 2.6, 1.3, -1.7), "post_blue")
	for i in 11:
		_box(node, Vector3(16.02, 0.02, 0.02), Vector3(0, 0.3 + i * 0.25, 1.29), "pale")
	for x: float in [-6.4, -3.8, 3.8, 6.4]:
		_box(node, Vector3(1.5, 0.95, 0.06), Vector3(x, 1.75, 1.28), "glass")
	_box(node, Vector3(1.1, 2.05, 0.08), Vector3(0, 1.05, 1.27), "hut_door")
	_plate(node, "嘉 明 湖 山 屋", Vector3(0, 3.05, -1.83), 78, Color(0.42, 0.28, 0.07))
	var line := [["signal", -4.6], ["door", -3.9], ["orange", -3.3], ["solar", -1.8], ["steel", -1.2], ["signal", 0.9], ["lime", 1.6], ["solar", 2.2], ["orange", 4.4]]   # 門廊晾著雨衣
	for item: Array in line:
		_box(node, Vector3(0.42, 0.75, 0.05), Vector3(item[1], 1.75, -1.35), item[0])
	_mesh_beam(node, Vector3(-5.2, 2.14, -1.35), Vector3(5.2, 2.14, -1.35), 0.01, "rope")
	var bag := CapsuleMesh.new()
	bag.radius = 0.2
	bag.height = 0.78
	for i in 34:   # 兩層沙包,中間留出口
		var x := -7.6 + (i % 17) * 0.94 + (0.45 if i > 16 else 0.0)
		if absf(x - 4.4) < 1.0:
			continue
		var at := _on_ground(node, Vector3(x, 0, -3.3))
		_mesh(node, bag, Transform3D(Basis(Vector3.BACK, PI / 2.0).scaled(Vector3(1, 1, 1.35)), at + Vector3.UP * (0.14 + (0.3 if i > 16 else 0.0))), "tarp", 200.0)
	for x: float in [-8.3, -7.9]:
		_mesh_beam(node, Vector3(x, 0, 6.5), Vector3(x, 7.6, 6.5), 0.03, "white")
	for spot: Vector3 in [Vector3(-13.5, 0, 13.0), Vector3(13.0, 0, 15.0)]:   # 旁邊的小紅頂白屋
		var foot := _on_ground(node, spot)
		_long_house(node, Transform3D(Basis(Vector3.UP, 0.3), foot), Vector3(6.0, 2.4, 3.6), "siding", "roof_red")


## 向陽山北峰旁的展望台地:低矮的「眺望玉山」全景牌與一塊尖石。
func _jiaming_view(node: Node3D) -> void:
	var panel := BoxMesh.new()
	panel.size = Vector3(2.4, 0.05, 0.85)
	_mesh(node, panel, Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(0, 0.85, 0)), "map_board")
	var ridge := BoxMesh.new()
	ridge.size = Vector3(2.3, 0.02, 0.3)
	_mesh(node, ridge, Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(0, 0.82, -0.16)), "solar")
	_plate(node, "眺望玉山", Vector3(-0.8, 1.05, -0.22), 22, Color(0.05, 0.10, 0.22))
	for x: float in [-1.0, 1.0]:
		_box(node, Vector3(0.09, 1.0, 0.09), Vector3(x, 0.35, 0.1), "sign_brown")
	_mesh(node, shard(251, 1.3, 0.75, 2.4), Transform3D(Basis(Vector3.BACK, 0.7), Vector3(3.3, 0.6, 1.4)), "pale_rock")
	_mesh(node, shard(252, 0.9, 0.7, 1.6), Transform3D(Basis(Vector3.UP, 0.7), Vector3(-2.6, 0.2, 1.6)), "pale_rock")


## 迎賓樹:鞍部上兩棵高高的枯木,步道從中間穿過。
func _jiaming_welcome(node: Node3D) -> void:
	var trail: Journey = _view.trails[RouteNetwork.MAIN]
	var at := _nearest(RouteNetwork.MAIN, Vector2(node.position.x, node.position.z))
	var tree := Scenery._dead_tree(16, 6)
	for part: Array in [[-2.7, 1.5, 0.72, 0.4], [2.9, -1.8, 0.62, 2.6]]:
		var foot := TrailView.beside(trail, at + part[1], part[0])
		foot.y = terrain.height_at(foot.x, foot.z) - 0.2
		var one := MeshInstance3D.new()
		one.mesh = tree
		one.transform = Transform3D(Basis(Vector3.UP, part[3]).rotated(Vector3.RIGHT, 0.04 * signf(part[0])).scaled(Vector3(0.75, 1.0, 0.75) * part[2]), foot)
		one.material_override = _materials["silver"]
		one.visibility_range_end = 900.0
		one.add_to_group("welcome_trees")
		add_child(one)


## 柏油公路與水泥車道:照路線資料的路面種類連續鋪設,公路外側是鍍鋅護欄。
func _build_pavement(trail: Journey) -> void:
	for section: Dictionary in _view.journey.route.sections:
		if section["line"] != trail.line or section["surface"] not in ["asphalt", "concrete"]:
			continue
		var from := trail._distance_of_km(section["from"])
		var to := trail._distance_of_km(section["to"])
		var points := PackedVector3Array()
		var count := maxi(2, ceili((to - from) / 2.0))
		for i in count + 1:
			points.append(trail.sample(lerpf(from, to, i / float(count)))["position"])
		if section["surface"] == "asphalt":
			_pave(points, 0.05, [[-2.85, -2.62, ASPHALT], [-2.62, -2.50, ROAD_RED], [-2.50, -0.07, ASPHALT], [-0.07, 0.07, ROAD_LINE], [0.07, 2.50, ASPHALT], [2.50, 2.62, ROAD_RED], [2.62, 2.85, ASPHALT]], 0.0)
			_build_road_rail(trail, from, to)
		else:   # 半邊是新鋪的淺色水泥,半邊是露出卵石的舊路面
			_pave(points, 0.05, [[-1.45, -0.1, CONCRETE_NEW], [-0.1, 1.45, CONCRETE_OLD]], 0.28)
			_build_road_edge(trail, from, to)


## 沿 points 鋪一條路面。strips:[離中線起, 迄, 顏色];wander 為內側分界左右晃動的幅度。
func _pave(points: PackedVector3Array, lift: float, strips: Array, wander: float) -> void:
	const PIECE := 40
	var noise := FastNoiseLite.new()
	noise.seed = 8
	noise.frequency = 0.09
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := points.size() - 1
	var previous := []
	for i in last + 1:
		var side := (points[mini(i + 1, last)] - points[maxi(i - 1, 0)]).slide(Vector3.UP).normalized().cross(Vector3.UP)
		var row := []
		for strip: Array in strips:
			var pair := []
			for k in 2:
				var away: float = strip[k]
				var inner := wander if absf(away) < absf(strips[0][0]) - 0.01 else 0.0
				pair.append(points[i] + side * (away + noise.get_noise_1d(i * 9.0) * inner * 2.0) + Vector3.UP * lift)
			row.append(pair)
		if i > 0:
			for n in strips.size():
				var tone := 1.0 + noise.get_noise_2d(i * 13.0, n * 40.0) * 0.35
				var tint: Color = strips[n][2] * tone
				if wander > 0.0 and i % 4 == 0 and n == 0:   # 水泥的伸縮縫與補過的痕跡
					tint = tint * 0.86
				tool.set_color(Color(tint.r, tint.g, tint.b))
				for point: Vector3 in [previous[n][0], row[n][1], row[n][0], previous[n][0], previous[n][1], row[n][1]]:
					tool.add_vertex(point)
		previous = row
		if i > 0 and (i % PIECE == 0 or i == last):
			tool.generate_normals()
			var node := MeshInstance3D.new()
			node.mesh = tool.commit()
			node.material_override = _materials["pavement"]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = FAR
			node.add_to_group("pavements")
			add_child(node)
			tool.clear()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)


## 下坡側的 W 型鍍鋅護欄,柱上有圓形反光片。岔路口與地標旁留開。
func _build_road_rail(trail: Journey, from: float, to: float) -> void:
	const SHAPE := [Vector2(0.0, 0.46), Vector2(0.07, 0.52), Vector2(0.0, 0.60), Vector2(0.07, 0.68), Vector2(0.0, 0.76)]
	var gaps: Array = trail.place_distances().values()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous := []
	var before := 0.0
	var filled := false
	var count := int((to - from) / 4.0)
	for i in count + 1:
		var at := from + i * 4.0
		var side := -uphill(trail, at)
		var foot := TrailView.beside(trail, at, side * 3.15)
		var edge := TrailView.beside(trail, at, side * 8.0)
		var steep := foot.y - terrain.height_at(edge.x, edge.z) > 1.2
		if not steep or gaps.any(func(gap: float) -> bool: return absf(gap - at) < 14.0):
			previous = []
			continue
		var inward := (trail.sample(at)["position"] as Vector3 - foot).slide(Vector3.UP).normalized()
		_beam(foot - Vector3.UP * 0.8 - inward * 0.08, foot + Vector3.UP * 0.80 - inward * 0.08, 0.06, "galvanized")
		if i % 3 == 0:
			_beam(foot + Vector3.UP * 0.86 - inward * 0.04, foot + Vector3.UP * 0.86 + inward * 0.02, 0.07, "cat_eye")
		var row := SHAPE.map(func(p: Vector2) -> Vector3: return foot + inward * p.x + Vector3.UP * p.y)
		if not previous.is_empty() and before == side:
			filled = true
			for k in SHAPE.size() - 1:
				for point: Vector3 in [previous[k], row[k + 1], row[k], previous[k], previous[k + 1], row[k + 1]]:
					tool.add_vertex(point)
		previous = row
		before = side
		if filled and (i % 15 == 0 or i == count):
			_commit_rail(tool)
			filled = false
	if filled:
		_commit_rail(tool)


func _commit_rail(tool: SurfaceTool) -> void:
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = _materials["galvanized"]
	node.visibility_range_end = 700.0
	node.add_to_group("road_rails")
	add_child(node)
	tool.clear()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)


## 水泥車道邊排著一段段方石。
func _build_road_edge(trail: Journey, from: float, to: float) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 0.02
	var places := []
	var at := from + 3.0
	while at < to - 3.0:
		if noise.get_noise_1d(at) > -0.05:
			var side := uphill(trail, at)
			var spot := TrailView.beside(trail, at, side * _random.randf_range(1.62, 1.72))
			var turn := Basis.looking_at(TrailView.direction(trail, at)).rotated(Vector3.UP, _random.randf_range(-0.12, 0.12))
			places.append(Transform3D(turn.scaled_local(Vector3(_random.randf_range(0.8, 1.15), _random.randf_range(0.7, 1.2), _random.randf_range(0.8, 1.1))), spot + Vector3.UP * 0.02))
		at += 0.62
	_multi(_beam_box(Vector3(0.34, 0.42, 0.56)), places, _materials["cobble"], 160.0)


## 遠處看得到、但路線不經過的公路:浮貼在山坡上的路面,下坡側補一道擋土牆。
func _build_far_road(feature: Dictionary) -> void:
	for path: Array in feature["paths"]:
		var points := PackedVector3Array()
		for i in path.size() - 1:
			var a := Vector2(path[i][0], path[i][1])
			var b := Vector2(path[i + 1][0], path[i + 1][1])
			var parts := maxi(1, ceili(a.distance_to(b) / 5.0))
			for k in parts:
				var at := a.lerp(b, k / float(parts))
				points.append(Vector3(at.x, 0, at.y))
		points.append(Vector3(path[-1][0], 0, path[-1][1]))
		var last := points.size() - 1
		var highs := PackedFloat32Array()
		for i in last + 1:
			var side := (points[mini(i + 1, last)] - points[maxi(i - 1, 0)]).normalized().cross(Vector3.UP)
			var best := -INF
			for away: float in [-3.0, -1.5, 0.0, 1.5, 3.0]:
				best = maxf(best, terrain.height_at(points[i].x + side.x * away, points[i].z + side.z * away))
			highs.append(best)
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var previous := []
		for i in last + 1:   # 前後取平均,路面才平順;不低於任何一處地面
			var mean := 0.0
			for k in range(-3, 4):
				mean += highs[clampi(i + k, 0, last)] / 7.0
			points[i].y = maxf(mean, highs[i]) + 0.12
			var side := (points[mini(i + 1, last)] - points[maxi(i - 1, 0)]).slide(Vector3.UP).normalized().cross(Vector3.UP)
			var row := []
			for away: float in [-3.0, 3.0]:
				var top := points[i] + side * away
				row.append([top, Vector3(top.x, minf(top.y, terrain.height_at(top.x, top.z)) - 0.6, top.z)])
			if i > 0:
				for n in 2:
					for point: Vector3 in [previous[n][0], row[n][1], row[n][0], previous[n][0], previous[n][1], row[n][1]]:
						tool.add_vertex(point)
			previous = row
		tool.generate_normals()
		var wall := MeshInstance3D.new()
		wall.mesh = tool.commit()
		wall.material_override = _materials["retaining"]
		wall.visibility_range_end = FAR
		wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wall)
		_pave(points, 0.0, [[-3.0, -2.75, ASPHALT], [-2.75, -2.55, ROAD_LINE], [-2.55, 2.55, ASPHALT], [2.55, 2.75, ROAD_LINE], [2.75, 3.0, ASPHALT]], 0.0)


## 合歡群峰的木階梯:一格格枕木框著碎石,兩側是灰白的木扶手。
func _build_log_stairs(trail: Journey, from: float, to: float, railed: bool) -> void:
	var treads := []
	var at := from + 0.2
	while at < to:
		var here: Vector3 = trail.sample(at)["position"]
		var grade := absf(trail.sample(at + 0.5)["position"].y - trail.sample(at - 0.5)["position"].y)
		treads.append(Transform3D(Basis.looking_at(TrailView.direction(trail, at)).rotated(Vector3.UP, _random.randf_range(-0.03, 0.03)), here + Vector3.UP * 0.02))
		at += clampf(0.17 / maxf(grade, 0.05), 0.34, 1.1)
	_multi(_beam_box(Vector3(1.25, 0.17, 0.16)), treads, _materials["log"], 170.0)
	if not railed:
		return
	var count := ceili((to - from) / 1.9)
	for side: float in [-1.0, 1.0]:
		var previous := Vector3.ZERO
		for i in count + 1:
			var foot := TrailView.beside(trail, lerpf(from, to, i / float(count)), side * 0.88)
			var top := foot + Vector3.UP * 0.92
			_beam(foot - Vector3.UP * 0.7, top, 0.05, "railwood")
			handrail_spots.append(foot)
			if i > 0:
				_beam(previous, top, 0.062, "greywood")
				_beam(previous - Vector3.UP * 0.42, top - Vector3.UP * 0.42, 0.010, "steel")
			previous = top


## 馬雅平台:兩道花崗岩壓頂的石牆夾著寬石階,下端向兩側展開成矮牆。from 是平台,to 是階梯底。
func _build_maya_stairs(trail: Journey, from: float, to: float) -> void:
	var treads := []
	var at := from
	while at < to:
		var here: Vector3 = trail.sample(at)["position"]
		treads.append(Transform3D(Basis.looking_at(TrailView.direction(trail, at)).rotated(Vector3.UP, _random.randf_range(-0.05, 0.05)), here + Vector3.UP * 0.0))
		at += 0.52
	_multi(_beam_box(Vector3(3.0, 0.26, 0.60)), treads, _materials["stair_stone"], SEE)
	var count := ceili((to - from) / 1.4)
	for side: float in [-1.0, 1.0]:
		var previous := Vector3.ZERO
		for i in count + 1:
			var top := TrailView.beside(trail, lerpf(from, to, i / float(count)), side * 1.85)
			top.y = trail.sample(lerpf(from, to, i / float(count)))["position"].y + 0.62
			if i > 0:
				_wall_piece(previous, top, 0.46, 2.4)
			previous = top
		# 上端圍住平台,下端往外展開。
		var way := TrailView.direction(trail, from)
		var out := way.cross(Vector3.UP) * side
		var high := TrailView.beside(trail, from, side * 1.85)
		high.y = trail.sample(from)["position"].y + 0.62
		_wall_piece(high, high + out * 3.4, 0.5, 2.8)
		var low_way := TrailView.direction(trail, to)
		var low_out := low_way.cross(Vector3.UP) * side
		var low := previous
		_wall_piece(low, low + low_out * 7.5, 0.5, 2.6)


## 一段砌石牆,頂上壓著淺色條石。a、b 為牆頂兩端。
func _wall_piece(a: Vector3, b: Vector3, thick: float, tall: float) -> void:
	var long := a.distance_to(b)
	var facing := Basis.looking_at((b - a) / long)
	_mesh(self, _beam_box(Vector3(thick * 0.82, tall, long + 0.05)), Transform3D(facing, (a + b) / 2.0 - Vector3.UP * (tall / 2.0 + 0.1)), "rubble_wall")
	_mesh(self, _beam_box(Vector3(thick, 0.16, long + 0.04)), Transform3D(facing, (a + b) / 2.0 - Vector3.UP * 0.05), "coping")
	get_child(-1).add_to_group("maya_walls")


## 昆陽的太魯閣國家公園界碑:兩座片石疊成的高墩夾著深灰石板,金色題字。
func _hehuan_park_stone(node: Node3D) -> void:
	_box(node, Vector3(5.4, 1.5, 2.6), Vector3(0, -0.35, 0.2), "stacked")
	_box(node, Vector3(5.5, 0.08, 2.7), Vector3(0, 0.43, 0.2), "paving")
	_box(node, Vector3(3.4, 1.85, 0.22), Vector3(-0.1, 1.42, 0.3), "slab_dark")
	for pier: Array in [[2.0, 2.75, 0.95], [-1.95, 2.35, 0.8]]:   # [橫向, 高, 寬]
		for i in 19:
			var t := i / 19.0
			var wide: float = pier[2] * (1.18 - t * 0.35)
			var layer := _beam_box(Vector3(wide + _random.randf_range(-0.07, 0.07), pier[1] / 19.0 + 0.02, 0.95 - t * 0.25 + _random.randf_range(-0.07, 0.07)))
			_mesh(node, layer, Transform3D(Basis(Vector3.UP, _random.randf_range(-0.05, 0.05)), Vector3(pier[0] - signf(pier[0]) * t * 0.12, 0.45 + (i + 0.5) * pier[1] / 19.0, 0.3)), "stacked")
	var seal := CylinderMesh.new()
	seal.top_radius = 0.24
	seal.bottom_radius = 0.24
	seal.height = 0.03
	_mesh(node, seal, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(1.05, 1.72, 0.18)), "seal_blue", 200.0)
	_plate(node, "太魯閣", Vector3(-0.35, 1.86, 0.17), 76, Color(0.85, 0.55, 0.10))
	_plate(node, "國家公園", Vector3(-0.35, 1.33, 0.17), 66, Color(0.85, 0.55, 0.10))
	_plate(node, "TAROKO NATIONAL PARK", Vector3(-0.15, 0.86, 0.17), 30, Color(0.62, 0.40, 0.08))


## 昆陽休息站的木牌:九片高低參差的深棕厚木板,白色立體字。
func _hehuan_kunyang(node: Node3D) -> void:
	_box(node, Vector3(9.0, 0.5, 5.0), Vector3(0, -0.22, 0.6), "paving")
	var tall := [1.75, 2.2, 2.32, 2.62, 2.75, 2.55, 2.42, 2.22, 2.0]
	for i in tall.size():
		_box(node, Vector3(0.325, tall[i] + 0.5, 0.17), Vector3(1.32 - i * 0.33, tall[i] / 2.0 - 0.25, 0.0), "deep_wood")
	_plate(node, "合歡山", Vector3(0.62, 2.02, -0.11), 62, Color.WHITE)
	_plate(node, "Mt.Hehuan", Vector3(-0.42, 1.82, -0.11), 28, Color.WHITE)
	_plate(node, "昆陽休息站", Vector3(0.25, 1.44, -0.11), 64, Color.WHITE)
	_plate(node, "Kunyang    Rest station", Vector3(0.1, 1.14, -0.11), 24, Color.WHITE)
	_plate(node, "海拔3,070M", Vector3(-0.45, 0.72, -0.11), 44, Color.WHITE)
	_plate(node, "Altitude", Vector3(-0.1, 0.48, -0.11), 24, Color.WHITE)
	for x: float in [-4.2, 4.2]:   # 後方的步道欄杆
		_box(node, Vector3(0.07, 1.1, 0.07), Vector3(x, 0.5, 2.6), "rust")
	_box(node, Vector3(8.4, 0.09, 0.07), Vector3(0, 1.05, 2.6), "rust")


## 合歡主峰登山口:路邊嵌滿卵石的矮牆上,立著一根淺綠石柱。
func _hehuan_pillar(node: Node3D) -> void:
	node.position.y = terrain.height_at(node.position.x, node.position.z)
	_box(node, Vector3(9.0, 2.3, 0.7), Vector3(0, -0.15, 0.2), "cobble")
	_box(node, Vector3(9.1, 0.12, 0.8), Vector3(0, 1.03, 0.2), "coping")
	_box(node, Vector3(0.34, 2.5, 0.24), Vector3(0, 2.2, 0.25), "jade")
	_plate(node, "△", Vector3(0, 3.22, 0.12), 34, Color(0.93, 0.95, 0.92))
	_plate(node, "\n".join("合歡山主峰登山口".split("")), Vector3(0, 2.2, 0.12), 32, Color(0.93, 0.95, 0.92))


## 主峰車道的棕色鐵柵門,掛著黃色禁止停車與紅色禁止露營牌;人從旁邊的缺口過。node 在路中央。
func _hehuan_gate(node: Node3D) -> void:
	_box(node, Vector3(0.75, 1.35, 0.35), Vector3(1.55, 0.5, 0), "gate_brown")
	_box(node, Vector3(0.75, 1.35, 0.35), Vector3(-4.6, 0.5, 0), "gate_brown")
	_box(node, Vector3(1.7, 1.0, 0.08), Vector3(-1.75, 0.62, 0), "gate_brown")
	for i in 5:
		_box(node, Vector3(1.7, 0.09, 0.05), Vector3(-3.4, 0.24 + i * 0.2, 0), "gate_brown")
	_box(node, Vector3(3.5, 0.12, 0.10), Vector3(-2.6, 1.18, 0), "greywood")
	for side: float in [-1.0, 1.0]:
		_box(node, Vector3(0.5, 0.82, 0.03), Vector3(-2.75, 0.68, side * 0.07), "sign_yellow")
		_box(node, Vector3(0.5, 0.5, 0.03), Vector3(-3.8, 0.75, side * 0.07), "signal")
	_plate(node, "禁止\n臨時停車", Vector3(-2.75, 0.62, -0.1), 20, Color(0.55, 0.04, 0.03))
	_plate(node, "禁止露營\n禁止炊煮", Vector3(-3.8, 0.75, -0.1), 18, Color(0.95, 0.95, 0.95))


## 武嶺觀景台:石砌的高台,正面是 A 字形的雙向鋼梯,台上有欄杆與深紅屋頂的小亭,旁邊立著監視器高桿。
func _hehuan_wuling(node: Node3D) -> void:
	const TOP := 4.7
	_box(node, Vector3(15.6, TOP + 3.0, 8.4), Vector3(0, TOP / 2.0 - 1.5, 0.6), "ashlar")
	for side: float in [-1.0, 1.0]:   # 往下略為外張的牆腳
		_mesh(node, _beam_box(Vector3(0.9, TOP + 1.2, 8.3)), Transform3D(Basis(Vector3.BACK, side * 0.12), Vector3(side * 7.7, TOP / 2.0 - 0.5, 0.6)), "ashlar")
	_box(node, Vector3(16.0, 0.22, 8.8), Vector3(0, TOP + 0.08, 0.6), "coping")
	# A 字鋼梯:兩道梯在中間的小平台會合。
	const APEX := 2.4            ## 平台的橫向位置
	_box(node, Vector3(1.5, 0.14, 1.7), Vector3(APEX, TOP, -4.4), "coping")
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(APEX + side * 5.9, 0.0, -4.45)
		var head := Vector3(APEX + side * 0.7, TOP, -4.45)
		var way := (head - foot).normalized()
		var long := foot.distance_to(head)
		var turn := Basis(Vector3.BACK, atan2(way.y, way.x))
		for z: float in [-0.75, 0.75]:
			_mesh(node, _beam_box(Vector3(long + 0.5, 0.36, 0.12)), Transform3D(turn, (foot + head) / 2.0 + Vector3(0, -0.12, z)), "coping")
			for high: float in [0.55, 1.0]:
				_mesh_beam(node, foot + Vector3(0, high, z), head + Vector3(0, high, z), 0.035, "galvanized")
			for i in 6:
				var at := foot.lerp(head, i / 5.0) + Vector3(0, 0, z)
				_mesh_beam(node, at, at + Vector3.UP * 1.0, 0.03, "galvanized")
		for i in 26:
			_box(node, Vector3(0.24, 0.05, 1.4), foot.lerp(head, (i + 0.5) / 26.0), "coping")
	for x: float in [APEX - 0.65, APEX + 0.65, APEX - 2.4, APEX + 2.4]:   # 梯下的立柱
		var high := TOP if absf(x - APEX) < 1.0 else TOP * 0.62
		_mesh_beam(node, Vector3(x, -0.6, -5.1), Vector3(x, high, -5.1), 0.06, "white")
	# 台上的欄杆
	for part: Array in [[Vector3(-7.7, TOP, -3.6), Vector3(APEX - 0.9, TOP, -3.6)], [Vector3(APEX + 0.9, TOP, -3.6), Vector3(7.7, TOP, -3.6)],
			[Vector3(-7.7, TOP, -3.6), Vector3(-7.7, TOP, 4.6)], [Vector3(7.7, TOP, -3.6), Vector3(7.7, TOP, 4.6)]]:
		for high: float in [0.45, 0.8, 1.15]:
			_mesh_beam(node, part[0] + Vector3.UP * high, part[1] + Vector3.UP * high, 0.035, "galvanized")
		var posts := ceili((part[0] as Vector3).distance_to(part[1]) / 1.8)
		for i in posts + 1:
			var at: Vector3 = (part[0] as Vector3).lerp(part[1], i / float(posts))
			_mesh_beam(node, at, at + Vector3.UP * 1.15, 0.035, "galvanized")
	# 小亭
	for x: float in [4.2, 6.6]:
		for z: float in [0.4, 2.6]:
			_box(node, Vector3(0.2, 2.1, 0.2), Vector3(x, TOP + 1.0, z), "redwood")
	var roof := CylinderMesh.new()
	roof.top_radius = 0.2
	roof.bottom_radius = 2.5
	roof.height = 0.75
	roof.radial_segments = 4
	roof.rings = 1
	_mesh(node, roof, Transform3D(Basis(Vector3.UP, PI / 4.0), Vector3(5.4, TOP + 2.4, 1.5)), "brick")
	_mesh_beam(node, Vector3(7.0, TOP, -2.8), Vector3(7.0, TOP + 5.2, -2.8), 0.07, "steel")
	for high: float in [3.4, 4.3, 5.0]:
		_box(node, Vector3(0.34, 0.2, 0.2), Vector3(7.1, TOP + high, -2.95), "steel")


## 武嶺停車場的墨綠木框直牌。
func _hehuan_wuling_frame(node: Node3D) -> void:
	_box(node, Vector3(3.4, 0.9, 1.3), Vector3(0, -0.12, 0), "stacked")
	for x: float in [-0.78, 0.78]:
		_box(node, Vector3(0.17, 3.5, 0.17), Vector3(x, 1.7, 0), "frame_green")
	for part: Array in [[Vector3(2.15, 0.17, 0.2), 3.42], [Vector3(1.6, 0.1, 0.12), 3.02], [Vector3(1.6, 0.1, 0.12), 0.72]]:
		_box(node, part[0], Vector3(0, part[1], 0), "frame_green")
	_box(node, Vector3(1.12, 2.0, 0.12), Vector3(0, 1.87, 0), "frame_green")
	_box(node, Vector3(0.94, 1.82, 0.15), Vector3(0, 1.87, 0), "frosted")
	_plate(node, "武\n嶺", Vector3(0, 2.02, -0.09), 96, Color(0.05, 0.09, 0.09))
	_plate(node, "Wuling", Vector3(0, 1.12, -0.09), 26, Color(0.07, 0.16, 0.14))


## 公路最高點的紅牌:單車騎士高舉車子的圖案、標高 3275 公尺、公路之巔。
func _hehuan_wuling_top(node: Node3D) -> void:
	node.position.y = terrain.height_at(node.position.x, node.position.z)
	_mesh_beam(node, Vector3(0, -0.6, 0.05), Vector3(0, 1.4, 0.05), 0.055, "galvanized")
	_box(node, Vector3(0.80, 1.36, 0.045), Vector3(0, 1.85, 0), "white")
	_box(node, Vector3(0.75, 1.31, 0.055), Vector3(0, 1.85, 0), "sign_red")
	for x: float in [-0.16, 0.16]:
		var wheel := TorusMesh.new()
		wheel.inner_radius = 0.075
		wheel.outer_radius = 0.09
		_mesh(node, wheel, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(x, 2.36, -0.035)), "white", 60.0)
	for limb: Array in [[Vector3(-0.16, 2.36, 0), Vector3(0.0, 2.27, 0)], [Vector3(0.16, 2.36, 0), Vector3(0.0, 2.27, 0)], [Vector3(-0.06, 2.12, 0), Vector3(-0.11, 2.30, 0)], [Vector3(0.06, 2.12, 0), Vector3(0.11, 2.30, 0)],
			[Vector3(0, 2.12, 0), Vector3(0, 1.98, 0)], [Vector3(-0.025, 1.98, 0), Vector3(-0.05, 1.82, 0)], [Vector3(0.025, 1.98, 0), Vector3(0.05, 1.82, 0)]]:
		_mesh_beam(node, limb[0] + Vector3(0, 0, -0.035), limb[1] + Vector3(0, 0, -0.035), 0.014, "slab_dark")
	var head := SphereMesh.new()
	head.radius = 0.035
	head.height = 0.07
	_mesh(node, head, Transform3D(Basis.IDENTITY, Vector3(0, 2.17, -0.035)), "white", 60.0)
	for y: float in [1.78, 1.42]:
		_box(node, Vector3(0.66, 0.012, 0.01), Vector3(0, y, -0.03), "white")
	_plate(node, "武 嶺\nWuling\n標高3275m", Vector3(0, 1.6, -0.035), 20, Color.WHITE)
	_plate(node, "公路之巔", Vector3(0, 1.31, -0.035), 24, Color.WHITE)


## 合歡山國家森林遊樂區的入口牌:三道山形的紅木斜面,底下是石砌基座與石柱。
func _hehuan_forest_sign(node: Node3D) -> void:
	_box(node, Vector3(6.4, 1.6, 1.3), Vector3(0, -0.25, 0.1), "ashlar_tan")
	_box(node, Vector3(6.0, 0.16, 1.4), Vector3(0.2, 0.62, 0.05), "coping")
	for i in 6:
		_box(node, Vector3(1.35 - i * 0.08, 0.5, 1.25 - i * 0.07), Vector3(-3.0, 0.2 + i * 0.44, 0.2), "ashlar_tan")
	# 山形木牆:由下往上的輪廓,左低右高的三個尖。正面朝 -Z。
	var outline := PackedVector2Array([Vector2(2.95, 0.7), Vector2(2.0, 2.05), Vector2(1.78, 1.95), Vector2(1.1, 2.75), Vector2(0.72, 2.55), Vector2(0.1, 3.45), Vector2(-2.55, 1.85), Vector2(-2.55, 0.7)])
	var indices := Geometry2D.triangulate_polygon(outline)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for side: float in [-0.11, 0.11]:
		for k in indices:
			tool.add_vertex(Vector3(outline[k].x, outline[k].y, side))
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		for p: Vector3 in [Vector3(a.x, a.y, -0.11), Vector3(b.x, b.y, 0.11), Vector3(b.x, b.y, -0.11), Vector3(a.x, a.y, -0.11), Vector3(a.x, a.y, 0.11), Vector3(b.x, b.y, 0.11)]:
			tool.add_vertex(p)
	tool.generate_normals()
	_mesh(node, tool.commit(), Transform3D.IDENTITY, "mahogany")
	for i in 7:   # 斜向的板縫
		var t := i / 7.0
		_mesh_beam(node, Vector3(2.3 - t * 1.4, 0.95 + t * 1.55, -0.115), Vector3(-2.4 + t * 2.3, 0.78 + t * 1.75, -0.115), 0.008, "slab_dark")
	_plate(node, "合歡山", Vector3(0.55, 1.72, -0.14), 88, Color.WHITE)
	_plate(node, "國家森林遊樂區", Vector3(0.62, 1.15, -0.14), 38, Color.WHITE)
	_plate(node, "HEHUANSHAN\nNATIONAL FOREST\nRECREATION AREA", Vector3(-1.55, 1.2, -0.14), 18, Color.WHITE)


## 松雪樓:灰藍外牆的四層旅館,二、三樓是一整排湖水綠玻璃陽台,頂樓藏在斜屋頂裡;門廊以片石砌成,掛著紅底金字。
func _hehuan_songxue(node: Node3D) -> void:
	const LONG := 38.0
	const DEEP := 11.0
	_box(node, Vector3(LONG + 1.0, 4.0, DEEP + 1.0), Vector3(0, -1.95, 1.0), "granite")
	_box(node, Vector3(LONG, 9.2, DEEP - 1.6), Vector3(0, 4.6, 1.8), "hotel_blue")
	for floor_y: float in [1.4, 4.4, 7.4]:   # 背面與兩端的窗戶
		_box(node, Vector3(LONG + 0.1, 0.16, DEEP - 1.4), Vector3(0, floor_y + 1.35, 1.8), "hotel_trim")
		for i in 12:
			_box(node, Vector3(1.5, 1.2, 0.1), Vector3(-LONG / 2.0 + (i + 0.5) * LONG / 12.0, floor_y, 1.8 + (DEEP - 1.6) / 2.0), "glass")
		for side: float in [-1.0, 1.0]:
			for z: float in [-0.4, 3.8]:
				_box(node, Vector3(0.1, 1.2, 1.3), Vector3(side * LONG / 2.0, floor_y, z), "glass")
	for floor_y: float in [3.1, 6.1]:
		_box(node, Vector3(LONG + 0.4, 0.28, 2.0), Vector3(0, floor_y, -3.6), "hotel_trim")
		for i in 12:
			var x := -LONG / 2.0 + (i + 0.5) * LONG / 12.0
			_box(node, Vector3(LONG / 12.0 - 0.22, 1.05, 0.06), Vector3(x, floor_y + 0.72, -4.55), "aqua")
			_box(node, Vector3(1.9, 1.5, 0.08), Vector3(x, floor_y + 1.55, -3.0), "glass")
	for i in 13:
		var x := -LONG / 2.0 + i * LONG / 12.0
		_box(node, Vector3(0.24, 9.0, 0.5), Vector3(x, 4.5, -4.3), "hotel_trim")
	for i in 11:
		_box(node, Vector3(2.0, 1.7, 0.08), Vector3(-LONG / 2.0 + 1.8 + i * 3.45, 1.55, -3.02), "glass")
	# 腰簷、頂樓與屋頂
	var eave := _beam_box(Vector3(LONG + 2.2, 0.2, 2.3))
	_mesh(node, eave, Transform3D(Basis(Vector3.RIGHT, -0.38), Vector3(0, 9.3, -4.0)), "slate_roof")
	_box(node, Vector3(LONG - 0.8, 2.5, DEEP - 3.4), Vector3(0, 10.4, 1.9), "hotel_blue")
	for i in 11:
		_box(node, Vector3(1.4, 0.95, 0.08), Vector3(-LONG / 2.0 + 2.2 + i * 3.35, 10.6, -1.92), "white")
		_box(node, Vector3(1.2, 0.75, 0.1), Vector3(-LONG / 2.0 + 2.2 + i * 3.35, 10.6, -1.94), "glass")
	for side: float in [-1.0, 1.0]:
		_mesh(node, _beam_box(Vector3(LONG + 1.8, 0.2, 6.0)), Transform3D(Basis(Vector3.RIGHT, side * 0.30), Vector3(0, 12.35, 1.9 + side * 2.75)), "slate_roof")
	var gable := PrismMesh.new()
	gable.size = Vector3(8.6, 1.6, LONG - 0.9)
	_mesh(node, gable, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 12.4, 1.9)), "hotel_blue")
	# 門廊
	const PORCH := 3.5          ## 門廊中心的橫向位置
	_box(node, Vector3(12.5, 0.6, 6.4), Vector3(PORCH, 0.0, -6.8), "coping")
	for x: float in [PORCH - 4.8, PORCH + 4.8]:
		_box(node, Vector3(2.7, 3.1, 2.0), Vector3(x, 1.7, -8.6), "stacked")
		_box(node, Vector3(1.05, 1.65, 0.12), Vector3(x + 0.35, 1.8, -9.62), "white")
		_box(node, Vector3(0.75, 1.35, 0.14), Vector3(x + 0.35, 1.8, -9.64), "glass")
	_box(node, Vector3(6.6, 2.7, 0.12), Vector3(PORCH, 1.6, -3.7), "glass")
	for side: float in [-1.0, 1.0]:
		_mesh(node, _beam_box(Vector3(13.6, 0.16, 4.2)), Transform3D(Basis(Vector3.RIGHT, side * 0.42), Vector3(PORCH, 4.0, -7.0 + side * 1.85)), "slate_roof")
	var front := PrismMesh.new()
	front.size = Vector3(7.0, 1.5, 12.6)
	_mesh(node, front, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(PORCH, 3.95, -7.0)), "white")
	for i in 4:
		_box(node, Vector3(5.6, 0.16, 0.42), Vector3(PORCH, 0.16 - i * 0.16, -10.2 - i * 0.4), "coping")
	_box(node, Vector3(0.62, 2.3, 0.08), Vector3(PORCH + 3.75, 1.85, -9.66), "sign_red")
	_plate(node, "松\n雪\n樓", Vector3(PORCH + 3.75, 1.85, -9.72), 76, Color(0.92, 0.72, 0.15))
	_box(node, Vector3(1.15, 0.36, 0.08), Vector3(PORCH + 5.15, 2.88, -9.66), "door")
	_plate(node, "3150", Vector3(PORCH + 5.15, 2.88, -9.72), 38, Color(0.92, 0.9, 0.82))
	_keep_far(node)


## 滑雪山莊:白牆深綠屋頂,兩棟錯落的斜頂房子。
func _hehuan_ski_lodge(node: Node3D) -> void:
	_box(node, Vector3(24.0, 4.0, 12.0), Vector3(0, -1.8, 0), "granite")
	for part: Array in [[Vector3(-5.0, 0, 0.5), 12.0, 4.6, 8.0], [Vector3(5.4, 0, -1.0), 10.0, 3.2, 7.0]]:
		_long_house(node, Transform3D(Basis.IDENTITY, part[0]), Vector3(part[1], part[2], part[3]), "white", "frame_green")
	_plate(node, "滑雪山莊", Vector3(5.4, 2.5, -4.58), 56, Color(0.10, 0.16, 0.14))
	_keep_far(node)


## 合歡山遊客服務中心:紅木牆、米黃牆腳,長長的金屬格板屋頂,中間是高起的山牆大門。
func _hehuan_visitor(node: Node3D) -> void:
	_box(node, Vector3(34.0, 3.4, 9.0), Vector3(0, -1.1, 0), "sand")
	_box(node, Vector3(33.6, 2.6, 8.6), Vector3(0, 1.85, 0), "mahogany")
	for i in 8:
		_box(node, Vector3(33.7, 0.025, 0.02), Vector3(0, 0.8 + i * 0.3, -4.32), "door")
	for side: float in [-1.0, 1.0]:
		_mesh(node, _beam_box(Vector3(34.8, 0.14, 5.4)), Transform3D(Basis(Vector3.RIGHT, side * 0.40), Vector3(0, 4.15, side * 2.3)), "sheet")
	for i in 24:   # 屋頂的格線
		_mesh(node, _beam_box(Vector3(0.06, 0.08, 5.4)), Transform3D(Basis(Vector3.RIGHT, -0.40), Vector3(-17.0 + i * 1.48, 4.22, -2.33)), "steel", 200.0)
	var end := PrismMesh.new()
	end.size = Vector3(8.8, 1.85, 33.4)
	_mesh(node, end, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 4.05, 0)), "mahogany")
	const DOOR := -6.0
	_box(node, Vector3(8.4, 4.0, 3.0), Vector3(DOOR, 1.95, -5.2), "mahogany")
	_box(node, Vector3(8.5, 1.0, 3.1), Vector3(DOOR, 0.4, -5.2), "sand")
	var gable := PrismMesh.new()
	gable.size = Vector3(8.4, 2.3, 7.0)
	_mesh(node, gable, Transform3D(Basis.IDENTITY, Vector3(DOOR, 5.1, -3.2)), "mahogany")
	for side: float in [-1.0, 1.0]:
		_mesh(node, _beam_box(Vector3(5.5, 0.16, 7.8)), Transform3D(Basis(Vector3.BACK, -side * 0.50), Vector3(DOOR + side * 2.3, 5.25, -3.3)), "sheet")
	_box(node, Vector3(5.6, 2.3, 0.1), Vector3(DOOR, 1.2, -6.74), "glass")
	for i in 5:
		_box(node, Vector3(0.1, 2.3, 0.14), Vector3(DOOR - 2.8 + i * 1.4, 1.2, -6.76), "door")
	for i in 7:
		_box(node, Vector3(1.5, 0.75, 0.1), Vector3(1.0 + i * 2.2, 1.75, -4.33), "glass")
	_plate(node, "合歡山\n遊客服務中心", Vector3(DOOR, 3.55, -6.76), 68, Color(0.62, 0.64, 0.64))
	_keep_far(node)


## 步道口的棕色方柱,直書步道名稱。
func _hehuan_post(node: Node3D, text: String) -> void:
	node.position.y = terrain.height_at(node.position.x, node.position.z)
	_box(node, Vector3(0.27, 2.3, 0.2), Vector3(0, 0.75, 0), "trail_brown")
	_plate(node, "△", Vector3(0, 1.68, -0.115), 26, Color(0.85, 0.70, 0.35))
	_plate(node, "\n".join(text.split("")), Vector3(0, 0.98, -0.115), 27, Color(0.96, 0.95, 0.90))


## 尖山北側的老合歡山莊販賣部:斑駁的米黃牆、一排鐵捲門,屋簷是連續起伏的折板。
func _hehuan_shutters(node: Node3D) -> void:
	const LONG := 11.0
	_box(node, Vector3(LONG, 4.4, 8.0), Vector3(0, 0.9, 1.0), "old_yellow")
	for i in 4:
		var x := -LONG / 2.0 + (i + 0.5) * LONG / 4.0
		_box(node, Vector3(2.15, 2.2, 0.08), Vector3(x, 1.15, -3.02), "shutter")
		_box(node, Vector3(2.3, 0.3, 0.3), Vector3(x, 2.35, -3.1), "galvanized")
		for k in 8:
			_box(node, Vector3(2.1, 0.03, 0.03), Vector3(x, 0.2 + k * 0.26, -3.07), "steel")
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.9, 2.2]:
			_box(node, Vector3(0.08, 1.6, 2.4), Vector3(side * (LONG / 2.0 + 0.02), 1.4, z), "shutter")
	for i in 8:   # 折板屋頂:一片上斜接一片下斜
		var x := -LONG / 2.0 - 0.6 + (i + 0.5) * (LONG + 1.2) / 8.0
		_mesh(node, _beam_box(Vector3((LONG + 1.2) / 8.0 / cos(0.34) + 0.06, 0.16, 11.0)), Transform3D(Basis(Vector3.BACK, 0.34 if i % 2 else -0.34) * Basis(Vector3.RIGHT, 0.05), Vector3(x, 3.35, 0.4)), "old_yellow")
	for i in 7:   # 外側的木柱欄杆
		_box(node, Vector3(0.2, 1.3, 0.2), Vector3(-LONG / 2.0 - 1.2, 0.45, -3.6 + i * 1.6), "greywood")
	_keep_far(node)


## 合歡尖山山頂:深色厚木柱直書山名與標高,旁邊有疊石與群峰解說牌。
func _hehuan_jian(node: Node3D) -> void:
	_box(node, Vector3(0.36, 2.9, 0.2), Vector3(0, 0.95, 0), "dark_post")
	_plate(node, "\n".join("合歡尖山海拔三二一七公尺".split("")), Vector3(0, 1.08, -0.115), 31, Color(0.82, 0.90, 0.88))
	var random := RandomNumberGenerator.new()
	random.seed = 17
	for i in 9:   # 疊石
		_mesh(node, shard(70 + i, 0.24 - i * 0.017, 0.045, 0.42 - i * 0.03), Transform3D(Basis(Vector3.UP, random.randf() * TAU), Vector3(1.5, 0.06 + i * 0.085, 0.4)), "horn_rock", 160.0)
	for i in 7:   # 山頂灰白的岩脊
		var at := _on_ground(node, Vector3(-1.6 - i * 0.55, 0, 0.6 + random.randf_range(-0.5, 0.9)))
		_mesh(node, shard(90 + i, random.randf_range(0.5, 0.95), random.randf_range(0.25, 0.5), random.randf_range(1.0, 2.2)), Transform3D(Basis(Vector3.UP, 0.5 + random.randf_range(-0.3, 0.3)) * Basis(Vector3.BACK, 0.45), at + Vector3.UP * 0.15), "horn_rock")
	_hehuan_panel(node, Vector3(2.7, 0, 0.9), "合歡東峰")


## 斜面的群峰解說牌。
func _hehuan_panel(node: Node3D, at: Vector3, title: String) -> void:
	at = _on_ground(node, at)
	for x: float in [-0.62, 0.62]:
		_box(node, Vector3(0.09, 1.4, 0.12), at + Vector3(x, 0.4, 0), "dark_post")
	var lean := Transform3D(Basis(Vector3.RIGHT, -0.75), at + Vector3(0, 1.0, 0))
	_mesh(node, _beam_box(Vector3(1.22, 0.78, 0.05)), lean, "panel_blue", 160.0)
	_mesh(node, _beam_box(Vector3(1.22, 0.12, 0.055)), lean * Transform3D(Basis.IDENTITY, Vector3(0, -0.3, -0.005)), "sign_yellow", 160.0)
	var plate := _view._label(title, 24, 0.0045)
	plate.transform = lean * Transform3D(Basis(Vector3.UP, PI), Vector3(0.25, 0.25, -0.032))
	plate.add_to_group("boards")
	node.add_child(plate)


## 馬雅平台旁伸出山崖的岩板:兩片斜層岩往外挑,底下懸空。node 的 -Z 朝步道,岩板往 +Z 伸出。
func _hehuan_ledge(node: Node3D) -> void:
	var base := _on_ground(node, Vector3.ZERO).y
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for part: Array in [[Vector3(0, base + 0.75, 1.3), Vector3(1.15, 0.36, 5.4), 0.14], [Vector3(1.2, base + 0.85, -0.4), Vector3(0.9, 0.32, 3.6), 0.2],
			[Vector3(-0.1, base + 0.2, 0.7), Vector3(1.0, 0.42, 3.6), 0.08], [Vector3(0.2, base - 0.45, 0.2), Vector3(1.2, 0.5, 3.0), 0.02], [Vector3(-1.4, base + 0.1, -0.6), Vector3(0.8, 0.3, 2.4), 0.16]]:
		var size: Vector3 = part[1]
		for k in 3:   # 每塊由幾層薄板疊成,看得到層理
			var layer := shard(30 + k + int(size.z * 3.0), size.x * (1.0 - k * 0.06), size.y / 3.0, size.z * (1.0 - absf(k - 1.0) * 0.08))
			_mesh(node, layer, Transform3D(Basis(Vector3.RIGHT, -float(part[2])) * Basis(Vector3.UP, random.randf_range(-0.05, 0.05)), part[0] + Vector3(0, (k - 1) * size.y * 0.62, random.randf_range(-0.12, 0.12))), "bark_rock")
	node.add_to_group("ledges")


## 主峰車道旁凸起的大岩石:一側是箭竹坡,另一側是往外傾的岩壁,像盆景裡的假山。
func _hehuan_crag(node: Node3D) -> void:
	const HIGH := 11.0
	var noise := FastNoiseLite.new()
	noise.seed = 44
	noise.frequency = 0.16
	noise.fractal_octaves = 3
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	const AROUND := 26
	const UP := 15
	var rings := []
	for k in UP + 1:
		var t := k / float(UP)
		var ring := []
		for i in AROUND:
			var angle := TAU * i / AROUND
			var out := Vector2(cos(angle), sin(angle))
			# 走在路上看:左邊(+X)是長長的緩坡,右邊(-X)陡直而略為外傾。
			var reach := lerpf(9.0, 1.2, pow(t, 0.8)) if out.x > 0.0 else lerpf(5.2, 2.6, t)
			reach = lerpf(reach, lerpf(5.0, 1.8, t), absf(out.y))
			var bed := absf(fposmod(t * HIGH * 0.9 + out.x * 1.6, 1.0) - 0.5) * 0.9
			reach += (noise.get_noise_3d(out.x * 9.0, t * 26.0, out.y * 9.0) * 1.9 + bed) * smoothstep(0.0, 0.15, t)
			var at := Vector3(out.x * reach - t * 2.4, 0, out.y * reach)
			var ground := _on_ground(node, at).y if k == 0 else 0.0
			at.y = ground - 1.5 if k == 0 else _on_ground(node, Vector3.ZERO).y + t * HIGH + noise.get_noise_2d(out.x * 8.0, out.y * 8.0 + t * 9.0) * 0.8
			ring.append(at)
		rings.append(ring)
	var top := Vector3(-2.3, _on_ground(node, Vector3.ZERO).y + HIGH + 0.5, 0)
	for i in AROUND:
		var next := (i + 1) % AROUND
		for k in UP:
			for p: Vector3 in [rings[k][i], rings[k + 1][next], rings[k][next], rings[k][i], rings[k + 1][i], rings[k + 1][next]]:
				tool.add_vertex(p)
		for p: Vector3 in [rings[UP][i], top, rings[UP][next]]:
			tool.add_vertex(p)
	tool.generate_normals()
	_mesh(node, tool.commit(), Transform3D.IDENTITY, "bark_rock", FAR)


## 主峰的圓形碉堡:模板紋路的老混凝土、方形門洞與小窗,屋頂只剩幾根橫梁。wall 時旁邊接一道彎曲的石牆。
func _hehuan_bunker(node: Node3D, wall: bool) -> void:
	const R := 2.05
	const HIGH := 3.0
	const SIDES := 32
	var base := _on_ground(node, Vector3.ZERO).y
	for i in SIDES:
		var angle := TAU * (i + 0.5) / SIDES
		var turn := Basis(Vector3.UP, angle)
		var out := turn * Vector3(0, 0, -1)   # 角度 0 朝門
		var bend := absf(wrapf(angle, -PI, PI))
		var wide := TAU * R / SIDES + 0.05
		var low := -1.2
		var tall := HIGH
		var spans := [[low, tall]]
		if bend < 0.30:   # 門洞
			spans = [[low, 0.12], [2.25, tall]]
		elif absf(bend - PI) < 0.16:   # 正對門的小窗
			spans = [[low, 1.45], [1.95, tall]]
		for span: Array in spans:
			_mesh(node, _beam_box(Vector3(wide, span[1] - span[0], 0.34)), Transform3D(turn, out * (R - 0.17) + Vector3.UP * (base + (span[0] + span[1]) / 2.0)), "old_concrete")
	var floor_disc := CylinderMesh.new()
	floor_disc.top_radius = R - 0.25
	floor_disc.bottom_radius = R - 0.25
	floor_disc.height = 0.16
	_mesh(node, floor_disc, Transform3D(Basis.IDENTITY, Vector3(0, base + 0.10, 0)), "greywood")
	for i in 5:
		_box(node, Vector3(0.1, 0.12, 3.4 - absf(i - 2.0) * 0.5), Vector3(-1.3 + i * 0.65, base + HIGH - 0.22, 0), "old_concrete")
	if wall:
		var previous := Vector3.ZERO
		for i in 11:
			var t := i / 10.0
			var at := _on_ground(node, Vector3(2.0 + t * 10.0, 0, -1.2 + 2.6 * t * t))
			at.y += lerpf(1.5, 0.45, t)
			if i > 0:
				_wall_piece(node.transform * previous, node.transform * at, 0.55, 2.2)
			previous = at
	_keep_far(node)


## 主峰頂的觀景平台:營舍拆除後改建的木平台,後方是黑木牆與單斜屋頂的休息處,旁邊豎著通訊鐵塔。
func _hehuan_deck(node: Node3D) -> void:
	_box(node, Vector3(13.0, 2.0, 6.4), Vector3(0, -0.85, 0.6), "rubble_wall")
	for i in 30:
		_box(node, Vector3(13.2, 0.06, 0.2), Vector3(0, 0.18, -2.7 + i * 0.225), "greywood")
	_box(node, Vector3(11.0, 2.6, 0.22), Vector3(0.6, 1.5, 3.3), "charred")
	for x: float in [-4.9, 6.1]:
		_box(node, Vector3(0.22, 2.6, 3.0), Vector3(x, 1.5, 1.9), "charred")
	for x: float in [-4.6, -1.0, 2.4, 5.8]:
		_mesh_beam(node, Vector3(x, 0.1, -0.2), Vector3(x, 2.5, -0.2), 0.09, "rust")
	_mesh(node, _beam_box(Vector3(12.4, 0.16, 5.0)), Transform3D(Basis(Vector3.RIGHT, -0.20), Vector3(0.6, 2.95, 1.4)), "charred")
	const MAST := Vector3(-8.6, 0, 3.4)
	var foot := _on_ground(node, MAST).y
	for x: float in [-0.55, 0.55]:
		for z: float in [-0.55, 0.55]:
			_mesh_beam(node, MAST + Vector3(x, foot - 0.5, z), MAST + Vector3(x * 0.5, 8.5, z * 0.5), 0.05, "galvanized")
	for i in 6:
		var y := lerpf(foot + 0.8, 8.2, i / 5.0)
		for k in 2:
			_mesh_beam(node, MAST + Vector3(-0.5, y, -0.5 + k), MAST + Vector3(0.5, minf(y + 1.2, 8.4), -0.5 + k), 0.025, "galvanized")
	for i in 5:
		_box(node, Vector3(0.28, 1.5, 0.16), MAST + Vector3(cos(i * 1.26) * 0.75, 7.6 - (i % 2) * 1.3, sin(i * 1.26) * 0.75), "white")
	var dish := CylinderMesh.new()
	dish.top_radius = 0.55
	dish.bottom_radius = 0.55
	dish.height = 0.22
	_mesh(node, dish, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), MAST + Vector3(0, 5.2, -0.7)), "white")
	_keep_far(node)


## 東峰半路的廢棄滑雪纜車站:剝落露出紅磚的山牆、塌了半邊的牆與懸在中間的鏽鐵桁架。node 朝步道。
func _hehuan_lift(node: Node3D) -> void:
	const HALF := 5.4
	const DEEP := 7.6
	var base := _on_ground(node, Vector3.ZERO).y
	var random := RandomNumberGenerator.new()
	random.seed = 23
	# 兩面山牆:左邊(+X)完整,右邊崩掉一角。
	for side: float in [1.0, -1.0]:
		var whole := side > 0.0
		for i in 14:
			var z := -DEEP / 2.0 + (i + 0.5) * DEEP / 14.0
			var top := 2.5 + 2.4 * (1.0 - absf(z) / (DEEP / 2.0))
			if not whole:
				top *= 0.45 + 0.55 * absf(sin(i * 1.7)) if z > -0.6 else 1.0
			_box(node, Vector3(0.32, top + 2.6, DEEP / 14.0 + 0.02), Vector3(side * HALF, base + top / 2.0 - 1.3, z), "old_concrete" if (i + int(whole)) % 4 else "broken_brick")
		for k in 5:   # 灰泥剝落處
			_box(node, Vector3(0.36, random.randf_range(0.4, 1.0), random.randf_range(0.5, 1.3)), Vector3(side * HALF, base + random.randf_range(0.3, 2.3), random.randf_range(-2.8, 2.8)), "broken_brick")
	_box(node, Vector3(0.4, 1.2, 0.75), Vector3(HALF, base + 1.9, 0.9), "door")
	# 正面只剩柱與橫梁,後牆半倒。
	for x: float in [-HALF, -1.8, 1.8, HALF]:
		_box(node, Vector3(0.38, 4.6, 0.38), Vector3(x, base + 0.1, -DEEP / 2.0), "old_concrete")
	_box(node, Vector3(HALF * 2.0 + 1.6, 0.34, 0.75), Vector3(0, base + 2.45, -DEEP / 2.0 - 0.2), "old_concrete")
	for i in 9:
		var tall := random.randf_range(0.7, 2.7)
		_box(node, Vector3(1.15, tall + 1.6, 0.3), Vector3(-4.8 + i * 1.2, base + tall / 2.0 - 0.8, DEEP / 2.0), "broken_brick" if i % 2 else "old_concrete")
	for z: float in [-1.6, 0.2, 1.8]:   # 桁架
		for y: float in [2.5, 3.2]:
			_mesh_beam(node, Vector3(-HALF, base + y - 0.5 * absf(z), z), Vector3(HALF, base + y, z), 0.05, "rust")
		for i in 9:
			var x := -HALF + i * 1.2
			_mesh_beam(node, Vector3(x, base + 2.45 - 0.4 * absf(z), z), Vector3(x + 1.2, base + 3.2, z), 0.03, "rust")
	var wheel := TorusMesh.new()   # 纜索轉盤
	wheel.inner_radius = 1.0
	wheel.outer_radius = 1.14
	_mesh(node, wheel, Transform3D(Basis(Vector3.BACK, 0.12), Vector3(0.4, base + 2.2, 0.0)), "rust")
	for i in 3:
		var out := Vector3(cos(i * PI / 3.0), 0, sin(i * PI / 3.0)) * 1.05
		_mesh_beam(node, Vector3(0.4, base + 2.2, 0) - out, Vector3(0.4, base + 2.2, 0) + out, 0.035, "rust")
	for i in 16:
		var at := _on_ground(node, Vector3(random.randf_range(-6.5, 6.5), 0, random.randf_range(-3.0, 5.0)))
		_mesh(node, _beam_box(Vector3(0.5, 0.22, 0.3) * random.randf_range(0.5, 1.4)), Transform3D(Basis(Vector3.UP, random.randf() * TAU), at + Vector3.UP * 0.05), "broken_brick", 160.0)
	_keep_far(node)


## 武嶺下方谷地的陸軍寒訓中心:一群紅屋頂長屋,由高處俯瞰。blocks:[東向位移, 南向位移, 長, 深, 轉角]。
func _hehuan_barracks(node: Node3D, blocks: Array) -> void:
	for i in blocks.size():
		var block: Array = blocks[i]
		var at := _on_ground(node, node.basis.inverse() * Vector3(block[0], 0, block[1]))
		_long_house(node, Transform3D(node.basis.inverse() * Basis(Vector3.UP, block[4]), at), Vector3(block[2], 3.0, block[3]), "sand" if i % 3 else "white", "barrack_red" if i % 5 != 4 else "frame_green")
	_keep_far(node)


## 建物從遠處的稜線上也看得到,小零件除外。
func _keep_far(node: Node3D) -> void:
	for part: Node in node.get_children():
		if part is MeshInstance3D and part.visibility_range_end > 500.0:
			part.visibility_range_end = FAR


func _mesh_beam(node: Node3D, from: Vector3, to: Vector3, radius: float, material: String) -> void:
	var bar := CylinderMesh.new()
	bar.top_radius = radius
	bar.bottom_radius = radius
	bar.height = from.distance_to(to)
	bar.radial_segments = 6
	_mesh(node, bar, Transform3D(Basis(Quaternion(Vector3.UP, (to - from).normalized())), (from + to) / 2.0), material, 300.0)


## 伊澤山頂的設備架:鐵網圍著的箱子,上面斜放太陽能板。
func _summit_rack(node: Node3D) -> void:
	for x: float in [-0.6, 0.6]:
		for z: float in [-0.5, 0.5]:
			_box(node, Vector3(0.06, 2.9 if z > 0.0 else 2.3, 0.06), Vector3(x, 1.1, z), "sheet")
	for high: float in [0.1, 1.0, 1.9]:
		for z: float in [-0.5, 0.5]:
			_box(node, Vector3(1.2, 0.04, 0.04), Vector3(0, high, z), "sheet")
		for x: float in [-0.6, 0.6]:
			_box(node, Vector3(0.04, 0.04, 1.0), Vector3(x, high, 0), "sheet")
	_box(node, Vector3(0.7, 1.25, 0.5), Vector3(0, 1.0, 0), "pale")
	var panel := BoxMesh.new()
	panel.size = Vector3(1.5, 0.05, 1.5)
	_mesh(node, panel, Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0, 2.45, 0)), "solar")
	_box(node, Vector3(0.04, 3.6, 0.04), Vector3(0.75, 1.7, 0.6), "steel")


## 加利山旁的通訊設備:兩排太陽能板與機箱。
func _summit_panels(node: Node3D) -> void:
	for x: float in [-2.3, 2.3]:
		var panel := BoxMesh.new()
		panel.size = Vector3(3.6, 0.06, 1.9)
		_mesh(node, panel, Transform3D(Basis(Vector3.RIGHT, -0.45), Vector3(x, 1.05, 0)), "solar")
		for k in 4:
			_mesh(node, _beam_box(Vector3(0.04, 0.07, 1.92)), Transform3D(Basis(Vector3.RIGHT, -0.45), Vector3(x - 1.8 + k * 1.2, 1.06, 0)), "sheet", 120.0)
		for z: float in [-0.7, 0.7]:
			for k: float in [-1.5, 1.5]:
				_box(node, Vector3(0.08, 2.0, 0.08), Vector3(x + k, 0.1 + z * 0.3, z), "sheet")
	_box(node, Vector3(2.0, 1.2, 0.8), Vector3(0.5, 0.7, 4.0), "pale")
	_box(node, Vector3(0.08, 4.2, 0.08), Vector3(1.8, 2.0, 4.0), "steel")
	_box(node, Vector3(0.3, 0.9, 0.2), Vector3(1.8, 3.4, 4.0), "white")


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


## 大霸尖山霸基的窄稜:兩側鋼管欄杆,每隔一段有一道跨過頭頂的門形鋼架。
func _build_railing(trail: Journey, from: float, to: float) -> void:
	var count := ceili((to - from) / 2.6)
	for side: float in [-1.25, 1.25]:
		var previous := Vector3.ZERO
		for i in count + 1:
			var top := TrailView.beside(trail, lerpf(from, to, i / float(count)), side) + Vector3.UP * 0.98
			_beam(top - Vector3.UP * 1.6, top, 0.035, "rust")
			if i > 0:
				_beam(previous, top, 0.045, "rust")
				_beam(previous - Vector3.UP * 0.45, top - Vector3.UP * 0.45, 0.022, "rust")
			previous = top
	for i in range(0, count + 1, 4):
		var at := lerpf(from, to, i / float(count))
		var left := TrailView.beside(trail, at, -1.25)
		var right := TrailView.beside(trail, at, 1.25)
		var top := maxf(left.y, right.y) + 2.55
		for foot: Vector3 in [left, right]:
			_beam(foot - Vector3.UP * 0.6, Vector3(foot.x, top, foot.z), 0.05, "rust")
		_beam(Vector3(left.x, top, left.z), Vector3(right.x, top, right.z), 0.05, "rust")


## 林道跨溪處的水泥護欄。
func _build_guardrail(trail: Journey, from: float, to: float) -> void:
	var count := ceili((to - from) / 2.0)
	for side: float in [-1.0, 1.0]:
		var away := side * (1.5 + TrailView.extra_width(trail, from))
		var previous := Vector3.ZERO
		for i in count + 1:
			var foot := TrailView.beside(trail, lerpf(from, to, i / float(count)), away)
			_beam(foot - Vector3.UP * 0.8, foot + Vector3.UP * 0.95, 0.06, "pale")
			if i > 0:
				for high: float in [0.12, 0.5, 0.9]:
					_beam(previous + Vector3.UP * high, foot + Vector3.UP * high, 0.05 if high < 0.8 else 0.035, "pale" if high < 0.2 else "steel")
			previous = foot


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
	_materials["outcrop"] = stone_material(Color(0.52, 0.61, 0.71), 0.5)
	_materials["sleeper"] = _wood(Color(0.92, 0.84, 0.70), 0.5)
	_materials["bamboo"] = _plain(Color.WHITE, 0.9)
	_materials["bamboo"].vertex_color_use_as_albedo = true
	_materials["bamboo"].cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials["asphalt"] = _plain(Color(0.115, 0.115, 0.12), 0.95)
	_materials["asphalt"].cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials["road_white"] = _plain(Color(0.62, 0.62, 0.60), 0.9)
	_materials["road_yellow"] = _plain(Color(0.66, 0.46, 0.08), 0.9)
	for line: String in ["road_white", "road_yellow"]:
		_materials[line].cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials["notice"] = _plain(Color(0.74, 0.52, 0.06), 0.7)
	_materials["map_blue"] = _plain(Color(0.25, 0.42, 0.55), 0.8)
	_materials["girder"] = _plain(Color(0.30, 0.25, 0.21), 0.7)
	_materials["reflector"] = _plain(Color.WHITE, 0.5)
	_materials["reflector"].metallic = 0.25
	if _view.journey.route.buildings.any(func(b: Dictionary) -> bool: return b["kind"] == "microwave_reflector"):
		_materials["reflector"].albedo_texture = _reflector_picture()
	_materials["schist"] = stone_material(SLATE * 0.85, 0.45)
	_materials["rope"] = _plain(Color(0.40, 0.37, 0.30), 0.95)
	_materials["pond"] = _plain(Color(0.10, 0.065, 0.035), 0.12)
	_materials["plaster"] = _plain(Color(0.47, 0.45, 0.39), 0.9)
	_materials["plank"] = _plain(Color(0.46, 0.32, 0.19), 0.85)
	_materials["roof_gray"] = _plain(Color(0.30, 0.32, 0.33), 0.55)
	_materials["lake_stone"] = stone_material(Color(0.68, 0.78, 0.90), 1.2)
	_materials["pale_rock"] = stone_material(Color(0.70, 0.82, 0.96), 0.35)
	_materials["silver"] = _wood(Color(1.25, 1.22, 1.16), 0.9)
	_materials["timber"] = _wood(Color(0.95, 0.62, 0.34), 0.45)
	_materials["deck"] = _wood(Color(0.92, 0.88, 0.80), 0.7)
	_materials["sign_brown"] = _plain(Color(0.115, 0.07, 0.05), 0.85)
	_materials["map_board"] = _plain(Color.WHITE, 0.6)
	_materials["map_board"].albedo_texture = _map_picture()
	_materials["road_red"] = _plain(ROAD_RED, 0.9)
	_materials["siding"] = _plain(Color(0.66, 0.68, 0.68), 0.7)
	_materials["roof_red"] = _plain(Color(0.50, 0.035, 0.035), 0.5)
	_materials["roof_red_pale"] = _plain(Color(0.52, 0.13, 0.13), 0.7)
	_materials["roof_brown"] = _plain(Color(0.27, 0.115, 0.095), 0.6)
	_materials["post_blue"] = _plain(Color(0.20, 0.29, 0.35), 0.7)
	_materials["tarp"] = _plain(Color(0.09, 0.24, 0.32), 0.7)
	_materials["lime"] = _plain(Color(0.42, 0.62, 0.05), 0.8)
	_materials["awning"] = _plain(Color(0.62, 0.66, 0.62, 0.55), 0.4)
	_materials["awning"].transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_materials["sandstone"] = stone_material(Color(0.92, 0.72, 0.52) * 1.05, 1.6)
	_materials["cliff"] = stone_material(SLATE * 0.92, 0.42)
	_materials["cutting"] = stone_material(SLATE * 0.95, 0.3)
	_materials["moss"] = stone_material(Color(0.31, 0.42, 0.40), 0.36)
	_materials["rust"] = _plain(Color(0.25, 0.20, 0.17), 0.65)
	_materials["hut"] = _plain(Color(0.40, 0.41, 0.36), 0.75)
	_materials["hut_door"] = _plain(Color(0.33, 0.27, 0.19), 0.8)
	_materials["zinc"] = _plain(Color(0.52, 0.54, 0.54), 0.45)
	_materials["mint"] = _plain(Color(0.47, 0.60, 0.55), 0.8)
	_materials["straw"] = _plain(Color(0.50, 0.50, 0.36), 0.8)
	_materials["crimson"] = _plain(Color(0.52, 0.05, 0.05), 0.7)
	_materials["sign_green"] = _plain(Color(0.05, 0.24, 0.17), 0.8)
	_materials["paving"] = stone_material(Color(0.62, 0.75, 0.90), 0.8)
	_materials["stele"] = stone_material(Color(0.52, 0.52, 0.50), 0.5)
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
	_materials["pavement"] = _plain(Color.WHITE, 0.92)
	_materials["pavement"].vertex_color_use_as_albedo = true
	_materials["pavement"].cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials["galvanized"] = _plain(Color(0.46, 0.49, 0.50), 0.4)
	_materials["galvanized"].cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials["cat_eye"] = _plain(Color(0.85, 0.42, 0.03), 0.3)
	_materials["retaining"] = _plain(Color(0.27, 0.27, 0.25), 0.95)
	_materials["retaining"].cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials["cobble"] = stone_material(Color(0.66, 0.74, 0.84), 2.2)
	_materials["coping"] = _plain(Color(0.42, 0.42, 0.39), 0.9)
	_materials["stair_stone"] = stone_material(Color(0.72, 0.80, 0.90), 0.9)
	_materials["rubble_wall"] = stone_material(Color(0.58, 0.58, 0.60), 1.3)
	_materials["stacked"] = stone_material(SLATE * 0.85, 2.6)
	_materials["ashlar"] = stone_material(Color(0.50, 0.53, 0.58), 1.1)
	_materials["ashlar_tan"] = stone_material(Color(0.95, 0.84, 0.66), 1.3)
	_materials["bark_rock"] = stone_material(Color(0.56, 0.61, 0.65), 0.7)
	_materials["horn_rock"] = stone_material(Color(0.78, 0.90, 1.0), 1.0)
	_materials["slab_dark"] = _plain(Color(0.045, 0.05, 0.055), 0.6)
	_materials["seal_blue"] = _plain(Color(0.10, 0.30, 0.45), 0.6)
	_materials["deep_wood"] = _plain(Color(0.115, 0.085, 0.075), 0.85)
	_materials["dark_post"] = _plain(Color(0.065, 0.055, 0.06), 0.9)
	_materials["trail_brown"] = _plain(Color(0.22, 0.10, 0.045), 0.8)
	_materials["greywood"] = _wood(Color(0.95, 0.93, 0.90), 0.8)
	_materials["railwood"] = _wood(Color(0.50, 0.32, 0.22), 0.8)
	_materials["mahogany"] = _plain(Color(0.23, 0.05, 0.03), 0.7)
	_materials["gate_brown"] = _plain(Color(0.14, 0.075, 0.06), 0.8)
	_materials["frame_green"] = _plain(Color(0.03, 0.12, 0.10), 0.75)
	_materials["frosted"] = _plain(Color(0.42, 0.50, 0.49), 0.35)
	_materials["jade"] = _plain(Color(0.33, 0.44, 0.37), 0.7)
	_materials["sign_yellow"] = _plain(Color(0.80, 0.50, 0.04), 0.7)
	_materials["sign_red"] = _plain(Color(0.36, 0.03, 0.025), 0.6)
	_materials["panel_blue"] = _plain(Color(0.20, 0.42, 0.50), 0.5)
	_materials["hotel_blue"] = _plain(Color(0.21, 0.27, 0.33), 0.8)
	_materials["hotel_trim"] = _plain(Color(0.28, 0.34, 0.39), 0.8)
	_materials["aqua"] = _plain(Color(0.10, 0.50, 0.50), 0.15)
	_materials["slate_roof"] = _plain(Color(0.13, 0.15, 0.17), 0.7)
	_materials["sand"] = _plain(Color(0.60, 0.45, 0.26), 0.9)
	_materials["old_yellow"] = _plain(Color(0.50, 0.42, 0.27), 0.95)
	_materials["shutter"] = _plain(Color(0.42, 0.46, 0.50), 0.5)
	_materials["old_concrete"] = stone_material(Color(0.66, 0.75, 0.88), 1.8)
	_materials["broken_brick"] = stone_material(Color(0.80, 0.33, 0.20), 1.8)
	_materials["charred"] = _plain(Color(0.045, 0.045, 0.047), 0.85)
	_materials["barrack_red"] = _plain(Color(0.42, 0.075, 0.05), 0.75)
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
