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


func test_every_character_is_in_bundled_font():
	var texts := ""
	for group: String in ["sign_labels", "boards", "stakes", "peaks"]:
		for label: Label3D in get_tree().get_nodes_in_group(group):
			texts += label.text
	assert_string_contains(texts, "保線所")
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), texts.replace("\n", "")), "")
