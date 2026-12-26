class_name Journey
extends RefCounted
## 一次行程:沿一條線移動,在岔路換線,並推進遊戲時間。以遊戲分鐘推進,不依賴畫面。

## 在行程盡頭或要去的地方停下。
signal arrived(place_id: String)
## 經過路段端點,包含停下的那個。
signal reached(place_id: String)

enum Pace { STOP, SLOW, NORMAL, FAST }

## 相對於路段時間的倍率(設計值)。
const PACE_FACTOR := {Pace.SLOW: 1.35, Pace.NORMAL: 1.0, Pace.FAST: 0.8}
## 玩家走路一律用這個步調;其他步調只供批次模擬比較。
const PLAYER_PACE := Pace.FAST

var route: RouteNetwork
## 目前這條線的所有路段。
var plan: Array
var line := RouteNetwork.MAIN
## 撤退時接下來要走的路段;空的代表沿目前這條線走。
var course := []
## 撤退的目的地;空的代表沒有指定。
var going_to := ""
## 停在哪個岔路等玩家選擇。
var choosing := ""
var pace := Pace.STOP
## 1 為朝行程終點,-1 為往回走。
var heading := 1
## 遊戲時間,午夜起算的分鐘。
var clock: float
## 沿行程的距離(公尺)。
var distance := 0.0
var total_length := 0.0
## 負重、狀態與天氣造成的時間倍率。
var slowdown := 1.0
## 健身模式:岔路不停下,走到盡頭就折返。
var nonstop := false
## 累計走過的公尺數,換地點不算。
var walked := 0.0

var _starts := PackedFloat64Array()
var _places := {}


func _init(network: RouteNetwork, journey_plan: Array, start_clock := 480.0) -> void:
	route = network
	clock = start_clock
	_follow(journey_plan)


## 從某條線上的一點出發。站在線的終點時面向回程,站在岔路時先選方向。
func start_at(on_line: String, at: float) -> void:
	_follow(route.line_plan(on_line))
	pace = Pace.STOP
	course = []
	going_to = ""
	choosing = ""
	distance = clampf(at, 0.0, total_length)
	heading = -1 if distance > total_length - 0.5 else 1
	for step: Dictionary in plan:
		var id := route.start_of(step)
		if absf(_places[id] - distance) < 0.5 and route.has_choice(id):
			distance = _places[id]
			choosing = id


## 暫存用:位置、方向與時間。
func snapshot() -> Dictionary:
	return {"line": line, "distance": distance, "heading": heading, "clock": clock, "choosing": choosing, "going_to": going_to}


func restore(data: Dictionary) -> void:
	start_at(data["line"], data["distance"])
	clock = data["clock"]
	heading = data["heading"]
	choosing = data["choosing"]
	if not data["going_to"].is_empty():
		go_to(data["going_to"])


func turn_around() -> void:
	heading = -heading
	course = []
	going_to = ""
	choosing = ""


func at_end() -> bool:
	return distance >= total_length if heading > 0 else distance <= 0.0


## 撤退或前往某地時,接下來要走的路段;走到路段端點時依序取用。
func go_to(place_id: String) -> void:
	var steps: Array = _path_to(place_id)["steps"]
	if steps.is_empty():
		return
	choosing = ""
	var first: Dictionary = steps.pop_front()
	if first["index"] == plan[_step_index()]["index"]:
		heading = 1 if first["forward"] == plan[_step_index()]["forward"] else -1
	else:
		_enter(first)
	course = steps
	going_to = place_id


## 目前位置到路段端點、再沿一串路段走的里程差總和(現場標示的公里數)。
func km_of(steps: Array) -> float:
	var total := 0.0
	for i in steps.size():
		var index: int = steps[i]["index"]
		var ends := [route.sample(index, 0.0)["km"], route.sample(index, route.segment_length(index))["km"]]
		if i == 0 and index == plan[_step_index()]["index"] and choosing.is_empty():
			ends[0 if steps[i]["forward"] else 1] = current()["km"]
		total += absf(ends[1] - ends[0])
	return total


## 由目前位置到某地的 {distance, minutes},時間為正常步調且不含減速。
func cost_to(place_id: String) -> Dictionary:
	return _path_to(place_id)


