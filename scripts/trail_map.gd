class_name TrailMap
extends Control
## 健身模式的地圖:地形陰影、所有軌跡與選到的位置。點選或拖曳軌跡來選。

signal picked

## 離軌跡多遠以內算點到(畫面上的點數),以及靠近地標時吸附的距離。
const REACH := 40.0
const SNAP := 8.0
const EVERY := 15.0
const BORDER := 700.0
const FONT_SIZE := 18
const INK := Color(0.13, 0.25, 0.23)
const ACCENT := Color(0.91, 0.69, 0.29)
const MARK := Color(0.80, 0.27, 0.18)

var route: RouteNetwork
## 選到的位置 {line, distance, km, elevation, name}。
var chosen := {}

static var _pictures := {}   ## 路線 id → 地形陰影,只算一次
static var _changes := -1
var _picture: ImageTexture
var _extent: Vector2      ## 整張地形的大小(公尺)
var _bounds: Rect2        ## 所有軌跡的範圍(公尺)
var _spots := []          ## 軌跡上的取樣 {line, distance, at}
var _places := []         ## {place, line, distance, at}
var _stops := []          ## 導覽各景的位置,有的話取代選到的位置
var _trails := {}         ## 線 id → 走完整條線的行程


func setup(network: RouteNetwork, terrain: TerrainData) -> void:
	route = network
	_extent = terrain.size()
	if _changes != Mountains.changes:   # 路線可能換了版本
		_changes = Mountains.changes
		_pictures = {}
	if not _pictures.has(route.id):
		_pictures[route.id] = _shade(terrain)
	_picture = _pictures[route.id]
	_spots.clear()
	_places.clear()
	_trails.clear()
	_stops.clear()
	for info: Dictionary in route.lines:
		var line: String = info["id"]
		var trail := Journey.new(route, route.line_plan(line))
		_trails[line] = trail
		for i in int(trail.total_length / EVERY) + 1:
			_spots.append(_spot(line, i * EVERY))
		_spots.append(_spot(line, trail.total_length))
		var distances := trail.place_distances()
		for place: Dictionary in route.places:
			if RouteNetwork.line_of(place) == line:
				var spot := _spot(line, distances[place["id"]])
				spot["place"] = place
				_places.append(spot)
	_bounds = Rect2(_spots[0]["at"], Vector2.ZERO)
	for spot: Dictionary in _spots:
		_bounds = _bounds.expand(spot["at"])
	_bounds = _bounds.grow(BORDER)
	choose(RouteNetwork.MAIN, 0.0)


## 沒有路線可以顯示。
func clear() -> void:
	_picture = null
	_spots.clear()
	_places.clear()
	_trails.clear()
	queue_redraw()


## 標出導覽各景的順序。
func show_stops(scenes: Array) -> void:
	_stops = scenes.map(func(scene: Dictionary) -> Vector2: return _spot(scene["line"], scene["from"])["at"])
	queue_redraw()


func _spot(line: String, distance: float) -> Dictionary:
	var at: Vector3 = _trails[line].sample(distance)["position"]
	return {"line": line, "distance": distance, "at": Vector2(at.x, at.z)}


func has_line(line: String) -> bool:
	return _trails.has(line)


func choose(line: String, distance: float) -> void:
	distance = clampf(distance, 0.0, _trails[line].total_length)
	var here: Dictionary = _trails[line].sample(distance)
	chosen = {"line": line, "distance": distance, "km": here["km"], "elevation": here["position"].y, "name": route.line_name(line)}
	for spot: Dictionary in _places:
		if spot["line"] == line and absf(spot["distance"] - distance) < 0.5:
			chosen["name"] = spot["place"]["name"]
	queue_redraw()
	picked.emit()


## 選畫面上某一點附近的軌跡;太遠時不改變。
func pick(point: Vector2) -> void:
	var spot := _nearest(_places, point, SNAP)
	if spot.is_empty():
		spot = _nearest(_spots, point, REACH)
	if not spot.is_empty():
		choose(spot["line"], spot["distance"])


func _nearest(spots: Array, point: Vector2, reach: float) -> Dictionary:
	var best := reach
	var found := {}
	for spot: Dictionary in spots:
		var gap := on_screen(spot["at"]).distance_to(point)
		if gap < best:
			best = gap
			found = spot
	return found


func _scale() -> float:
	return minf(size.x / _bounds.size.x, size.y / _bounds.size.y)


