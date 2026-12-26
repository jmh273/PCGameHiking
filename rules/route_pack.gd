class_name RoutePack
extends RefCounted
## 一條路線的所有資料:zip 路線包,或開發時的 data/<id>/ 資料夾。只含資料,不含程式。

## 這版遊戲讀得懂的最新格式。2:岩塔(tower)、石頭排字(stones)與只到山腳的目標(foot)。3:拉繩攀爬(rope)。
## 4:合歡、嘉明湖與南橫的地景與建物:枕木階梯(sleepers)、崩壁稜緣(scarp)、箭竹隧道(bamboo)、路口的公路(roadside)、
## 高山湖(lake)、枯白的圓柏(silverwood)、亂石堆(boulders)、測繪的崩壁範圍(screes)、柏油與水泥路面、人工階梯(log_stairs、maya_stairs)、遠處的公路(far_road)、
## 隧道(tunnel)、明隧道(rock_shed)、鋼便橋(steel_bridge)、木棧階(plank_steps)、岩壁護網(net_nanheng)與雲海(cloud_sea)。
## 5:泥水的小池(lake 的 muddy)。
const FORMAT := 5
const ID := "^[a-z][a-z0-9_]{0,31}$"
const MOST_BYTES := 200 * 1024 * 1024
const LONGEST_NAME := 16
const FILES := ["route.json", "terrain.bin", "sights.json", "credits.json"]
const CREDIT := ["name", "author", "source", "license"]
## 這版遊戲做得出來的設施、建物與路面。
const FEATURES := ["bridge", "suspension", "cliff", "chain", "shelter", "poles", "railing", "guardrail", "waterfall", "slide", "unbroken", "tower",
		"stones", "rope", "sleepers", "scarp", "bamboo", "roadside", "lake", "silverwood", "boulders", "log_stairs", "maya_stairs",
		"far_road", "tunnel", "steel_bridge", "rock_shed", "plank_steps", "net_nanheng", "cloud_sea"]
const BUILDINGS := ["pavilion", "pavilion_deck", "lodge", "station", "shrine", "temple", "plaza", "jiujiu", "zhongba", "rack", "panels", "depot",
		"tianchi", "monument", "stone_gate", "heishuitang", "pond", "chenggong", "qilai_lodge", "hehuan_north_gate",
		"microwave_reflector", "west_peak_notice", "mud_pond", "xiangyang_gate", "xiangyang_deck", "xiangyang_hut", "xiangyang_tree",
		"jiaming_rock", "jiaming_hut", "jiaming_view", "jiaming_welcome", "hehuan_park_stone", "hehuan_kunyang", "hehuan_pillar",
		"hehuan_gate", "hehuan_wuling", "hehuan_wuling_frame", "hehuan_wuling_top", "hehuan_forest_sign", "hehuan_songxue",
		"hehuan_ski_lodge", "hehuan_visitor", "hehuan_post", "hehuan_shutters", "hehuan_jian", "hehuan_ledge", "hehuan_crag",
		"hehuan_bunker", "hehuan_deck", "hehuan_lift", "hehuan_barracks", "jinjing_board", "giant_hemlock", "fallen_giant", "u_tree",
		"kuha_hut", "taguan_wall", "octopus_tree", "red_snag", "daguan_post", "log_stools", "control_booth", "yakou_lot", "slate_crag",
		"ling_stone"]
const SURFACES := ["road", "forest", "grass", "rubble", "scree", "rock", "asphalt", "concrete", "highway"]

const NOT_A_PACK := "這不是路線檔"
const NEEDS_UPDATE := "這條路線需要較新的遊戲,請先更新遊戲"
const INCOMPLETE := "路線檔不完整,請重新取得:%s"
const WRONG := "路線資料有誤:%s"

var id: String
var name: String
var version: int
var order: int
var path: String
## 由玩家匯入,可以移除。
var imported := false
var info: Dictionary


