extends GutTest
## 大霸群峰的步道場景。

var game: Node3D


func before_all() -> void:
	Quality._high = 1
	Journal.use("user://test_daba_journal.json", "user://test_daba_photos")
	TripSetup._mountain = "daba"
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


func _trees_near(at: Vector3, reach := 60.0) -> int:
	var count := 0
	for chunk: Array in game.get_node("%Scenery")._trees.values():
		for tree: Array in chunk:
			count += int((tree[0] as Vector3).distance_to(at) < reach)
	return count


func test_starts_at_guanwu():
	assert_eq(game.journey.route.name, "大霸群峰")
	assert_eq(game.journey.current()["km"], 0.0)
	assert_eq(game.journey.destination(), "daba")


func test_signs_and_landmarks():
	var texts := get_tree().get_nodes_in_group("sign_labels").map(func(l: Label3D) -> String: return l.text)
	for wanted: String in ["加利山", "伊澤山", "小霸尖山"]:
		assert_gt(texts.filter(func(t: String) -> bool: return wanted in t).size(), 0, wanted)
	var works: Node3D = game.get_node("%Works")
	for kind: String in ["jiujiu", "zhongba", "rack", "panels"]:
		assert_gt(works.get_node(kind).get_child_count(), 3, kind)
	assert_eq(get_tree().get_nodes_in_group("suspensions").size(), 1)
	var boards := get_tree().get_nodes_in_group("boards").map(func(l: Label3D) -> String: return l.text)
	for text: String in ["九九山莊", "中霸山屋"]:
		assert_has(boards, text)


## 里程樁寫的是現場里程:步道段重新從 1 算起,不會出現 20K 以上。
func test_stakes_restart_on_the_trail():
	for stake: Label3D in get_tree().get_nodes_in_group("stakes"):
		assert_lt(stake.text.to_float(), 19.6, stake.text)


## 大小霸之間用石頭排的字:日期是今天,在步道旁、不壓到路,背後是大霸。
func test_stones_spell_todays_date():
	var writing := get_tree().get_nodes_in_group("stone_writing")
	assert_eq(writing.size(), 1)
	assert_eq(StoneWriting.today(), Time.get_date_string_from_system().replace("-", "."))
	assert_ne(StoneWriting.lay_out("2026.12.25"), StoneWriting.lay_out("2026.12.26"))
	for letter in "0123456789.":
		assert_true(StoneWriting.STROKES.has(letter), letter)
	var multi: MultiMesh = writing[0].multimesh
	assert_gt(multi.instance_count, 150)
	var trail: Journey = game.get_node("%Trail").trails["xiaoba"]
	var path := PackedVector2Array()
	for i in int(trail.total_length):
		var at: Vector3 = trail.sample(i)["position"]
		path.append(Vector2(at.x, at.z))
	var closest := INF
	var spots: PackedVector3Array = game.get_node("%Works").stone_spots
	assert_eq(spots.size(), multi.instance_count)
	for at in spots:
		for point in path:
			closest = minf(closest, point.distance_to(Vector2(at.x, at.z)))
	assert_between(closest, 1.2, 5.0)


