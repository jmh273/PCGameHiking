class_name TripLog
extends RefCounted
## 行程紀錄:主要事件,以及遇到危險時玩家怎麼決定。

## 危險出現後,等這麼多分鐘再看玩家的反應。
const REACTION := 10.0
const WEATHER := {Weather.Kind.FOG: "起霧", Weather.Kind.RAIN: "下雨", Weather.Kind.GALE: "強風"}

## 依時間排列的 {clock, text, risky};risky 是遇到危險仍繼續前進。
var entries: Array[Dictionary] = []

var _waiting: Array[Dictionary] = []
var _weather := Weather.Kind.CLEAR
var _dark := false
var _dangers := {}


func add(clock: float, text: String, risky := false) -> void:
	entries.append({"clock": clock, "text": text, "risky": risky})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["clock"] < b["clock"])


## 每個整分鐘呼叫一次。
func watch(clock: float, journey: Journey, weather: int, dangers: Dictionary) -> void:
	for item: Dictionary in _waiting.duplicate():
		if clock - item["clock"] >= REACTION:
			_settle(item, journey)
	var advancing := journey.is_advancing()
	if weather != _weather and WEATHER.has(weather) and advancing:
		_wait(clock, WEATHER[weather])
	_weather = weather as Weather.Kind
	var dark := Weather.is_dark(clock)
	if dark and not _dark and advancing:
		_wait(clock, "天黑")
	_dark = dark
	for id: String in dangers:
		if not _dangers.has(id):
			_wait(clock, dangers[id].get_slice(",", 0))
	_dangers = dangers


## 行程結束或過夜前,把還在等反應的事件記下來。
func flush(journey: Journey) -> void:
	for item: Dictionary in _waiting.duplicate():
		_settle(item, journey)


func snapshot() -> Dictionary:
	return {"entries": entries, "waiting": _waiting, "weather": _weather, "dark": _dark, "dangers": _dangers}.duplicate(true)


func restore(data: Dictionary) -> void:
	entries.assign(data["entries"])
	_waiting.assign(data["waiting"])
	_weather = data["weather"]
	_dark = data["dark"]
	_dangers = data["dangers"]


func _wait(clock: float, text: String) -> void:
	_waiting.append({"clock": clock, "text": text})


func _settle(item: Dictionary, journey: Journey) -> void:
	_waiting.erase(item)
	var risky := false
	var answer := "停下"
	if journey.pace != Journey.Pace.STOP:
		risky = journey.is_advancing()
		answer = "仍繼續上攻" if risky else "往回走"
	add(item["clock"], "%s,%s" % [item["text"], answer], risky)
