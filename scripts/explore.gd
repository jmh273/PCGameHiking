extends Control
## 探索模式:在地圖上選起點;途中也能打開來改選地點。

## 途中選好地點。
signal picked(line: String, distance: float)
## 途中按了返回。
signal closed

## 上次選的位置,回到這一頁時沿用;換路線就清掉。
static var _last := {}
## 目前載入的是哪條路線的資料。
static var _loaded := ""
static var _route: RouteNetwork
static var _terrain: TerrainData

## 在途中打開:只回報選到的地點,不換場景。
var inside := false
## 途中打開時的目前位置 {line, distance}。
var start := {}


func _ready() -> void:
	%BackButton.pressed.connect(_back)
	%GoButton.pressed.connect(_go)
	%RoutePicker.changed.connect(_open)
	if inside:
		%RoutePicker.lock()
	%Map.picked.connect(_refresh)
	_open()
	%GoButton.grab_focus()


func _open() -> void:
	if _loaded != TripSetup.mountain or not _route or not _terrain:
		_last = {} if not _loaded.is_empty() else _last
		_loaded = TripSetup.mountain
		_route = RouteNetwork.load_file(Mountains.file(_loaded, "route.json"))
		_terrain = TerrainData.load_file(Mountains.file(_loaded, "terrain.bin"))
	%GoButton.disabled = false
	if not _route or not _terrain:
		%PlaceName.text = "找不到遊戲資料,請重新解壓縮遊戲"
		%GoButton.disabled = true
		return
	%Map.setup(_route, _terrain)
	var at := start if inside else _last
	if not at.is_empty():
		%Map.choose(at["line"], at["distance"])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _refresh() -> void:
	%PlaceName.text = %Map.chosen["name"]
	%Km.text = "%.1fK" % %Map.route.shown_km(%Map.chosen["line"], %Map.chosen["km"])
	%Elevation.text = "%d m" % roundi(%Map.chosen["elevation"])


## 記下選的位置,交給步道場景。
func prepare() -> void:
	_last = %Map.chosen
	TripSetup.explore(_last["line"], _last["distance"])


func _go() -> void:
	if inside:
		_last = %Map.chosen
		picked.emit(_last["line"], _last["distance"])
		return
	prepare()
	get_tree().change_scene_to_file("res://scenes/trail_game.tscn")


func _back() -> void:
	if inside:
		closed.emit()
		return
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
