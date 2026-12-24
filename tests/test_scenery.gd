extends GutTest
## 植被不可長在路上或擋住標示,也不可影響規則。

var game: Node3D
var scenery: Scenery


func before_all() -> void:
	TripSetup._mountain = "yushan"
	Quality._high = 1
	TripSetup.renew(1)
	game = load("res://scenes/trail_game.tscn").instantiate()
	add_child(game)
	if not game.is_playable:
		await game.playable
	game.set_process(false)
	scenery = game.get_node("%Scenery")


func after_all() -> void:
	game.free()
	Quality._high = -1


func _places(root: Node) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for node: MultiMeshInstance3D in root.find_children("*", "MultiMeshInstance3D", true, false):
		if str(node.get_meta("kind", "")).begins_with("shard"):
			continue
		for i in node.multimesh.instance_count:
			found.append(node.position + node.multimesh.get_instance_transform(i).origin)
	return found


func test_nothing_grows_on_the_path():
	var checked := 0
	for id: String in ["front_fork", "paiyun", "wind_gap"]:
		game.jump_to(game.journey.place_distances()[id])
		scenery.grow(20000)
		var nearest := 99.0
		for chunk: Node3D in scenery._live_plants.values():
			for at in _places(chunk):
				checked += 1
				nearest = minf(nearest, scenery.path_distance(at.x, at.z))
		assert_gt(nearest, 0.7, id)
	assert_gt(checked, 1000, "必須真的看到植物")


func test_trees_keep_clear_of_path_and_signs():
	var signs: Array[Vector3] = game.get_node("%Trail").marker_spots()
	var count := 0
	for trees: Array in scenery._trees.values():
		for tree: Array in trees:
			count += 1
			var at: Vector3 = tree[0]
			if scenery.path_distance(at.x, at.z) < 2.6:
				fail_test("樹長在路上:%s" % at)
				return
			for spot in signs:
				if Vector2(spot.x - at.x, spot.z - at.z).length() < 5.9:
					fail_test("樹擋住標示:%s" % at)
					return
	assert_gt(count, 1000, "必須真的看到樹")


func test_rubble_lies_on_the_path_and_not_inside_buildings():
	game.jump_to(game.journey.place_distances()["menglu"])
	scenery.grow(20000)
	var stones := 0
	for node: MultiMeshInstance3D in scenery.find_children("*", "MultiMeshInstance3D", true, false):
		if str(node.get_meta("kind", "")).begins_with("shard"):
			stones += node.multimesh.instance_count
	assert_gt(stones, 100)
	var pad: Vector3 = game.get_node("%Works").pads()[0]
	for chunk: Node3D in scenery._live_plants.values():
		for at in _places(chunk):
			if Vector2(at.x - pad.x, at.z - pad.y).length() < pad.z - 0.1 and scenery.path_distance(at.x, at.z) > 0.8:
				fail_test("植物長在涼亭裡:%s" % at)
				return


func test_no_forest_near_summit():
	assert_almost_eq(scenery.woodland(5000, 5000, 3900.0), 0.0, 0.001)


func test_plants_are_recycled_when_walking_away():
	game.jump_to(500.0)
	scenery.grow(20000)
	var here := scenery._live_plants.keys()
	game.jump_to(5000.0)
	scenery.grow(20000)
	for key: Vector2i in here:
		assert_false(scenery._live_plants.has(key))
	assert_gt(scenery._live_plants.size(), 0)


func test_low_quality_skips_detailed_trees():
	assert_gt(scenery._live_trees.size(), 0)
	Quality._high = 0
	var low := Scenery.new()
	add_child_autofree(low)
	var clear: Array[Vector3] = []
	await low.build(scenery.terrain, PackedVector3Array([Vector3(3000, 0, 3000)]), clear)
	low.focus = Vector3(3000, 0, 3000)
	low.grow(20000)
	assert_eq(low._live_trees.size(), 0)
	Quality._high = 1


func test_hiker_shows_raincoat_and_poles():
	var hiker: Hiker = game.get_node("%Hiker")
	hiker.wear(true, true)
	assert_eq(hiker._materials["jacket"].albedo_color, Hiker.RAINCOAT)
	assert_true(hiker._joints["pole1"].visible)
	hiker.wear(false, false)
	assert_ne(hiker._materials["jacket"].albedo_color, Hiker.RAINCOAT)
	assert_false(hiker._joints["pole1"].visible)
