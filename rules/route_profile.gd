class_name RouteProfile
extends RefCounted
## 高度圖的排版:主線由左到右依距離展開,支線由岔路接出去,用同一個比例。單位都是公尺。

## 太短的支線至少佔主線的這個比例,才看得出來。
const SHORTEST := 0.025
const SAMPLES := 500

## 線 id → {trail, from, span, parent, at}:from 為起點的橫向位置,span 為橫向長度(接回左邊時為負),
## parent 與 at 為由哪條線的哪裡岔出來;主線的 parent 為空字串。
var tracks := {}
## 所有地標 [{place, line, distance}],每個地標只出現一次。
var spots := []
var width := 0.0
var lowest := INF
var highest := -INF


func _init(route: RouteNetwork) -> void:
	var placed := {}   # 地標 id → [線, 沿線距離]
	var waiting := route.lines.map(func(item: Dictionary) -> String: return item["id"])
	waiting.erase(RouteNetwork.MAIN)
	waiting.push_front(RouteNetwork.MAIN)
	var left := waiting.size() * waiting.size()
	while not waiting.is_empty() and left > 0:
		left -= 1
		var line: String = waiting.pop_front()
		var plan := route.line_plan(line)
		if plan.is_empty():
			continue
		var start := route.start_of(plan[0])
		if line != RouteNetwork.MAIN and not placed.has(start):
			waiting.append(line)   # 由另一條還沒排的支線岔出來
			continue
		_add(route, line, plan, placed)


func _add(route: RouteNetwork, line: String, plan: Array, placed: Dictionary) -> void:
	var trail := Journey.new(route, plan)
	var track := {"trail": trail, "from": 0.0, "span": trail.total_length, "parent": "", "at": 0.0}
	if line != RouteNetwork.MAIN:
		var fork: Array = placed[route.start_of(plan[0])]
		var end := route.end_of(plan[-1])
		track["parent"] = fork[0]
		track["at"] = fork[1]
		track["from"] = x_of(fork[0], fork[1])
		track["span"] = maxf(trail.total_length, tracks[RouteNetwork.MAIN]["span"] * SHORTEST)
		if placed.has(end):   # 兩端都接在已經排好的線上
			track["span"] = x_of(placed[end][0], placed[end][1]) - track["from"]
	tracks[line] = track
	width = maxf(width, track["from"] + track["span"])
	for i in SAMPLES + 1:
		var height := height_of(line, trail.total_length * i / SAMPLES)
		lowest = minf(lowest, height)
		highest = maxf(highest, height)
	var distances := trail.place_distances()
	for id: String in distances:
		if not placed.has(id):
			placed[id] = [line, distances[id]]
			spots.append({"place": route.place(id), "line": line, "distance": distances[id]})


func x_of(line: String, distance: float) -> float:
	var track: Dictionary = tracks[line]
	return track["from"] + track["span"] * distance / track["trail"].total_length


func height_of(line: String, distance: float) -> float:
	return tracks[line]["trail"].sample(distance)["position"].y


## 橫向位置 x 在這條線上的沿線距離;超出兩端時為端點。
func distance_of(line: String, x: float) -> float:
	var track: Dictionary = tracks[line]
	return clampf((x - track["from"]) / track["span"], 0.0, 1.0) * track["trail"].total_length


## 由登山口到這裡走過的線 [[線, 沿線距離]],由主線開始。
func way_to(line: String, distance: float) -> Array:
	var way := [[line, distance]]
	while not tracks[line]["parent"].is_empty():
		way.push_front([tracks[line]["parent"], tracks[line]["at"]])
		line = tracks[line]["parent"]
	return way