## 只讀 pack.json;不是路線包或格式較新時為 null。
static func open(from: String) -> RoutePack:
	var pack := RoutePack.new()
	pack.path = from
	var data: Variant = _json(pack.read("pack.json"))
	if not data is Dictionary or not _is_number(data.get("format")) or int(data["format"]) < 1 or int(data["format"]) > FORMAT:
		return null
	if not data.get("id") is String or not data.get("name") is String or not _is_number(data.get("version")):
		return null
	if not RegEx.create_from_string(ID).search(data["id"]) or data["name"].strip_edges().is_empty():
		return null
	pack.info = data
	pack.id = data["id"]
	pack.name = data["name"]
	pack.version = int(data["version"])
	pack.order = int(data["order"]) if _is_number(data.get("order")) else 1000
	return pack


## open() 打不開的原因。
static func why_not(from: String) -> String:
	var pack := RoutePack.new()
	pack.path = from
	var data: Variant = _json(pack.read("pack.json"))
	return NEEDS_UPDATE if data is Dictionary and _is_number(data.get("format")) and data["format"] > FORMAT else NOT_A_PACK


## 沒有這個檔時為空的。
func read(file: String) -> PackedByteArray:
	if path.get_extension() != "zip":
		var whole := path.path_join(file)
		return FileAccess.get_file_as_bytes(whole) if FileAccess.file_exists(whole) else PackedByteArray()
	var zip := ZIPReader.new()
	if not FileAccess.file_exists(path) or zip.open(path) != OK:
		return PackedByteArray()
	var bytes := zip.read_file(file) if zip.file_exists(file) else PackedByteArray()
	zip.close()
	return bytes


func route() -> RouteNetwork:
	var data: Variant = _json(read("route.json"))
	return RouteNetwork.from_data(data) if data is Dictionary else null


func terrain() -> TerrainData:
	return TerrainData.from_bytes(read("terrain.bin"))


func sights() -> Array:
	var data: Variant = _json(read("sights.json"))
	return data if data is Array else []


func credits() -> Array:
	var data: Variant = _json(read("credits.json"))
	return data if data is Array else []


func photo(sight: String) -> PackedByteArray:
	return read("photos/%s.jpg" % sight)


## 寫成路線包。files 是 檔名 → 內容,不含 pack.json;雜湊在這裡補上。
static func write(to: String, about: Dictionary, files: Dictionary) -> Error:
	var hashes := {}
	for file: String in files:
		hashes[file] = _hash(files[file])
	var full := about.merged({"files": hashes}, true)
	for key: String in ["format", "version", "order"]:   # 由 JSON 讀進來的是小數
		if full.has(key):
			full[key] = int(full[key])
	var all := {"pack.json": JSON.stringify(full, "  ").to_utf8_buffer()}
	all.merge(files)
	var zip := ZIPPacker.new()
	var error := zip.open(to)
	for file: String in all:
		if error == OK:
			error = zip.start_file(file)
		if error == OK:
			error = zip.write_file(all[file])
		if error == OK:
			error = zip.close_file()
	var closed := zip.close()
	return error if error != OK else closed


## 完整檢查,通過時為空字串。匯入與打包時用;遊戲載入時不再檢查。
func problem() -> String:
	var sizes := FileAccess.open(path, FileAccess.READ) if path.get_extension() == "zip" else null
	if sizes and sizes.get_length() > MOST_BYTES:
		return NOT_A_PACK
	var bad := _damaged()
	if not bad.is_empty():
		return INCOMPLETE % bad
	var data: Variant = _json(read("route.json"))
	if not data is Dictionary:
		return WRONG % "route.json"
	if data.get("id") != id or data.get("name") != name:
		return WRONG % "route.json 與 pack.json 的 id 或名稱不同"
	if name.length() > LONGEST_NAME:
		return WRONG % ("名稱超過 %d 個字" % LONGEST_NAME)
	bad = _route_problem(data)
	if bad == NEEDS_UPDATE:
		return bad
	if bad.is_empty():
		bad = _path_problem(RouteNetwork.from_data(data))
	if bad.is_empty():
		bad = _sights_problem(data)
	if bad.is_empty():
		bad = _credits_problem()
	return "" if bad.is_empty() else WRONG % bad


