class_name PeakFinder
extends RefCounted
## 從某處看得到哪些山頭:沿視線逐點檢查地形有沒有擋住。

const STEP := 20.0
## 太近的地形不算遮擋:腳邊的坡,以及山頂本身。
const NEAR := 40.0
const TOP := 60.0
## 站在山頂上時不標自己。
const HERE := 80.0


## peaks 與回傳值同為 [{name, x, y, z}]。
static func visible_from(terrain: TerrainData, eye: Vector3, peaks: Array) -> Array:
	return peaks.filter(func(peak: Dictionary) -> bool: return _is_clear(terrain, eye, Vector3(peak["x"], peak["y"], peak["z"])))


static func _is_clear(terrain: TerrainData, eye: Vector3, top: Vector3) -> bool:
	var length := Vector2(top.x - eye.x, top.z - eye.z).length()
	if length < HERE:
		return false
	var at := NEAR
	while at < length - TOP:
		var point := eye.lerp(top, at / length)
		if terrain.height_at(point.x, point.z) > point.y:
			return false
		at += STEP
	return true
