class_name TrailCut
extends RefCounted
## 把里程用的真實距離換成畫面上的位置:畫面走 1 公尺等於 RATIO 公尺。
## 定點(地標、岔路、里程樁)的位置不變;相鄰定點之間只走兩端,中間略過。
## 地形或景物有明顯變化的路段(所有工程設施,以及標為 unbroken 的路段)整段走完,畫面與里程 1:1。

const RATIO := 10.0
## 現實 1 秒等於遊戲 20 秒。
const TIME_SCALE := 20.0
## 路段的公尺/分鐘 × SCREEN_PACE = 畫面上每秒幾公尺。
const SCREEN_PACE := TIME_SCALE / 60.0 / RATIO
const STAKE_KM := 0.5
## 整段走完的路段離定點或下一段不到這麼多公尺時,一路走到那裡,免得頻繁略過。
const JOIN := 60.0
## 整段走完時,行走中的遊戲時間放慢的倍率;腳步比平常快一點,約每秒 1.3 公尺。
const UNBROKEN_TIME := 1.5 / RATIO

var _stops := PackedFloat64Array()
var _cuts := PackedFloat64Array()
## 每個定點到下一個定點之間是否整段走完。
var _unbroken: Array[bool] = []


## exact:另外指定、要照實際位置顯示的一點(健身模式選到的地方)。
func _init(trail: Journey, exact := -1.0) -> void:
	var stops := [0.0, trail.total_length, exact]
	stops.append_array(trail.place_distances().values())
	for i in range(1, int(trail.sample(trail.total_length)["km"] / STAKE_KM) + 1):
		stops.append(trail._distance_of_km(i * STAKE_KM))
	var whole := _whole(trail, stops)
	for part: Vector2 in whole:
		stops.append_array([part.x, part.y])
	stops.sort()
	for stop: float in stops:
		if stop >= 0.0 and (_stops.is_empty() or stop - _stops[-1] > 0.5):
			_stops.append(stop)
	for i in _stops.size() - 1:
		var middle := (_stops[i] + _stops[i + 1]) / 2.0
		_unbroken.append(whole.any(func(part: Vector2) -> bool: return middle > part.x and middle < part.y))
		if not _unbroken[-1]:
			_cuts.append(middle)


## 整條線都 1:1、不略過,導覽用。
static func continuous(trail: Journey) -> TrailCut:
	var made := TrailCut.new(trail)
	made._unbroken.fill(true)
	made._cuts.clear()
	return made


## 整段走完的範圍 Vector2(起, 迄),依序且不重疊。
static func _whole(trail: Journey, stops: Array) -> Array[Vector2]:
	var parts: Array[Vector2] = []
	for feature: Dictionary in trail.route.features:
		if feature["line"] == trail.line and feature["kind"] != "tunnel":   # 隧道裡沒有變化,只走兩端
			parts.append(Vector2(trail._distance_of_km(feature["from"]), trail._distance_of_km(feature["to"])))
	parts.sort()
	var result: Array[Vector2] = []
	for part in parts:
		for stop: float in stops:
			if stop < part.x and part.x - stop < JOIN:
				part.x = stop
			if stop > part.y and stop - part.y < JOIN:
				part.y = stop
		if not result.is_empty() and part.x - result[-1].y < JOIN:
			result[-1].y = maxf(result[-1].y, part.y)
		else:
			result.append(part)
	return result


## 畫面上的沿線位置(公尺)。
func shown(distance: float) -> float:
	var gap := _gap(distance)
	if _unbroken[gap]:
		return distance
	var stop := _stops[gap if distance <= (_stops[gap] + _stops[gap + 1]) / 2.0 else gap + 1]
	return stop + (distance - stop) / RATIO


func _gap(distance: float) -> int:
	return clampi(_stops.bsearch(distance, false) - 1, 0, _unbroken.size() - 1)


## 走在 distance 時遊戲時間的倍率。
func time_rate(distance: float) -> float:
	return UNBROKEN_TIME if _unbroken[_gap(distance)] else 1.0


## 前面有幾個略過處;改變時就是略過了一段。
func piece(distance: float) -> int:
	return _cuts.bsearch(distance)


## 離前方下一個略過處還要走幾公尺(畫面上的距離),沒有時為無限大。
func to_cut(distance: float, heading := 1) -> float:
	var next := piece(distance) - (0 if heading > 0 else 1)
	return absf(_cuts[next] - distance) / RATIO if next >= 0 and next < _cuts.size() else INF
