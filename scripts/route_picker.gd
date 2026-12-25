class_name RoutePicker
extends VBoxContainer
## 選要走的路線:每條一顆按鈕,選中的反白;也在這裡匯入、更新與移除。
## 匯入與檢查更新的小按鈕放在頁面右上角的 %RouteTools。選擇存在 TripSetup.mountain。

signal changed

const ROW := 46
## 清單最多顯示幾條,再多就捲動。
const SHOWN := 4

## 目前開著的確認框。
var dialog: RouteDialog

var _group := ButtonGroup.new()
var _buttons := {}
var _locked := false
var _waiting: Array[String] = []
var _updates := RouteUpdates.new()
var _progress: Button      ## 正在下載的那一列

@onready var _empty := Label.new()
@onready var _scroll := ScrollContainer.new()
@onready var _list := VBoxContainer.new()
@onready var _import := _make_button("匯入路線")
@onready var _check := _make_button("檢查更新")


func _ready() -> void:
	_empty.text = "還沒有路線"
	add_child(_empty)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	_scroll.add_child(_list)
	var tools: Node = owner.get_node("%RouteTools")
	for made: Button in [_import, _check]:
		made.custom_minimum_size = Vector2(84, 28)
		made.add_theme_font_size_override("font_size", 15)
		tools.add_child(made)
	_import.name = "Import"
	_import.pressed.connect(_choose_files)
	_check.name = "Check"
	_check.pressed.connect(check_updates)
	add_child(_updates)
	get_window().files_dropped.connect(import_files)
	_fill()
	get_tree().process_frame.connect(_show_chosen, CONNECT_ONE_SHOT)   # 版面排好才知道位置


## 路線多時,開頁先捲到選中的那一條。
func _show_chosen() -> void:
	if is_inside_tree() and _buttons.has(TripSetup.mountain):
		_scroll.ensure_control_visible(_buttons[TripSetup.mountain])


func _make_button(text: String) -> Button:
	var made := Button.new()
	made.text = text
	made.theme_type_variation = "StepButton"
	made.custom_minimum_size.y = ROW
	return made


func _fill() -> void:
	for row in _list.get_children():
		row.free()
	_buttons = {}
	_progress = null
	var newer := RouteUpdates.waiting()
	for id: String in Mountains.ids():
		var row := HBoxContainer.new()
		_list.add_child(row)
		var choice := _make_button(Mountains.title(id))
		choice.name = id
		choice.toggle_mode = true
		choice.button_group = _group
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.button_pressed = id == TripSetup.mountain
		choice.disabled = _locked
		choice.pressed.connect(_choose.bind(id))
		row.add_child(choice)
		_buttons[id] = choice
		if newer.has(id):
			_add_update(row, newer[id], "更新")
		elif Mountains.pack(id).imported:
			var away := _make_button("還原" if Mountains.shipped(id) else "移除")
			away.name = "Remove"
			away.disabled = _locked
			away.pressed.connect(_ask_remove.bind(id))
			row.add_child(away)
	for id: String in newer:
		if not Mountains.has(id):
			var row := HBoxContainer.new()
			_list.add_child(row)
			var label := Label.new()
			label.text = newer[id]["name"]
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(label)
			_add_update(row, newer[id], "下載")
	var count := _list.get_child_count()
	_empty.visible = count == 0
	_scroll.visible = count > 0
	_scroll.custom_minimum_size.y = mini(count, SHOWN) * (ROW + 8) - 8
	_import.disabled = _locked
	_check.disabled = _locked


func _add_update(row: Node, item: Dictionary, text: String) -> void:
	var fetch := _make_button(text)
	fetch.name = "Update"
	fetch.disabled = _locked or not _updates.busy.is_empty()
	fetch.pressed.connect(_update.bind(item))
	row.add_child(fetch)
	if _updates.busy == item["id"]:
		_progress = fetch


func _process(_delta: float) -> void:
	if is_instance_valid(_progress):
		_progress.text = "%d%%" % _updates.percent


func check_updates() -> void:
	_check.disabled = true
	_check.text = "檢查中"
	var error := await _updates.check()
	_check.text = "檢查更新" if not error.is_empty() or not RouteUpdates.waiting().is_empty() else "已是最新"
	_fill()
	if not error.is_empty():
		_say(error, "", Callable())
		return
	await get_tree().process_frame   # 等清單排好
	var first := _list.find_child("Update", true, false) as Control
	if first:
		_scroll.ensure_control_visible(first)


