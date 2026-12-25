class_name RouteNetwork
extends RefCounted
## 由點與路段組成的路線。「行程」是依序走過的路段,可以是原路、環狀或縱走。

const MAIN := "main"
const TREELINE := 3330.0

var id: String
var name: String
var places: Array
var segments: Array
var branches: Array
## 主線與支線:[{id, name}],主線在前。
var lines: Array
## 畫面用:路面種類、工程設施與建物(見 tools/build_mountain_data.py)。
var sections: Array
var features: Array
## 高海拔仍長滿低矮灌叢的路段,只影響畫面。
var scrub: Array
var groves: Array = []   ## 林線以上仍有森林的路段
var buildings: Array
## 林道開在陡坡上的路段:內側山壁、外側懸崖。
var cuts: Array
## 辨識山頭用:[{name, x, y, z}]。
var peaks: Array
## 測繪到的崩壁範圍,只供地表著色:[{ring: [[x, z]], pale}]。
var screes: Array
## 林線的高程(公尺);以上只有草坡、灌木與岩石。
var treeline := TREELINE
var strata := false   ## 岩壁是水平岩層

var _place_by_id := {}
var _lengths: Array[PackedFloat32Array] = []


static func load_file(path: String) -> RouteNetwork:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return from_data(data) if data is Dictionary else null


static func from_data(data: Dictionary) -> RouteNetwork:
	var route := RouteNetwork.new()
	route.id = data["id"]
	route.name = data["name"]
	route.places = data["places"]
	route.segments = data["segments"]
	route.branches = data.get("branches", [])
	route.lines = data.get("lines", [{"id": MAIN, "name": route.name}])
	route.sections = data.get("sections", [])
	route.features = data.get("features", [])
	route.scrub = data.get("scrub", [])
	route.groves = data.get("groves", [])
	route.buildings = data.get("buildings", [])
	route.cuts = data.get("cuts", [])
	route.peaks = data.get("peaks", [])
	route.screes = data.get("screes", [])
	route.treeline = data.get("treeline", TREELINE)
	route.strata = data.get("strata", false)
	for item: Dictionary in route.places:
		route._place_by_id[item["id"]] = item
	for segment: Dictionary in route.segments:
		var lengths := PackedFloat32Array([0.0])
		var points: Array = segment["points"]
		for i in range(1, points.size()):
			lengths.append(lengths[i - 1] + Vector2(points[i][0] - points[i - 1][0],
					points[i][2] - points[i - 1][2]).length())
		route._lengths.append(lengths)
	return route


## 路段結構的摘要,只看路段的順序與兩端。
func shape() -> int:
	return hash("|".join(segments.map(func(s: Dictionary) -> String: return "%s %s %s" % [line_of(s), s["from"], s["to"]])))


func place(place_id: String) -> Dictionary:
	return _place_by_id.get(place_id, {})


func places_with(flag: String) -> Array:
	return places.filter(func(item: Dictionary) -> bool: return item.get(flag, false))


## 有某個旗標的第一個地點;沒有時為空字串。
func first_with(flag: String) -> String:
	var found := places_with(flag)
	return found[0]["id"] if not found.is_empty() else ""


## 路段或地標屬於哪條線。
static func line_of(item: Dictionary) -> String:
	return item.get("line", MAIN)


func line_name(line: String) -> String:
	for item: Dictionary in lines:
		if item["id"] == line:
			return item["name"]
	return ""


## 現場標示的里程:林道接登山步道時,里程樁會重新由 0 起算(資料中的 restart)。
func shown_km(line: String, km: float) -> float:
	for item: Dictionary in lines:
		if item["id"] == line and item.has("restart") and km >= item["restart"] - 0.0001:
			return maxf(0.0, km - item["restart"])
	return km


## 某里程的路面:road、forest、grass、rubble、scree、rock;沒有資料時為空字串。
func surface_at(line: String, km: float) -> String:
	for section: Dictionary in sections:
		if section["line"] == line and km <= section["to"] + 0.001:
			return section["surface"]
	return ""


## 這裡是要拉繩攀爬的路段。
func roped(line: String, km: float) -> bool:
	return features.any(func(f: Dictionary) -> bool: return f["kind"] == "rope" and f["line"] == line and km >= f["from"] and km <= f["to"])


## 走完整條線的行程,依資料順序。
func line_plan(line: String) -> Array:
	var plan := []
	for i in segments.size():
		if line_of(segments[i]) == line:
			plan.append({"index": i, "forward": true})
	return plan


func start_of(step: Dictionary) -> String:
	return segments[step["index"]]["from" if step["forward"] else "to"]


func end_of(step: Dictionary) -> String:
	return segments[step["index"]]["to" if step["forward"] else "from"]


## 一串路段的 {distance, minutes},時間為正常步調。
func measure(steps: Array) -> Dictionary:
	var total := {"distance": 0.0, "minutes": 0.0}
	for step: Dictionary in steps:
		total["distance"] += segment_length(step["index"])
		total["minutes"] += minutes(step["index"], step["forward"])
	return total


## 岔路上有開放的支線可選。
func has_choice(place_id: String) -> bool:
	return branches.any(func(b: Dictionary) -> bool: return b["at"] == place_id and b["open"])


func segment_length(index: int) -> float:
	return _lengths[index][-1]


## 兩點間最省時的行程;每一項是 {index, forward}。不相通時回傳空陣列。
func plan_between(from: String, to: String) -> Array:
	var cost := {from: 0.0}
	var previous := {}
	var open := [from]
	while not open.is_empty():
		open.sort_custom(func(a: String, b: String) -> bool: return cost[a] < cost[b])
		var current: String = open.pop_front()
		if current == to:
			break
		for i in segments.size():
			for forward: bool in [true, false]:
				if segments[i]["from" if forward else "to"] != current:
					continue
				var next: String = segments[i]["to" if forward else "from"]
				var total: float = cost[current] + minutes(i, forward)
				if total < cost.get(next, INF):
					cost[next] = total
					previous[next] = {"index": i, "forward": forward, "place": current}
					if next not in open:
						open.append(next)
	var plan := []
	var at := to
	while at != from:
		if not previous.has(at):
			return []
		var step: Dictionary = previous[at]
		plan.push_front({"index": step["index"], "forward": step["forward"]})
		at = step["place"]
	return plan


func minutes(index: int, forward: bool) -> float:
	return segments[index]["minutes" if forward else "minutes_back"]


## 路段上某距離(由 from 端起算)的位置、里程。
func sample(index: int, distance: float) -> Dictionary:
	var lengths := _lengths[index]
	var points: Array = segments[index]["points"]
	var i := clampi(lengths.bsearch(distance) - 1, 0, points.size() - 2)
	var span := lengths[i + 1] - lengths[i]
	var t := clampf((distance - lengths[i]) / span, 0.0, 1.0) if span > 0.0 else 0.0
	var a: Array = points[i]
	var b: Array = points[i + 1]
	return {
		"position": Vector3(lerpf(a[0], b[0], t), lerpf(a[1], b[1], t), lerpf(a[2], b[2], t)),
		"km": lerpf(a[3], b[3], t),
	}
