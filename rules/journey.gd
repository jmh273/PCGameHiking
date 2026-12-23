class_name Journey
extends RefCounted
## 一次行程:沿規劃好的路段移動,並推進遊戲時間。以遊戲分鐘推進,不依賴畫面。

signal arrived(place_id: String)

enum Pace { STOP, SLOW, NORMAL, FAST }

## 相對於路段時間的倍率(設計值)。
const PACE_FACTOR := {Pace.SLOW: 1.35, Pace.NORMAL: 1.0, Pace.FAST: 0.8}

var route: RouteNetwork
var plan: Array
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

var _starts := PackedFloat32Array()


func _init(network: RouteNetwork, journey_plan: Array, start_clock := 480.0) -> void:
	route = network
	plan = journey_plan
	clock = start_clock
	for step: Dictionary in plan:
		_starts.append(total_length)
		total_length += route.segment_length(step["index"])


func turn_around() -> void:
	heading = -heading


func at_end() -> bool:
	return distance >= total_length if heading > 0 else distance <= 0.0


func advance(minutes: float) -> void:
	var left := minutes
	while left > 0.0 and pace != Pace.STOP:
		if at_end():
			_stop_at_end()
			break
		var step := _step_index()
		var item: Dictionary = plan[step]
		var length := route.segment_length(item["index"])
		var forward: bool = item["forward"] == (heading > 0)
		var speed: float = length / (route.minutes(item["index"], forward) * PACE_FACTOR[pace] * slowdown)
		var edge := _starts[step] + (length if heading > 0 else 0.0)
		var needed := absf(edge - distance) / speed
		if needed > left:
			distance += heading * speed * left
			clock += left
			return
		distance = edge if step < plan.size() - 1 or heading < 0 else total_length
		clock += needed
		left -= needed
		if at_end():
			_stop_at_end()
	clock += left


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


## 行程上每個點的沿線距離:{place_id: 公尺}。環狀路線的起點記第一次經過處。
func place_distances() -> Dictionary:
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
		if not result.has(place["id"]):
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
	pace = Pace.STOP
	var item: Dictionary = plan[-1 if heading > 0 else 0]
	var toward: bool = item["forward"] == (heading > 0)
	arrived.emit(route.segments[item["index"]]["to" if toward else "from"])
