extends GutTest
## 合歡群峰的步道場景:公路、階梯、建物與地名牌;走得過去、沒有埋進土裡、現場看得到。

const HEIGHTS := [0.45, 1.0, 1.6]

var game: Node3D


func before_all() -> void:
	Quality._high = 1
	Journal.use("user://test_hh_journal.json", "user://test_hh_photos")
	TripSetup._mountain = "hehuan"
	TripSetup.renew(1)
	game = load("res://scenes/trail_game.tscn").instantiate()
	add_child(game)
	if not game.is_playable:
		await game.playable
	game.set_process(false)


func after_all() -> void:
	game.free()
	Quality._high = -1
	TripSetup._mountain = "yushan"
	DirAccess.remove_absolute(Journal.path)
	Journal.use(Journal.DEFAULT_PATH, Journal.DEFAULT_PHOTOS)


func _trail(line: String) -> Journey:
	return game.get_node("%Trail").trails[line]


func _ground(at: Vector3) -> float:
	return game.get_node("%Works").terrain.height_at(at.x, at.z)


## 每座 hehuan_ 建物:路線資料與場景裡的節點。
func _buildings() -> Array:
	var works: Node = game.get_node("%Works")
	var result := []
	for data: Dictionary in game.journey.route.buildings:
		if not data["kind"].begins_with("hehuan_"):
			continue
		for node: Node in works.get_children():
			if node is Node3D and absf(node.position.x - data["x"]) < 0.01 and absf(node.position.z - data["z"]) < 0.01:
				result.append([data, node])
				break
	return result


## 節點底下(含自己)的每一片網格。無畫面時讀不到 MultiMesh 的位置,梁柱另外驗。
func _solids(root: Node) -> Array:
	var result := []
	var nodes := root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		nodes.append(root)
	for node: Node in nodes:
		if node is MeshInstance3D and node.mesh:
			result.append({"mesh": node.mesh, "at": node.global_transform, "name": "%s/%s" % [root.name, node.name]})
	return result


func _box(node: Node3D) -> AABB:
	var parts := _solids(node).map(func(s: Dictionary) -> AABB: return s["at"] * (s["mesh"] as Mesh).get_aabb())
	return parts.reduce(func(all: AABB, part: AABB) -> AABB: return all.merge(part))


## 從步道上某一點看得到這個節點的上半部,中間沒有山坡擋住。
func _sees(line: String, km: float, target: Vector3) -> bool:
	var trail := _trail(line)
	var eye: Vector3 = trail.sample(trail._distance_of_km(km))["position"] + Vector3.UP * 1.7
	for k in range(1, 40):
		var q := eye.lerp(target, k / 40.0)
		if q.y < _ground(q) - 0.1:
			return false
	return true


## 招牌景物:從步道的這一點看得到,而且看到的是正面。
const VIEWS := [
	["hehuan_park_stone", 0, "main", 0.13], ["hehuan_kunyang", 0, "main", 0.235], ["hehuan_pillar", 0, "main", 1.625], ["hehuan_gate", 0, "summit", 0.03],
	["hehuan_wuling_top", 0, "main", 2.185], ["hehuan_wuling", 0, "main", 2.36], ["hehuan_wuling_frame", 0, "main", 2.37], ["hehuan_forest_sign", 0, "main", 3.78],
	["hehuan_visitor", 0, "main", 3.78], ["hehuan_post", 0, "main", 3.86], ["hehuan_jian", 0, "main", 4.14], ["hehuan_shutters", 0, "main", 4.29],
	["hehuan_songxue", 0, "east", 0.11], ["hehuan_ski_lodge", 0, "east", 0.32], ["hehuan_post", 1, "east", 0.24], ["hehuan_lift", 0, "east", 0.7],
	["hehuan_ledge", 0, "summit", 0.488], ["hehuan_crag", 0, "summit", 1.08], ["hehuan_bunker", 0, "summit", 1.41], ["hehuan_bunker", 1, "summit", 1.62], ["hehuan_deck", 0, "summit", 1.70],
]


func test_landmarks_are_seen_from_the_trail():
	for view: Array in VIEWS:
		var node: Node3D = _buildings().filter(func(p: Array) -> bool: return p[0]["kind"] == view[0])[view[1]][1]
		var top := node.position
		top.y = _box(node).end.y - 0.4
		assert_true(_sees(view[2], view[3], top), "%s %d" % [view[0], view[1]])
		var trail := _trail(view[2])
		var at := trail._distance_of_km(view[3])
		var way: Vector3 = (node.position - trail.sample(at)["position"]).slide(Vector3.UP)
		if view[0] not in ["hehuan_ledge", "hehuan_crag"]:
			assert_gt((-node.basis.z).dot(-way.normalized()), 0.2, "%s %d 看到的是正面" % [view[0], view[1]])
		gut.p("%s %s=%.3f=%d  %.0f m" % [view[0], view[2], view[3], roundi(rad_to_deg(TrailView.direction(trail, at).signed_angle_to(way, Vector3.UP))), way.length()])


## 建物站在地上:底部碰得到土,上半部露在外面。
func test_buildings_stand_on_the_ground():
	assert_eq(_buildings().size(), 22)
	for pair: Array in _buildings():
		if pair[0]["kind"] == "hehuan_barracks":   # 一片營區,每棟各自落地
			continue
		var node: Node3D = pair[1]
		var box := _box(node)
		var ground := _ground(node.position)
		assert_lt(box.position.y, ground + 0.05, pair[0]["kind"])
		assert_gt(box.end.y, ground + 1.3, pair[0]["kind"])


