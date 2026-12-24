class_name Sights
extends RefCounted
## 沿途風光的照片。

const FOLDER := "res://assets/sights/"


static func photo(id: String) -> Texture2D:
	var path := FOLDER + id + ".jpg"
	return load(path) if ResourceLoader.exists(path) else null
