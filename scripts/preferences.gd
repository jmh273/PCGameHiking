class_name Preferences
extends RefCounted
## 途中的視角與控制方式,和畫質存在同一個設定檔。


static func read(id: String, fallback: Variant) -> Variant:
	var file := ConfigFile.new()
	file.load(Quality.path)
	var value: Variant = file.get_value("play", id, fallback)
	return value if typeof(value) == typeof(fallback) else fallback


static func write(id: String, value: Variant) -> void:
	var file := ConfigFile.new()
	file.load(Quality.path)
	file.set_value("play", id, value)
	file.save(Quality.path)