## 缺少或與雜湊不符的檔名。資料夾沒有雜湊,只看有沒有檔。
func _damaged() -> String:
	var hashes: Variant = info.get("files", {})
	if not hashes is Dictionary:
		return "pack.json"
	var needed := FILES.duplicate()
	for file: String in hashes:
		if file not in needed:
			needed.append(file)
	for file: String in needed:
		var bytes := read(file)
		if bytes.is_empty() or path.get_extension() == "zip" and hashes.get(file) != _hash(bytes):
			return file
	return ""


static func _hash(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		context.update(bytes)
	return context.finish().hex_encode()


static func _json(bytes: PackedByteArray) -> Variant:
	var json := JSON.new()
	return json.data if not bytes.is_empty() and json.parse(bytes.get_string_from_utf8()) == OK else null


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)


static func _are_numbers(value: Variant, count := -1) -> bool:
	return value is Array and (count < 0 or value.size() == count) and value.all(_is_number)


## 每一項都要有的欄位:text、number、flag。回傳有問題的地方。
static func _fields(data: Dictionary, list: String, texts: Array, numbers: Array, flags := []) -> String:
	var items: Variant = data.get(list, [])
	if not items is Array:
		return list
	for i in items.size():
		var item: Variant = items[i]
		var where := "%s 第 %d 項" % [list, i + 1]
		if not item is Dictionary:
			return where
		for key: String in texts:
			if not item.get(key) is String or item[key].is_empty():
				return "%s 的 %s" % [where, key]
		for key: String in numbers:
			if not _is_number(item.get(key)):
				return "%s 的 %s" % [where, key]
		for key: String in flags:
			if not item.get(key) is bool:
				return "%s 的 %s" % [where, key]
	return ""


