class_name Workout
extends RefCounted
## 健身模式的運動紀錄。時間為現實秒數;步道的距離與爬升為路線上的實際數值。

## 移動不到這麼多秒就不留紀錄。
const SHORTEST := 60.0
## 比最低點高出這麼多公尺才算爬升,濾掉地形資料的小起伏。
const RISE := 5.0

## 移動的秒數。
var seconds := 0.0
## 步道上走過的公尺數。
var distance := 0.0
var climbed := 0.0
var steps := 0.0

var _low := INF
var _stepping := 0.0
var _beats := 0.0
var _beating := 0.0


## 一幀:elevation 為目前海拔,walked 為這一幀在步道上走的公尺數;沒有踏步裝置時 cadence 與 heart 為 0。
func tick(delta: float, walked: float, elevation: float, cadence := 0.0, heart := 0) -> void:
	if walked > 0.0:
		seconds += delta
		distance += walked
		_low = minf(_low, elevation)
		if elevation - _low >= RISE:
			climbed += elevation - _low
			_low = elevation
	if cadence > 0.0:
		_stepping += delta
		steps += cadence / 60.0 * delta
		if heart > 0:
			_beating += delta
			_beats += heart * delta


## 換到別的地點,中間的高度差不算爬升。
func moved() -> void:
	_low = INF


func worth_keeping() -> bool:
	return seconds >= SHORTEST


## 存進日誌的內容;沒量到的項目為 0。
func summary() -> Dictionary:
	return {"minutes": roundi(seconds / 60.0), "distance": roundi(distance), "climbed": roundi(climbed), "steps": roundi(steps),
			"cadence": roundi(steps / _stepping * 60.0) if _stepping > 0.0 else 0,
			"heart": roundi(_beats / _beating) if _beating > 0.0 else 0}
