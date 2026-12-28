class_name Tema
extends RefCounted
## Estilo de la interfaz: cosas del bodegón. Cada material tiene su trabajo:
##  - chapa pintada (bordó y dorado): el nombre del juego, los minijuegos y el botón principal
##  - pizarrón y tiza: menú principal y opciones
##  - comanda amarilla con birome: turno, formularios, pausa y avisos
##  - papelitos blancos: chat, nombres y etiquetas
## Todo se diseña para 1080 de alto: colgá los controles de un Lienzo, que los escala.
##
## Textos: label() para texto impreso sobre papel, mano() para birome, tiza() para el pizarrón,
## titulo() para letras fileteadas y suelto() para texto que va directo sobre el juego.

const TINTA := Color("#262019")
const BIROME := Color("#262545")
const BORDO := Color("#871c18")
const ROJO := Color("#a3211a")
const DORADO := Color("#ffd362")
const CREMA := Color("#fff6df")
const TIZA := Color("#f3efe2")
const TIZA_AMARILLA := Color("#f2c74e")
const TIZA_GRIS := Color("#c9c6b8")
const VERDE := Color("#2c6e3f")

const IMPRESA: Font = preload("res://datos/fuentes/BarlowCondensed-Medium.ttf")
const IMPRESA_NEGRITA: Font = preload("res://datos/fuentes/BarlowCondensed-SemiBold.ttf")
const MANUSCRITA: Font = preload("res://datos/fuentes/Kalam-Bold.ttf")
const FILETEADA: Font = preload("res://datos/fuentes/BerkshireSwash.woff2")

const PAPEL: Texture2D = preload("res://datos/ui/papel.jpg")
const BLANCO: Texture2D = preload("res://datos/ui/blanco.jpg")

static var _tema: Theme = null
static var _mat_tiza: ShaderMaterial = null


static func fuente_titulo() -> Font:
	return FILETEADA