## 站在岔路上能走的方向:[{target, line, distance, minutes, step}]。
func options() -> Array:
	var result := []
	if choosing.is_empty():
		return result
	for info: Dictionary in route.lines:
		var steps := route.line_plan(info["id"])
		for i in steps.size():
			if route.start_of(steps[i]) == choosing:
				_add_option(result, info["id"], steps.slice(i))
		for i in steps.size():
			if route.end_of(steps[i]) == choosing:
				var back := steps.slice(0, i + 1)
				back.reverse()
				_add_option(result, info["id"], back.map(
						func(step: Dictionary) -> Dictionary: return {"index": step["index"], "forward": not step["forward"]}))
	return result


## 選這個方向時,一開始往哪裡走(水平)。
func way_of(option: Dictionary) -> Vector3:
	var index: int = option["step"]["index"]
	var length := route.segment_length(index)
	var forward: bool = option["step"]["forward"]
	var from: Vector3 = route.sample(index, 0.0 if forward else length)["position"]
	var to: Vector3 = route.sample(index, 5.0 if forward else length - 5.0)["position"]
	return (to - from).slide(Vector3.UP).normalized()


func _add_option(result: Array, on_line: String, steps: Array) -> void:
	var item := route.measure(steps)
	item["km"] = km_of(steps)
	item.merge({"target": route.end_of(steps[-1]), "line": on_line, "step": steps[0]})
	result.append(item)


func choose(option: Dictionary) -> void:
	choosing = ""
	course = []
	going_to = ""
	_enter(option["step"])


## 目前方向走到底會到的地點。
func destination() -> String:
	if not going_to.is_empty():
		return going_to
	var item: Dictionary = plan[-1 if heading > 0 else 0]
	return route.end_of(item) if heading > 0 else route.start_of(item)


## 往山頂或目標前進,而不是往回走。
func is_advancing() -> bool:
	var target := route.place(destination())
	return target.get("goal", false) or target.get("peak", false)


func advance(minutes: float) -> void:
	var left := minutes
	while left > 0.0 and pace != Pace.STOP:
		if at_end():
			if not nonstop:
				_stop_at_end()
				break
			go_on()
		choosing = ""
		var step := _step_index()
		var item: Dictionary = plan[step]
		var length := route.segment_length(item["index"])
		var forward: bool = item["forward"] == (heading > 0)
		var speed: float = length / (route.minutes(item["index"], forward) * PACE_FACTOR[pace] * slowdown)
		var edge := _starts[step] + (length if heading > 0 else 0.0)
		var needed := absf(edge - distance) / speed
		if needed > left + 1e-6:
			distance += heading * speed * left
			walked += speed * left
			clock += left
			return
		distance = edge if step < plan.size() - 1 or heading < 0 else total_length
		walked += speed * needed
		clock += needed
		left -= needed
		_pass(route.segments[item["index"]]["to" if forward else "from"])
	clock += left


## 走到路段端點:依行程換線、在岔路停下,或在盡頭停下。
func _pass(place_id: String) -> void:
	reached.emit(place_id)
	if not course.is_empty():
		_enter(course.pop_front())
	elif nonstop:
		if at_end():
			go_on()
	elif not going_to.is_empty():
		_stop_at_end()
	elif route.has_choice(place_id):
		choosing = place_id
		pace = Pace.STOP
	elif at_end():
		_stop_at_end()


## 在盡頭接著走:支線回到主線(或另一條支線)時接過去往終點走,其他盡頭折返。
func go_on() -> void:
	var back_at_fork := heading < 0
	choosing = destination()
	going_to = ""
	var ways := options().filter(func(way: Dictionary) -> bool: return way["line"] != line)
	var main := ways.filter(func(way: Dictionary) -> bool: return way["line"] == RouteNetwork.MAIN)
	if line != RouteNetwork.MAIN and not main.is_empty():
		choose(main[0])
	elif line != RouteNetwork.MAIN and back_at_fork and not ways.is_empty():
		choose(ways[0])
	else:
		turn_around()


func _enter(step: Dictionary) -> void:
	var target := RouteNetwork.line_of(route.segments[step["index"]])
	if target != line or not plan.any(func(item: Dictionary) -> bool: return item["index"] == step["index"]):
		_follow(route.line_plan(target))
	for i in plan.size():
		if plan[i]["index"] == step["index"]:
			var same: bool = plan[i]["forward"] == step["forward"]
			heading = 1 if same else -1
			distance = _starts[i] + (0.0 if same else route.segment_length(step["index"]))


func _follow(journey_plan: Array) -> void:
	plan = journey_plan
	line = RouteNetwork.line_of(route.segments[plan[0]["index"]])
	_starts = PackedFloat64Array()
	total_length = 0.0
	for step: Dictionary in plan:
		_starts.append(total_length)
		total_length += route.segment_length(step["index"])
	_places = _find_places()


