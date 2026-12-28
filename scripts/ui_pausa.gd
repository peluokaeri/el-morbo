class_name UiPausa
extends Control
## Pausa (ESC): a la izquierda la comanda con las opciones y las teclas; a la derecha, el volumen
## de cada jugador y de tu micrófono, sin entrar a ningún menú.

signal seguir
signal opciones

const TECLAS := [["E", "Usar lo que mirás"], ["T", "Gestos"], ["B", "Susurrar al de al lado"], ["Y", "Chat"], ["M", "Mutearte"], ["Tab", "Puntos"], ["F11", "Pantalla completa"]]

var _volumenes: PanelContainer
var _volver: Button
var _abierto: CheckBox


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sombra := ColorRect.new()
	sombra.color = Color(0.04, 0.02, 0.01, 0.55)
	sombra.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sombra.mouse_filter = Control.MOUSE_FILTER_IGNORE   # un clic afuera de los papeles vuelve al juego
	add_child(sombra)

	var papel := Tema.comanda()
	papel.position = Vector2(70, 66)
	papel.custom_minimum_size.x = 520
	Tema.torcer(papel, -0.8)
	add_child(papel)
	var caja := Tema.columna(8)
	papel.add_child(caja)
	caja.add_child(Tema.titulo("Pausa", 58))
	caja.add_child(HSeparator.new())
	var b := Tema.boton_chapa("Seguir jugando")
	b.pressed.connect(func(): seguir.emit())
	caja.add_child(b)
	_renglon(caja, "Opciones").pressed.connect(func(): opciones.emit())
	if Red.codigo_sala != "":
		var cod := _renglon(caja, "Copiar el código")
		cod.tooltip_text = "Lo copia sin mostrarlo. Pasalo por privado."
		cod.pressed.connect(func():
			DisplayServer.clipboard_set(Red.codigo_sala)
			cod.text = "Copiado"
			get_tree().create_timer(1.5).timeout.connect(func():
				if is_instance_valid(cod):
					cod.text = "Copiar el código"))
	_volver = _renglon(caja, "Volver al lobby")
	_volver.pressed.connect(Juego.volver_al_lobby)
	_renglon(caja, "Salir de la mesa").pressed.connect(Red.salir)
	var aire := Control.new()
	aire.custom_minimum_size.y = 14
	caja.add_child(aire)
	caja.add_child(Tema.negrita("Teclas"))
	var grilla := GridContainer.new()
	grilla.columns = 2
	grilla.add_theme_constant_override("h_separation", 26)
	grilla.add_theme_constant_override("v_separation", 8)
	caja.add_child(grilla)
	for t in TECLAS:
		var f := Tema.fila(12)
		f.add_child(Tema.tecla(t[0]))
		f.add_child(Tema.label(t[1]))
		grilla.add_child(f)

	_volumenes = Tema.comanda()
	_volumenes.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_volumenes.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_volumenes.offset_left = -50
	_volumenes.offset_right = -50
	_volumenes.offset_top = 42
	_volumenes.custom_minimum_size.x = 580
	Tema.torcer(_volumenes, 0.8)
	Tema.a_medida(_volumenes)
	add_child(_volumenes)


func _renglon(caja: Control, texto: String) -> Button:
	var b := Tema.boton_texto(texto, 30, Tema.TINTA, true)
	b.add_theme_font_override("font", Tema.IMPRESA_NEGRITA)
	caja.add_child(b)
	return b


func abrir() -> void:
	visible = true
	_volver.visible = Red.soy_host()
	_armar_volumenes()


## Si M cambió el micrófono con la pausa abierta.
func actualizar() -> void:
	if is_instance_valid(_abierto):
		_abierto.set_pressed_no_signal(Micro.abierto)


func _armar_volumenes() -> void:
	for c in _volumenes.get_children():
		_volumenes.remove_child(c)
		c.queue_free()
	var caja := Tema.columna(12)
	_volumenes.add_child(caja)
	caja.add_child(Tema.negrita("Volumen de cada uno", 32))
	caja.add_child(HSeparator.new())
	var solo := true
	for id in Red.ids_por_asiento():
		if id == Red.mi_id():
			continue
		solo = false
		var nombre := Red.nombre_de(id)
		var quien := Tema.fila(16)
		quien.add_child(Tema.cara(Red.personaje_de(id)))
		var l := Tema.mano(nombre, 30)
		quien.add_child(l)
		_fila(caja, quien, l, Micro.volumen_jugador(nombre), func(v: float): Micro.set_volumen_jugador(id, nombre, v), "chapita")
	if solo:
		caja.add_child(Tema.label("Todavía no hay nadie más en la mesa."))
	caja.add_child(HSeparator.new())
	var yo := Tema.fila(14)
	yo.add_child(Tema.icono("mic", 30, Tema.TINTA))
	var ly := Tema.negrita("Tu micrófono")
	yo.add_child(ly)
	_fila(caja, yo, ly, Micro.ganancia, func(v: float): Micro.set_ganancia(v), "chapita_azul")
	_abierto = CheckBox.new()
	_abierto.text = "Que me escuchen"
	_abierto.button_pressed = Micro.abierto
	_abierto.toggled.connect(Micro.set_abierto)
	caja.add_child(_abierto)


func _fila(caja: Control, quien: Control, nombre: Label, valor: float, al_cambiar: Callable, chapita: String) -> void:
	var fila := Tema.fila(14)
	caja.add_child(fila)
	quien.custom_minimum_size.x = 236
	nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nombre.clip_text = true
	nombre.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	fila.add_child(quien)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 2.0
	s.step = 0.05
	s.value = valor
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fila.add_child(s)
	var pct := Tema.negrita("", 26)
	pct.custom_minimum_size.x = 72
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fila.add_child(pct)
	var pintar := func(v: float):
		pct.text = "mudo" if v < 0.01 else "%d%%" % int(round(v * 100))
		nombre.modulate.a = 0.5 if v < 0.01 else 1.0
		var ico: Texture2D = load("res://datos/ui/%s.png" % ("chapita_gris" if v < 0.01 else chapita))
		s.add_theme_icon_override("grabber", ico)
		s.add_theme_icon_override("grabber_highlight", ico)
	pintar.call(valor)
	s.value_changed.connect(func(v: float):
		pintar.call(v)
		al_cambiar.call(v))
