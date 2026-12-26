extends GutTest
## 奇萊南華的步道場景。

var game: Node3D


func before_all() -> void:
	Quality._high = 1
	Journal.use("user://test_qilai_journal.json", "user://test_qilai_photos")
	TripSetup._mountain = "qilai"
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


func test_starts_at_the_temple_trailhead():
	assert_eq(game.journey.route.name, "奇萊南華")
	assert_eq(game.journey.current()["km"], 0.0)
	assert_eq(game.journey.destination(), "south_peak")


func test_signs_name_the_closed_road_and_side_trails():
	var texts := get_tree().get_nodes_in_group("sign_labels").map(func(l: Label3D) -> String: return l.text)
	for wanted: String in ["屯原登山口(未開放)", "光被八表 2.7K", "南華山 1.5K", "尾上山(未開放)"]:
		assert_eq(texts.filter(func(t: String) -> bool: return wanted in t).size(), 2, wanted)


func test_landmarks_and_bridges_exist():
	var works: Node3D = game.get_node("%Works")
	for kind: String in ["temple", "depot", "tianchi", "monument"]:
		assert_gt(works.get_node(kind).get_child_count(), 10, kind)
	assert_eq(get_tree().get_nodes_in_group("suspensions").size(), 4)
	var boards := get_tree().get_nodes_in_group("boards").map(func(l: Label3D) -> String: return l.text)
	for text: String in ["天池山莊", "雲海保線所", "雲天宮", "表"]:
		assert_has(boards, text)
	for gone: String in ["光", "被", "八", "光被八表\n"]:
		assert_does_not_have(boards, gone, "地震後只剩「表」字")


## 高處是草坡:奇萊南峰與南華山周圍 60 公尺沒有大樹,雲海保線所附近則有森林。
func test_trees_stop_below_the_ridge():
	var scenery: Scenery = game.get_node("%Scenery")
	var near := func(at: Vector3) -> int:
		var count := 0
		for chunk: Array in scenery._trees.values():
			for tree: Array in chunk:
				count += int((tree[0] as Vector3).distance_to(at) < 60.0)
		return count
	var trails: Dictionary = game.get_node("%Trail").trails
	for line: String in ["main", "nanhua"]:
		assert_eq(near.call(trails[line].sample(trails[line].total_length)["position"]), 0, line)
	assert_eq(near.call(trails["guangbei"].sample(trails["guangbei"].total_length)["position"]), 0, "能高鞍部是開闊的草坡")
	assert_gt(near.call(trails["main"].sample(trails["main"].place_distances()["yunhai"])["position"]), 20)


## 大崩壁與 10K 崩壁上下整片裸露:沒有樹,只有碎石與零星的小灌木;崩壁外照常有森林。
func test_landslides_are_bare_rock():
	var scenery: Scenery = game.get_node("%Scenery")
	var trail: Journey = game.get_node("%Trail").trails["main"]
	for place: String in ["slide_5k", "slide_10k"]:
		var middle: Vector3 = trail.sample(trail.place_distances()[place])["position"]
		assert_gt(scenery.bare_rock(middle.x, middle.z), 0.9, place)
		scenery.focus = middle
		scenery.grow(20000)
		var stones := 0
		var greens := 0
		for chunk: Node3D in scenery._live_plants.values():
			for node: MultiMeshInstance3D in chunk.get_children():
				for i in node.multimesh.instance_count:
					var at := node.position + node.multimesh.get_instance_transform(i).origin
					if scenery.bare_rock(at.x, at.z) > 0.65:
						if node.get_meta("kind").begins_with("debris"):
							stones += 1
						else:
							greens += 1
		assert_gt(stones, 300, place)
		assert_lt(greens, stones / 50.0, place)
	var trees := 0
	for chunk: Array in scenery._trees.values():
		for tree: Array in chunk:
			trees += int(scenery.bare_rock(tree[0].x, tree[0].z) > 0.2)
	assert_eq(trees, 0)
	for km: float in [5.45, 5.66, 6.05, 9.85]:
		var outside: Vector3 = trail.sample(trail._distance_of_km(km))["position"]
		assert_lt(scenery.bare_rock(outside.x, outside.z), 0.35, "%.2fK 在崩壁外,植物照長" % km)


