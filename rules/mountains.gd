class_name Mountains
extends RefCounted
## 可以走的路線。每條的資料在 res://data/<id>/。

const ALL := {"yushan": "玉山主峰線", "qilai": "奇萊南華", "daba": "大霸群峰"}
const DEFAULT := "yushan"


static func file(id: String, name: String) -> String:
	return "res://data/%s/%s" % [id, name]
