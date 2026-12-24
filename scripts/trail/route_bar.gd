class_name RouteBar
extends Control
## 路線條:目前這條線的場景(圓點)、岔路(分叉)與位置。

## 點了路線條上的某處(探索模式)。
signal picked(distance: float)

const MARGIN := 24.0
const INK := Color(0.13, 0.25, 0.23)
const ACCENT := Color(0.91, 0.69, 0.29)

var journey: Journey
var hovered := ""
## 可以點選來換位置。
var pickable := false:
	set(value):
		pickable = value
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if value else CURSOR_ARROW

var _symbols := []
var _line := ""


func setup(trip: Journey) -> void:
	journey = trip
	follow()


## 換到另一條線時重排符號。
func follow() -> void:
	queue_redraw()
	if _line == journey.line:
		return
	_line = journey.line
	_symbols.clear()
	hovered = ""
	%HoverName.visible = false
	%LineName.text = journey.route.line_name(_line)
	%LineName.visible = _line != RouteNetwork.MAIN
	var distances := journey.place_distances()
	for place: Dictionary in journey.route.places:
		if distances.has(place["id"]):
			_symbols.append({"place": place, "distance": distances[place["id"]]})


func x_of(distance: float) -> float:
	return lerpf(_left(), size.x - MARGIN, distance / journey.total_length)


## 走在支線時,左端留給支線名稱。
func _left() -> float:
	return MARGIN + (%LineName.get_minimum_size().x + 12.0 if %LineName.visible else 0.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover(event.position.x)
	elif pickable and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed \
			and Rect2(Vector2.ZERO, size).has_point(event.position):
		hover(event.position.x)
		picked.emit(distance_at(event.position.x))


## 路線條上這個位置的沿線距離;靠近地標時就是該地標。
func distance_at(x: float) -> float:
	for symbol: Dictionary in _symbols:
		if symbol["place"]["id"] == hovered:
			return symbol["distance"]
	return clampf(inverse_lerp(_left(), size.x - MARGIN, x), 0.0, 1.0) * journey.total_length


func hover(x: float) -> void:
	var best := 12.0
	hovered = ""
	%HoverName.visible = false
	for symbol: Dictionary in _symbols:
		var at := x_of(symbol["distance"])
		if absf(at - x) < best:
			best = absf(at - x)
			hovered = symbol["place"]["id"]
			_show_name("%s %.1fK" % [symbol["place"]["name"], journey.route.shown_km(journey.line, symbol["place"]["km"])], at)
	if hovered.is_empty() and pickable:
		_show_name("%.1fK" % journey.route.shown_km(journey.line, journey.sample(distance_at(x))["km"]), x)


func _show_name(text: String, at: float) -> void:
	%HoverName.text = text
	%HoverName.reset_size()
	%HoverName.position = Vector2(clampf(at - %HoverName.size.x / 2.0, 0.0, size.x - %HoverName.size.x), -34)
	%HoverName.visible = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		hovered = ""
		%HoverName.visible = false


func _draw() -> void:
	if not journey:
		return
	var y := size.y / 2.0
	draw_line(Vector2(_left(), y), Vector2(size.x - MARGIN, y), INK, 3.0, true)
	draw_line(Vector2(_left(), y), Vector2(x_of(journey.distance), y), ACCENT, 5.0, true)
	for symbol: Dictionary in _symbols:
		var at := Vector2(x_of(symbol["distance"]), y)
		var place: Dictionary = symbol["place"]
		if place["fork"]:
			draw_line(at, at + Vector2(7, -13), INK, 3.0, true)
			draw_line(at, at + Vector2(-7, -13), INK, 3.0, true)
		if place["kind"] == "scene":
			draw_circle(at, 6.0, INK)
			draw_circle(at, 3.5, Color.WHITE)
	var here := Vector2(x_of(journey.distance), y)
	var tip := 9.0 * journey.heading
	draw_colored_polygon(PackedVector2Array([here + Vector2(tip, 0), here + Vector2(-tip, -9), here + Vector2(-tip, 9)]), Color(0.80, 0.27, 0.18))
