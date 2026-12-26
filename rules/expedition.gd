class_name Expedition
extends RefCounted
## 一次完整行程:整合路線、狀態、天氣與裝備。狀態只在每個整分鐘更新,結果與步進大小無關。

## 抵達出口或必須待援。
signal finished

const HUT_RANGE := 60.0
const SUMMIT_RANGE := 60.0
## 岔路前後這麼多公尺內,都能選擇走支線。
const DETOUR_RANGE := 150.0
const HUT_OPENS := 14 * 60
const HUT_CLOSES := 4 * 60
const WAKE_UP := 5 * 60
## 摸黑出發看日出的起床時間;至少要能睡這麼多分鐘。
const WAKE_EARLY := 2 * 60 + 30
const SHORTEST_SLEEP := 180.0
const DAY := 1440
## 結算分數(設計值):回得來才算。
const HOME_SCORE := 40
const GOAL_SCORE := 30
const PEAK_SCORE := 10
## 健身模式中,天氣最多讓時間變成這麼多倍。
const FITNESS_SLOWEST := 1.15
## 不適合坐下休息的路段。
const NO_REST := ["slide", "cliff", "rope", "suspension", "bridge", "steel_bridge", "tunnel", "rock_shed", "chain"]

var journey: Journey
## 可以過夜的山莊。
## 可以過夜的山屋;有好幾間時為離目前位置最近的。
var hut: String:
	get:
		var at := journey.place_distances()
		var best := ""
		for place: Dictionary in journey.route.places_with("hut"):
			if best.is_empty() or absf(at.get(place["id"], INF) - journey.distance) < absf(at.get(best, INF) - journey.distance):
				best = place["id"]
		return best
var state := HikerState.new()
var weather: Weather
var gear: Gear
var log := TripLog.new()
## 依序登上的山。
var peaks: Array[String] = []
## 從哪個出口下山;空的代表還在山上。
var exit_id := ""
## 健身模式:不消耗狀態,不會結束,天氣只稍微減速。
var exploring := false
## 坐著休息,體力與元氣恢復較快。
var resting := false
## 坐在涼亭或山屋,沒有風雨。
var sheltered := false
var vitality := Vitality.new()
## 這次坐下後已經吃過東西。
var _eaten := false
## 這一趟已經讓元氣提升過的風光。
var _enjoyed: Array[String] = []

var _next_tick: float


func _init(trip: Journey, sky: Weather, pack: Gear, seed_value: int, explore := false) -> void:
	exploring = explore
	journey = trip
	journey.nonstop = explore
	weather = sky
	gear = pack
	var random := RandomNumberGenerator.new()
	random.seed = seed_value + 7919
	state.sensitivity = random.randf_range(0.5, 2.0)
	journey.reached.connect(_reached)
	journey.arrived.connect(_arrived)
	log.add(journey.clock, "%s出發" % journey.route.place(journey.route.start_of(journey.plan[0])).get("name", ""))
	_next_tick = floorf(journey.clock) + 1.0
	_update_slowdown(surroundings())


## 暫存用:重新建立同一趟行程需要的一切,只有基本型別。
func snapshot() -> Dictionary:
	return {"journey": journey.snapshot(), "state": state.snapshot(), "log": log.snapshot(), "peaks": Array(peaks),
			"next_tick": _next_tick, "hours": Array(weather.hours), "forecast": weather.forecast.duplicate(true),
			"vitality": vitality.snapshot(), "enjoyed": Array(_enjoyed), "counts": gear.counts.duplicate(), "worn": gear.worn.duplicate()}


## 接在建立之後呼叫,種子要和暫存時相同。
func restore(data: Dictionary) -> void:
	journey.restore(data["journey"])
	state.restore(data["state"])
	vitality.restore(data.get("vitality", {}))
	_enjoyed.assign(data.get("enjoyed", []))
	log.restore(data["log"])
	peaks.assign(data["peaks"])
	_next_tick = data["next_tick"]
	weather.hours.assign(data["hours"])
	weather.forecast = data["forecast"]
	gear.counts.merge(data["counts"], true)
	gear.worn.merge(data["worn"], true)
	_update_slowdown(surroundings())


func is_over() -> bool:
	return not state.rescue.is_empty() or not exit_id.is_empty()


func advance(minutes: float) -> void:
	var until := journey.clock + minutes
	while not is_over():
		if _next_tick > until + 1e-6:
			journey.advance(maxf(0.0, until - journey.clock))
			return
		journey.advance(maxf(0.0, _next_tick - journey.clock))
		if is_over():
			return
		_tick()
		_next_tick += 1.0


func set_pace(pace: int) -> void:
	if pace != Journey.Pace.STOP and journey.nonstop and journey.at_end():
		journey.go_on()
	if pace != Journey.Pace.STOP and (state.exhausted or is_over() or journey.at_end()):
		pace = Journey.Pace.STOP
	journey.pace = pace as Journey.Pace


