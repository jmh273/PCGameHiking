class_name Expedition
extends RefCounted
## 一次完整行程:整合路線、狀態、天氣與裝備。狀態只在每個整分鐘更新,結果與步進大小無關。

signal rescued(reason: String)

const HUT := "paiyun"
const HUT_RANGE := 60.0
const HUT_OPENS := 14 * 60
const HUT_CLOSES := 4 * 60
const WAKE_UP := 5 * 60
const DAY := 1440

var journey: Journey
var state := HikerState.new()
var weather: Weather
var gear: Gear

var _hut_distance: float
var _next_tick: float


func _init(trip: Journey, sky: Weather, pack: Gear, seed_value: int) -> void:
	journey = trip
	weather = sky
	gear = pack
	var random := RandomNumberGenerator.new()
	random.seed = seed_value + 7919
	state.sensitivity = random.randf_range(0.5, 2.0)
	_hut_distance = journey.place_distances().get(HUT, -INF)
	_next_tick = floorf(journey.clock) + 1.0
	_update_slowdown(surroundings())


func is_over() -> bool:
	return not state.rescue.is_empty()


func advance(minutes: float) -> void:
	var until := journey.clock + minutes
	while not is_over():
		if _next_tick > until + 1e-6:
			journey.advance(maxf(0.0, until - journey.clock))
			return
		journey.advance(maxf(0.0, _next_tick - journey.clock))
		_tick()
		_next_tick += 1.0


func set_pace(pace: int) -> void:
	if pace != Journey.Pace.STOP and (state.exhausted or is_over() or journey.at_end()):
		pace = Journey.Pace.STOP
	journey.pace = pace as Journey.Pace


func wear(id: String, on: bool) -> void:
	gear.wear(id, on)


func current_weather() -> int:
	return weather.at(journey.clock)


func near_hut() -> bool:
	return absf(journey.distance - _hut_distance) <= HUT_RANGE


func hut_is_open() -> bool:
	var time := fmod(journey.clock, DAY)
	return time >= HUT_OPENS or time < HUT_CLOSES


func can_sleep() -> bool:
	return near_hut() and hut_is_open() and not is_over()


func sleep() -> void:
	if not can_sleep():
		return
	journey.pace = Journey.Pace.STOP
	var today := floorf(journey.clock / DAY)
	if fmod(journey.clock, DAY) >= WAKE_UP:
		today += 1.0
	journey.clock = today * DAY + WAKE_UP
	_next_tick = journey.clock + 1.0
	state.sleep(gear)
	weather.refresh_forecast(int(today))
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
		"wind": weather.wind(journey.clock, elevation, here["km"]),
		"rain": kind == Weather.Kind.RAIN,
		"fog": kind == Weather.Kind.FOG,
	}


func _tick() -> void:
	var around := surroundings()
	state.tick(around, gear)
	if state.exhausted:
		journey.pace = Journey.Pace.STOP
	_update_slowdown(around)
	if is_over():
		journey.pace = Journey.Pace.STOP
		rescued.emit(state.rescue)


func _update_slowdown(around: Dictionary) -> void:
	var factor := state.slowdown() * (1.0 + 0.02 * gear.weight())
	if around["rain"]:
		factor *= 1.1
	factor *= 1.0 + maxf(0.0, around["wind"] - 8.0) * 0.02
	if Weather.is_dark(journey.clock):
		factor *= 1.1 if gear.has("headlamp") else 1.8
	if gear.has("poles") and not around["climbing"]:
		factor *= 0.93
	journey.slowdown = factor