## 地圖座標(公尺)換成畫面上的位置。
func on_screen(at: Vector2) -> Vector2:
	return (at - _bounds.get_center()) * _scale() + size / 2.0


func _gui_input(event: InputEvent) -> void:
	var pressed: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if pressed or event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pick(event.position)


func _draw() -> void:
	if not _picture:
		return
	draw_texture_rect(_picture, Rect2(on_screen(Vector2.ZERO), _extent * _scale()), false)
	for line: String in _trails:
		var points := PackedVector2Array()
		for spot: Dictionary in _spots:
			if spot["line"] == line:
				points.append(on_screen(spot["at"]))
		draw_polyline(points, INK, 7.0, true)
		draw_polyline(points, ACCENT if line == RouteNetwork.MAIN else Color.WHITE, 4.0, true)
	for spot: Dictionary in _places:
		draw_circle(on_screen(spot["at"]), 6.0, INK)
		draw_circle(on_screen(spot["at"]), 3.5, Color.WHITE)
	_draw_names()
	if not _stops.is_empty():
		_draw_stops()
		return
	var here: Dictionary = _spot(chosen["line"], chosen["distance"])
	draw_circle(on_screen(here["at"]), 11.0, Color.WHITE)
	draw_circle(on_screen(here["at"]), 8.0, MARK)


## 前面的景畫在上層,靠在一起時看得到先後。
func _draw_stops() -> void:
	var font := get_theme_default_font()
	for i in range(_stops.size() - 1, -1, -1):
		var at := on_screen(_stops[i])
		draw_circle(at, 13.0, Color.WHITE)
		draw_circle(at, 11.0, MARK)
		draw_string(font, at + Vector2(-13.0, 5.0), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 26.0, 14, Color.WHITE)


## 山頂與登山口優先;放不下的名稱不畫,選到時右側會顯示。
func _draw_names() -> void:
	var font := get_theme_default_font()
	var ranked := _places.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _rank(a["place"]) < _rank(b["place"]))
	var taken: Array[Rect2] = []
	for spot: Dictionary in ranked:
		var text: String = spot["place"]["name"]
		var area := Rect2(Vector2.ZERO, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE))
		var at := on_screen(spot["at"])
		for corner: Vector2 in [Vector2(-area.size.x / 2.0, -area.size.y - 9.0), Vector2(-area.size.x / 2.0, 9.0), Vector2(12.0, -area.size.y / 2.0)]:
			area.position = at + corner
			if not Rect2(Vector2.ZERO, size).encloses(area) or taken.any(func(r: Rect2) -> bool: return r.intersects(area)):
				continue
			taken.append(area)
			var base := area.position + Vector2(0, font.get_ascent(FONT_SIZE))
			draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 7, INK)
			draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)
			break


static func _rank(place: Dictionary) -> int:
	if place.get("goal", false) or place.get("peak", false) or place.get("start", false):
		return 0
	return 1 if place["kind"] == "scene" else 2


## 由西北方打光的地形陰影,低處偏綠、高處偏灰。
static func _shade(terrain: TerrainData) -> ImageTexture:
	var bytes := PackedByteArray()
	bytes.resize(terrain.columns * terrain.rows * 3)
	var heights := terrain.heights
	var columns := terrain.columns
	var sun := Vector3(-1, 1.6, -1).normalized()
	var at := 0
	for row in terrain.rows:
		var up := maxi(row - 1, 0) * columns
		var down := mini(row + 1, terrain.rows - 1) * columns
		for column in columns:
			var here := row * columns + column
			var normal := Vector3(heights[here - mini(column, 1)] - heights[here + mini(columns - 1 - column, 1)],
					terrain.cell * 2.0, heights[up + column] - heights[down + column]).normalized()
			var light := 0.45 + 0.65 * maxf(0.0, normal.dot(sun))
			var color := Color(0.42, 0.55, 0.40).lerp(Color(0.74, 0.73, 0.70), smoothstep(2700.0, 3650.0, heights[here])) * light
			bytes[at] = int(clampf(color.r, 0.0, 1.0) * 255.0)
			bytes[at + 1] = int(clampf(color.g, 0.0, 1.0) * 255.0)
			bytes[at + 2] = int(clampf(color.b, 0.0, 1.0) * 255.0)
			at += 3
	return ImageTexture.create_from_image(Image.create_from_data(columns, terrain.rows, false, Image.FORMAT_RGB8, bytes))
