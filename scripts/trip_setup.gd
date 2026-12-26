class_name TripSetup
extends RefCounted
## 行前準備的結果,交給步道場景使用。

const DEFAULT := {"raincoat": 1, "jacket": 1, "headlamp": 1, "water": 2, "food": 2}

## 選的路線,跨次啟動保留;沒有任何路線時為空字串。
static var mountain: String:
	get:
		if _mountain.is_empty():
			_mountain = Preferences.read("mountain", Mountains.DEFAULT)
		if not Mountains.has(_mountain):
			_mountain = Mountains.fallback()
		return _mountain
	set(value):
		_mountain = value
		Preferences.write("mountain", value)
static var seed_value := 0
static var gear: Gear
static var weather: Weather
## 健身模式的起點 {line, distance};登山模式時為空的。
static var start := {}
## 路線導覽:選路線頁與步道場景都看這個。回到主選單時關掉。
static var touring := false
## 接續的暫存;從頭開始時為空的。
static var saved := {}


## 每次行前準備重新抽天氣;裝備沿用上次的選擇。
static func renew(new_seed: int) -> void:
	seed_value = new_seed
	start = {}
	saved = {}
	weather = Weather.new(new_seed)
	var chosen: Dictionary = _last if not _last.is_empty() else DEFAULT
	gear = Gear.load_file()
	if gear:
		for id: String in chosen:
			for i in chosen[id]:
				gear.change(id, 1)


## 登山模式:接續暫存的行程。
static func resume(data: Dictionary) -> void:
	renew(data["seed"])
	saved = data


## 健身模式:從指定的位置出發;fair 為一直晴天。頭燈一律有帶,夜裡才看得到路。
static func explore(line: String, distance: float, fair := false) -> void:
	renew(randi())
	if fair:
		weather.hours.fill(Weather.Kind.CLEAR)
	if gear:
		gear.counts["headlamp"] = 1
	start = {"line": line, "distance": distance}


static var _last := {}
static var _mountain := ""


static func remember() -> void:
	_last = gear.counts.duplicate()
