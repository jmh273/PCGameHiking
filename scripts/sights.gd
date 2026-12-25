class_name Sights
extends RefCounted
## 沿途風光的照片。


## 沒有照片時為 null。
static func photo(mountain: String, id: String) -> Texture2D:
	var bytes := Mountains.pack(mountain).photo(id) if Mountains.has(mountain) else PackedByteArray()
	var image := Image.new()
	return ImageTexture.create_from_image(image) if not bytes.is_empty() and image.load_jpg_from_buffer(bytes) == OK else null