## 三處瀑布都在,由步道看過去前方沒有大樹擋住。
func test_waterfalls_are_in_view():
	assert_eq(get_tree().get_nodes_in_group("waterfalls").size(), 4, "能高瀑布有兩段")
	var works: TrailWorks = game.get_node("%Works")
	var scenery: Scenery = game.get_node("%Scenery")
	var trail: Journey = game.get_node("%Trail").trails["main"]
	for km: float in [3.25, 10.547, 12.75]:
		var distance := trail._distance_of_km(km)
		var here: Vector3 = trail.sample(distance)["position"]
		var falls := works._pools.filter(func(p: Vector3) -> bool: return Vector2(p.x - here.x, p.y - here.z).length() < 100.0)
		assert_gt(falls.size(), 0, "%.2fK" % km)
		for fall: Vector3 in falls:
			var from := Vector2(here.x, here.z)
			var to := Vector2(fall.x, fall.y)
			var blocked := 0
			for chunk: Array in scenery._trees.values():
				for tree: Array in chunk:
					var at := Vector2(tree[0].x, tree[0].z)
					blocked += int(Geometry2D.get_closest_point_to_segment(at, from, to).distance_to(at) < 3.0 and at.distance_to(from) > 6.0)
			assert_eq(blocked, 0, "%.2fK 的瀑布被樹擋住" % km)


## 站在吊橋上,能高瀑布上面那段至少有一半高過下面那段的岩頂。
func test_both_tiers_of_nenggao_falls_show_from_the_bridge():
	var trail: Journey = game.get_node("%Trail").trails["main"]
	var works: TrailWorks = game.get_node("%Works")
	var feature: Dictionary = game.journey.route.features.filter(func(f: Dictionary) -> bool: return f["kind"] == "waterfall")[-1]
	var distance := (trail._distance_of_km(feature["from"]) + trail._distance_of_km(feature["to"])) / 2.0
	var eye: Vector3 = trail.sample(distance)["position"] + Vector3.UP * 1.6
	var out := TrailView.direction(trail, distance).cross(Vector3.UP) * works.uphill(trail, distance)
	var slope := func(drop: Array, part: float) -> float:
		var foot := eye + out * float(drop[0])
		return (works.terrain.height_at(foot.x, foot.z) + float(drop[1]) * part - eye.y) / (float(drop[0]) + float(drop[1]) * 0.16 * part)
	assert_gt(slope.call(feature["drops"][1], 0.5), slope.call(feature["drops"][0], 1.0))


func test_every_character_is_in_bundled_font():
	var texts := ""
	for group: String in ["sign_labels", "boards", "stakes", "peaks"]:
		for label: Label3D in get_tree().get_nodes_in_group(group):
			texts += label.text
	assert_string_contains(texts, "保線所")
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), texts.replace("\n", "")), "")


## 天池:水裡沒有草木,對岸的草長得到水邊,碎石不落在路上。
func test_tianchi_pond_is_open_water():
	var water: MeshInstance3D = game.get_node_or_null("%Works/Lake")
	assert_not_null(water)
	if not water:
		return
	var scenery: Scenery = game.get_node("%Scenery")
	var center := Vector2(water.position.x, water.position.z)
	for z in range(-12, 13, 4):
		assert_true(scenery._on_pad(center.x, center.y + z, 0.0), "水面 %d 公尺" % z)
	assert_false(scenery._on_pad(center.x - 13.0, center.y, 0.0), "對岸長著箭竹")
	for chunk: Array in scenery._trees.values():
		for tree: Array in chunk:
			assert_gt(Vector2(tree[0].x, tree[0].z).distance_to(center), 25.0)