## 往前、往後各找一次,取較快的一邊。steps 的第一項是目前所在的路段。
func _path_to(place_id: String) -> Dictionary:
	var index := _step_index()
	var item: Dictionary = plan[index]
	var length := route.segment_length(item["index"])
	var best := {"distance": INF, "minutes": INF, "steps": []}
	for ahead: bool in [true, false]:
		var step := {"index": item["index"], "forward": item["forward"] == ahead}
		var part := absf(_starts[index] + (length if ahead else 0.0) - distance)
		var from := route.end_of(step)
		var rest := route.plan_between(from, place_id)
		if rest.is_empty() and from != place_id:
			continue
		var cost := route.measure(rest)
		cost["distance"] += part
		cost["minutes"] += route.minutes(step["index"], step["forward"]) * part / length
		if part > 0.01 or rest.is_empty():
			rest.push_front(step)
		if cost["minutes"] < best["minutes"]:
			best = cost
			best["steps"] = rest
	best["km"] = km_of(best["steps"])
	return best


## 由 from(沿線公尺)起接下來要走的路上的點,最多 reach 公尺;越遠越疏。
func ahead(from: float, reach: float) -> PackedVector3Array:
	var index := _step_index()
	var here: Dictionary = plan[index]
	var length := route.segment_length(here["index"])
	var local := clampf(from - _starts[index], 0.0, length)
	var steps := [{"index": here["index"], "forward": here["forward"] == (heading > 0)}]
	if not going_to.is_empty():
		steps.append_array(course)
	else:
		var next := index + heading
		while next >= 0 and next < plan.size():
			steps.append({"index": plan[next]["index"], "forward": plan[next]["forward"] == (heading > 0)})
			next += heading
	var points := PackedVector3Array()
	var gone := 0.0
	var at := local if here["forward"] else length - local
	for step: Dictionary in steps:
		length = route.segment_length(step["index"])
		if not points.is_empty():
			at = 0.0 if step["forward"] else length
		var left := length - at if step["forward"] else at
		while left > 0.01 and gone < reach:
			points.append(route.sample(step["index"], at)["position"])
			var stride := minf(clampf(gone * 0.03, 2.0, 15.0), left)
			at += stride if step["forward"] else -stride
			left -= stride
			gone += stride
		if gone >= reach:
			break
	if not points.is_empty() and gone < reach:
		points.append(route.sample(steps[-1]["index"], at)["position"])
	return points


func current() -> Dictionary:
	return sample(distance)


func sample(at: float) -> Dictionary:
	at = clampf(at, 0.0, total_length)
	var step := clampi(_starts.bsearch(at, false) - 1, 0, plan.size() - 1)
	var item: Dictionary = plan[step]
	var local := at - _starts[step]
	if not item["forward"]:
		local = route.segment_length(item["index"]) - local
	return route.sample(item["index"], local)


## 目前這條線上每個點的沿線距離:{place_id: 公尺}。環狀路線的起點記第一次經過處。
func place_distances() -> Dictionary:
	return _places


func _find_places() -> Dictionary:
	var result := {}
	for i in plan.size():
		var item: Dictionary = plan[i]
		var segment: Dictionary = route.segments[item["index"]]
		var from: String = segment["from" if item["forward"] else "to"]
		if not result.has(from):
			result[from] = _starts[i]
		if i == plan.size() - 1:
			var to: String = segment["to" if item["forward"] else "from"]
			if not result.has(to):
				result[to] = total_length
	for place: Dictionary in route.places:
		if not result.has(place["id"]) and RouteNetwork.line_of(place) == line:
			var found := _distance_of_km(place["km"])
			if found >= 0.0:
				result[place["id"]] = found
	return result


func _distance_of_km(km: float) -> float:
	for i in plan.size():
		var item: Dictionary = plan[i]
		var length := route.segment_length(item["index"])
		var low := 0.0
		var high := length
		if km < route.sample(item["index"], 0.0)["km"] or km > route.sample(item["index"], length)["km"]:
			continue
		for round in 30:
			var middle := (low + high) / 2.0
			if route.sample(item["index"], middle)["km"] < km:
				low = middle
			else:
				high = middle
		return _starts[i] + (low if item["forward"] else length - low)
	return -1.0


func _step_index() -> int:
	# 剛好在交界時,依前進方向取下一段。
	var index := _starts.bsearch(distance, heading < 0) - 1
	return clampi(index, 0, plan.size() - 1)


func _stop_at_end() -> void:
	var here := destination()
	pace = Pace.STOP
	going_to = ""
	arrived.emit(here)
