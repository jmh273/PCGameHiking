extends Node
## 打包版檢查用:以 `-- --smoke=<輸出檔>` 啟動時,走正常主場景並把結果寫成 JSON,最後按下「離開」結束。
## 加上 `--shots=<資料夾>` 會另存兩個畫面的截圖(需要視窗模式)。

const FRAMES := 5


func _ready() -> void:
	var output := _argument("--smoke=")
	if output.is_empty():
		queue_free()
		return
	_run.call_deferred(output, _argument("--shots="))


func _argument(prefix: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefix):
			return argument.trim_prefix(prefix)
	return ""


func _run(output: String, shots: String) -> void:
	Journal.use("user://smoke_journal.json", "user://smoke_photos")
	Quality.path = "user://smoke_settings.cfg"   # 不受玩家選的控制方式影響
	TripSave.folder = "user://smoke_saves"
	Mountains.imported = "user://smoke_routes"
	for id: String in Mountains.ids():
		TripSave.erase(id)
	DirAccess.remove_absolute(Journal.path)
	TripSetup.mountain = Mountains.DEFAULT
	await _settle()
	var menu := get_tree().current_scene
	var version: String = menu.get_node("%Version").text.trim_prefix("v")
	await _shot(shots, "menu")
	menu.get_node("%CreditsButton").pressed.emit()
	await _settle()
	await _shot(shots, "credits")
	var page: Control = menu.get_node("%CreditsPage")
	var font: Font = page.get_theme_default_font()
	var scene := menu.scene_file_path
	var credits_visible := page.is_visible_in_tree()
	var credits_count := page.get_node("%List").get_child_count()
	var missing := Glyphs.missing(font, Glyphs.texts_in(menu))
	page.closed.emit()
	var watch := await _watch(menu, shots)
	var routes := await _routes(menu, shots)
	menu = get_tree().current_scene
	var trail := await _walk(menu, shots)
	menu = get_tree().current_scene
	var journal := await _journal(menu, shots)
	var explore := await _explore(menu, shots)
	menu = get_tree().current_scene
	var tour := await _tour(menu, shots)
	menu = get_tree().current_scene
	var report := {
		"version": version,
		"scene": scene,
		"credits_visible": credits_visible,
		"credits_count": credits_count,
		"font": font.get_font_name(),
		"missing_glyphs": missing + watch["missing_glyphs"] + routes["missing_glyphs"] + trail["missing_glyphs"] + journal["missing_glyphs"] + explore["missing_glyphs"] + tour["missing_glyphs"],
		"journal": journal,
		"trail": trail,
		"watch": watch,
		"explore": explore,
		"tour": tour,
		"routes": routes,
		"user_dir": OS.get_user_data_dir(),
		"files": _files("res://"),
		"renderer": RenderingServer.get_current_rendering_method(),
	}
	var file := FileAccess.open(output, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	menu.get_node("%QuitButton").pressed.emit()


## 由遊戲開啟手錶連線程式:要真的找過一次手錶(沒有藍牙也算),關掉後也要自己結束。
func _watch(menu: Node, shots: String) -> Dictionary:
	menu.get_node("%SettingsButton").pressed.emit()
	var page: Control = menu.get_node("%SettingsPage")
	var steps: StepInput = page.get_node("%Steps")
	page.get_node("%StepsWatch").pressed.emit()
	var until := Time.get_ticks_msec() + 30000
	while not steps.connected and steps.tries == 0 and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	await _shot(shots, "watch")
	menu._show_page(page, false, menu.get_node("%SettingsButton"))   # 狀態不可蓋住按鈕;打包版的版面可能和開發版不同
	await _settle()
	var covered: bool = menu.get_node("%Device").get_global_rect().intersects(menu.get_node("%SettingsButton").get_global_rect())
	await _shot(shots, "device")
	var result := {"covered": covered, "searched": steps.connected or steps.tries > 0, "bluetooth": steps.bluetooth, "text": page.get_node("%StepsState").text,
			"missing_glyphs": Glyphs.missing(page.get_theme_default_font(), Glyphs.texts_in(page))}
	page.get_node("%StepsOff").pressed.emit()
	page.closed.emit()
	until = Time.get_ticks_msec() + 12000
	while WatchLink.running() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	result["closed"] = not WatchLink.running()
	return result


## 把玉山改個 id 另做成路線包,在探索地圖匯入再移除。
func _routes(menu: Node, shots: String) -> Dictionary:
	var result := {"ids": Mountains.ids(), "photo": Sights.photo("yushan", "sunrise") != null, "imported": "", "error": "", "removed": false, "online": "", "missing_glyphs": ""}
	var from := Mountains.pack(Mountains.DEFAULT)
	if not from:
		return result
	var route: Dictionary = JSON.parse_string(from.read("route.json").get_string_from_utf8())
	route.merge({"id": "smoke_route", "name": "測試路線"}, true)
	var made := "user://smoke_route.zip"
	RoutePack.write(made, {"format": RoutePack.FORMAT, "id": "smoke_route", "name": "測試路線", "version": 1},
			{"route.json": JSON.stringify(route).to_utf8_buffer(), "terrain.bin": from.read("terrain.bin"),
			"sights.json": "[]".to_utf8_buffer(), "credits.json": from.read("credits.json")})
	var menu_path := menu.scene_file_path
	menu.get_node("%ExploreButton").pressed.emit()
	await get_tree().scene_changed
	await _settle()
	var page := get_tree().current_scene
	var picker: RoutePicker = page.get_node("%RoutePicker")
	picker.import_files([made])
	await _settle()
	await _shot(shots, "routes")
	result["missing_glyphs"] = Glyphs.missing(ThemeDB.get_project_theme().default_font, Glyphs.texts_in(page))
	if picker.dialog:
		result["error"] = picker.dialog.find_child("Text", true, false).text
	else:
		result["imported"] = page.get_node("%Map").route.id
		RouteUpdates.found = [{"id": "qilai", "name": "奇萊南華", "version": 1000}, {"id": "smoke_new", "name": "新路線", "version": 1}]
		picker._fill()
		await _settle()
		await _shot(shots, "updates")
		result["missing_glyphs"] += Glyphs.missing(ThemeDB.get_project_theme().default_font, Glyphs.texts_in(page))
		result["online"] = await picker._updates.check()   # 真的連一次 GitHub
		RouteUpdates.found = null
		picker._ask_remove("smoke_route")
		await _settle()
		await _shot(shots, "remove")
		picker.dialog.close(true)
		result["removed"] = not Mountains.has("smoke_route") and TripSetup.mountain == Mountains.DEFAULT
	DirAccess.remove_absolute(made)
	get_tree().change_scene_to_file(menu_path)
	await get_tree().scene_changed
	return result


## 按「開始」走一小段,再回到主選單。
func _walk(menu: Node, shots: String) -> Dictionary:
	var menu_path := menu.scene_file_path
	menu.get_node("%StartButton").pressed.emit()
	await get_tree().scene_changed
	await _settle()
	var prepare := get_tree().current_scene
	await _shot(shots, "prepare")
	var font := ThemeDB.get_project_theme().default_font
	var missing := Glyphs.missing(font, Glyphs.texts_in(prepare))
	if prepare.get_node("%GoButton").disabled:   # 裝備資料讀不到,交給檢查腳本回報
		var reason: String = prepare.get_node("%Weight").text
		get_tree().change_scene_to_file(menu_path)
		await get_tree().scene_changed
		return {"scene": reason, "km": -1.0, "elevation": 0.0, "missing_glyphs": ""}
	TripSetup.weather = Weather.new(1)
	prepare.get_node("%GoButton").pressed.emit()
	await get_tree().scene_changed
	var game := get_tree().current_scene
	var trail_path := game.scene_file_path
	if not game.journey:   # 路線資料讀不到,交給檢查腳本回報
		get_tree().change_scene_to_file(menu_path)
		await get_tree().scene_changed
		return {"scene": trail_path, "km": -1.0, "elevation": 0.0, "missing_glyphs": ""}
	if not game.is_playable:
		await game.playable
	await _shot(shots, "trail")
	var hud := game.get_node("%Hud")
	game.expedition.weather.hours.fill(Weather.Kind.CLEAR)
	hud._card_wait = 0.0
	hud.refresh(0.0)
	await _settle()
	await _shot(shots, "sight")
	game.expedition.set_pace(Journey.PLAYER_PACE)
	game.expedition.advance(90.0)
	hud.show_all = true
	hud.refresh(0.0)
	await _settle()
	var here: Dictionary = game.journey.current()
	var signs := ""
	for label: Label3D in get_tree().get_nodes_in_group("sign_labels"):
		signs += label.text
	var result := {
		"scene": trail_path,
		"km": here["km"],
		"elevation": here["position"].y,
		"elevation_text": hud.get_node("%Elevation").text,
		"stamina": game.expedition.state.stamina,
		"gear_kg": game.expedition.gear.weight(),
		"retreat": _retreat(game),
		"missing_glyphs": missing + Glyphs.missing(font, Glyphs.texts_in(game) + signs),
	}
	hud.leave_confirmed.emit()
	await get_tree().scene_changed
	return result


## 觀察登山口的風光,確認日誌頁打得開而且記得住。
func _journal(menu: Node, shots: String) -> Dictionary:
	menu.get_node("%JournalButton").pressed.emit()
	await _settle()
	await _shot(shots, "journal")
	var page: Control = menu.get_node("%JournalPage")
	var result := {"tab": page.get_node("%SightsTab").text, "trips": Journal.trips().size(),
			"missing_glyphs": Glyphs.missing(page.get_theme_default_font(), Glyphs.texts_in(page))}
	page.closed.emit()
	DirAccess.remove_absolute(Journal.path)
	return result


## 健身模式:從主峰出發,切換視角並放一次空拍機。
func _explore(menu: Node, shots: String) -> Dictionary:
	var menu_path := menu.scene_file_path
	menu.get_node("%ExploreButton").pressed.emit()
	await get_tree().scene_changed
	await _settle()
	var page := get_tree().current_scene
	var font := ThemeDB.get_project_theme().default_font
	var result := {"line": "", "height": 0.0, "landed": false, "missing_glyphs": Glyphs.missing(font, Glyphs.texts_in(page))}
	if page.get_node("%GoButton").disabled:   # 路線資料讀不到,交給檢查腳本回報
		get_tree().change_scene_to_file(menu_path)
		await get_tree().scene_changed
		return result
	page.get_node("%WeatherFair").button_pressed = true   # 空拍機要好天氣才能飛
	page.get_node("%Map").choose(RouteNetwork.MAIN, 1e9)
	await _shot(shots, "explore")
	page.get_node("%GoButton").pressed.emit()
	await get_tree().scene_changed
	var game := get_tree().current_scene
	if not game.is_playable:
		await game.playable
	game.set_process(false)
	var hud := game.get_node("%Hud")
	var camera: CameraRig = game.get_node("%Camera")
	result["line"] = hud.shown_place
	for view: int in [CameraRig.View.POV, CameraRig.View.DRONE, CameraRig.View.FOLLOW]:
		camera.set_view(view)
		game._update_view(0.0)
		await _settle()
		await _shot(shots, "view%d" % view)
	hud.refresh(0.0)
	hud.call_drone()
	var drone: Drone = game.get_node("%Drone")
	for i in 130:
		if not drone.flying:
			break
		game._process(0.5)
		result["height"] = maxf(result["height"], camera.position.y - game.get_node("%Hiker").position.y)
		if i in [3, 7, 10, 28, 46, 64, 82]:
			await _settle()
			await _shot(shots, "drone%d" % i)
	result["landed"] = not drone.flying
	result["missing_glyphs"] += Glyphs.missing(font, Glyphs.texts_in(game))
	hud.leave_confirmed.emit()
	await get_tree().scene_changed
	return result


## 路線導覽:由主選單進入,快轉播完,要自己回到選路線的頁面。curated 為讀到了編排檔。
func _tour(menu: Node, shots: String) -> Dictionary:
	var menu_path := menu.scene_file_path
	menu.get_node("%TourButton").pressed.emit()
	await get_tree().scene_changed
	await _settle()
	var page := get_tree().current_scene
	var font := ThemeDB.get_project_theme().default_font
	var result := {"curated": not Tour.load_picks(TripSetup.mountain).is_empty(), "scenes": 0, "returned": false,
			"missing_glyphs": Glyphs.missing(font, Glyphs.texts_in(page))}
	await _shot(shots, "tour")
	if not page.get_node("%GoButton").disabled:
		page.get_node("%GoButton").pressed.emit()
		await get_tree().scene_changed
		var game := get_tree().current_scene
		if not game.is_playable:
			await game.playable
		game.set_process(false)
		var show: TourShow = game.get_node("%Tour")
		var state := {"done": false}
		show.finished.connect(func() -> void: state["done"] = true)
		var last := -1
		for i in 400:
			if show.index != last:
				last = show.index
				result["scenes"] += 1
				result["missing_glyphs"] += Glyphs.missing(font, Glyphs.texts_in(show))
				if last in [0, 5]:
					show.advance(2.0)
					await _settle()
					await _shot(shots, "tour%d" % last)
			show.advance(0.5)
			if state["done"]:
				break
		if state["done"]:
			await get_tree().scene_changed
			result["returned"] = get_tree().current_scene.get_node_or_null("%GoButton") != null
	get_tree().change_scene_to_file(menu_path)
	await get_tree().scene_changed
	return result


## 撤退回登山口,確認行程會結束並顯示結算。
func _retreat(game: Node) -> Dictionary:
	var hud := game.get_node("%Hud")
	hud.get_node("%RetreatButton").button_pressed = true
	var ways := hud.get_node("%WayRows")
	if ways.get_child_count() > 0:
		ways.get_child(0).pressed.emit()
	for i in 60:
		game.expedition.set_pace(Journey.Pace.NORMAL)
		game.expedition.advance(10.0)
	return {"shown": hud.get_node("%Summary").visible, "title": hud.get_node("%SummaryTitle").text,
			"score": game.expedition.result()["score"], "events": hud.get_node("%Timeline").get_child_count() / 2}


## 執行檔內含的所有檔案,供檢查是否混入測試或開發工具。
func _files(folder: String) -> Array:
	var found := []
	for file in DirAccess.get_files_at(folder):
		found.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		found.append_array(_files(folder.path_join(sub)))
	return found


func _settle() -> void:
	for i in FRAMES:
		await get_tree().process_frame


func _shot(folder: String, title: String) -> void:
	if folder.is_empty():
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join(title + ".png"))