## 能撤退到的出口:[{place, km, minutes}],快的在前。
func exits() -> Array:
	var result := []
	for place: Dictionary in journey.route.places_with("exit"):
		var cost := journey.cost_to(place["id"])
		if cost["minutes"] < INF:
			result.append({"place": place, "km": cost["km"], "minutes": cost["minutes"] * journey.slowdown})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["minutes"] < b["minutes"])
	return result


func retreat(place_id: String) -> void:
	if is_over():
		return
	if not _has_goal():
		log.add(journey.clock, "決定撤退")
	journey.go_to(place_id)


func choose(option: Dictionary) -> void:
	var target: Dictionary = journey.route.place(option["target"])
	if option["line"] != journey.line and target.get("peak", false):
		log.add(journey.clock, "轉往%s" % target["name"])
	journey.choose(option)


## 結局:{title, reason, score, parts:[[項目, 分數]]}。
func result() -> Dictionary:
	var home := not exit_id.is_empty()
	var parts := []
	if home:
		parts.append(["平安下山", HOME_SCORE])
	for id: String in peaks:
		var place := journey.route.place(id)
		parts.append([place["name"], (GOAL_SCORE if place.get("goal", false) else PEAK_SCORE) if home else 0])
	var score := 0
	for part: Array in parts:
		score += part[1]
	var title := "待援"
	if home:
		title = _success() if _has_goal() else "撤退"
	return {"title": title, "reason": state.rescue, "score": score, "parts": parts}


## 山頂禁止攀登的目標只到山腳,不說登頂。
func _success() -> String:
	var goal := journey.route.place(journey.route.first_with("goal"))
	return "抵達%s並下山" % goal["name"] if goal.get("foot", false) else "登頂並下山"


func _has_goal() -> bool:
	return peaks.any(func(id: String) -> bool: return journey.route.place(id).get("goal", false))


func _reached(place_id: String) -> void:
	var place := journey.route.place(place_id)
	if (place.get("goal", false) or place.get("peak", false)) and place_id not in peaks:
		peaks.append(place_id)
		vitality.add(Vitality.GOAL if place.get("goal", false) else Vitality.PEAK)
		log.add(journey.clock, ("抵達%s" if place.get("foot", false) else "登上%s") % place["name"])
	elif place.get("hut", false) and not log.entries.any(func(e: Dictionary) -> bool: return e["text"] == "抵達" + place["name"]):
		log.add(journey.clock, "抵達" + place["name"])


func _arrived(place_id: String) -> void:
	if not journey.route.place(place_id).get("exit", false) or is_over() or exploring:
		return
	exit_id = place_id
	log.flush(journey)
	log.add(journey.clock, "回到%s" % journey.route.place(place_id)["name"])
	finished.emit()


func wear(id: String, on: bool) -> void:
	gear.wear(id, on)


## 附近的涼亭(路線資料的建物);沒有時為空的。
func pavilion() -> Dictionary:
	var places := journey.place_distances()
	for building: Dictionary in journey.route.buildings:
		if building["kind"].begins_with("pavilion") and absf(places.get(building["at"], -INF) - journey.distance) <= HUT_RANGE:
			return building
	return {}


## 附近能坐下休息的地點:涼亭、山屋、景點與山頂,取最近的;沒有時為空的。
func rest_place() -> Dictionary:
	var building := pavilion()
	if not building.is_empty():
		return journey.route.place(building["at"])
	var places := journey.place_distances()
	var best := {}
	var closest := HUT_RANGE
	for id: String in places:
		var place := journey.route.place(id)
		var gap := absf(places[id] - journey.distance)
		if gap <= closest and can_rest_at(journey.route, place) and (exploring or not place.get("exit", false)):
			closest = gap
			best = place
	return best


## 起點、岔路,以及崩壁、橋與拉繩等路段不設座位。
static func can_rest_at(route: RouteNetwork, place: Dictionary) -> bool:
	if place["kind"] != "scene" or place.get("start", false):
		return false
	return not route.features.any(func(f: Dictionary) -> bool:
		return f["kind"] in NO_REST and f["line"] == RouteNetwork.line_of(place) and place["km"] >= f["from"] - 0.01 and place["km"] <= f["to"] + 0.01)


func sit_down() -> void:
	if not resting:
		var place := rest_place()
		resting = true
		sheltered = place.get("hut", false) or not pavilion().is_empty()
		_eaten = false
		log.add(journey.clock, "在%s休息" % place["name"])


func get_up() -> void:
	resting = false
	sheltered = false


## 坐下後可以吃一次;登山模式用掉一份行動糧。
func can_eat() -> bool:
	return resting and not _eaten and (exploring or gear.has("food"))


func eat() -> void:
	if not can_eat():
		return
	_eaten = true
	vitality.add(Vitality.MEAL)
	if not exploring:
		gear.change("food", -1)
		state.energy = minf(100.0, state.energy + HikerState.FOOD)


## 看到一處風光;同一處一趟只算一次。
func enjoy(id: String) -> void:
	if id not in _enjoyed:
		_enjoyed.append(id)
		vitality.add(Vitality.SIGHT)


