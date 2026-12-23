class_name Weather
extends RefCounted
## 由種子決定的逐時天氣與預報。時間為第一天午夜起算的分鐘。

enum Kind { CLEAR, FOG, RAIN, GALE }

const NAMES := {Kind.CLEAR: "晴", Kind.FOG: "霧", Kind.RAIN: "雨", Kind.GALE: "強風"}
const HOURS := 96
const DAYS := 2
## 各時段出現晴、霧、雨、強風的權重。
const MORNING := [68.0, 14.0, 8.0, 10.0]
const AFTERNOON := [34.0, 30.0, 24.0, 12.0]
const NIGHT := [60.0, 15.0, 10.0, 15.0]
const BAD_DAY := 0.45
const KEEP := 0.75
const ACCURACY := [0.8, 0.65]
const WIND := {Kind.CLEAR: 3.0, Kind.FOG: 2.0, Kind.RAIN: 6.0, Kind.GALE: 15.0}
const COOLING := {Kind.CLEAR: 0.0, Kind.FOG: 1.0, Kind.RAIN: 3.0, Kind.GALE: 2.0}
## 主南岔路的海拔,以上是裸露稜線。
const RIDGE := 3559.0

var hours: Array[int] = []
## 每天一個 [上午, 下午]。
var forecast: Array = []

var _random := RandomNumberGenerator.new()


func _init(seed_value: int) -> void:
	_random.seed = seed_value
	var bad := false
	var kind := Kind.CLEAR
	for hour in HOURS:
		if hour % 24 == 0:
			bad = _random.randf() < BAD_DAY
		if hour == 0 or _random.randf() > KEEP:
			var weights: Array = _period(hour % 24).duplicate()
			if bad:
				weights[Kind.RAIN] *= 3.0
				weights[Kind.GALE] *= 3.0
			kind = _random.rand_weighted(PackedFloat32Array(weights)) as Kind
		hours.append(kind)
	for day in DAYS:
		forecast.append([_predict(day, 0, ACCURACY[day]), _predict(day, 1, ACCURACY[day])])


static func _period(hour: int) -> Array:
	if hour < 6 or hour >= 20:
		return NIGHT
	return MORNING if hour < 12 else AFTERNOON


func at(clock: float) -> int:
	return hours[clampi(int(clock / 60.0), 0, HOURS - 1)]


## 某天上午(6–12 時)或下午(12–18 時)最常出現的天氣。
func actual(day: int, half: int) -> int:
	var tally := [0, 0, 0, 0]
	for hour in range(6 + half * 6, 12 + half * 6):
		tally[hours[day * 24 + hour]] += 1
	return tally.find(tally.max())


func _predict(day: int, half: int, accuracy: float) -> int:
	var truth := actual(day, half)
	if _random.randf() < accuracy:
		return truth
	return (truth + _random.randi_range(1, 3)) % 4


## 在山莊取得的當天新預報。
func refresh_forecast(day: int) -> void:
	if day < DAYS:
		forecast[day] = [_predict(day, 0, ACCURACY[0]), _predict(day, 1, ACCURACY[0])]


func temperature(clock: float, elevation: float) -> float:
	var hour := fmod(clock / 60.0, 24.0)
	return 9.0 + 5.0 * cos((hour - 13.0) / 24.0 * TAU) - (elevation - 2600.0) * 0.006 - COOLING[at(clock)]


func wind(clock: float, elevation: float) -> float:
	var height := 1.0 + maxf(0.0, elevation - 2600.0) * 0.0003
	return WIND[at(clock)] * height * (1.5 if elevation > RIDGE else 1.0)


static func is_dark(clock: float) -> bool:
	var hour := fmod(clock / 60.0, 24.0)
	return hour < 5.0 or hour >= 18.0
