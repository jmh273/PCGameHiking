class_name TrailCut
extends RefCounted
## 把里程用的真實距離換成畫面上的位置:畫面走 1 公尺等於 RATIO 公尺。
## 定點(地標、岔路、里程樁、工程設施)的位置不變;相鄰定點之間只走兩端,中間略過。

const RATIO := 10.0
## 現實 1 秒等於遊戲 20 秒。
const TIME_SCALE := 20.0
## 路段的公尺/分鐘 × SCREEN_PACE = 畫面上每秒幾公尺。
const SCREEN_PACE := TIME_SCALE / 60.0 / RATIO
const STAKE_KM := 0.5
## 工程設施離其他定點太近時不另設定點,免得頻繁略過。
const FEATURE_GAP := 150.0

var _stops := PackedFloat64Array()
var _cuts := PackedFloat64Array()


func _init(trail: Journey) -> void:
	var stops := [0.0, trail.total_length]
	stops.append_array(trail.place_distances().values())
	for i in range(1, int(trail.sample(trail.total_length)["km"] / STAKE_KM) + 1):
		stops.append(trail._distance_of_km(i * STAKE_KM))
	for feature: Dictionary in trail.route.features:
		if feature["line"] == trail.line:
			var at := trail._distance_of_km(feature["from"])
			if stops.all(func(s: float) -> bool: return absf(s - at) > FEATURE_GAP):
				stops.append(at)
	stops.sort()
	for stop: float in stops:
		if stop >= 0.0 and (_stops.is_empty() or stop - _stops[-1] > 0.5):
			_stops.append(stop)
	for i in _stops.size() - 1:
		_cuts.append((_stops[i] + _stops[i + 1]) / 2.0)


## 畫面上的沿線位置(公尺)。
func shown(distance: float) -> float:
	var stop := _stops[piece(distance)]
	return stop + (distance - stop) / RATIO


## 目前屬於第幾個定點;改變時就是略過了一段。
func piece(distance: float) -> int:
	return _cuts.bsearch(distance)


## 離前方下一個略過處還要走幾公尺(畫面上的距離),沒有時為無限大。
func to_cut(distance: float, heading := 1) -> float:
	var next := piece(distance) - (0 if heading > 0 else 1)
	return absf(_cuts[next] - distance) / RATIO if next >= 0 and next < _cuts.size() else INF