## 欄位齊全、代號都對得上。之後才能安心建立 RouteNetwork。
static func _route_problem(data: Dictionary) -> String:
	for list: String in ["lines", "places", "segments"]:
		if not data.get(list) is Array or data[list].is_empty():
			return list
	var checks := [
		_fields(data, "lines", ["id", "name"], []),
		_fields(data, "places", ["id", "name", "kind", "line"], ["km"], ["fork"]),
		_fields(data, "segments", ["from", "to", "line"], ["minutes", "minutes_back"]),
		_fields(data, "branches", ["at", "name"], [], ["open"]),
		_fields(data, "sections", ["line", "surface"], ["from", "to"]),
		_fields(data, "features", ["line", "kind"], ["from", "to"]),
		_fields(data, "scrub", ["line"], ["from", "to", "up", "down"]),
		_fields(data, "groves", ["line"], ["from", "to", "reach"]),
		_fields(data, "cuts", ["line"], ["from", "to"]),
		_fields(data, "buildings", ["at", "kind"], ["radius", "x", "y", "z"]),
		_fields(data, "peaks", ["name"], ["x", "y", "z"]),
	]
	for found: String in checks:
		if not found.is_empty():
			return found
	if not _is_number(data.get("treeline", 0)) or not data.get("strata", false) is bool:
		return "treeline 或 strata"
	var lines := {}
	for line: Dictionary in data["lines"]:
		if lines.has(line["id"]) or not _is_number(line.get("restart", 0)):
			return "lines 的 %s" % line["id"]
		lines[line["id"]] = true
	if data["lines"][0]["id"] != RouteNetwork.MAIN:
		return "lines 的第一項要是 main"
	for list: String in ["places", "segments", "sections", "features", "scrub", "groves", "cuts"]:
		for item: Dictionary in data.get(list, []):
			if not lines.has(item["line"]):
				return "%s 的 line:%s" % [list, item["line"]]
	var places := {}
	for place: Dictionary in data["places"]:
		if places.has(place["id"]) or not _is_number(place.get("height", 0)):
			return "places 的 %s" % place["id"]
		for flag: String in ["start", "goal", "exit", "peak", "hut", "boulder", "trig", "foot", "slant_frame", "plate", "green"]:
			if not place.get(flag, false) is bool:
				return "places 的 %s" % place["id"]
		places[place["id"]] = true
	for segment: Dictionary in data["segments"]:
		var title := "%s 到 %s 的路段" % [segment["from"], segment["to"]]
		if not places.has(segment["from"]) or not places.has(segment["to"]) or segment["minutes"] <= 0 or segment["minutes_back"] <= 0:
			return title
		var points: Variant = segment.get("points")
		if not points is Array or points.size() < 2 or not points.all(_are_numbers.bind(4)):
			return title
		for i in range(1, points.size()):
			if points[i][3] < points[i - 1][3]:
				return title + ":里程倒退"
	for list: String in ["branches", "buildings"]:
		for item: Dictionary in data.get(list, []):
			if not places.has(item["at"]):
				return "%s 的 at:%s" % [list, item["at"]]
	for branch: Dictionary in data.get("branches", []):
		if not _are_numbers(branch.get("direction"), 2) or branch["open"] and not lines.has(branch.get("line")):
			return "branches 的 %s" % branch["name"]
	for feature: Dictionary in data.get("features", []):
		if feature["kind"] not in FEATURES:
			return NEEDS_UPDATE
		if feature["kind"] == "slide" and not (_is_number(feature.get("up")) and _is_number(feature.get("down"))):
			return "features 的 slide"
		if feature["kind"] == "rope" and not (feature.get("side") is float and feature.get("walls") is Array and feature["walls"].all(_are_numbers.bind(2))):
			return "features 的 rope"
		if feature["kind"] == "roadside" and not (_is_number(feature.get("half")) and feature.get("path") is Array and feature["path"].size() >= 2 and feature["path"].all(_are_numbers.bind(3))):
			return "features 的 roadside"
		if feature["kind"] == "scarp" and not _is_number(feature.get("side")) or feature["kind"] in ["scarp", "sleepers"] and not _is_number(feature.get("rope", 0)):
			return "features 的 %s" % feature["kind"]
		if feature["kind"] == "net_nanheng" and not _is_number(feature.get("side")):
			return "features 的 net_nanheng"
		if feature["kind"] == "plank_steps" and not (feature.get("rope", []) is Array and feature.get("rope", []).all(_are_numbers.bind(2))):
			return "features 的 plank_steps"
		if feature["kind"] == "cloud_sea" and not (_is_number(feature.get("level")) and _is_number(feature.get("reach")) and _are_numbers(feature.get("at"), 2)):
			return "features 的 cloud_sea"
		if feature["kind"] == "stones" and not (_are_numbers(feature.get("at"), 2) and _are_numbers(feature.get("up"), 2) and _is_number(feature.get("radius"))):
			return "features 的 stones"
		if feature["kind"] == "tower" and not (feature.get("ring") is Array and feature["ring"].size() >= 12 and feature["ring"].all(_are_numbers.bind(3)) \
				and _are_numbers(feature.get("top"), 3)):
			return "features 的 tower"
		if feature["kind"] == "boulders" and not _is_number(feature.get("reach")):
			return "features 的 boulders"
		if feature["kind"] == "lake" and not (feature.get("ring") is Array and feature["ring"].size() >= 12 and feature["ring"].all(_are_numbers.bind(2)) \
				and _is_number(feature.get("level")) and _is_number(feature.get("clear", 0)) and feature.get("muddy", false) is bool):
			return "features 的 lake"
		if feature["kind"] == "far_road" and not (feature.get("paths") is Array and feature["paths"].all(func(path: Variant) -> bool: return path is Array and path.size() >= 2 and path.all(_are_numbers.bind(2)))):
			return "features 的 far_road"
		if feature["kind"] == "waterfall" and not (feature.get("drops") is Array and not feature["drops"].is_empty() and feature["drops"].all(_are_numbers.bind(3))):
			return "features 的 waterfall"
	var screes: Variant = data.get("screes", [])
	if not screes is Array or not screes.all(func(s: Variant) -> bool: return s is Dictionary and s.get("ring") is Array \
			and s["ring"].size() >= 3 and s["ring"].all(_are_numbers.bind(2)) and s.get("pale", false) is bool):
		return "screes"
	for building: Dictionary in data.get("buildings", []):
		if building["kind"] not in BUILDINGS:
			return NEEDS_UPDATE
		if not _are_numbers(building.get("facing"), 2) or Vector2(building["facing"][0], building["facing"][1]).is_zero_approx() \
				or not _is_number(building.get("clear", 0)):
			return "buildings 的 %s" % building["at"]
		if building["kind"] == "hehuan_post" and not building.get("text") is String \
				or building["kind"] == "hehuan_barracks" and not (building.get("blocks") is Array and building["blocks"].all(_are_numbers.bind(5))):
			return "buildings 的 %s" % building["kind"]
	for section: Dictionary in data.get("sections", []):
		if section["surface"] not in SURFACES:
			return NEEDS_UPDATE
	return ""