## 岩塔四面近垂直,把 20 m 網格拉成的斜坡整個包住。
func test_the_tower_is_a_wall():
	var towers := get_tree().get_nodes_in_group("towers")
	assert_eq(towers.size(), 1)
	var points: PackedVector3Array = towers[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var feature: Dictionary = game.journey.route.features.filter(func(f: Dictionary) -> bool: return f["kind"] == "tower")[0]
	var center := Vector2(feature["top"][0], feature["top"][2])
	var low := INF
	var high := -INF
	for point in points:
		low = minf(low, point.y)
		high = maxf(high, point.y)
	assert_almost_eq(high, 3492.0, 6.0)
	assert_gt(high - low, 130.0)
	var terrain: TerrainData = game.get_node("%Works").terrain
	for corner: Array in feature["ring"]:
		var out := (Vector2(corner[0], corner[1]) - center).normalized()
		var inside := Vector2(corner[0], corner[1]) - out * 9.0
		var foot := Vector2(corner[0], corner[1]) + out * 2.0
		assert_lt(terrain.height_at(inside.x, inside.y), terrain.height_at(foot.x, foot.y) + 25.0, "地形沒有穿出岩壁")


func test_forest_below_and_bare_ridge_above():
	var trail: Journey = game.get_node("%Trail").trails["main"]
	assert_gt(_trees_near(trail.sample(trail._distance_of_km(8.0))["position"]), 20, "林道旁是森林")
	assert_gt(_trees_near(trail.sample(trail._distance_of_km(21.5))["position"]), 20, "山莊下方是森林")
	assert_gt(_trees_near(trail.sample(trail._distance_of_km(29.05))["position"]), 20, "中霸山屋之後的冷杉林")
	assert_eq(_trees_near(trail.sample(trail.total_length)["position"]), 0, "霸基沒有大樹")
	var scenery: Scenery = game.get_node("%Scenery")
	var foot: Vector3 = trail.sample(trail._distance_of_km(29.98))["position"]
	assert_gt(scenery.bare_rock(foot.x, foot.z), 0.6, "霸基是裸露的碎石稜")
	assert_almost_eq(float(game.get_node("%Terrain").material.get_shader_parameter("strata")), 1.0, 0.001)


func test_rock_wall_beside_the_road_does_not_cover_it():
	var trail: Journey = game.get_node("%Trail").trails["main"]
	var walls := get_tree().get_nodes_in_group("cuttings")
	assert_gt(walls.size(), 100)
	var end := trail._distance_of_km(19.0)
	var near := {}   ## 4 m 格 → 路中線的點
	for i in int(end / 2.0):
		var at: Vector3 = trail.sample(i * 2.0)["position"]
		near[Vector2i(floori(at.x / 4.0), floori(at.z / 4.0))] = at
	var closest := INF
	for wall: MeshInstance3D in walls:
		var points := wall.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		for k in range(0, points.size(), 7):
			var cell := Vector2i(floori(points[k].x / 4.0), floori(points[k].z / 4.0))
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					var road: Vector3 = near.get(cell + Vector2i(dx, dz), Vector3.INF)
					if road.is_finite() and absf(road.y - points[k].y) < 2.5:
						closest = minf(closest, Vector2(road.x - points[k].x, road.z - points[k].z).length())
	assert_between(closest, 2.2, 4.0, "山壁在路外")


func test_both_tiers_of_the_waterfall_show_from_the_road():
	assert_eq(get_tree().get_nodes_in_group("waterfalls").size(), 2)
	var trail: Journey = game.get_node("%Trail").trails["main"]
	var works: TrailWorks = game.get_node("%Works")
	var feature: Dictionary = game.journey.route.features.filter(func(f: Dictionary) -> bool: return f["kind"] == "waterfall")[0]
	var distance := (trail._distance_of_km(feature["from"]) + trail._distance_of_km(feature["to"])) / 2.0
	var eye: Vector3 = trail.sample(distance)["position"] + Vector3.UP * 1.6
	var out := TrailView.direction(trail, distance).cross(Vector3.UP) * works.uphill(trail, distance)
	var slope := func(drop: Array, part: float) -> float:
		var foot := eye + out * float(drop[0])
		return (works.terrain.height_at(foot.x, foot.z) + float(drop[1]) * part - eye.y) / (float(drop[0]) + float(drop[1]) * 0.16 * part)
	assert_gt(slope.call(feature["drops"][1], 0.5), slope.call(feature["drops"][0], 1.0))
	for drop: Array in feature["drops"]:
		var foot := eye + out * float(drop[0])
		for chunk: Array in game.get_node("%Scenery")._trees.values():
			for tree: Array in chunk:
				var at := Vector2(tree[0].x, tree[0].z)
				var from := Vector2(eye.x, eye.z)
				var near := Geometry2D.get_closest_point_to_segment(at, from, Vector2(foot.x, foot.z)).distance_to(at)
				assert_false(near < 3.0 and at.distance_to(from) > 6.0, "樹擋住瀑布")


func test_every_character_is_in_bundled_font():
	var texts := ""
	for group: String in ["sign_labels", "boards", "stakes", "peaks"]:
		for label: Label3D in get_tree().get_nodes_in_group(group):
			texts += label.text
	assert_string_contains(texts, "山屋")
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), texts.replace("\n", "")), "")
