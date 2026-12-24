extends Control
## 探索模式:在地圖上選起點。

const FOLDER := "res://data/yushan/"

## 上次選的位置,回到這一頁時沿用。
static var _last := {}


func _ready() -> void:
	%BackButton.pressed.connect(_back)
	%GoButton.pressed.connect(_go)
	var route := RouteNetwork.load_file(FOLDER + "route.json")
	var terrain := TerrainData.load_file(FOLDER + "terrain.bin")
	if not route or not terrain:
		%PlaceName.text = "找不到遊戲資料,請重新解壓縮遊戲"
		%GoButton.disabled = true
		return
	%Map.picked.connect(_refresh)
	%Map.setup(route, terrain)
	if not _last.is_empty():
		%Map.choose(_last["line"], _last["distance"])
	%GoButton.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _refresh() -> void:
	%PlaceName.text = %Map.chosen["name"]
	%Km.text = "%.1fK" % %Map.chosen["km"]
	%Elevation.text = "%d m" % roundi(%Map.chosen["elevation"])


## 記下選的位置,交給步道場景。
func prepare() -> void:
	_last = %Map.chosen
	TripSetup.explore(_last["line"], _last["distance"])


func _go() -> void:
	prepare()
	get_tree().change_scene_to_file("res://scenes/trail_game.tscn")


func _back() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
