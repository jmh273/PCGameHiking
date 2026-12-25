extends GutTest
## 高度圖的排版:八條路線的主線與所有支線。


func test_every_line_and_place_is_laid_out_on_all_routes():
	for id: String in Mountains.ids():
		var route := Mountains.route(id)
		var profile := RouteProfile.new(route)
		assert_eq(profile.tracks.size(), route.lines.size(), id)
		assert_eq(profile.spots.size(), route.places.size(), id)
		for spot: Dictionary in profile.spots:
			var x := profile.x_of(spot["line"], spot["distance"])
			assert_between(x, 0.0, profile.width, "%s %s" % [id, spot["place"]["name"]])
			assert_between(profile.height_of(spot["line"], spot["distance"]), profile.lowest - 1.0, profile.highest + 1.0)


## 支線由岔路接出去:兩條線在岔路的位置與高度相同。
func test_side_lines_leave_from_their_fork():
	for id: String in Mountains.ids():
		var profile := RouteProfile.new(Mountains.route(id))
		for line: String in profile.tracks:
			var track: Dictionary = profile.tracks[line]
			if track["parent"].is_empty():
				assert_eq(line, RouteNetwork.MAIN)
				continue
			assert_almost_eq(profile.x_of(line, 0.0), profile.x_of(track["parent"], track["at"]), 0.01, id + line)
			assert_almost_eq(profile.height_of(line, 0.0), profile.height_of(track["parent"], track["at"]), 1.0, id + line)


func test_side_line_of_a_side_line_and_a_loop():
	var yushan := RouteProfile.new(Mountains.route("yushan"))
	assert_eq(yushan.way_to("shrine", 50.0).map(func(part: Array) -> String: return part[0]), ["main", "west", "shrine"])
	var jiaming := RouteProfile.new(Mountains.route("jiaming"))
	var east: Dictionary = jiaming.tracks["sancha_east"]
	assert_almost_eq(east["from"] + east["span"], jiaming.x_of("sancha", jiaming.tracks["sancha"]["span"]), 0.01, "東坡接回同一個三叉山")


func test_distance_and_position_match_both_ways():
	var profile := RouteProfile.new(Mountains.route("jiaming"))
	for line: String in profile.tracks:
		var middle: float = profile.tracks[line]["trail"].total_length * 0.4
		assert_almost_eq(profile.distance_of(line, profile.x_of(line, middle)), middle, 0.1, line)