static func obtener() -> Theme:
	if _tema != null:
		return _tema
	var t := Theme.new()
	t.default_font_size = 26
	t.default_font = IMPRESA

	var papel := estilo_comanda()
	t.set_stylebox("panel", "PanelContainer", papel)
	t.set_stylebox("panel", "Panel", papel)
	t.set_color("font_color", "Label", TINTA)

	# Botón común: impreso, con recuadro negro
	t.set_font("font", "Button", IMPRESA_NEGRITA)
	t.set_font_size("font_size", "Button", 28)
	t.set_stylebox("normal", "Button", _recuadro(Color(1, 1, 1, 0.0), TINTA))
	t.set_stylebox("hover", "Button", _recuadro(TINTA, TINTA))
	t.set_stylebox("pressed", "Button", _recuadro(ROJO, ROJO))
	t.set_stylebox("disabled", "Button", _recuadro(Color(1, 1, 1, 0.0), Color(TINTA, 0.35)))
	t.set_stylebox("focus", "Button", _foco())
	t.set_color("font_color", "Button", TINTA)
	t.set_color("font_focus_color", "Button", TINTA)
	t.set_color("font_hover_color", "Button", CREMA)
	t.set_color("font_pressed_color", "Button", CREMA)
	t.set_color("font_hover_pressed_color", "Button", CREMA)
	t.set_color("font_disabled_color", "Button", Color(TINTA, 0.4))

	# Renglón para escribir: línea de puntos y birome
	var renglon := _renglon(TINTA)
	t.set_stylebox("normal", "LineEdit", renglon)
	t.set_stylebox("read_only", "LineEdit", renglon)
	t.set_stylebox("focus", "LineEdit", _renglon(ROJO))
	t.set_font("font", "LineEdit", MANUSCRITA)
	t.set_font_size("font_size", "LineEdit", 36)
	t.set_color("font_color", "LineEdit", BIROME)
	t.set_color("caret_color", "LineEdit", BIROME)
	t.set_color("selection_color", "LineEdit", Color(ROJO, 0.3))
	t.set_color("font_placeholder_color", "LineEdit", Color(BIROME, 0.4))

	for flecha in ["up", "down"]:
		for e in ["", "_hover", "_pressed", "_disabled"]:
			t.set_icon(flecha + e, "SpinBox", load("res://datos/ui/%s%s.png" % ["mas" if flecha == "up" else "menos", "_rojo" if e in ["_hover", "_pressed"] else ""]))
	t.set_icon("updown", "SpinBox", ImageTexture.new())

	for estado in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(estado, "CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("focus", "CheckBox", _foco())
	t.set_font("font", "CheckBox", IMPRESA)
	t.set_font_size("font_size", "CheckBox", 26)
	t.set_constant("h_separation", "CheckBox", 12)
	t.set_color("font_color", "CheckBox", TINTA)
	t.set_color("font_pressed_color", "CheckBox", TINTA)
	t.set_color("font_focus_color", "CheckBox", TINTA)
	t.set_color("font_hover_color", "CheckBox", ROJO)
	t.set_color("font_hover_pressed_color", "CheckBox", ROJO)
	t.set_icon("checked", "CheckBox", preload("res://datos/ui/tilde.png"))
	t.set_icon("unchecked", "CheckBox", preload("res://datos/ui/tilde_no.png"))

	# Volúmenes: una línea de birome con una chapita que se corre
	for g in ["grabber", "grabber_highlight"]:
		t.set_icon(g, "HSlider", preload("res://datos/ui/chapita.png"))
	t.set_icon("grabber_disabled", "HSlider", preload("res://datos/ui/chapita_gris.png"))
	t.set_stylebox("slider", "HSlider", _linea(Color(BIROME, 0.4), 4))
	t.set_stylebox("grabber_area", "HSlider", _linea(BIROME, 8))
	t.set_stylebox("grabber_area_highlight", "HSlider", _linea(BIROME, 8))

	# Menús desplegables
	var hoja := EstiloPapel.crear(BLANCO, EstiloPapel.Borde.RECTO, 14, 12)
	t.set_stylebox("panel", "PopupMenu", hoja)
	var marcado := StyleBoxFlat.new()
	marcado.bg_color = Color(ROJO, 0.18)
	t.set_stylebox("hover", "PopupMenu", marcado)
	t.set_font("font", "PopupMenu", IMPRESA)
	t.set_font_size("font_size", "PopupMenu", 26)
	t.set_constant("v_separation", "PopupMenu", 10)
	t.set_color("font_color", "PopupMenu", TINTA)
	t.set_color("font_hover_color", "PopupMenu", ROJO)
	t.set_stylebox("panel", "TooltipPanel", EstiloPapel.crear(BLANCO, EstiloPapel.Borde.RECTO, 12, 6))
	t.set_color("font_color", "TooltipLabel", TINTA)
	t.set_font_size("font_size", "TooltipLabel", 20)

	for barra in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", barra, _barra(Color(TINTA, 0.15)))
		for g in ["grabber", "grabber_highlight", "grabber_pressed"]:
			t.set_stylebox(g, barra, _barra(Color(TINTA, 0.6)))

	var sep := StyleBoxLine.new()
	sep.color = Color(TINTA, 0.45)
	sep.thickness = 2
	t.set_stylebox("separator", "HSeparator", sep)
	t.set_constant("separation", "HSeparator", 18)
	_tema = t
	return t


# --- Estilos ---------------------------------------------------------------------

static func estilo_comanda(colgada := false) -> EstiloPapel:
	return EstiloPapel.crear(PAPEL, EstiloPapel.Borde.COLGADO if colgada else EstiloPapel.Borde.PICADO, 36, 30)


static func estilo_papelito(mx := 18.0, my := 8.0) -> EstiloPapel:
	return EstiloPapel.crear(BLANCO, EstiloPapel.Borde.RECTO, mx, my)


static func _recuadro(fondo: Color, borde: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fondo
	s.draw_center = fondo.a > 0.0
	s.border_color = borde
	s.set_border_width_all(3)
	s.content_margin_left = 20
	s.content_margin_right = 20
	s.content_margin_top = 5
	s.content_margin_bottom = 7
	return s


static func _foco() -> StyleBoxFlat:
	var s := _recuadro(Color(0, 0, 0, 0), Color(ROJO, 0.8))
	s.set_border_width_all(2)
	s.set_expand_margin_all(5)
	return s


static func _renglon(c: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.draw_center = false
	s.border_color = c
	s.border_width_bottom = 3
	s.set_content_margin_all(4)
	return s


static func _linea(c: Color, alto: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(alto / 2)
	s.content_margin_top = alto / 2.0
	s.content_margin_bottom = alto / 2.0
	return s


static func _barra(c: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_content_margin_all(5)
	return s


static func _caja(fondo: Color, borde: Color, grosor: int, radio: int, margen: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fondo
	s.border_color = borde
	s.set_border_width_all(grosor)
	s.set_corner_radius_all(radio)
	if margen > 0:
		s.set_content_margin_all(margen)
	return s


# --- Textos ----------------------------------------------------------------------

## Texto impreso sobre papel.
static func label(texto: String, tam: int = 26, color: Color = TINTA) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	return l


static func negrita(texto: String, tam: int = 28, color: Color = TINTA) -> Label:
	var l := label(texto, tam, color)
	l.add_theme_font_override("font", IMPRESA_NEGRITA)
	return l


## Letra de birome (nombres, lo que cambia).
static func mano(texto: String, tam: int = 32, color: Color = BIROME) -> Label:
	var l := label(texto, tam, color)
	l.add_theme_font_override("font", MANUSCRITA)
	return l


## Letra de tiza, para el pizarrón.
static func tiza(texto: String, tam: int = 36, color: Color = TIZA) -> Label:
	var l := mano(texto, tam, color)
	l.material = material_tiza()
	return l


## Letra fileteada. Sobre papel va en bordó; sobre chapa, pasá DORADO y sombra.
static func titulo(texto: String, tam: int = 44, color: Color = BORDO) -> Label:
	var l := label(texto, tam, color)
	l.add_theme_font_override("font", FILETEADA)
	if color != BORDO:
		sombra(l, maxi(2, tam / 22))
	return l


## Texto que va directo arriba del juego, sin papel: blanco con sombra.
static func suelto(texto: String, tam: int = 28, color: Color = CREMA) -> Label:
	var l := negrita(texto, tam, color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 8)
	return l


## "TE TOCA" -> "Te toca". Lo que no está todo en mayúsculas queda igual.
static func sin_gritar(texto: String) -> String:
	return texto.left(1) + texto.substr(1).to_lower() if texto == texto.to_upper() else texto


static func sombra(c: Control, d: int, color := Color("#1c0604")) -> void:
	c.add_theme_color_override("font_shadow_color", color)
	c.add_theme_constant_override("shadow_offset_x", d)
	c.add_theme_constant_override("shadow_offset_y", d + 1)


static func material_tiza() -> ShaderMaterial:
	if _mat_tiza == null:
		_mat_tiza = ShaderMaterial.new()
		_mat_tiza.shader = preload("res://shaders/tiza.gdshader")
		_mat_tiza.set_shader_parameter("grano", preload("res://datos/ui/tiza.png"))
	return _mat_tiza


# --- Piezas ----------------------------------------------------------------------

static func comanda(colgada := false) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", estilo_comanda(colgada))
	return p


static func papelito(mx := 18.0, my := 8.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", estilo_papelito(mx, my))
	return p


static func pizarron(mx := 42.0, my := 30.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", EstiloPizarron.crear(mx, my))
	return p


static func columna(sep := 10) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", sep)
	return c


static func fila(sep := 12) -> HBoxContainer:
	var c := HBoxContainer.new()
	c.add_theme_constant_override("separation", sep)
	return c


## Botón principal de cada pantalla (uno solo por pantalla): chapa bordó con letra fileteada.
static func boton_chapa(texto: String, tam := 36) -> Button:
	var b := Button.new()
	b.text = texto
	vestir_chapa(b, tam)
	return b


static func vestir_chapa(b: Button, tam: int, con_filete := false) -> void:
	b.add_theme_font_override("font", FILETEADA)
	b.add_theme_font_size_override("font_size", tam)
	for c in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Color("#ffe9b0"))
	b.add_theme_color_override("font_disabled_color", Color("#cdb9a0"))
	var mx := tam * 0.8
	var my := tam * 0.3
	b.add_theme_stylebox_override("normal", EstiloChapa.crear(BORDO, EstiloChapa.DORADO, mx, my, con_filete))
	b.add_theme_stylebox_override("hover", EstiloChapa.crear(BORDO.lightened(0.12), DORADO, mx, my, con_filete, 0.6))
	b.add_theme_stylebox_override("pressed", EstiloChapa.crear(BORDO.darkened(0.25), EstiloChapa.DORADO, mx, my, con_filete))
	b.add_theme_stylebox_override("disabled", EstiloChapa.crear(Color("#5d4a40"), Color("#8d7a5c"), mx, my, con_filete))
	b.add_theme_stylebox_override("focus", _foco())
	b.add_theme_color_override("font_outline_color", Color("#2a0705"))
	b.add_theme_constant_override("outline_size", 6)


## Botón de solo texto (opciones secundarias). subrayado = una rayita abajo.
static func boton_texto(texto: String, tam := 28, color := TINTA, subrayado := false) -> Button:
	var b := Button.new()
	b.text = texto
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", tam)
	for e in ["normal", "hover", "pressed", "disabled"]:
		var s := StyleBoxFlat.new()
		s.draw_center = false
		s.border_color = Color(color, 0.55) if e != "hover" else ROJO
		s.border_width_bottom = 2 if subrayado else 0
		s.content_margin_top = 4
		s.content_margin_bottom = 4
		b.add_theme_stylebox_override(e, s)
	b.add_theme_stylebox_override("focus", _foco())
	var encima := ROJO if color == TINTA else DORADO
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_focus_color", color)
	b.add_theme_color_override("font_hover_color", encima)
	b.add_theme_color_override("font_pressed_color", encima)
	b.add_theme_color_override("font_hover_pressed_color", encima)
	if color == CREMA:
		b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
		b.add_theme_constant_override("outline_size", 8)
	return b


## Una tecla dibujada: [E]
static func tecla(k: String, tam := 24) -> Label:
	var l := negrita(k, tam)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(tam * 1.5, tam * 1.5)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var s := _caja(Color("#f6f0dd"), TINTA, 2, 4)
	s.border_width_bottom = 5
	s.content_margin_left = 9
	s.content_margin_right = 9
	l.add_theme_stylebox_override("normal", s)
	return l


## Una ayuda sobre el juego: [E] Dispararle a Beto
static func ayuda_tecla(k: String, texto: String, tam := 28) -> HBoxContainer:
	var f := fila(12)
	f.add_child(tecla(k))
	f.add_child(suelto(texto.left(1).to_upper() + texto.substr(1), tam))
	return f


static func icono(nombre: String, alto := 30.0, color := Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load("res://datos/ui/%s.png" % nombre)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var tam := t.texture.get_size()
	t.custom_minimum_size = Vector2(alto * tam.x / tam.y, alto)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.modulate = color
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## Foto carnet del personaje (volúmenes de la pausa). Si no hay foto, un cuadradito de color.
static func cara(clave: String, lado := 68.0) -> Control:
	var marco := papelito(4, 4)
	marco.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fondo := ColorRect.new()
	fondo.color = Color("#a9b7b0")
	fondo.custom_minimum_size = Vector2(lado - 8, lado - 8)
	fondo.clip_contents = true
	marco.add_child(fondo)
	var ruta := "res://datos/ui/cara_%s.png" % clave
	if ResourceLoader.exists(ruta):
		var t := TextureRect.new()
		t.texture = load(ruta)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		fondo.add_child(t)
	return marco


## Las vidas de la ruleta en fósforos: prendidos los que quedan, quemados los perdidos.
static func fosforos(quedan: int, total: int, alto := 144.0) -> HBoxContainer:
	var f := fila(0)
	for i in maxi(total, quedan):
		f.add_child(icono("fosforo" if i < quedan else "fosforo_quemado", alto))
	return f


## El papel se achica o agranda solo con su contenido, desde el lugar donde está anclado.
## (Un contenedor crece solo pero no se achica, y los textos de varios renglones primero piden de más.)
static func a_medida(c: Control) -> void:
	var lados := [c.offset_left, c.offset_top, c.offset_right, c.offset_bottom]
	var ajustar := func():
		c.offset_left = lados[0]
		c.offset_top = lados[1]
		c.offset_right = lados[2]
		c.offset_bottom = lados[3]
	c.minimum_size_changed.connect(ajustar, CONNECT_DEFERRED)


## Gira un control un poquito, alrededor del centro (papeles apoyados a mano).
static func torcer(c: Control, grados: float) -> void:
	c.rotation_degrees = grados
	var centrar := func(): c.pivot_offset = c.size / 2.0
	c.resized.connect(centrar)
	centrar.call()
