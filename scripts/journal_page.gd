extends Control
## 登山日誌:看過的風光、完成的行程與照片。每次顯示時重新讀取。

signal closed

const FAINT := Color(0.13, 0.25, 0.23, 0.55)
const THUMBNAIL := Vector2i(256, 144)

var _tabs := {}
var _choice := ButtonGroup.new()
## 還沒做成縮圖的照片;每幀做一張,開頁才不會卡住。
var _waiting: Array = []


func _ready() -> void:
	_tabs = {"sights": [%SightsTab, %Sights], "trips": [%TripsTab, %Trips], "workouts": [%WorkoutsTab, %Workouts], "photos": [%PhotosTab, %Photos]}
	for id: String in _tabs:
		_tabs[id][0].pressed.connect(show_tab.bind(id))
	%BackButton.pressed.connect(closed.emit)
	%BigPhoto.gui_input.connect(_big_photo_input)
	visibility_changed.connect(_shown)
	show_tab("sights")
	_shown()


func _shown() -> void:
	if not is_visible_in_tree():
		return
	%BigPhoto.visible = false
	_fill_sights()
	_fill_trips()
	_fill_workouts()
	_fill_photos()
	%BackButton.grab_focus()


func _process(_delta: float) -> void:
	if not _waiting.is_empty():
		_add_photo(_waiting.pop_front())


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if %BigPhoto.visible:
		%BigPhoto.visible = false
	else:
		closed.emit()


func show_tab(id: String) -> void:
	for tab: String in _tabs:
		_tabs[tab][0].set_pressed_no_signal(tab == id)
		_tabs[tab][1].visible = tab == id


func _clear(box: Node) -> void:
	for child in box.get_children():
		child.free()


func _add_label(box: Node, text: String, faint := false) -> Label:
	var label := Label.new()
	label.text = text
	if faint:
		label.add_theme_color_override("font_color", FAINT)
	box.add_child(label)
	return label


func _fill_sights() -> void:
	_clear(%SightList)
	%SightName.text = ""
	%SightPhoto.texture = null
	%SightWhere.text = ""
	%SightText.text = ""
	var count := 0
	var total := 0
	for id: String in Mountains.ids():
		var sights := Mountains.sights(id)
		var route := Mountains.route(id)
		if not route:
			continue
		_add_label(%SightList, Mountains.title(id)).add_theme_font_size_override("font_size", 32)
		count += _fill_mountain(sights, route)
		total += sights.size()
	%SightsTab.text = "風光 %d/%d" % [count, total]


## 列出一條路線的風光,回傳看過幾處。
func _fill_mountain(sights: Array, route: RouteNetwork) -> int:
	var count := 0
	var line := ""
	for sight: Dictionary in sights:
		if sight["line"] != line:
			line = sight["line"]
			_add_label(%SightList, route.line_name(line)).add_theme_font_size_override("font_size", 26)
		if not Journal.has_seen(sight["id"]):
			_add_label(%SightList, "?  " + Sightings.hint(sight), true)
			continue
		count += 1
		var button := Button.new()
		button.text = sight["name"]
		button.toggle_mode = true
		button.button_group = _choice
		button.theme_type_variation = "StepButton"
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_open_sight.bind(route.id, sight, route.line_name(line)))
		%SightList.add_child(button)
		if %SightName.text.is_empty():
			button.set_pressed_no_signal(true)
			_open_sight(route.id, sight, route.line_name(line))
	return count


func _open_sight(mountain: String, sight: Dictionary, line: String) -> void:
	%SightName.text = sight["name"]
	%SightPhoto.texture = Sights.photo(mountain, sight["id"])
	%SightWhere.text = "%s  %s  %s  看過 %d 次" % [sight["kind"], line, Sightings.hint(sight), Journal.times_seen(sight["id"])]
	%SightText.text = sight["text"]


func _fill_trips() -> void:
	_clear(%TripList)
	for trip: Dictionary in Journal.trips():
		_add_label(%TripList, trip["date"])
		_add_label(%TripList, trip["title"])
		_add_label(%TripList, "%d 分" % trip["score"])
		_add_label(%TripList, "、".join(trip["peaks"]))
		_add_label(%TripList, "新發現 %d" % trip["found"] if trip["found"] > 0 else "")


## 沒量到的數據留空。
func _fill_workouts() -> void:
	_clear(%WorkoutList)
	for done: Dictionary in Journal.workouts():
		var stepped: bool = done["steps"] > 0
		_add_label(%WorkoutList, done["date"])
		_add_label(%WorkoutList, done["route"])
		_add_label(%WorkoutList, "%d 分" % done["minutes"])
		_add_label(%WorkoutList, "步道 %.1f km" % (done["distance"] / 1000.0))
		_add_label(%WorkoutList, "爬升 %d m" % done["climbed"])
		_add_label(%WorkoutList, "%d 步" % done["steps"] if stepped else "")
		_add_label(%WorkoutList, "步頻 %d" % done["cadence"] if stepped else "")
		_add_label(%WorkoutList, "心率 %d" % done["heart"] if done["heart"] > 0 else "")


func _fill_photos() -> void:
	_clear(%PhotoGrid)
	_waiting = Journal.photos()
	%PhotosTab.text = "照片 %d" % _waiting.size() if not _waiting.is_empty() else "照片"
	if not _waiting.is_empty():
		_add_photo(_waiting.pop_front())


func _add_photo(path: String) -> void:
	var image := Image.load_from_file(path)
	if not image or image.is_empty():
		return
	image.resize(THUMBNAIL.x, maxi(1, THUMBNAIL.x * image.get_height() / image.get_width()), Image.INTERPOLATE_BILINEAR)
	var button := TextureButton.new()
	button.custom_minimum_size = THUMBNAIL
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_COVERED
	button.texture_normal = ImageTexture.create_from_image(image)
	button.pressed.connect(open_photo.bind(path))
	%PhotoGrid.add_child(button)


func open_photo(path: String) -> void:
	var image := Image.load_from_file(path)
	if not image or image.is_empty():
		return
	%BigPhoto.texture = ImageTexture.create_from_image(image)
	%BigPhoto.visible = true


func _big_photo_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		%BigPhoto.visible = false
