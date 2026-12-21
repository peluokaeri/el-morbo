class_name Tema
extends RefCounted
## Estilo de la interfaz: madera oscura, bordes dorados y botones de papel.
## Más adelante se reemplaza por arte propio, pero ya da el clima de bodegón.

const CREMA := Color(0.97, 0.91, 0.78)
const DORADO := Color(0.95, 0.75, 0.35)
const ROJO := Color(0.85, 0.22, 0.15)
const VERDE := Color(0.45, 0.85, 0.4)
const MADERA := Color(0.13, 0.07, 0.035, 0.9)

static var _tema: Theme = null


static func fuente_titulo() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Book Antiqua", "DejaVu Serif", "serif"])
	f.font_weight = 700
	return f


static func obtener() -> Theme:
	if _tema != null:
		return _tema
	var t := Theme.new()
	t.default_font_size = 19
	var normal := SystemFont.new()
	normal.font_names = PackedStringArray(["Segoe UI", "Trebuchet MS", "DejaVu Sans", "sans-serif"])
	t.default_font = normal

	var panel := _caja(MADERA, Color(0.7, 0.5, 0.25, 0.9), 2, 12)
	panel.shadow_color = Color(0, 0, 0, 0.45)
	panel.shadow_size = 10
	panel.set_content_margin_all(16)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)

	t.set_color("font_color", "Label", CREMA)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.8))
	t.set_constant("outline_size", "Label", 4)

	var papel := Color(0.93, 0.86, 0.68)
	t.set_stylebox("normal", "Button", _caja(papel, Color(0.55, 0.35, 0.15), 2, 8, 10))
	t.set_stylebox("hover", "Button", _caja(papel.lightened(0.15), DORADO, 2, 8, 10))
	t.set_stylebox("pressed", "Button", _caja(papel.darkened(0.15), Color(0.55, 0.35, 0.15), 2, 8, 10))
	t.set_stylebox("disabled", "Button", _caja(Color(0.5, 0.45, 0.4, 0.6), Color(0.4, 0.3, 0.2), 2, 8, 10))
	t.set_stylebox("focus", "Button", _caja(Color(0, 0, 0, 0), DORADO, 2, 8, 10))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "Button", Color(0.22, 0.1, 0.04))
	t.set_color("font_disabled_color", "Button", Color(0.25, 0.2, 0.15))

	var campo := _caja(Color(0.05, 0.03, 0.02, 0.9), Color(0.6, 0.42, 0.2), 1, 6, 8)
	t.set_stylebox("normal", "LineEdit", campo)
	t.set_stylebox("focus", "LineEdit", _caja(Color(0, 0, 0, 0), DORADO, 2, 6, 8))
	t.set_color("font_color", "LineEdit", CREMA)
	t.set_color("font_placeholder_color", "LineEdit", Color(0.97, 0.91, 0.78, 0.4))
	for estado in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		t.set_stylebox(estado, "CheckBox", StyleBoxEmpty.new())
	t.set_color("font_color", "CheckBox", CREMA)
	t.set_color("font_hover_color", "CheckBox", DORADO)
	t.set_color("font_pressed_color", "CheckBox", CREMA)
	t.set_color("font_hover_pressed_color", "CheckBox", DORADO)

	var sep := StyleBoxLine.new()
	sep.color = Color(0.7, 0.5, 0.25, 0.5)
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	_tema = t
	return t


static func _caja(fondo: Color, borde: Color, grosor: int, radio: int, margen: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fondo
	s.border_color = borde
	s.set_border_width_all(grosor)
	s.set_corner_radius_all(radio)
	if margen > 0:
		s.content_margin_left = margen + 4
		s.content_margin_right = margen + 4
		s.content_margin_top = margen * 0.6
		s.content_margin_bottom = margen * 0.6
	return s


static func label(texto: String, tam: int = 19, color: Color = CREMA) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	return l


static func titulo(texto: String, tam: int = 30, color: Color = DORADO) -> Label:
	var l := label(texto, tam, color)
	l.add_theme_font_override("font", fuente_titulo())
	l.add_theme_constant_override("outline_size", 8)
	return l
