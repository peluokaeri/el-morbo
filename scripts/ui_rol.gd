class_name UiRol
extends Control
## Papeles del medio de la pantalla: las reglas antes de cada juego (comanda) y lo que te tocó
## en el impostor (hoja de carpeta). Solo los ve este jugador.

var _reglas: PanelContainer
var _caja_reglas: VBoxContainer
var _hoja: PanelContainer
var _arriba: Label
var _nombre: Label
var _abajo: Label
var _reloj: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reglas = Tema.comanda()
	_centrar(_reglas)
	Tema.torcer(_reglas, -0.8)
	_caja_reglas = Tema.columna(10)
	_caja_reglas.custom_minimum_size.x = 760
	_reglas.add_child(_caja_reglas)

	_hoja = PanelContainer.new()
	_hoja.add_theme_stylebox_override("panel", EstiloHoja.crear())
	_centrar(_hoja)
	_hoja.custom_minimum_size = Vector2(940, 540)
	Tema.torcer(_hoja, -2.0)
	var caja := Tema.columna(0)
	_hoja.add_child(caja)
	_arriba = Tema.mano("", 36)
	_nombre = Tema.mano("", 92)
	_abajo = Tema.mano("", 36)
	for l in [_arriba, _nombre, _abajo]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 740
		caja.add_child(l)
	_nombre.add_theme_constant_override("line_spacing", -24)

	_reloj = Tema.suelto("", 28)
	_reloj.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reloj.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_reloj.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_reloj.offset_top = -210
	_reloj.offset_bottom = -170
	add_child(_reloj)


func _centrar(p: Control) -> void:
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.offset_top = -70
	p.offset_bottom = -70
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	Tema.a_medida(p)
	add_child(p)


func reglas(arriba: String, nombre: String, lista: Array) -> void:
	_hoja.visible = false
	_reglas.visible = true
	for c in _caja_reglas.get_children():
		_caja_reglas.remove_child(c)
		c.queue_free()
	_caja_reglas.add_child(Tema.negrita(arriba, 26))
	_caja_reglas.add_child(Tema.titulo(nombre, 64))
	_caja_reglas.add_child(HSeparator.new())
	for i in lista.size():
		var fila := Tema.fila(18)
		var n := Tema.mano("%d" % (i + 1), 40, Tema.ROJO)
		n.custom_minimum_size.x = 30
		n.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		fila.add_child(n)
		var t := Tema.label(String(lista[i]), 32)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = 700
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fila.add_child(t)
		_caja_reglas.add_child(fila)


## en_rojo = es el impostor.
func papel(arriba: String, nombre: String, abajo: String, en_rojo: bool) -> void:
	_reglas.visible = false
	_hoja.visible = true
	_arriba.text = arriba
	_nombre.text = Tema.sin_gritar(nombre) if en_rojo else nombre
	_nombre.add_theme_color_override("font_color", Tema.ROJO if en_rojo else Tema.BIROME)
	# Los nombres largos más chicos, para que no se corten
	_nombre.add_theme_font_size_override("font_size", 92 if nombre.length() <= 15 else (72 if nombre.length() <= 20 else 56))
	_abajo.text = abajo


func reloj(texto: String) -> void:
	_reloj.text = texto