## 路線走得通,而且都在地形範圍內。
func _path_problem(network: RouteNetwork) -> String:
	var ground := terrain()
	if not ground:
		return "terrain.bin"
	var area := Rect2(Vector2.ZERO, ground.size())
	for i in network.segments.size():
		if network.segment_length(i) < 1.0:
			return "路段太短"
		for point: Array in network.segments[i]["points"]:
			if not area.has_point(Vector2(point[0], point[2])):
				return "路線超出地形"
	var start := network.first_with("start")
	if start.is_empty() or network.first_with("goal").is_empty() or network.first_with("exit").is_empty():
		return "沒有起點、目標或出口"
	for line: Dictionary in network.lines:
		var steps := network.line_plan(line["id"])
		if steps.is_empty():
			return "%s 沒有路段" % line["name"]
		for i in range(1, steps.size()):
			if network.start_of(steps[i]) != network.end_of(steps[i - 1]):
				return "%s 的路段不相連" % line["name"]
		var first := network.start_of(steps[0])
		if first != start and network.plan_between(start, first).is_empty():
			return "走不到%s" % line["name"]
		var on_line := Journey.new(network, steps).place_distances()
		for place: Dictionary in network.places:
			if place["line"] == line["id"] and not on_line.has(place["id"]):
				return "%s 不在%s上" % [place["name"], line["name"]]
	if network.start_of(network.line_plan(RouteNetwork.MAIN)[0]) != start:
		return "主線不是從起點開始"
	return ""


func _sights_problem(data: Dictionary) -> String:
	var list: Variant = _json(read("sights.json"))
	var bad := _fields({"sights": list}, "sights", ["id", "name", "kind", "line", "text"], ["from", "to"])
	if not bad.is_empty():
		return bad
	var lines: Array = data["lines"].map(func(line: Dictionary) -> String: return line["id"])
	var ids := {}
	for sight: Dictionary in list:
		var weather: Variant = sight.get("weather", [])
		if ids.has(sight["id"]) or sight["line"] not in lines or not sight["id"].is_valid_filename() \
				or sight.has("time") and not Sightings.TIMES.has(sight["time"]) or not _is_number(sight.get("chance", 0)) \
				or not weather is Array or not weather.all(func(kind: Variant) -> bool: return Sightings.KINDS.has(kind)):
			return "風光 %s" % sight["id"]
		ids[sight["id"]] = true
		if photo(sight["id"]).is_empty():
			return "風光 %s 沒有照片" % sight["id"]
	return ""


func _credits_problem() -> String:
	return _fields({"credits": _json(read("credits.json"))}, "credits", CREDIT, [])
