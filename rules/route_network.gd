class_name RouteNetwork
extends RefCounted
## 由點與路段組成的路線。「行程」是依序走過的路段,可以是原路、環狀或縱走。

var id: String
var name: String
var places: Array
var segments: Array
var branches: Array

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


func place(place_id: String) -> Dictionary:
	return _place_by_id.get(place_id, {})


func places_with(flag: String) -> Array:
	return places.filter(func(item: Dictionary) -> bool: return item.get(flag, false))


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
