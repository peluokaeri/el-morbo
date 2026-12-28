class_name UiTurno
extends Control
## De quién es el turno: una comanda colgada arriba al medio, con el reloj a la derecha.
## Las teclas que vienen en el texto ("E: dispararle a Beto") se dibujan abajo a la derecha.

var _papel: PanelContainer
var _titulo: Label
var _sub: Label
var _reloj: Label
var _corte: Control
var _teclas: HBoxContainer
var _sub_puesto := "-"
var _es_tecla := RegEx.create_from_string("^(E|F|Q|T|B|1-6|Enter)( en [^:]+)?: (.+)$")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_papel = Tema.comanda(true)
	_papel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_papel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_papel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var estilo := Tema.estilo_comanda(true)
	estilo.content_margin_top = 12
	estilo.content_margin_bottom = 24
	_papel.add_theme_stylebox_override("panel", estilo)
	Tema.a_medida(_papel)
	add_child(_papel)
	var fila := Tema.fila(30)
	_papel.add_child(fila)
	var izq := Tema.columna(-6)
	izq.alignment = BoxContainer.ALIGNMENT_CENTER
	fila.add_child(izq)
	_titulo = Tema.mano("", 46)
	izq.add_child(_titulo)
	_sub = Tema.label("", 26)
	izq.add_child(_sub)
	_corte = Control.new()
	_corte.custom_minimum_size.x = 3
	_corte.draw.connect(func():
		_corte.draw_dashed_line(Vector2(1, 12), Vector2(1, _corte.size.y - 6), Tema.TINTA, 3.0, 8.0))
	fila.add_child(_corte)
	_reloj = Tema.negrita("", 68, Tema.ROJO)
	_reloj.custom_minimum_size.x = 118
	_reloj.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fila.add_child(_reloj)
	_teclas = Tema.fila(34)
	_teclas.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_teclas.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_teclas.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_teclas.position -= Vector2(48, 50)
	add_child(_teclas)


## titulo: "TE TOCA · 0:45" o "VOTACIÓN · 0:50  (2/3)". Vacío = se esconde.
func poner(titulo: String, sub: String, urgente: bool) -> void:
	visible = titulo != ""
	if not visible:
		return
	var reloj := ""
	var corte := titulo.rfind(" · ")
	if corte >= 0:
		reloj = titulo.substr(corte + 3)
		titulo = titulo.left(corte)
	if reloj.contains("  ("):
		titulo += " " + reloj.get_slice("  ", 1)
		reloj = reloj.get_slice("  ", 0)
	_titulo.text = Tema.sin_gritar(titulo)
	_titulo.add_theme_color_override("font_color", Tema.ROJO if urgente else Tema.BIROME)
	_reloj.text = reloj
	_reloj.visible = reloj != ""
	_corte.visible = reloj != ""
	if sub == _sub_puesto:
		return
	_sub_puesto = sub
	for t in _teclas.get_children():
		_teclas.remove_child(t)
		t.queue_free()
	var frases := PackedStringArray()
	for parte in sub.split("·"):
		var p := parte.strip_edges()
		var m := _es_tecla.search(p)
		if m == null:
			if p != "":
				frases.append(p)
			continue
		var texto := m.get_string(3)
		if m.get_string(2) != "":
			texto += m.get_string(2)
		_teclas.add_child(Tema.ayuda_tecla(m.get_string(1), texto))
	_sub.text = " · ".join(frases)
	_sub.visible = not frases.is_empty()
	# Las frases largas van en dos renglones
	var largo := Tema.IMPRESA.get_string_size(_sub.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if largo > 720.0 else TextServer.AUTOWRAP_OFF
	_sub.custom_minimum_size.x = 720.0 if largo > 720.0 else 0.0
