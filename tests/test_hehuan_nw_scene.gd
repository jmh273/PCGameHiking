extends GutTest
## 合歡北西峰的步道場景:反射板、山頂牌、枕木階梯、崩壁與箭竹隧道。

var game: Node3D
var works: Node3D
var view: Node3D


func before_all() -> void:
	Quality._high = 1
	Journal.use("user://test_hw_journal.json", "user://test_hw_photos")
	TripSetup._mountain = "hehuan_nw"
	TripSetup.renew(1)
	game = load("res://scenes/trail_game.tscn").instantiate()
	add_child(game)
	if not game.is_playable:
		await game.playable
	game.set_process(false)
	works = game.get_node("%Works")
	view = game.get_node("%Trail")


func after_all() -> void:
	game.free()
	Quality._high = -1
	TripSetup._mountain = "yushan"
	DirAccess.remove_absolute(Journal.path)
	Journal.use(Journal.DEFAULT_PATH, Journal.DEFAULT_PHOTOS)


func _ground(at: Vector3) -> float:
	return view.terrain.height_at(at.x, at.z)


func _at(line: String, km: float) -> Vector3:
	var trail: Journey = view.trails[line]
	return trail.sample(trail._distance_of_km(km))["position"]


## 由 from 的眼睛高度看得到 to:中間的地形都在視線以下。
func _sees(from: Vector3, to: Vector3) -> bool:
	var eye := from + Vector3.UP * 1.6
	for i in range(1, 60):
		var point := eye.lerp(to, i / 60.0)
		if _ground(point) > point.y:
			return false
	return true


var _path := {}   ## 16 公尺格 → 步道上的點


## 離步道最近的水平距離;16 公尺外沒有步道時為無限大。
func _off_trail(at: Vector3) -> float:
	if _path.is_empty():
		for point: Vector3 in view.path_points(0.5):
			_path.get_or_add(Vector2i(floori(point.x / 16.0), floori(point.z / 16.0)), []).append(Vector2(point.x, point.z))
	var here := Vector2(at.x, at.z)
	var cell := Vector2i(floori(at.x / 16.0), floori(at.z / 16.0))
	var best := INF
	for x in range(-1, 2):
		for y in range(-1, 2):
			for point: Vector2 in _path.get(cell + Vector2i(x, y), []):
				best = minf(best, point.distance_to(here))
	return best


func test_landmarks_and_boards():
	for kind: String in ["hehuan_north_gate", "microwave_reflector", "west_peak_notice", "mud_pond"]:
		assert_gt(works.get_node(kind).get_child_count(), 0, kind)
	var texts := get_tree().get_nodes_in_group("peaks").map(func(l: Label3D) -> String: return l.text)
	assert_has(texts, "合歡北峰\nHehuan North Peak\n3422M")
	assert_has(texts, "合歡西峰\nHehuan West Peak\n3145M")
	var boards := get_tree().get_nodes_in_group("boards").map(func(l: Label3D) -> String: return l.text)
	for text: String in ["合歡山北(西)峰登山口", "MICROFLECTOR", "敬告遊客", "往西合歡山→"]:
		assert_has(boards, text)


## 北峰在主線中途:牌子要在北峰旁,不是跑到線的終點。
func test_peak_boards_stand_beside_their_summits():
	for label: Label3D in get_tree().get_nodes_in_group("peaks"):
		var km := 1.95 if "北峰" in label.text else 6.7
		var away := label.global_position - _at("main", km)
		assert_between(Vector2(away.x, away.z).length(), 1.8, 4.0, label.text)
		assert_between(label.global_position.y - _ground(label.global_position), 0.5, 1.4, label.text)
		assert_gt(label.global_basis.z.dot(-away.normalized()), 0.6, "字面朝向走來的人")


## 反射板:立在地上、不擋路,由支線終點與主線上的 1.2K、2.3K 都看得到。
func test_reflector_dominates_the_plateau():
	var node: Node3D = works.get_node("microwave_reflector")
	var middle := node.global_position + Vector3.UP * 7.5
	assert_almost_eq(node.global_position.y, _ground(node.global_position), 0.6)
	for x: float in [-7.3, 0.0, 7.3]:
		var foot: Vector3 = node.global_transform * Vector3(x, 0, 0)
		assert_gt(_off_trail(foot), 1.2)
		assert_between(foot.y - _ground(foot), -0.7, 0.7, "鋼架站在地上")
	var end := _at("reflector", 0.15)
	assert_gt((end - node.global_position).normalized().dot(-node.global_basis.z), 0.75, "支線終點在正面")
	assert_between(end.distance_to(node.global_position), 10.0, 24.0)
	for spot: Vector3 in [end, _at("main", 1.2), _at("main", 2.3)]:
		assert_true(_sees(spot, middle))
	var texture: Texture2D = works._materials["reflector"].albedo_texture
	assert_eq(texture.get_size(), Vector2(960, 600))


