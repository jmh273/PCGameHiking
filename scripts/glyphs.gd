class_name Glyphs
## 檢查文字在隨附字型中是否都有字形(不看系統字型)。


static func missing(font: Font, text: String) -> String:
	var result := ""
	for i in text.length():
		var code := text.unicode_at(i)
		if code > 32 and not font.has_char(code) and text[i] not in result:
			result += text[i]
	return result


static func texts_in(node: Node) -> String:
	var result := ""
	if node is Label or node is Button:
		result += node.text
	for child in node.get_children():
		result += texts_in(child)
	return result
