class_name Strategies
extends RefCounted
## 批次模擬用的固定策略。每套策略只使用玩家看得到的資訊,步調與玩家相同。

const ALL := {
	"輕裝快攻": {"gear": {"raincoat": 1, "jacket": 1, "headlamp": 1, "poles": 1, "water": 1, "food": 1, "altitude_medicine": 1}, "sleep": false},
	"單日穩走": {"gear": {"raincoat": 1, "jacket": 1, "headlamp": 1, "poles": 1, "water": 2, "food": 2, "altitude_medicine": 1}, "sleep": false},
	"過夜保守": {"gear": {"raincoat": 1, "jacket": 1, "hat_gloves": 1, "dry_clothes": 1, "headlamp": 1, "sleeping_bag": 1, "water": 2, "food": 2,
			"altitude_medicine": 1, "blanket": 1}, "sleep": true, "turn_back": true},
	"過夜硬上": {"gear": {"raincoat": 1, "jacket": 1, "poles": 1, "headlamp": 1, "water": 2, "food": 2}, "sleep": true},
	"重裝過夜": {"gear": {"raincoat": 1, "jacket": 1, "hat_gloves": 1, "stove": 1, "sleeping_bag": 1, "headlamp": 1, "water": 2, "food": 3,
			"altitude_medicine": 1}, "sleep": true, "turn_back": true},
	"加走西峰": {"gear": {"raincoat": 1, "jacket": 1, "hat_gloves": 1, "poles": 1, "headlamp": 1, "sleeping_bag": 1, "water": 2, "food": 3,
			"altitude_medicine": 1}, "sleep": true, "turn_back": true, "peaks": ["west_peak"]},
	"四峰全走": {"gear": {"raincoat": 1, "jacket": 1, "hat_gloves": 1, "poles": 1, "headlamp": 1, "sleeping_bag": 1, "water": 2, "food": 3,
			"altitude_medicine": 1}, "sleep": true, "turn_back": true, "peaks": ["front_peak", "west_peak", "north_peak"]},
	"主北兩峰": {"gear": {"raincoat": 1, "jacket": 1, "hat_gloves": 1, "poles": 1, "headlamp": 1, "sleeping_bag": 1, "water": 2, "food": 3,
			"altitude_medicine": 1}, "sleep": true, "turn_back": true, "peaks": ["north_peak"]},
	"只走前峰": {"gear": {"raincoat": 1, "jacket": 1, "poles": 1, "water": 1, "food": 1}, "sleep": false,
			"peaks": ["front_peak"], "skip_goal": true},
	"不帶雨具": {"gear": {"jacket": 1, "headlamp": 1, "poles": 1, "water": 2, "food": 2}, "sleep": true},
}
const TIMEOUT := 90 * 60.0   ## 天氣只排到 96 小時
## 下山途中經過山莊時,離出口還有這麼多分鐘以上就再住一晚。
const FAR_FROM_HOME := 420.0


static func run_all(count: int, mountain := Mountains.DEFAULT) -> Dictionary:
	var route := Mountains.route(mountain)
	var results := {}
	for name: String in ALL:
		results[name] = []
		for seed_value in count:
			results[name].append(run(route, ALL[name], seed_value))
	return results


static func run(route: RouteNetwork, strategy: Dictionary, seed_value: int) -> Dictionary:
	var gear := Gear.load_file()
	for id: String in strategy["gear"]:
		for i in strategy["gear"][id]:
			gear.change(id, 1)
	var trip := Expedition.new(Journey.new(route, route.line_plan(RouteNetwork.MAIN)), Weather.new(seed_value), gear, seed_value)
	var journey := trip.journey
	var state := trip.state
	var begin := journey.clock
	var slept := false
	var slept_again := false
	var resting := false
	var sitting := false
	var goal := route.first_with("goal")
	while journey.clock - begin < TIMEOUT and not trip.is_over():
		var kind := trip.current_weather()
		var going_up := journey.going_to.is_empty() and not trip.peaks.has(goal)
		if not journey.choosing.is_empty():
			trip.choose(_pick(trip, strategy))
		elif journey.at_end() and journey.distance > 0.0:
			journey.turn_around()
		if journey.going_to.is_empty() and strategy.get("turn_back", false) and _should_retreat(trip):
			trip.retreat(route.first_with("exit"))
		var again: bool = not going_up and not slept_again and trip.near_hut() and journey.cost_to(route.first_with("exit"))["minutes"] > FAR_FROM_HOME
		if strategy["sleep"] and (not slept and going_up and trip.near_hut() or again):
			if trip.can_sleep():
				trip.sleep()
				slept = true
				slept_again = again
			else:
				trip.wear("raincoat", kind == Weather.Kind.RAIN or kind == Weather.Kind.GALE)
				trip.wear("jacket", true)
				trip.set_pace(Journey.Pace.STOP)
				trip.advance(5.0)
				continue
		if state.stamina < 12.0:
			resting = true
		elif state.stamina > 30.0 or state.temperature < 35.5:
			resting = false
		# 元氣低時在休息點坐到恢復。
		sitting = not trip.rest_place().is_empty() and trip.vitality.value < (60.0 if sitting else 30.0) and journey.choosing.is_empty() and state.temperature > 35.5
		if sitting:
			trip.sit_down()
			trip.eat()
		else:
			trip.get_up()
		var windy := kind == Weather.Kind.RAIN or kind == Weather.Kind.GALE
		trip.wear("raincoat", windy)
		trip.wear("jacket", resting or sitting or state.temperature < 36.6)
		trip.set_pace(Journey.Pace.STOP if resting or sitting else Journey.PLAYER_PACE)
		trip.advance(5.0)
	var outcome := "timeout"
	if trip.is_over():
		outcome = state.rescue if not state.rescue.is_empty() else ("summit" if trip.peaks.has(goal) else "retreat")
	return {"outcome": outcome, "hours": (journey.clock - begin) / 60.0, "score": trip.result()["score"]}


## 岔路上先走想去且還沒去的支線,再往目標,最後下山。
static func _pick(trip: Expedition, strategy: Dictionary) -> Dictionary:
	var options := trip.journey.options()
	for option: Dictionary in options:
		if option["target"] in strategy.get("peaks", []) and option["target"] not in trip.peaks:
			return option
	var route := trip.journey.route
	var goal := route.first_with("goal")
	var next := route.first_with("exit") if trip.peaks.has(goal) or strategy.get("skip_goal", false) else goal
	for option: Dictionary in options:
		if option["target"] == next:
			return option
	# 在支線山頂的岔路,先沿原路線回去。
	return options.filter(func(o: Dictionary) -> bool: return o["line"] == trip.journey.line)[0]


static func _should_retreat(trip: Expedition) -> bool:
	return trip.state.temperature < 35.5 or trip.state.sickness > 70.0


## 每個種子中,分數最高的策略得一勝;同分比時間。
static func wins(results: Dictionary) -> Dictionary:
	var tally := {}
	var count: int = results.values()[0].size()
	for i in count:
		var best := ""
		var best_score := -INF
		for name: String in results:
			var one: Dictionary = results[name][i]
			var score: float = one["score"] * 1000.0 - one["hours"]
			if score > best_score:
				best_score = score
				best = name
		tally[best] = tally.get(best, 0) + 1
	return tally