## 岔路附近可以走的支線:[{place, km, minutes}]。
func detours() -> Array:
	var result := []
	var places := journey.place_distances()
	for branch: Dictionary in journey.route.branches:
		if not branch["open"] or branch["line"] == journey.line or absf(places.get(branch["at"], -INF) - journey.distance) > DETOUR_RANGE:
			continue
		var target := journey.route.end_of(journey.route.line_plan(branch["line"])[-1])
		if journey.going_to != target and target != branch["at"]:   # 山頂的岔路是下山的另一條路,不是支線
			var cost := journey.cost_to(target)
			result.append({"place": journey.route.place(target), "km": cost["km"], "minutes": cost["minutes"] * journey.slowdown})
	return result


## 由目前位置走到支線的終點,途中岔路不停下。
func detour(place_id: String) -> void:
	if is_over():
		return
	log.add(journey.clock, "轉往%s" % journey.route.place(place_id)["name"])
	journey.go_to(place_id)


func current_weather() -> int:
	return weather.at(journey.clock)


func near_hut() -> bool:
	return absf(journey.distance - journey.place_distances().get(hut, -INF)) <= HUT_RANGE


## 站在主峰或支線的山頂。
func at_summit() -> bool:
	var places := journey.place_distances()
	return places.keys().any(func(id: String) -> bool:
		var place := journey.route.place(id)
		return (place.get("goal", false) or place.get("peak", false)) and absf(places[id] - journey.distance) <= SUMMIT_RANGE)


func hut_is_open() -> bool:
	var time := fmod(journey.clock, DAY)
	return time >= HUT_OPENS or time < HUT_CLOSES


func can_sleep() -> bool:
	return near_hut() and hut_is_open() and not is_over()


## 下一次到某個時刻(當天的分鐘)的遊戲時間。
func _next(time: int) -> float:
	var today := floorf(journey.clock / DAY) * DAY
	return today + time + (float(DAY) if fmod(journey.clock, DAY) >= time else 0.0)


func can_wake_early() -> bool:
	return can_sleep() and _next(WAKE_EARLY) - journey.clock >= SHORTEST_SLEEP


func sleep(early := false) -> void:
	if not can_sleep() or early and not can_wake_early():
		return
	journey.pace = Journey.Pace.STOP
	log.flush(journey)
	log.add(journey.clock, "在%s過夜" % journey.route.place(hut)["name"])
	journey.clock = _next(WAKE_EARLY if early else WAKE_UP)
	_next_tick = journey.clock + 1.0
	if not exploring:
		state.sleep(gear)
	vitality.sleep()
	weather.refresh_forecast(int(journey.clock / DAY))
	_update_slowdown(surroundings())


func surroundings() -> Dictionary:
	var here := journey.current()
	var ahead: float = journey.sample(journey.distance + journey.heading * 20.0)["position"].y
	var elevation: float = here["position"].y
	var kind := current_weather()
	return {
		"pace": journey.pace,
		"climbing": ahead >= elevation,
		"elevation": elevation,
		"temperature": weather.temperature(journey.clock, elevation),
		"wind": 0.0 if sheltered else weather.wind(journey.clock, elevation),
		"rain": kind == Weather.Kind.RAIN and not sheltered,
		"resting": resting,
		"fog": kind == Weather.Kind.FOG,
		"roped": journey.route.roped(journey.line, here["km"]),
	}


func _tick() -> void:
	var around := surroundings()
	vitality.tick(around, gear.worn["raincoat"])
	if exploring:   # 元氣只供參考,不減速也不待援
		_update_slowdown(around)
		return
	var food: int = gear.counts["food"]
	state.tick(around, gear)
	if gear.counts["food"] < food:
		vitality.add(Vitality.SNACK)
	if vitality.spent() and state.rescue.is_empty():
		state.rescue = "元氣耗盡"
	if state.exhausted:
		journey.pace = Journey.Pace.STOP
	_update_slowdown(around)
	if is_over():
		journey.pace = Journey.Pace.STOP
		log.flush(journey)
		log.add(journey.clock, "%s,待援" % state.rescue)
		finished.emit()
	else:
		log.watch(journey.clock, journey, current_weather(), _dangers())


func _dangers() -> Dictionary:
	var result := state.dangers()
	if vitality.value < Vitality.LOW:
		result["vitality"] = "元氣不足"
	return result


func _update_slowdown(around: Dictionary) -> void:
	if exploring:
		var push: float = 1.0 + maxf(0.0, around["wind"] - 8.0) * 0.02
		journey.slowdown = minf(FITNESS_SLOWEST, push * (1.1 if around["rain"] else 1.0))
		return
	var factor := state.slowdown() * vitality.slowdown() * (1.0 + 0.02 * gear.weight())
	if around["rain"]:
		factor *= 1.35 if around["roped"] else 1.1   # 岩面濕滑
	factor *= 1.0 + maxf(0.0, around["wind"] - 8.0) * 0.02
	if Weather.is_dark(journey.clock):
		factor *= 1.1 if gear.has("headlamp") else 1.8
	if gear.has("poles") and not around["climbing"] and not around["roped"]:
		factor *= 0.93
	journey.slowdown = factor