## 下載後直接換上;會讓暫存接不上時先問。
func _update(item: Dictionary) -> void:
	if not _updates.busy.is_empty():
		return
	_updates.busy = item["id"]
	_fill()
	var result := await _updates.download(item)
	_fill()
	var pack: RoutePack = result["pack"]
	if not result["error"].is_empty():
		_say("%s\n%s" % [item["name"], result["error"]], "", Callable())
	elif _loses_save(pack):
		_say("更新「%s」後,未完成的行程無法接續。仍要更新?" % pack.name, "更新", _finish_update.bind(pack), RouteUpdates.discard.bind(pack.path))
	else:
		_finish_update(pack)


func _finish_update(pack: RoutePack) -> void:
	_install(pack, not Mountains.has(pack.id))
	RouteUpdates.discard(pack.path)


## 新版的路段不同時,舊的行程暫存接不上。
func _loses_save(pack: RoutePack) -> bool:
	return not TripSave.read(pack.id).is_empty() and pack.route().shape() != Mountains.shape(pack.id)


## 某條路線的按鈕;沒有時為 null。
func button(id: String) -> Button:
	return _buttons.get(id)


func titles() -> Array:
	return _buttons.values().map(func(b: Button) -> String: return b.text)


func _choose(id: String) -> void:
	if id != TripSetup.mountain:
		TripSetup.mountain = id
		changed.emit()


## 途中不能換路線,也不能匯入或移除。
func lock() -> void:
	_locked = true
	_fill()


func _choose_files() -> void:
	var files := FileDialog.new()
	files.use_native_dialog = true
	files.access = FileDialog.ACCESS_FILESYSTEM
	files.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	files.title = "匯入路線"
	files.filters = PackedStringArray(["*.zip;路線檔"])
	files.files_selected.connect(import_files)
	files.files_selected.connect(files.queue_free.unbind(1))
	files.canceled.connect(files.queue_free)
	add_child(files)
	files.popup_centered(Vector2i(900, 600))


## 一次可以匯入好幾個;要確認的一個一個問。
func import_files(paths: PackedStringArray) -> void:
	if _locked:
		return
	_waiting.append_array(Array(paths))
	if not is_instance_valid(dialog):
		_next()


func _next() -> void:
	while not _waiting.is_empty():
		var path: String = _waiting.pop_front()
		var found := Mountains.check(path)
		var pack: RoutePack = found["pack"]
		var old: RoutePack = found["old"]
		if not found["error"].is_empty():
			_say("%s\n%s" % [path.get_file(), found["error"]], "", Callable())
			return
		if old and old.imported:
			_say("把「%s」第 %d 版換成「%s」第 %d 版?" % [old.name, old.version, pack.name, pack.version]
					+ ("未完成的行程會無法接續。" if _loses_save(pack) else ""), "取代", _install.bind(pack))
			return
		if _loses_save(pack):
			_say("匯入「%s」後,未完成的行程無法接續。仍要匯入?" % pack.name, "匯入", _install.bind(pack))
			return
		if not _install(pack):
			return


## 裝好就選它(更新現有路線時不換)。失敗時已經開了說明,回傳 false。
func _install(pack: RoutePack, select := true) -> bool:
	var done := Mountains.install(pack)
	if done and select:
		TripSetup.mountain = pack.id
	_fill()
	changed.emit()
	if not done:
		_say("無法存入「%s」,請確認磁碟空間" % pack.name, "", Callable())
	return done


func _ask_remove(id: String) -> void:
	var kept := Mountains.shipped(id)
	if kept:
		_say("把「%s」換回遊戲隨附的第 %d 版?" % [Mountains.title(id), kept.version], "還原", _remove.bind(id))
	else:
		_say("移除「%s」?存檔與日誌會保留。" % Mountains.title(id), "移除", _remove.bind(id))


func _remove(id: String) -> void:
	var title := Mountains.title(id)
	var done := Mountains.remove(id)
	_fill()
	changed.emit()
	if not done:
		_say("無法移除「%s」,檔案可能正被其他程式使用" % title, "", Callable())


## 關掉後接著處理其餘等待匯入的檔案。
func _say(text: String, yes: String, action: Callable, refused := Callable()) -> void:
	dialog = RouteDialog.ask(owner if owner is Control else self, text, yes)
	dialog.answered.connect(func(agreed: bool) -> void:
		dialog = null
		if agreed:
			action.call()
		elif refused.is_valid():
			refused.call()
		if not dialog:
			_next())
