class_name RouteChart
extends Control
## 高度圖:主線與所有支線的起伏、地標、岔路與目前位置。

## 點了圖上的某處(健身模式)。
signal picked(line: String, distance: float)

const LEFT := 44.0
const RIGHT := 20.0
const TOP := 29.0
const BOTTOM := 8.0
const NAME_SIZE := 14
const SCALE_SIZE := 12
const REACH := 12.0
const INK := RouteBar.INK
const ACCENT := RouteBar.ACCENT
const MARK := Color(0.80, 0.27, 0.18)
const PAPER := Color(1, 1, 1, 0.9)

var journey: Journey
var profile: RouteProfile
var pickable := false:
	set(value):
		pickable = value
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if value else CURSOR_ARROW

## 由下往上:走過的路、地標與名稱、目前位置;走動時不重畫地標。
var _walked := Control.new()
var _marks := Control.new()
var _here := Control.new()
var _shown := []
var _curves := {}            ## 線 → 畫面上的折線


func _ready() -> void:
	var layers := {_walked: _draw_walked, _marks: _draw_marks, _here: _draw_here}
	for layer: Control in layers:
		layer.mouse_filter = MOUSE_FILTER_IGNORE
		layer.set_anchors_preset(PRESET_FULL_RECT)
		layer.draw.connect(layers[layer])
		add_child(layer)
	resized.connect(_layout)


func setup(trip: Journey) -> void:
	journey = trip
	profile = RouteProfile.new(trip.route)
	_layout()


func follow() -> void:
	var now := [journey.line, journey.distance, journey.heading]
	if now == _shown:
		return
	if _shown.is_empty() or _shown[0] != now[0]:
		queue_redraw()
	_shown = now
	_walked.queue_redraw()
	_here.queue_redraw()


func _layout() -> void:
	if not profile:
		return
	_curves.clear()
	for line: String in profile.tracks:
		_curves[line] = _curve(line, 0.0, profile.tracks[line]["trail"].total_length)
	for layer: Control in [self, _walked, _marks, _here]:
		layer.queue_redraw()


func point_of(line: String, distance: float) -> Vector2:
	var tall := maxf(profile.highest - profile.lowest, 1.0)
	return Vector2(LEFT + (size.x - LEFT - RIGHT) * profile.x_of(line, distance) / profile.width,
			_y((profile.height_of(line, distance) - profile.lowest) / tall))


func _y(share: float) -> float:
	return lerpf(size.y - BOTTOM, TOP, share)


## 每兩個畫面點取一次高度。
func _curve(line: String, from: float, to: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var wide := absf(point_of(line, to).x - point_of(line, from).x)
	var count := maxi(2, int(wide / 2.0))
	for i in count + 1:
		points.append(point_of(line, lerpf(from, to, float(i) / count)))
	return points


## 滑鼠所在處的 {line, distance},在地標旁時另有 place;不能點選時只找地標。
func at(point: Vector2) -> Dictionary:
	var best := REACH
	var found := {}
	for spot: Dictionary in profile.spots:
		var gap := point_of(spot["line"], spot["distance"]).distance_to(point)
		if gap < best:
			best = gap
			found = spot
	if not found.is_empty() or not pickable:
		return found
	best = INF
	for line: String in profile.tracks:
		var distance := profile.distance_of(line, (point.x - LEFT) / (size.x - LEFT - RIGHT) * profile.width)
		var gap := point_of(line, distance).distance_to(point)
		if gap < best:
			best = gap
			found = {"line": line, "distance": distance}
	return found


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover(event.position)
	elif pickable and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed \
			and Rect2(Vector2.ZERO, size).has_point(event.position):
		var found := at(event.position)
		picked.emit(found["line"], found["distance"])


func hover(point: Vector2) -> void:
	var found := at(point)
	%ChartName.visible = not found.is_empty()
	if found.is_empty():
		return
	var spot: Dictionary = profile.tracks[found["line"]]["trail"].sample(found["distance"])
	%ChartName.text = "%.1fK  %d m" % [journey.route.shown_km(found["line"], spot["km"]), roundi(spot["position"].y)]
	if found.has("place"):
		%ChartName.text = found["place"]["name"] + "  " + %ChartName.text
	%ChartName.reset_size()
	var x := point_of(found["line"], found["distance"]).x
	%ChartName.position = Vector2(clampf(x - %ChartName.size.x / 2.0, 0.0, size.x - %ChartName.size.x), -34)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		%ChartName.visible = false


func _ready_to_draw() -> bool:
	return profile != null and size.x > LEFT + RIGHT + 10.0


func _draw() -> void:
	if not _ready_to_draw():
		return
	_draw_scale()
	_draw_ground(_curves[RouteNetwork.MAIN])
	for line: String in _curves:
		if line != journey.line:
			draw_polyline(_curves[line], Color(INK, 0.55), 2.0, true)
	draw_polyline(_curves[journey.line], INK, 3.0, true)


func _draw_marks() -> void:
	if not _ready_to_draw():
		return
	for spot: Dictionary in profile.spots:
		var here := point_of(spot["line"], spot["distance"])
		if spot["place"]["kind"] == "scene":
			_marks.draw_circle(here, 5.0, INK, true, -1.0, true)
			_marks.draw_circle(here, 2.8, Color.WHITE, true, -1.0, true)
		else:
			_marks.draw_circle(here, 3.5, INK, true, -1.0, true)
	_draw_names()


## 等高的橫線與海拔,最多四條。
func _draw_scale() -> void:
	var tall := profile.highest - profile.lowest
	var step := 1000.0
	for option: float in [500.0, 200.0, 100.0, 50.0]:
		if tall / option <= 4.0:
			step = option
	var font := get_theme_default_font()
	var level := ceilf(profile.lowest / step) * step
	while level <= profile.highest:
		var y := _y((level - profile.lowest) / tall)
		draw_line(Vector2(LEFT, y), Vector2(size.x - RIGHT, y), Color(INK, 0.15), 1.0)
		draw_string(font, Vector2(0, y + 4.0), str(int(level)), HORIZONTAL_ALIGNMENT_RIGHT, LEFT - 8.0, SCALE_SIZE, Color(INK, 0.75))
		level += step


func _draw_ground(curve: PackedVector2Array) -> void:
	var points := PackedVector2Array()
	var corners := PackedInt32Array()
	for i in curve.size():
		points.append(curve[i])
		points.append(Vector2(curve[i].x, size.y))
		if i > 0:
			var a := i * 2
			corners.append_array([a - 2, a - 1, a, a - 1, a + 1, a])
	var colors := PackedColorArray()
	colors.resize(points.size())
	colors.fill(Color(INK, 0.13))
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), corners, points, colors)


