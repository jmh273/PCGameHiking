class_name TripSetup
extends RefCounted
## 行前準備的結果,交給步道場景使用。

const DEFAULT := {"raincoat": 1, "jacket": 1, "headlamp": 1, "water": 2, "food": 2}

static var seed_value := 0
static var gear: Gear
static var weather: Weather


## 每次行前準備重新抽天氣;裝備沿用上次的選擇。
static func renew(new_seed: int) -> void:
	seed_value = new_seed
	weather = Weather.new(new_seed)
	var chosen: Dictionary = _last if not _last.is_empty() else DEFAULT
	gear = Gear.load_file()
	if gear:
		for id: String in chosen:
			for i in chosen[id]:
				gear.change(id, 1)


static var _last := {}


static func remember() -> void:
	_last = gear.counts.duplicate()