## 谷底營區的每一棟都露出屋頂,而且從武嶺往下走的公路看得到大半。
func test_barracks_roofs_show_in_the_valley():
	var camp: Array = _buildings().filter(func(p: Array) -> bool: return p[0]["kind"] == "hehuan_barracks")[0]
	var seen := 0
	for block: Array in camp[0]["blocks"]:
		var at := Vector3(camp[0]["x"] + block[0], 0, camp[0]["z"] + block[1])
		at.y = _ground(at) + 4.0
		seen += int([2.45, 2.6, 2.8, 3.0, 3.2].any(func(km: float) -> bool: return _sees("main", km, at)))
	assert_gt(seen, 9)
	gut.p("看得到 %d / %d 棟" % [seen, camp[0]["blocks"].size()])


## 沿著每條線走,身體前方不會撞到任何網格。
func test_nothing_blocks_the_way():
	var solids := []
	var works: Node = game.get_node("%Works")
	for child: Node in works.get_children():
		solids.append_array(_solids(child))
	assert_gt(solids.size(), 1000)
	var cells := {}
	for i in solids.size():
		var box: AABB = solids[i]["at"] * (solids[i]["mesh"] as Mesh).get_aabb()
		for x in range(floori(box.position.x / 8.0), floori(box.end.x / 8.0) + 1):
			for z in range(floori(box.position.z / 8.0), floori(box.end.z / 8.0) + 1):
				cells.get_or_add(Vector2i(x, z), []).append(i)
	var triangles := {}
	var hits := {}
	for line: String in game.get_node("%Trail").trails:
		var trail := _trail(line)
		var at := 1.0
		while at < trail.total_length - 1.0:
			if game.get_node("%Trail").climbing(trail, at) <= 0.0:
				for side: float in [-0.35, 0.0, 0.35]:
					var a := TrailView.beside(trail, at, side)
					var b := TrailView.beside(trail, at + 0.5, side)
					for i: int in cells.get(Vector2i(floori(a.x / 8.0), floori(a.z / 8.0)), []):
						var mesh: Mesh = solids[i]["mesh"]
						if not triangles.has(mesh):
							triangles[mesh] = mesh.generate_triangle_mesh()
						var back: Transform3D = (solids[i]["at"] as Transform3D).affine_inverse()
						for high: float in HEIGHTS:
							if triangles[mesh] and not triangles[mesh].intersect_segment(back * (a + Vector3.UP * high), back * (b + Vector3.UP * high)).is_empty():
								hits["%s %s" % [line, solids[i]["name"]]] = "%.3fK" % trail.sample(at)["km"]
			at += 0.5
	assert_eq(hits, {})


## 木階梯的欄杆在兩側,不會橫過路面。
func test_handrails_stand_beside_the_steps():
	var spots: PackedVector3Array = game.get_node("%Works").handrail_spots
	assert_gt(spots.size(), 100)
	var closest := INF
	for line: String in ["main", "east"]:
		var trail := _trail(line)
		for i in int(trail.total_length * 4.0):
			var at: Vector3 = trail.sample(i / 4.0)["position"]
			for spot in spots:
				if absf(spot.y - at.y) < 1.5:
					closest = minf(closest, Vector2(spot.x - at.x, spot.z - at.z).length())
	assert_gt(closest, 0.5)


## 柏油與水泥鋪在步道的位置上,沒有被地形或路面底層蓋住。
func test_pavement_lies_on_top():
	var roads := get_tree().get_nodes_in_group("pavements")
	assert_gt(roads.size(), 10)
	var trail := _trail("main")
	var checked := 0
	for km: float in [0.1, 0.6, 1.0, 1.5, 1.9, 2.3, 2.7, 3.1, 3.5, 3.8]:
		var here: Vector3 = trail.sample(trail._distance_of_km(km))["position"]
		var best := -INF
		for node: MeshInstance3D in roads:
			for point: Vector3 in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				if Vector2(point.x - here.x, point.z - here.z).length() < 3.2:
					best = maxf(best, point.y)
					checked += 1
		assert_between(best, here.y - 0.25, here.y + 0.4, "%.1fK 的路面" % km)
		assert_gt(best, _ground(here) - 0.02, "%.1fK 的路面沒有埋住" % km)
	assert_gt(checked, 40)


func test_names_on_the_summits():
	var peaks := get_tree().get_nodes_in_group("peaks").map(func(l: Label3D) -> String: return l.text)
	for text: String in ["合歡山主峰\nMt. Hehuan\n3417M", "合歡山東峰\nMt. Hehuan East Peak\n3421M", "石門山\nMt.Shihmen\n3237M"]:
		assert_has(peaks, text)
	var all := ""
	for group: String in ["sign_labels", "boards", "stakes", "peaks"]:
		for label: Label3D in get_tree().get_nodes_in_group(group):
			all += label.text
	for text: String in ["公路之巔", "昆陽休息站", "3,070", "3275"]:
		assert_string_contains(all, text)
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), all.replace("\n", "")), "")


## 尖山南側的拉繩段要用手爬。
func test_ropes_on_the_horn():
	assert_gt(game.get_node("%Works").rope_spots.size(), 10)
	assert_eq(game.get_node("%Trail")._walls["main"].size(), 2)
