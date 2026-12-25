class_name GroundMap
extends RefCounted
## 崩壁與高山灌叢的範圍:由步道沿最陡的方向往上、往下追出整片坡面。地表著色與植被共用,只影響畫面。

enum { BARE, PALE, SCRUB }

const CELL := 10.0
const STRIDE := 4.0
## 每一步塗開的半徑,要大於相鄰兩條落水線分開的距離。
const BRUSH := 13.0

var columns: int
var rows: int
var _values: PackedByteArray   ## 每格三個值:崩壁裸露程度、是否為淺色的碎石、灌叢


func _init(terrain: TerrainData) -> void:
	columns = ceili(terrain.size().x / CELL) + 1
	rows = ceili(terrain.size().y / CELL) + 1
	_values.resize(columns * rows * 3)


## up、down:裸露坡面在步道上方與下方的水平長度(公尺)。side 不為 0 時只崩在那一側(1 右、-1 左),步道留在草坡上。
func add_slide(trail: Journey, terrain: TerrainData, from: float, to: float, up: float, down: float, pale := false, side := 0.0) -> void:
	var edge := FastNoiseLite.new()
	edge.frequency = 0.02
	for i in ceili((to - from) / 3.0) + 1:
		var at := minf(from + i * 3.0, to)
		var start := TrailView.beside(trail, at, side * 14.0)
		var ragged := 0.85 + edge.get_noise_1d(at) * 0.5
		# 兩端收窄,像一道往上往下都尖的崩溝。
		ragged *= lerpf(0.35, 1.0, smoothstep(0.0, 0.25, minf(at - from, to - at) / (to - from)))
		_trace(terrain, Vector2(start.x, start.z), up * ragged, 1.0, PALE if pale else BARE)
		_trace(terrain, Vector2(start.x, start.z), down * ragged, -1.0, PALE if pale else BARE)


## 岩塔腳下一圈碎石坡。
func add_skirt(ring: Array, center: Vector2, wide: float) -> void:
	for point: Array in ring:
		var edge := Vector2(point[0], point[1])
		for i in int(wide / 8.0) + 1:
			_paint(edge + (edge - center).normalized() * i * 8.0, BARE)


## 測繪到的崩壁範圍,邊緣略為參差。
func add_area(ring: Array, pale := false) -> void:
	var outline := PackedVector2Array(ring.map(func(p: Array) -> Vector2: return Vector2(p[0], p[1])))
	var box := Rect2(outline[0], Vector2.ZERO)
	for point in outline:
		box = box.expand(point)
	var edge := FastNoiseLite.new()
	edge.frequency = 0.03
	for row in range(maxi(ceili(box.position.y / CELL), 0), mini(floori(box.end.y / CELL), rows - 1) + 1):
		for column in range(maxi(ceili(box.position.x / CELL), 0), mini(floori(box.end.x / CELL), columns - 1) + 1):
			var here := Vector2(column, row) * CELL
			if Geometry2D.is_point_in_polygon(here + Vector2(edge.get_noise_2dv(here), edge.get_noise_2d(here.y, here.x)) * 14.0, outline):
				var index := (row * columns + column) * 3
				_values[index + BARE] = 255
				if pale:
					_values[index + PALE] = 255


## 灌叢長在稜線兩側,因此左右各往下追一次。
func add_scrub(trail: Journey, terrain: TerrainData, from: float, to: float, up: float, down: float) -> void:
	for i in ceili((to - from) / 5.0) + 1:
		var at := minf(from + i * 5.0, to)
		var start: Vector3 = trail.sample(at)["position"]
		_trace(terrain, Vector2(start.x, start.z), up, 1.0, SCRUB)
		for side: float in [-14.0, 14.0]:
			var beside := TrailView.beside(trail, at, side)
			_paint(Vector2(beside.x, beside.z), SCRUB)
			_trace(terrain, Vector2(beside.x, beside.z), down, -1.0, SCRUB)


func _trace(terrain: TerrainData, at: Vector2, reach: float, way: float, kind: int) -> void:
	for i in int(reach / STRIDE):
		_paint(at, kind)
		var rise := Vector2(terrain.height_at(at.x + 15.0, at.y) - terrain.height_at(at.x - 15.0, at.y),
				terrain.height_at(at.x, at.y + 15.0) - terrain.height_at(at.x, at.y - 15.0))
		if rise.length() < 3.0:   # 到了稜頂或谷底
			return
		at += rise.normalized() * way * STRIDE


func _paint(at: Vector2, kind: int) -> void:
	var low := ((at - Vector2.ONE * BRUSH * 1.4) / CELL).ceil()
	var high := ((at + Vector2.ONE * BRUSH * 1.4) / CELL).floor()
	for row in range(maxi(int(low.y), 0), mini(int(high.y), rows - 1) + 1):
		for column in range(maxi(int(low.x), 0), mini(int(high.x), columns - 1) + 1):
			var gap := at.distance_to(Vector2(column, row) * CELL)
			var value := int(255.0 * (1.0 - smoothstep(BRUSH * 0.6, BRUSH * 1.4, gap)))
			var index := (row * columns + column) * 3
			var channel := SCRUB if kind == SCRUB else BARE
			_values[index + channel] = maxi(_values[index + channel], value)
			if kind == PALE:
				_values[index + PALE] = 255


## 0 到 1:這裡裸露(BARE)或長灌叢(SCRUB)的程度。
func at(x: float, z: float, channel := BARE) -> float:
	var u := clampf(x / CELL, 0.0, columns - 1.001)
	var v := clampf(z / CELL, 0.0, rows - 1.001)
	var index := (int(v) * columns + int(u)) * 3 + channel
	var below := index + columns * 3
	return lerpf(lerpf(_values[index], _values[index + 3], u - int(u)), lerpf(_values[below], _values[below + 3], u - int(u)), v - int(v)) / 255.0


func texture() -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(columns, rows, false, Image.FORMAT_RGB8, _values))