## 登山口的公路與步道起點同高,路面沒有埋進山坡。
func test_road_at_the_trailhead():
	assert_eq(get_tree().get_nodes_in_group("roadsides").size(), 5)
	var road: Dictionary = game.journey.route.features.filter(func(f: Dictionary) -> bool: return f["kind"] == "roadside")[0]
	var start := _at("main", 0.0)
	var closest := INF
	for i in range(1, road["path"].size() - 1):
		var at := Vector3(road["path"][i][0], road["path"][i][1], road["path"][i][2])
		closest = minf(closest, at.distance_to(start))
		var way := Vector3(road["path"][i + 1][0] - road["path"][i - 1][0], 0, road["path"][i + 1][2] - road["path"][i - 1][2]).normalized()
		for away: float in [-3.0, 0.0, 3.0]:
			var edge := at + way.cross(Vector3.UP) * away
			assert_lt(_ground(edge), at.y + 0.03, "路面第 %d 點 %.0f m" % [i, away])
	assert_lt(closest, 3.0)


## 枕木在路面上;繩子就在左手邊。
func test_sleepers_and_rope_beside_the_trail():
	assert_gt(works.sleeper_spots.size(), 150)
	for spot: Vector3 in works.sleeper_spots:
		assert_lt(_off_trail(spot), 0.6)
	var trail: Journey = view.trails["main"]
	for km: float in [2.47, 3.2, 3.3]:
		var hand := TrailView.beside(trail, trail._distance_of_km(km), -0.82) + Vector3.UP * 0.5
		var best := INF
		for point: Vector3 in works.rope_spots:
			best = minf(best, point.distance_to(hand))
		assert_lt(best, 0.9, "%.2fK" % km)


## 崩壁的裸岩在右側,不蓋住路面。
func test_scarps_leave_the_path_clear():
	var nodes := get_tree().get_nodes_in_group("scarps")
	assert_eq(nodes.size(), 2)
	var trail: Journey = view.trails["main"]
	for node: MeshInstance3D in nodes:
		var bumps := 0
		for point: Vector3 in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			bumps += int(point.y > _ground(point) + 0.4)
		assert_gt(bumps, 100, "要看得出凸起的岩塊")
	for km: float in [2.46, 3.1, 3.25]:
		var at := trail._distance_of_km(km)
		var right := TrailView.beside(trail, at, 16.0)
		var left := TrailView.beside(trail, at, -16.0)
		assert_gt(works.ground().at(right.x, right.z), 0.5, "右側崩壁")
		assert_lt(works.ground().at(left.x, left.z), 0.3, "左側還是草坡")


func test_bamboo_tunnel_leaves_room_to_walk():
	assert_gt(get_tree().get_nodes_in_group("bamboo").size(), 20)
	for i in range(0, works.bamboo_spots.size(), 7):
		assert_gt(_off_trail(works.bamboo_spots[i]), 0.75)


## 鞍部有樹林,北峰與池塘營地一帶是開闊的草坡。
func test_forest_in_the_saddles_only():
	var count := func(km: float) -> int:
		var total := 0
		var middle := _at("main", km)
		for chunk: Array in game.get_node("%Scenery")._trees.values():
			for tree: Array in chunk:
				total += int((tree[0] as Vector3).distance_to(middle) < 40.0)
		return total
	for km: float in [2.64, 3.6, 4.7, 5.88]:
		assert_gt(count.call(km), 12, "%.2fK" % km)
	for km: float in [1.4, 1.95, 2.3]:
		assert_lt(count.call(km), 4, "%.2fK" % km)


func test_ponds_lie_beside_the_trail():
	var ponds: Array = game.journey.route.buildings.filter(func(b: Dictionary) -> bool: return b["kind"] == "mud_pond")
	assert_eq(ponds.size(), 2)
	for pond: Dictionary in ponds:
		var at := Vector3(pond["x"], pond["y"], pond["z"])
		assert_between(_off_trail(at), 5.0, 14.0)
		assert_between(at.y - 0.3 - _ground(at), 0.3, 0.8, "水面下有水深")
		for turn in 8:
			assert_gt(_ground(at + Vector3(cos(turn * TAU / 8.0), 0, sin(turn * TAU / 8.0)) * pond["radius"]), at.y - 0.3, "岸邊高過水面")


func test_every_character_is_in_bundled_font():
	var texts := ""
	for group: String in ["sign_labels", "boards", "stakes", "peaks"]:
		for label: Label3D in get_tree().get_nodes_in_group(group):
			texts += label.text
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), texts.replace("\n", "")), "")
