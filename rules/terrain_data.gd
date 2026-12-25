class_name TerrainData
extends RefCounted
## 山區地形高程(格式見 tools/build_mountain_data.py)。座標原點在西北角,x 向東、z 向南,單位公尺。

var columns: int
var rows: int
var cell: float
var subdivisions: int
var heights: PackedFloat32Array
## Vector2i(欄, 列) → 細分高程在 fine_heights 的起點
var fine_cells := {}
var fine_heights: PackedFloat32Array

## 隧道拱頂離路面的高度,以及裁掉山體的半寬(公尺)。
const CROWN := 4.9
const BORE := 3.15
## 洞口的山坡是 4 公尺一格的斜面,裁到洞口外這麼多公尺才不會擋住洞口。
const MOUTH := 4.2
## 穿過山體的隧道兩端的路面位置;沒有隧道時為空的。一條路線最多一座。
var tunnel := PackedVector3Array()


static func load_file(path: String) -> TerrainData:
	return from_bytes(FileAccess.get_file_as_bytes(path))


## 大小與檔頭對不上時為 null。
static func from_bytes(bytes: PackedByteArray) -> TerrainData:
	if bytes.size() < 24 or not _is_whole(bytes):
		return null
	var data := TerrainData.new()
	data.columns = bytes.decode_s32(0)
	data.rows = bytes.decode_s32(4)
	data.cell = bytes.decode_s32(8)
	data.subdivisions = bytes.decode_s32(12)
	var fine_count := bytes.decode_s32(16)
	var scale := 1.0 / bytes.decode_s32(20)
	var offset := 24
	data.heights = _read(bytes, offset, data.columns * data.rows, scale)
	offset += data.columns * data.rows * 2
	var per_cell := (data.subdivisions + 1) * (data.subdivisions + 1)
	for i in fine_count:
		var key := Vector2i(bytes.decode_u16(offset + i * 4), bytes.decode_u16(offset + i * 4 + 2))
		data.fine_cells[key] = i * per_cell
	offset += fine_count * 4
	data.fine_heights = _read(bytes, offset, fine_count * per_cell, scale)
	return data


static func _is_whole(bytes: PackedByteArray) -> bool:
	var wide := bytes.decode_s32(0)
	var tall := bytes.decode_s32(4)
	var parts := bytes.decode_s32(12)
	var fine := bytes.decode_s32(16)
	if wide < 2 or wide > 10000 or tall < 2 or tall > 10000 or bytes.decode_s32(8) < 1 or parts < 1 or parts > 100 \
			or fine < 0 or fine > wide * tall or bytes.decode_s32(20) < 1:
		return false
	return bytes.size() == 24 + wide * tall * 2 + fine * (4 + (parts + 1) * (parts + 1) * 2)


static func _read(bytes: PackedByteArray, offset: int, count: int, scale: float) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.resize(count)
	for i in count:
		result[i] = bytes.decode_u16(offset + i * 2) * scale
	return result


func size() -> Vector2:
	return Vector2(columns - 1, rows - 1) * cell


func height_at(x: float, z: float) -> float:
	var u := clampf(x / cell, 0.0, columns - 1.001)
	var v := clampf(z / cell, 0.0, rows - 1.001)
	var key := Vector2i(int(u), int(v))
	u -= key.x
	v -= key.y
	if not fine_cells.has(key):
		return _blend(heights, key.y * columns + key.x, columns, u, v)
	u = minf(u * subdivisions, subdivisions - 0.001)
	v = minf(v * subdivisions, subdivisions - 0.001)
	var start: int = fine_cells[key] + int(v) * (subdivisions + 1) + int(u)
	return _blend(fine_heights, start, subdivisions + 1, u - int(u), v - int(v))


## 這一點在隧道裡(margin 為超出兩端的公尺數)。
func in_tunnel(point: Vector3, margin := 0.0) -> bool:
	return point.y < _tunnel_floor(point, margin) + CROWN


## 所在位置的隧道路面高程;不在隧道的範圍時為 -INF。
func _tunnel_floor(point: Vector3, margin: float) -> float:
	if tunnel.size() < 2:
		return -INF
	var a := Vector2(tunnel[0].x, tunnel[0].z)
	var way := Vector2(tunnel[1].x, tunnel[1].z) - a
	var here := Vector2(point.x, point.z) - a
	var along := here.dot(way.normalized())
	if along < -margin or along > way.length() + margin or absf(here.cross(way.normalized())) > BORE:
		return -INF
	return lerpf(tunnel[0].y, tunnel[1].y, clampf(along / way.length(), 0.0, 1.0))


## 鏡頭要高過的地面:在隧道裡是路面,其他地方同 height_at。
func ground_below(point: Vector3) -> float:
	return _tunnel_floor(point, MOUTH) if in_tunnel(point, MOUTH) else height_at(point.x, point.z)


## 與畫面網格相同的三角形內插(對角線由西北到東南)。
static func _blend(values: PackedFloat32Array, start: int, stride: int, u: float, v: float) -> float:
	var a := values[start]
	var c := values[start + stride + 1]
	if u >= v:
		var b := values[start + 1]
		return a + (b - a) * u + (c - b) * v
	var d := values[start + stride]
	return a + (d - a) * v + (c - d) * u
