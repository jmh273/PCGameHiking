extends GutTest
## 嘉明湖的步道場景:湖面、大崩壁、名樹、迎賓樹與兩座山屋。

var game: Node3D


func before_all() -> void:
	Quality._high = 1
	Journal.use("user://test_jm_journal.json", "user://test_jm_photos")
	TripSetup._mountain = "jiaming"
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


func _trail(line := "main") -> Journey:
	return game.get_node("%Trail").trails[line]


func _path(km: float, line := "main") -> Vector3:
	var trail := _trail(line)
	return trail.sample(trail._distance_of_km(km))["position"]


## 離步道最近的水平距離。
func _off(at: Vector3) -> float:
	var works: Node3D = game.get_node("%Works")
	var near := INF
	for line: String in game.get_node("%Trail").trails:
		var here: Vector3 = _trail(line).sample(works._nearest(line, Vector2(at.x, at.z)))["position"]
		near = minf(near, Vector2(here.x - at.x, here.z - at.z).length())
	return near


func test_buildings_and_name_boards():
	var works: Node3D = game.get_node("%Works")
	for kind: String in ["xiangyang_gate", "xiangyang_deck", "xiangyang_hut", "pond", "xiangyang_tree", "jiaming_rock", "jiaming_hut", "jiaming_view"]:
		assert_gt(works.get_node(kind).get_child_count(), 0, kind)
	var texts := get_tree().get_nodes_in_group("peaks").map(func(l: Label3D) -> String: return l.text)
	for text: String in ["向陽山\nMt. Siangyang\n3603m", "三叉山\nMt. Sancha\n3496m", "嘉明湖\nJiaming Lake\n3310m"]:
		assert_has(texts, text)


## 水面蓋滿湖盆、邊緣埋進湖岸,湖岸著色的範圍也設好了。
func test_water_fills_the_basin():
	var water: MeshInstance3D = game.get_node("%Works/Lake")
	var ground: TerrainData = game.get_node("%Works").terrain
	var box := water.mesh.get_aabb()
	assert_between(box.size.x, 65.0, 100.0)
	assert_between(box.size.z, 105.0, 140.0)
	var rim := 0
	for point: Vector3 in water.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var at := water.position + point
		if Vector2(point.x, point.z).length() > 30.0:
			assert_almost_eq(at.y, water.position.y, 0.001)
		if ground.height_at(at.x, at.z) > at.y:
			rim += 1
	assert_gt(rim, 60, "水面的邊緣在地面以下,看不到薄片的邊")
	var shore: Vector4 = game.get_node("%Terrain").material.get_shader_parameter("lake")
	assert_almost_eq(shore.y, water.position.y, 0.001)
	assert_gt(shore.w, 80.0)


## 湖裡和湖岸沒有草也沒有樹。
func test_nothing_grows_in_the_lake():
	var scenery: Node3D = game.get_node("%Scenery")
	var water: MeshInstance3D = game.get_node("%Works/Lake")
	for turn in 12:
		for far: float in [0.0, 20.0, 34.0]:
			var out := Vector2.RIGHT.rotated(TAU * turn / 12.0) * far
			assert_true(scenery._on_pad(water.position.x + out.x, water.position.z + out.y, 0.0))
	assert_true(scenery._in_clearing(water.position.x + 300.0, water.position.z))
	for key: Vector2i in scenery._trees:
		for tree: Array in scenery._trees[key]:
			if Vector2(tree[0].x - water.position.x, tree[0].z - water.position.z).length() < 600.0:
				fail_test("湖四周不該有大樹")
				return


## 兩棵枯木分站步道兩旁,中間走得過去。
func test_trail_passes_between_the_welcome_trees():
	var trees := get_tree().get_nodes_in_group("welcome_trees")
	assert_eq(trees.size(), 2)
	var works: Node3D = game.get_node("%Works")
	var sides := []
	for tree: MeshInstance3D in trees:
		var trail := _trail()
		var at: float = works._nearest("main", Vector2(tree.position.x, tree.position.z))
		var here: Vector3 = trail.sample(at)["position"]
		var gap := tree.position - here
		sides.append(signf(gap.dot(TrailView.direction(trail, at).cross(Vector3.UP))))
		assert_between(Vector2(gap.x, gap.z).length(), 1.8, 4.0)
		assert_lt(absf(tree.position.y - works.terrain.height_at(tree.position.x, tree.position.z)), 0.5, "站在地上")
	assert_eq(sides[0], -sides[1])


## 建物、名樹、巨石與枯木都不擋路,也沒有懸空或整個埋住。
func test_nothing_blocks_the_trail():
	var works: Node3D = game.get_node("%Works")
	for kind: String in ["xiangyang_gate", "xiangyang_deck", "xiangyang_hut", "xiangyang_tree", "jiaming_rock", "jiaming_hut", "jiaming_view"]:
		var root: Node3D = works.get_node(kind)
		var high := -INF
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var part := node as MeshInstance3D
			var box := part.global_transform * part.mesh.get_aabb()
			high = maxf(high, box.end.y - works.terrain.height_at(box.get_center().x, box.get_center().z))
			for i in 9:   # 八個角與中心
				var corner := part.global_transform * (part.mesh.get_aabb().get_endpoint(i) if i < 8 else part.mesh.get_aabb().get_center())
				var ground: float = works.terrain.height_at(corner.x, corner.z)
				if corner.y > ground + 0.25 and corner.y < ground + 2.0:
					assert_gt(_off(corner), 0.75, "%s 的 %s" % [kind, part.mesh])
		assert_gt(high, 0.9, kind + " 露出地面")
	assert_gt(get_tree().get_nodes_in_group("silverwood").size(), 25)
	for snag: MeshInstance3D in get_tree().get_nodes_in_group("silverwood"):
		assert_gt(_off(snag.position), 1.5)


## 走在名樹、跳跳石與山屋旁時,招牌景物離眼睛夠近,中間沒有地形擋住。
func test_landmarks_are_in_sight():
	var works: Node3D = game.get_node("%Works")
	for known: Array in [["xiangyang_tree", 5.94, 3.0, 25.0], ["jiaming_rock", 8.12, 1.4, 30.0], ["jiaming_hut", 8.38, 3.0, 35.0], ["xiangyang_hut", 4.33, 2.5, 30.0]]:
		var eye := _path(known[1]) + Vector3.UP * 1.6
		var goal: Vector3 = works.get_node(known[0]).position + Vector3.UP * known[2]
		assert_lt(eye.distance_to(goal), known[3], known[0])
		for k in range(1, 20):
			var here := eye.lerp(goal, k / 20.0)
			assert_lt(works.terrain.height_at(here.x, here.z), here.y + 0.1, "%s 被地形擋住" % known[0])


## 路面沒有被湖盆、平台與岩石的整地埋住。
func test_trail_stays_above_ground():
	var ground: TerrainData = game.get_node("%Works").terrain
	for line: String in game.get_node("%Trail").trails:
		var trail := _trail(line)
		for i in int(trail.total_length / 3.0):
			var at: Vector3 = trail.sample(i * 3.0)["position"]
			assert_lt(ground.height_at(at.x, at.z), at.y + 0.08, "%s %d m" % [line, i * 3])


func test_every_character_is_in_bundled_font():
	var texts := ""
	for label: Node in game.find_children("*", "Label3D", true, false):
		texts += (label as Label3D).text
	assert_string_contains(texts, "嘉 明 湖 山 屋")
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), texts.replace("\n", "")), "")
