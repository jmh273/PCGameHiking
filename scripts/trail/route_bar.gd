class_name RouteBar
extends Control
## 路線條:依里程排列場景(圓點)與岔路(分叉),並顯示目前位置。

const MARGIN := 24.0
const INK := Color(0.13, 0.25, 0.23)
const ACCENT := Color(0.91, 0.69, 0.29)

var journey: Journey
var hovered := ""

var _symbols := []


func setup(trip: Journey) -> void:
	journey = trip
	var distances := journey.place_distances()
	for place: Dictionary in journey.route.places:
		if distances.has(place["id"]):
			_symbols.append({"place": place, "distance": distances[place["id"]]})
	queue_redraw()


func x_of(distance: float) -> float:
	return lerpf(MARGIN, size.x - MARGIN, distance / journey.total_length)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover(event.position.x)


func hover(x: float) -> void:
	var best := 12.0
	hovered = ""
	%HoverName.visible = false
	for symbol: Dictionary in _symbols:
		var at := x_of(symbol["distance"])
		if absf(at - x) < best:
			best = absf(at - x)
			hovered = symbol["place"]["id"]
			%HoverName.text = "%s %.1fK" % [symbol["place"]["name"], symbol["place"]["km"]]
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
	draw_line(Vector2(MARGIN, y), Vector2(size.x - MARGIN, y), INK, 3.0, true)
	draw_line(Vector2(MARGIN, y), Vector2(x_of(journey.distance), y), ACCENT, 5.0, true)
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
