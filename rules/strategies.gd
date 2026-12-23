class_name Strategies
extends RefCounted
## 批次模擬用的固定策略。每套策略只使用玩家看得到的資訊。

const ALL := {
	"輕裝快攻": {"gear": {"raincoat": 1, "jacket": 1, "headlamp": 1, "poles": 1, "water": 1, "food": 1, "altitude_medicine": 1}, "pace": Journey.Pace.FAST, "sleep": false},
	"單日穩走": {"gear": {"raincoat": 1, "jacket": 1, "headlamp": 1, "poles": 1, "water": 2, "food": 2, "altitude_medicine": 1},
			"pace": Journey.Pace.NORMAL, "sleep": false},
	"過夜保守": {"gear": {"raincoat": 1, "jacket": 1, "hat_gloves": 1, "dry_clothes": 1, "headlamp": 1, "sleeping_bag": 1, "water": 2, "food": 2,
			"altitude_medicine": 1, "blanket": 1}, "pace": Journey.Pace.NORMAL, "sleep": true, "turn_back": true},
	"過夜硬上": {"gear": {"raincoat": 1, "jacket": 1, "poles": 1, "headlamp": 1, "water": 2, "food": 2}, "pace": Journey.Pace.NORMAL, "sleep": true},
	"慢走重裝": {"gear": {"raincoat": 1, "jacket": 1, "hat_gloves": 1, "stove": 1, "sleeping_bag": 1, "headlamp": 1, "water": 2, "food": 3,
			"altitude_medicine": 1}, "pace": Journey.Pace.SLOW, "sleep": true, "turn_back": true},
	"不帶雨具": {"gear": {"jacket": 1, "headlamp": 1, "poles": 1, "water": 2, "food": 2}, "pace": Journey.Pace.NORMAL, "sleep": true},
}
const TIMEOUT := 3 * 1440.0


static func run_all(count: int) -> Dictionary:
	var route := RouteNetwork.load_file("res://data/yushan/route.json")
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
	var trip := Expedition.new(Journey.new(route, route.plan_between("trailhead", "summit")), Weather.new(seed_value), gear, seed_value)
	var journey := trip.journey
	var state := trip.state
	var begin := journey.clock
	var slept := false
	var reached := false
	var resting := false
	while journey.clock - begin < TIMEOUT and not trip.is_over():
		var kind := trip.current_weather()
		var going_up := journey.heading > 0
		if going_up and journey.at_end():
			reached = true
			journey.turn_around()
		elif going_up and strategy.get("turn_back", false) and _should_retreat(trip):
			journey.turn_around()
		elif not going_up and journey.at_end():
			break
		if strategy["sleep"] and not slept and going_up and trip.near_hut():
			if trip.can_sleep():
				trip.sleep()
				slept = true
			else:
				trip.set_pace(Journey.Pace.STOP)
				trip.advance(5.0)
				continue
		if state.stamina < 12.0:
			resting = true
		elif state.stamina > 30.0 or state.temperature < 35.5:
			resting = false
		var windy := kind == Weather.Kind.RAIN or kind == Weather.Kind.GALE
		trip.wear("raincoat", windy)
		trip.wear("jacket", resting or state.temperature < 36.6)
		trip.set_pace(Journey.Pace.STOP if resting else strategy["pace"])
		trip.advance(5.0)
	var outcome := state.rescue
	if outcome.is_empty():
		outcome = "timeout" if journey.clock - begin >= TIMEOUT else ("summit" if reached else "retreat")
	return {"outcome": outcome, "hours": (journey.clock - begin) / 60.0}


static func _should_retreat(trip: Expedition) -> bool:
	return trip.state.temperature < 35.5 or trip.state.sickness > 70.0


## 每個種子中,結果最好的策略各得一勝:登頂平安 > 平安撤退 > 待援;同級比時間。
static func wins(results: Dictionary) -> Dictionary:
	var tally := {}
	var count: int = results.values()[0].size()
	for i in count:
		var best := ""
		var best_score := -INF
		for name: String in results:
			var one: Dictionary = results[name][i]
			var score: float = {"summit": 2000.0, "retreat": 1000.0}.get(one["outcome"], 0.0) - one["hours"]
			if score > best_score:
				best_score = score
				best = name
		tally[best] = tally.get(best, 0) + 1
	return tally
