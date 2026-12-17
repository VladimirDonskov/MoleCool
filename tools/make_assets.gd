extends SceneTree
## Подготовка графики: заставка PNG и иконки приложения (PNG, Android, ICO).
## godot --headless --path . --script res://tools/make_assets.gd
## Иконка собирается из рендера shots/icon.png (godot --path . -- --shot=icon).

const OUT := "res://assets/"


func _init() -> void:
	var splash := Image.load_from_file(ProjectSettings.globalize_path("res://assets/splash_src.webp"))
	splash.convert(Image.FORMAT_RGB8)
	splash.save_png(ProjectSettings.globalize_path(OUT + "splash.png"))
	print("splash: ", splash.get_size())

	var render_path := ProjectSettings.globalize_path("res://shots/icon.png")
	var fg := Image.load_from_file(render_path)
	fg.convert(Image.FORMAT_RGBA8)
	var used := fg.get_used_rect()
	fg = fg.get_region(used)
	print("molecule bbox: ", used)

	_save(_compose(1024, 0.74, 0.2, true), "icon.png")
	_save(_compose(192, 0.74, 0.2, true), "icon_192.png")
	_save(_compose_fg(432, fg, 0.56), "icon_fg_432.png")
	_save(_background(432, 0.0), "icon_bg_432.png")
	_write_ico([256, 128, 64, 48, 32, 16])
	print("done")
	quit()


var _fg: Image


func _molecule() -> Image:
	if _fg == null:
		var fg := Image.load_from_file(ProjectSettings.globalize_path("res://shots/icon.png"))
		fg.convert(Image.FORMAT_RGBA8)
		_fg = fg.get_region(fg.get_used_rect())
	return _fg


func _background(size: int, corner: float) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c0 := Color("1f252c")
	var c1 := Color("0b0d10")
	var r := corner * size
	for y in size:
		for x in size:
			var u := (x + 0.5) / size - 0.5
			var v := (y + 0.5) / size - 0.38
			var d: float = clamp(sqrt(u * u + v * v) / 0.75, 0.0, 1.0)
			var col := c0.lerp(c1, d)
			var a := 1.0
			if r > 0.0:
				var dx: float = max(0.0, max(r - x - 0.5, x + 0.5 - (size - r)))
				var dy: float = max(0.0, max(r - y - 0.5, y + 0.5 - (size - r)))
				var dist := sqrt(dx * dx + dy * dy)
				a = clamp(r - dist + 0.5, 0.0, 1.0)
			col.a = a
			img.set_pixel(x, y, col)
	return img


func _fit(src: Image, box_px: int) -> Image:
	var s := src.duplicate()
	var k: float = float(box_px) / max(s.get_width(), s.get_height())
	s.resize(max(1, int(s.get_width() * k)), max(1, int(s.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	return s


func _compose(size: int, scale: float, corner: float, rounded: bool) -> Image:
	var bg := _background(size, corner if rounded else 0.0)
	var m := _fit(_molecule(), int(size * scale))
	var pos := Vector2i((size - m.get_width()) / 2, (size - m.get_height()) / 2)
	bg.blend_rect(m, Rect2i(Vector2i.ZERO, m.get_size()), pos)
	# blend_rect не трогает альфу углов фона, но может поднять её под молекулой — восстановим маску
	if rounded:
		var mask := _background(size, corner)
		for y in size:
			for x in size:
				var c := bg.get_pixel(x, y)
				c.a = min(c.a, mask.get_pixel(x, y).a)
				bg.set_pixel(x, y, c)
	return bg


func _compose_fg(size: int, src: Image, scale: float) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var m := _fit(src, int(size * scale))
	img.blend_rect(m, Rect2i(Vector2i.ZERO, m.get_size()), Vector2i((size - m.get_width()) / 2, (size - m.get_height()) / 2))
	return img


func _save(img: Image, name: String) -> void:
	img.save_png(ProjectSettings.globalize_path(OUT + name))
	print("saved ", name, " ", img.get_size())


func _write_ico(sizes: Array) -> void:
	var big := _compose(256, 0.74, 0.2, true)
	var blobs: Array = []
	for s in sizes:
		var im := big.duplicate()
		if s != 256:
			im.resize(s, s, Image.INTERPOLATE_LANCZOS)
		blobs.append(im.save_png_to_buffer())
	var out := PackedByteArray()
	out.resize(6 + 16 * sizes.size())
	out.encode_u16(0, 0)
	out.encode_u16(2, 1)
	out.encode_u16(4, sizes.size())
	var offset := out.size()
	for i in sizes.size():
		var s: int = sizes[i]
		var e := 6 + 16 * i
		out[e] = 0 if s >= 256 else s
		out[e + 1] = 0 if s >= 256 else s
		out[e + 2] = 0
		out[e + 3] = 0
		out.encode_u16(e + 4, 1)
		out.encode_u16(e + 6, 32)
		out.encode_u32(e + 8, blobs[i].size())
		out.encode_u32(e + 12, offset)
		offset += blobs[i].size()
	for b in blobs:
		out.append_array(b)
	var f := FileAccess.open(ProjectSettings.globalize_path(OUT + "icon.ico"), FileAccess.WRITE)
	f.store_buffer(out)
	f.close()
	print("saved icon.ico")