## 山頂與登山口優先;放不下或會壓到線的名稱不畫,游標移過去時會顯示。山頂的名稱壓到線也要畫。
func _draw_names() -> void:
	var font := get_theme_default_font()
	var ranked := profile.spots.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _rank(a) < _rank(b))
	var taken: Array[Rect2] = []
	for spot: Dictionary in profile.spots:
		taken.append(Rect2(point_of(spot["line"], spot["distance"]) - Vector2(5, 5), Vector2(10, 10)))
	for spot: Dictionary in ranked:
		var text: String = spot["place"]["name"]
		var here := point_of(spot["line"], spot["distance"])
		var area := Rect2(Vector2.ZERO, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE))
		var corners := [Vector2(-area.size.x / 2.0, -area.size.y - 6.0), Vector2(-area.size.x / 2.0, 6.0),
				Vector2(9.0, -area.size.y / 2.0), Vector2(-area.size.x - 9.0, -area.size.y / 2.0)]
		for i in corners.size() * (2 if _rank(spot) == 0 else 1):
			area.position = here + corners[i % corners.size()]
			area.position.x = clampf(area.position.x, LEFT, size.x - area.size.x)
			if area.position.y < 0.0 or area.end.y > size.y or taken.any(func(r: Rect2) -> bool: return r.intersects(area)):
				continue
			if i < corners.size() and _crosses(area.grow(-3.0)):
				continue
			taken.append(area)
			var base := area.position + Vector2(0, font.get_ascent(NAME_SIZE))
			_marks.draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, 5, PAPER)
			_marks.draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, INK)
			break


func _crosses(area: Rect2) -> bool:
	for line: String in _curves:
		for point: Vector2 in _curves[line]:
			if area.has_point(point):
				return true
	return false


static func _rank(spot: Dictionary) -> int:
	var place: Dictionary = spot["place"]
	if place.get("goal", false) or place.get("peak", false) or place.get("start", false):
		return 0
	return 1 if place["kind"] == "scene" else 2


func _draw_walked() -> void:
	if not _ready_to_draw():
		return
	for part: Array in profile.way_to(journey.line, journey.distance):
		if part[1] > 0.5:
			_walked.draw_polyline(_curve(part[0], 0.0, part[1]), ACCENT, 4.0, true)


func _draw_here() -> void:
	if not _ready_to_draw():
		return
	var here := point_of(journey.line, journey.distance)
	var tip := 9.0 * journey.heading * signf(profile.tracks[journey.line]["span"])
	var arrow := PackedVector2Array([here + Vector2(tip, 0), here + Vector2(-tip, -9), here + Vector2(-tip, 9)])
	_here.draw_colored_polygon(arrow, MARK)
	arrow.append(arrow[0])
	_here.draw_polyline(arrow, Color.WHITE, 1.5, true)
