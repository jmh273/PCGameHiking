class_name PeakNames
extends Control
## 辨山:在畫面上標出看得到的山頭。不在視野內的標在左右邊緣。

const EVERY := 0.5
const EDGE := 24.0
## 右側留給按鈕。
const RIGHT := 240.0
const LIFT := 34.0
const FONT_SIZE := 22
const OUTLINE := Color(0.13, 0.25, 0.23)

var hidden_by_weather := false
## 目前看得到的山頭。
var found: Array = []

var _terrain: TerrainData
var _peaks: Array
var _wait := 0.0


func setup(terrain: TerrainData, peaks: Array) -> void:
	_terrain = terrain
	_peaks = peaks


## delta 為 0 時立刻重算。
func look(delta: float) -> void:
	if not visible:
		return
	queue_redraw()
	_wait -= delta
	var camera := get_viewport().get_camera_3d()
	if delta > 0.0 and _wait > 0.0 or not camera:
		return
	_wait = EVERY
	found = [] if hidden_by_weather else PeakFinder.visible_from(_terrain, camera.global_position, _peaks)


## 每座山頭的 {text, at, top};at 為文字左上角,top 為山頂位置,在畫面外時沒有 top。
func labels() -> Array:
	var camera := get_viewport().get_camera_3d()
	var font := get_theme_default_font()
	var result := []
	for peak: Dictionary in found:
		var top := Vector3(peak["x"], peak["y"], peak["z"])
		var local := camera.global_transform.affine_inverse() * top
		var at := camera.unproject_position(top) if local.z < 0.0 else Vector2.INF
		var item := {"text": peak["name"]}
		if at.x < EDGE or at.x > size.x - RIGHT or at == Vector2.INF:
			item["text"] = "→ " + item["text"] if local.x > 0.0 else "← " + item["text"]
			var width := font.get_string_size(item["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
			item["at"] = Vector2(size.x - RIGHT - width if local.x > 0.0 else EDGE, size.y * 0.3)
		else:
			var width := font.get_string_size(item["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
			item["top"] = at
			item["at"] = Vector2(clampf(at.x - width / 2.0, EDGE, size.x - RIGHT - width), clampf(at.y - LIFT - FONT_SIZE, 100.0, size.y * 0.7))
		result.append(item)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"].y < b["at"].y)
	for i in result.size():   # 重疊時往下錯開
		for j in i:
			if absf(result[i]["at"].x - result[j]["at"].x) < 130.0 and absf(result[i]["at"].y - result[j]["at"].y) < 28.0:
				result[i]["at"].y = result[j]["at"].y + 30.0
	return result


func _draw() -> void:
	var font := get_theme_default_font()
	for item: Dictionary in labels():
		var base: Vector2 = item["at"] + Vector2(0, FONT_SIZE)
		if item.has("top") and item["top"].y > base.y + 6.0:
			draw_line(Vector2(item["top"].x, base.y + 6.0), item["top"], Color.WHITE, 2.0, true)
		draw_string_outline(font, base, item["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 8, OUTLINE)
		draw_string(font, base, item["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)
