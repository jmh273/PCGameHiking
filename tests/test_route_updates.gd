extends GutTest
## 檢查更新與下載:用本機的小伺服器代替 GitHub。


## 每個網址回固定內容;cut 為只送一半就斷線。
class Server extends Node:
	var tcp := TCPServer.new()
	var pages := {}
	var asked: Array[String] = []
	var _open: Array[StreamPeerTCP] = []
	var _sending := {}   ## 連線 → 還沒送出的內容;分次送,才不會卡住同一條執行緒的下載

	func _ready() -> void:
		tcp.listen(0, "127.0.0.1")

	func root() -> String:
		return "http://127.0.0.1:%d/" % tcp.get_local_port()

	func _process(_delta: float) -> void:
		if tcp.is_connection_available():
			_open.append(tcp.take_connection())
		for peer: StreamPeerTCP in _open.duplicate():
			peer.poll()
			if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
				_open.erase(peer)
				_sending.erase(peer)
			elif _sending.has(peer):
				var sent: Array = peer.put_partial_data(_sending[peer].slice(0, 200000))
				_sending[peer] = _sending[peer].slice(sent[1])
				if _sending[peer].is_empty():
					peer.disconnect_from_host()
			elif peer.get_available_bytes() > 0:
				var path := peer.get_utf8_string(peer.get_available_bytes()).get_slice(" ", 1).trim_prefix("/")
				asked.append(path)
				var page: Dictionary = pages.get(path, {"code": 404, "body": PackedByteArray()})
				var body: PackedByteArray = page["body"]
				_sending[peer] = ("HTTP/1.1 %d X\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [page.get("code", 200), body.size()]).to_ascii_buffer() \
						+ (body.slice(0, body.size() / 2) if page.get("cut", false) else body)


var bundled := RoutePack.open("res://data/qilai").version   # 隨附的版本
var server: Server
var picker: RoutePicker
var page: Control
var urls: Array
var settings: String


func before_each() -> void:
	settings = Quality.path
	Quality.path = "user://test_updates_settings.cfg"
	urls = [RouteUpdates.list_url, RouteUpdates.files_url]
	server = Server.new()
	add_child_autofree(server)
	RouteUpdates.list_url = server.root() + "routes.json"
	RouteUpdates.files_url = server.root() + "files/"
	RouteUpdates.found = null
	TripSetup._mountain = "yushan"
	page = load("res://scenes/explore.tscn").instantiate()
	add_child_autofree(page)
	picker = page.get_node("%RoutePicker")


func after_each() -> void:
	await wait_process_frames(1)   # 離開下載完成的訊號,才能釋放畫面
	RouteUpdates.list_url = urls[0]
	RouteUpdates.files_url = urls[1]
	RouteUpdates.found = null
	for id: String in ["qilai", "test_new"]:
		Mountains.remove(id)
		TripSave.erase(id)
	TripSetup._mountain = "yushan"
	DirAccess.remove_absolute(Quality.path)
	Quality.path = settings


## 把一條路線放上伺服器,回傳清單中的一筆。
func _publish(id: String, version: int, change := Callable()) -> Dictionary:
	var source := RoutePack.open("res://data/qilai")
	var route: Dictionary = JSON.parse_string(source.read("route.json").get_string_from_utf8())
	var name := "奇萊南華" if id == "qilai" else "新的路線"
	route.merge({"id": id, "name": name}, true)
	if change.is_valid():
		change.call(route)
	var path := TripSave.folder.path_join("publish.zip")
	DirAccess.make_dir_recursive_absolute(TripSave.folder)
	RoutePack.write(path, {"format": 1, "id": id, "name": name, "version": version}, {"route.json": JSON.stringify(route).to_utf8_buffer(),
			"terrain.bin": source.read("terrain.bin"), "sights.json": "[]".to_utf8_buffer(), "credits.json": source.read("credits.json")})
	var bytes := FileAccess.get_file_as_bytes(path)
	server.pages["files/%s.zip" % id] = {"body": bytes}
	return {"id": id, "name": name, "version": version, "needs": 1, "size": bytes.size(), "sha256": FileAccess.get_sha256(path),
			"url": RouteUpdates.files_url + id + ".zip"}


func _list(items: Array) -> void:
	server.pages["routes.json"] = {"body": JSON.stringify({"format": 1, "routes": items}).to_utf8_buffer()}


func _fetch(id: String) -> void:
	await picker._update(RouteUpdates.waiting()[id])


func _said() -> String:
	return picker.dialog.find_child("Text", true, false).text if picker.dialog else ""


func test_update_replaces_bundled_and_can_be_undone():
	_list([_publish("qilai", bundled + 1), _publish("test_new", 1)])
	await picker.check_updates()
	assert_eq(RouteUpdates.waiting().keys(), ["qilai", "test_new"])
	assert_not_null(picker.button("qilai").get_parent().get_node_or_null("Update"))
	assert_null(picker.button("yushan").get_parent().get_node_or_null("Update"))
	assert_string_contains(Glyphs.texts_in(page), "新的路線")
	await _fetch("qilai")
	assert_eq(_said(), "")
	assert_eq(Mountains.pack("qilai").version, bundled + 1)
	assert_eq(TripSetup.mountain, "yushan", "更新別條不換選取")
	assert_eq(DirAccess.get_files_at(Mountains.imported + "-download").size(), 0, "不留下載的檔案")
	assert_eq(picker.button("qilai").get_parent().get_node("Remove").text, "還原")
	picker.button("qilai").get_parent().get_node("Remove").pressed.emit()
	assert_string_contains(_said(), "第 %d 版" % bundled)
	picker.dialog.close(true)
	assert_eq(Mountains.pack("qilai").version, bundled)
	await _fetch("test_new")
	assert_eq(TripSetup.mountain, "test_new", "新路線下載後就選它")
	assert_eq(Glyphs.missing(load("res://assets/fonts/NotoSansTC.ttf"), Glyphs.texts_in(page)), "")


func test_new_route_is_scrolled_into_view():
	var item := _publish("test_new", 1)
	_list([item, item.merged({"id": "test_more"}, true)])
	await picker._updates.check()
	await _fetch("test_new")
	picker._scroll.scroll_vertical = 0
	await picker.check_updates()
	await wait_process_frames(2)
	assert_gt(picker._scroll.scroll_vertical, 0, "裝了八條,新的排最後,要捲動才看得到")
	var first: Control = picker._list.find_child("Update", true, false)
	assert_true(picker._scroll.get_global_rect().encloses(first.get_global_rect()))


func test_nothing_new():
	_list([_publish("qilai", bundled)])
	await picker.check_updates()
	assert_eq(RouteUpdates.waiting(), {})
	assert_eq(picker.owner.get_node("%RouteTools/Check").text, "已是最新")


func test_nothing_is_asked_before_pressing():
	await wait_seconds(0.5)
	assert_eq(server.asked, [] as Array[String])
	_list([])
	await picker.check_updates()
	assert_eq(server.asked, ["routes.json"] as Array[String], "伺服器確實收得到")


func test_list_that_cannot_be_read():
	server.pages["routes.json"] = {"body": "壞掉".to_utf8_buffer()}
	assert_eq(await picker._updates.check(), RouteUpdates.BAD_LIST)
	server.pages.erase("routes.json")
	assert_eq(await picker._updates.check(), RouteUpdates.BAD_LIST)
	var port := server.root()
	server.tcp.stop()
	RouteUpdates.list_url = port + "routes.json"
	await picker.check_updates()
	assert_eq(_said(), RouteUpdates.OFFLINE)
	assert_false(picker.owner.get_node("%RouteTools/Check").disabled, "可以再試")


func test_bad_downloads_change_nothing():
	var good := _publish("qilai", bundled + 1)
	for case: Array in [["cut", RouteUpdates.BROKEN], ["hash", RouteUpdates.BROKEN], ["missing", RouteUpdates.BROKEN],
			["version", RouteUpdates.BAD_LIST], ["needs", RoutePack.NEEDS_UPDATE], ["good", ""]]:
		var item := good.duplicate()
		server.pages["files/qilai.zip"].erase("cut")
		match case[0]:
			"cut": server.pages["files/qilai.zip"]["cut"] = true
			"hash": item["sha256"] = "0".repeat(64)
			"missing": item["url"] = RouteUpdates.files_url + "none.zip"
			"version": item["version"] = bundled + 2
			"needs": item["needs"] = RoutePack.FORMAT + 1
		_list([item])
		await picker._updates.check()
		await _fetch("qilai")
		assert_eq(_said(), "奇萊南華\n" + case[1] if case[1] else "", case[0])
		assert_eq(Mountains.pack("qilai").version, bundled + 1 if case[0] == "good" else bundled, case[0])
		assert_eq(DirAccess.get_files_at(Mountains.imported + "-download").size() if DirAccess.dir_exists_absolute(Mountains.imported + "-download") else 0, 0, case[0])
		if picker.dialog:
			picker.dialog.close(false)


func test_only_files_of_this_project_are_listed():
	var item := _publish("qilai", bundled + 1)
	_list([item.merged({"url": "https://example.com/qilai.zip"}, true), item.merged({"id": "../x"}, true), {"id": "qilai"}, 5])
	assert_eq(await picker._updates.check(), "")
	assert_eq(RouteUpdates.waiting(), {})


func test_update_asks_when_the_saved_trip_would_be_lost():
	TripSave.write("qilai", {"km": "1.0K"})
	_list([_publish("qilai", bundled + 1, func(route: Dictionary) -> void:
		var last: int = route["segments"].size() - 1
		route["segments"].insert(0, route["segments"].pop_at(last)))])
	await picker._updates.check()
	await _fetch("qilai")
	assert_string_contains(_said(), "無法接續")
	picker.dialog.close(false)
	assert_eq(Mountains.pack("qilai").version, bundled)
	assert_eq(TripSave.read("qilai").get("km"), "1.0K")
	await _fetch("qilai")
	picker.dialog.close(true)
	assert_eq(Mountains.pack("qilai").version, bundled + 1)
	assert_eq(TripSave.read("qilai"), {})
