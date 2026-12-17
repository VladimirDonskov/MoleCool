class_name UIKit
## Визуальная система: графитовые поверхности, тонкие линии, один акцент.
## Шрифты (SIL OFL): Source Sans Pro — интерфейс, Noto Serif — заголовки, JetBrains Mono — формулы и данные.

const BG := Color("0c0e11")
const SURFACE := Color("13161a")
const SURFACE_2 := Color("1a1e23")
const SURFACE_3 := Color("232830")
const LINE := Color("2b3139")
const LINE_STRONG := Color("3a424c")
const TEXT := Color("e3e6ea")
const MUTED := Color("8c939d")
const FAINT := Color("5c636d")
const ACCENT := Color("4fbfae")
const GOOD := Color("62bf84")
const WARN := Color("d9a441")
const BAD := Color("d9605a")
const BRAND := Color("ff4fa3")

static var sans: Font
static var sans_semi: Font
static var sans_bold: Font
static var serif: Font
static var serif_bold: Font
static var mono: Font
static var mono_medium: Font
static var mono_bold: Font
static var mono_caps: FontVariation


static func _load(path: String, fallbacks: Array = []) -> Font:
	var f: FontFile = load(path)
	f = f.duplicate()
	f.fallbacks = fallbacks
	return f


static func make_theme() -> Theme:
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Segoe UI", "Roboto", "Noto Sans", "sans-serif"])
	mono = _load("res://assets/fonts/JetBrainsMono-Regular.ttf", [sys])
	mono_medium = _load("res://assets/fonts/JetBrainsMono-Medium.ttf", [sys])
	mono_bold = _load("res://assets/fonts/JetBrainsMono-Bold.ttf", [sys])
	sans = _load("res://assets/fonts/SourceSansPro-Regular.ttf", [mono, sys])
	sans_semi = _load("res://assets/fonts/SourceSansPro-SemiBold.ttf", [mono_medium, sys])
	sans_bold = _load("res://assets/fonts/SourceSansPro-Bold.ttf", [mono_bold, sys])
	serif = _load("res://assets/fonts/NotoSerif-Regular.ttf", [sans, sys])
	serif_bold = _load("res://assets/fonts/NotoSerif-Bold.ttf", [sans_bold, sys])
	mono_caps = FontVariation.new()
	mono_caps.base_font = mono_medium
	mono_caps.spacing_glyph = 2

	var t := Theme.new()
	t.default_font = sans
	t.default_font_size = 19

	t.set_stylebox("normal", "Button", box(SURFACE_2, LINE))
	t.set_stylebox("hover", "Button", box(SURFACE_3, LINE_STRONG))
	t.set_stylebox("pressed", "Button", box(Color("16302d"), ACCENT))
	t.set_stylebox("hover_pressed", "Button", box(Color("1a3834"), ACCENT))
	t.set_stylebox("disabled", "Button", box(SURFACE, LINE))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_font("font", "Button", sans_semi)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", FAINT)
	t.set_color("font_color", "Label", TEXT)

	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_stylebox("panel", "Panel", panel_box())

	var le := box(BG, LINE)
	le.content_margin_left = 12
	t.set_stylebox("normal", "LineEdit", le)
	var lf := box(BG, ACCENT)
	lf.content_margin_left = 12
	t.set_stylebox("focus", "LineEdit", lf)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", FAINT)
	t.set_color("caret_color", "LineEdit", ACCENT)

	t.set_stylebox("normal", "OptionButton", box(SURFACE_2, LINE))
	t.set_stylebox("hover", "OptionButton", box(SURFACE_3, LINE_STRONG))
	t.set_stylebox("pressed", "OptionButton", box(SURFACE_3, ACCENT))
	t.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	t.set_stylebox("panel", "PopupMenu", box(SURFACE, LINE_STRONG))
	t.set_stylebox("hover", "PopupMenu", box(SURFACE_3, Color(0, 0, 0, 0)))
	t.set_font_size("font_size", "PopupMenu", 19)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)

	t.set_stylebox("normal", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("hover", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("pressed", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("hover_pressed", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("focus", "CheckButton", StyleBoxEmpty.new())

	t.set_stylebox("background", "ProgressBar", flat(SURFACE_3, 0))
	t.set_stylebox("fill", "ProgressBar", flat(ACCENT, 0))

	var grab := flat(LINE_STRONG, 2)
	for sb in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("grabber", sb, grab)
		t.set_stylebox("grabber_highlight", sb, flat(FAINT, 2))
		t.set_stylebox("grabber_pressed", sb, flat(MUTED, 2))
		t.set_stylebox("scroll", sb, StyleBoxEmpty.new())
	t.set_stylebox("separator", "VSeparator", flat(LINE, 0))
	t.set_constant("separation", "VSeparator", 1)
	t.set_stylebox("separator", "HSeparator", flat(LINE, 0))
	t.set_stylebox("normal", "LinkButton", StyleBoxEmpty.new())
	t.set_stylebox("focus", "LinkButton", StyleBoxEmpty.new())
	t.set_color("font_color", "LinkButton", MUTED)
	t.set_color("font_hover_color", "LinkButton", TEXT)
	t.set_color("font_pressed_color", "LinkButton", TEXT)
	return t


static func flat(c: Color, r: int = 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	return s


static func box(c: Color, border: Color, r: int = 4) -> StyleBoxFlat:
	var s := flat(c, r)
	s.border_color = border
	s.set_border_width_all(1 if border.a > 0 else 0)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


static func panel_box() -> StyleBoxFlat:
	var s := box(Color(SURFACE, 0.94), LINE, 6)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 14
	s.content_margin_bottom = 14
	return s


# ------------------------------------------------------------- тексты

static func label(text: String, size: int = 19, color: Color = TEXT, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Подпись-заголовок: моноширинный, прописные, разрядка.
static func caps(text: String, color: Color = MUTED, size: int = 13) -> Label:
	return label(text.to_upper(), size, color, mono_caps)


static func formula(text: String, size: int = 30, color: Color = TEXT) -> Label:
	return label(text, size, color, sans_semi)


static func title(text: String, size: int = 28, color: Color = TEXT) -> Label:
	return label(text, size, color, serif_bold)


# ------------------------------------------------------------- кнопки

static func button(text: String, cb: Callable, size: int = 19, min_h: int = 50, hint: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func():
		Sfx.play("click")
		cb.call())
	if hint != "" and not OS.has_feature("mobile"):
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var h := label(hint, 12, FAINT, mono)
		h.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		h.offset_right = -12
		h.offset_left = -12
		h.offset_top = -9
		h.offset_bottom = 9
		h.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		b.add_child(h)
	return b


static func primary_button(text: String, cb: Callable, size: int = 21, min_h: int = 58) -> Button:
	var b := button(text, cb, size, min_h)
	b.add_theme_stylebox_override("normal", box(ACCENT, ACCENT))
	b.add_theme_stylebox_override("hover", box(ACCENT.lightened(0.12), ACCENT.lightened(0.12)))
	b.add_theme_stylebox_override("pressed", box(ACCENT.darkened(0.15), ACCENT.darkened(0.15)))
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color("0a1412"))
	b.add_theme_font_override("font", sans_bold)
	return b


static func ghost_button(text: String, cb: Callable, size: int = 19, min_h: int = 46) -> Button:
	var b := button(text, cb, size, min_h)
	var n := box(Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	n.content_margin_left = 2
	var h := n.duplicate()
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_color_override("font_color", MUTED)
	b.add_theme_color_override("font_hover_color", TEXT)
	b.add_theme_font_override("font", sans)
	return b


static func tool_button(text: String, cb: Callable) -> Button:
	var b := button(text, cb, 18, 56)
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(104, 56)
	return b


## Плитка элемента в стиле периодической таблицы.
static func element_tile(sym: String, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(60, 60)
	b.tooltip_text = "%s — %s, валентность %s" % [sym, Elements.DATA[sym]["name"],
		"/".join(Elements.valences(sym).map(func(v): return str(v)))]
	var num := label(str(Elements.DATA[sym]["num"]), 11, MUTED, mono)
	num.position = Vector2(6, 3)
	b.add_child(num)
	var s := label(sym, 24, TEXT, sans_bold)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.offset_top = 6
	b.add_child(s)
	set_tile_selected(b, sym, false)
	b.pressed.connect(func():
		Sfx.play("click", 1.3)
		cb.call(sym))
	return b


static func set_tile_selected(b: Button, sym: String, on: bool) -> void:
	var c := Elements.color(sym)
	var bg := SURFACE_2.lerp(c, 0.16) if not on else SURFACE_3.lerp(c, 0.26)
	var n := flat(bg, 3)
	n.border_color = c if not on else ACCENT
	n.border_width_top = 3
	if on:
		n.border_width_left = 2
		n.border_width_right = 2
		n.border_width_bottom = 2
	b.add_theme_stylebox_override("normal", n)
	var h := n.duplicate()
	h.bg_color = bg.lightened(0.06)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)


static func panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


static func vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func hline() -> HSeparator:
	var s := HSeparator.new()
	s.add_theme_constant_override("separation", 10)
	return s


static func dots(n: int, total: int = 6) -> String:
	return "●".repeat(n) + "○".repeat(max(0, total - n))
