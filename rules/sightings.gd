class_name Sightings
extends RefCounted
## 沿途的風光:依里程、時段與天氣判斷現在看得到哪些。同一趟看過的不再出現。

## 時段(小時);起點大於終點代表跨過午夜。
const TIMES := {
	"day": {"name": "白天", "from": 6.0, "to": 17.5},
	"morning": {"name": "上午", "from": 6.0, "to": 11.0},
	"dusk": {"name": "傍晚", "from": 15.5, "to": 18.5},
	"evening": {"name": "傍晚到清晨", "from": 15.5, "to": 8.0},
	"night": {"name": "夜裡", "from": 19.0, "to": 4.5},
	"dawn": {"name": "清晨", "from": 4.0, "to": 7.0},
	"sunrise": {"name": "日出", "from": 5.0, "to": 7.0},
}
const KINDS := {"clear": Weather.Kind.CLEAR, "fog": Weather.Kind.FOG, "rain": Weather.Kind.RAIN, "gale": Weather.Kind.GALE}

## 依資料順序的所有風光。
var all: Array
## 這一趟觀察過的 id。
var seen: Array[String] = []

var _absent := {}


static func load_file(path: String) -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Array else []


## seed_value 決定這一趟遇得到哪些不一定會出現的動物。
func _init(sights: Array, seed_value: int) -> void:
	all = sights
	var random := RandomNumberGenerator.new()
	for sight: Dictionary in all:
		if sight.has("chance"):
			random.seed = hash("%d %s" % [seed_value, sight["id"]])
			_absent[sight["id"]] = random.randf() >= sight["chance"]


## 現在可以觀察的風光;還沒看過的才列出。
func near(line: String, km: float, clock: float, weather: int) -> Array:
	return all.filter(func(sight: Dictionary) -> bool:
		return sight["line"] == line and km >= sight["from"] - 0.001 and km <= sight["to"] + 0.001 \
				and sight["id"] not in seen and not _absent.get(sight["id"], false) \
				and _is_time(sight, clock) and _is_weather(sight, weather))


static func _is_time(sight: Dictionary, clock: float) -> bool:
	if not sight.has("time"):
		return true
	var hour := fmod(clock / 60.0, 24.0)
	var time: Dictionary = TIMES[sight["time"]]
	if time["from"] < time["to"]:
		return hour >= time["from"] and hour < time["to"]
	return hour >= time["from"] or hour < time["to"]


static func _is_weather(sight: Dictionary, weather: int) -> bool:
	return not sight.has("weather") or sight["weather"].any(func(id: String) -> bool: return KINDS[id] == weather)


## 還沒看過時的提示,例如「4.9K–5.5K 白天、晴」。
static func hint(sight: Dictionary) -> String:
	var parts := PackedStringArray()
	if sight.has("time"):
		parts.append(TIMES[sight["time"]]["name"])
	if sight.has("weather"):
		parts.append("或".join(sight["weather"].map(func(id: String) -> String: return Weather.NAMES[KINDS[id]])))
	return ("%.1fK–%.1fK  %s" % [sight["from"], sight["to"], "、".join(parts)]).strip_edges()
