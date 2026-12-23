class_name Quality
extends RefCounted
## 畫質:高為完整陰影、細緻樹木與環境遮蔽;低給沒有獨立顯示卡的電腦。

static var path := "user://settings.cfg"
static var _high := -1


static func is_high() -> bool:
	if _high < 0:
		var file := ConfigFile.new()
		var fallback := RenderingServer.get_current_rendering_method() == "forward_plus"
		_high = int(file.get_value("video", "high", fallback) if file.load(path) == OK else fallback)
	return _high == 1


static func set_high(high: bool) -> void:
	_high = int(high)
	var file := ConfigFile.new()
	file.load(path)
	file.set_value("video", "high", high)
	file.save(path)


static func label() -> String:
	return "畫質 高" if is_high() else "畫質 低"
