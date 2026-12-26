class_name Tour
extends RefCounted
## 路線導覽的腳本:挑出最重要的風光,排好每一景的位置、時刻、天氣、鏡頭與秒數。
## 隨附路線的編排在 data/tours.json;沒有編排的路線自動挑選。

const FILE := "res://data/tours.json"
## 整段導覽的秒數上限(3 分鐘),留一點給最後的換場。
const LIMIT := 175.0
const SCENE := 11.0
const FLIGHT := 30.0
## 自動挑選時,飛行以外的景數。
const AUTO := 12
## 每一景往前走幾公尺。
const WALK := 14.0
const VIEWS := ["high", "follow", "pov"]
const FLY := "flight"
## 鏡頭的俯角(度),負的為仰角。飛行時是比平常再往下看多少。
const PITCH := {"high": 26.0, "follow": 16.0, "pov": 3.0, "flight": 9.0}
## 各時段的時刻(分鐘);沒有指定時段時為上午 10 點。
const CLOCKS := {"day": 600.0, "morning": 480.0, "dusk": 1035.0, "evening": 1005.0, "night": 1230.0, "dawn": 350.0, "sunrise": 365.0}
## 鏡頭在一景當中由左到右轉過的角度(度);看向特定目標時只微微移動。
const SWEEP := {"high": Vector2(-50, 10), "follow": Vector2(-35, 25), "pov": Vector2(-25, 25), "flight": Vector2.ZERO}
const DRIFT := Vector2(-6, 6)


static func load_picks(id: String) -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return data.get(id, []) if data is Dictionary else []


## 各景:{id, name, text, line, from, to, clock, weather, view, yaw, target, seconds}。
## yaw 為相對於行進方向(有 target 時為相對於目標)的起訖角度(度);target 為要看的位置,沒有時為 null。
## 編排的每一項:sight、view,以及可省略的 km、look(地點 id 或 [x, z])、bearing(方位角,北 0 東 90)、yaw、pitch。
static func scenes(route: RouteNetwork, sights: Array, picks: Array) -> Array:
	var by_id := {}
	for sight: Dictionary in sights:
		by_id[sight["id"]] = sight
	var chosen := picks.filter(func(pick: Dictionary) -> bool: return by_id.has(pick["sight"]))
	if chosen.is_empty():
		var found := _auto(route, sights)
		by_id = found["sights"]
		chosen = found["picks"]
	var trails := {}
	for info: Dictionary in route.lines:
		trails[info["id"]] = Journey.new(route, route.line_plan(info["id"]))
	var flights := chosen.filter(func(pick: Dictionary) -> bool: return pick["view"] == FLY).size()
	var walks := chosen.size() - flights
	var seconds := minf(SCENE, (LIMIT - flights * FLIGHT) / maxi(walks, 1))
	return chosen.map(func(pick: Dictionary) -> Dictionary: return _scene(route, trails, by_id[pick["sight"]], pick, seconds))


static func _scene(route: RouteNetwork, trails: Dictionary, sight: Dictionary, pick: Dictionary, seconds: float) -> Dictionary:
	var trail: Journey = trails[sight["line"]]
	var view: String = pick["view"]
	var flying := view == FLY
	var km: float = pick.get("km", sight["to"] if flying else (sight["from"] + sight["to"]) / 2.0)
	var at := trail._distance_of_km(km)
	var from := at if flying else clampf(at, 0.0, maxf(0.0, trail.total_length - WALK))
	var target: Variant = null
	if pick.get("look") is Array:
		target = Vector3(pick["look"][0], trail.sample(at)["position"].y, pick["look"][1])
	elif pick.has("bearing"):
		var angle := deg_to_rad(pick["bearing"])
		target = trail.sample(at)["position"] + Vector3(sin(angle), 0, -cos(angle)) * 1e5
	elif pick.has("look"):
		var place := route.place(pick["look"])
		var other: Journey = trails[RouteNetwork.line_of(place)]
		target = other.sample(other.place_distances()[place["id"]])["position"]
	var yaw: Vector2 = DRIFT if target != null else SWEEP[view]
	if pick.has("yaw"):
		yaw = Vector2(pick["yaw"][0], pick["yaw"][1])
	var weathers: Array = sight.get("weather", ["clear"])
	return {
		"id": sight["id"], "name": sight["name"], "text": sight["text"], "line": sight["line"],
		"from": from, "to": at if flying else minf(trail.total_length, from + WALK),
		"clock": CLOCKS[sight.get("time", "day")], "weather": Sightings.KINDS["clear" if "clear" in weathers else weathers[0]],
		"view": view, "yaw": yaw, "pitch": pick.get("pitch", PITCH[view]), "target": target, "seconds": FLIGHT if flying else seconds,
	}


## 自動挑選:沿路平均取,輪流換視角,最後在主要目標放空拍機。動物與不一定出現的不挑,場景裡看不到。
static func _auto(route: RouteNetwork, sights: Array) -> Dictionary:
	var pool := sights.filter(func(s: Dictionary) -> bool: return s.get("kind", "") != "動物" and not s.has("chance"))
	var goal := route.place(route.first_with("goal"))
	var last := {}
	for sight: Dictionary in pool:
		if not goal.is_empty() and sight["line"] == RouteNetwork.line_of(goal) \
				and goal["km"] >= sight["from"] - 0.05 and goal["km"] <= sight["to"] + 0.05:
			last = sight
	if last.is_empty():
		last = _of_place(goal if not goal.is_empty() else route.places[-1])
	pool.erase(last)
	if pool.size() < VIEWS.size():   # 風光太少時用地點補
		pool.append_array(route.places.filter(func(p: Dictionary) -> bool: return p != goal).map(_of_place))
	var picks := []
	var count := clampi(pool.size(), VIEWS.size(), AUTO)
	var by_id := {last["id"]: last}
	for i in count:
		var sight: Dictionary = pool[int(float(i) * pool.size() / count)] if not pool.is_empty() else last
		by_id[sight["id"]] = sight
		picks.append({"sight": sight["id"], "view": VIEWS[i % VIEWS.size()]})
	picks.append({"sight": last["id"], "view": FLY})
	return {"sights": by_id, "picks": picks}


static func _of_place(place: Dictionary) -> Dictionary:
	return {"id": "place:" + place["id"], "name": place["name"], "text": "", "line": RouteNetwork.line_of(place),
			"from": place["km"], "to": place["km"]}
