extends Control
## 健身模式:在地圖上選起點;途中也能打開來改選地點。路線導覽也用這一頁選路線。

## 途中選好地點。
signal picked(line: String, distance: float)
## 途中按了返回。
signal closed

## 目前載入的是哪條路線的資料。
static var _loaded := ""
static var _route: RouteNetwork
static var _terrain: TerrainData
static var _changes := -1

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
	var group := ButtonGroup.new()
	for button: Button in [%WeatherMixed, %WeatherFair]:
		button.button_group = group
		button.disabled = inside
	(%WeatherFair if Preferences.read("fair", false) else %WeatherMixed).set_pressed_no_signal(true)
	%WeatherMixed.pressed.connect(Preferences.write.bind("fair", false))
	%WeatherFair.pressed.connect(Preferences.write.bind("fair", true))
	%Map.picked.connect(_refresh)
	if TripSetup.touring:
		%Map.mouse_filter = MOUSE_FILTER_IGNORE
		for part: Control in [%PlaceName, %Km, %Elevation, %WeatherFair.get_parent()]:
			part.visible = false
		%GoButton.text = "開始導覽"
	_open()
	%GoButton.grab_focus()


func _open() -> void:
	if _changes != Mountains.changes or _loaded != TripSetup.mountain or not _route or not _terrain:
		_changes = Mountains.changes
		_loaded = TripSetup.mountain
		_route = Mountains.route(_loaded)
		_terrain = Mountains.terrain(_loaded)
	%GoButton.disabled = false
	if not _route or not _terrain:
		%Map.clear()
		%PlaceName.visible = true
		%PlaceName.text = "" if _loaded.is_empty() else "讀不到這條路線,請重新匯入或重新解壓縮遊戲"
		%Km.text = ""
		%Elevation.text = ""
		%GoButton.disabled = true
		return
	%Map.setup(_route, _terrain)
	if TripSetup.touring:
		%PlaceName.visible = false
		%Map.show_stops(Tour.scenes(_route, Mountains.sights(_loaded), Tour.load_picks(_loaded)))
		return
	var at := start if inside else TripSave.read(_loaded, true)   # 每條路線各自回到上次的位置
	if %Map.has_line(at.get("line", "")):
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
	if TripSetup.touring:
		TripSetup.explore(RouteNetwork.MAIN, 0.0, true)
		return
	TripSetup.explore(%Map.chosen["line"], %Map.chosen["distance"], %WeatherFair.button_pressed)
	TripSave.write(_loaded, TripSetup.start, true)


func _go() -> void:
	if inside:
		picked.emit(%Map.chosen["line"], %Map.chosen["distance"])
		return
	prepare()
	get_tree().change_scene_to_file("res://scenes/trail_game.tscn")


func _back() -> void:
	if inside:
		closed.emit()
		return
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
