class_name UiVolumenes
extends VBoxContainer
## Volumen de cada jugador y de tu micrófono. Va adentro de un papel: en la pausa y en las opciones
## del lobby. El nombre del que está hablando se pone verde, para saber a quién subir o bajar.

var _abierto: CheckBox
var _nombres: Dictionary = {}   ## id -> Label


func _init() -> void:
	add_theme_constant_override("separation", 12)


## Vuelve a armar los renglones con los que están ahora.
func armar() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_nombres.clear()
	add_child(Tema.negrita("Volumen de cada uno", 32))
	add_child(HSeparator.new())
	# En la mesa van también los que miran de afuera (si estás muerto, los escuchás)
	var ids: Array = Red.ids_por_asiento() + Red.mirones.keys()
	for id in ids:
		if id == Red.mi_id():
			continue
		var afuera: bool = Red.mirones.has(id)
		var nombre: String = Red.mirones[id]["nombre"] if afuera else Red.nombre_de(id)
		var personaje: String = Red.mirones[id]["personaje"] if afuera else Red.personaje_de(id)
		var quien := Tema.fila(16)
		quien.add_child(Tema.cara(personaje, 68.0 if ids.size() <= 8 else 48.0))
		var l := Tema.mano(nombre, clampi(290 / maxi(nombre.length(), 1), 20, 30))   # los nombres largos, más chicos
		quien.add_child(l)
		_nombres[id] = l
		_fila(quien, l, Micro.volumen_jugador(nombre), func(v: float): Micro.set_volumen_jugador(id, nombre, v), "chapita")
	if _nombres.is_empty():
		add_child(Tema.label("Todavía no hay nadie más en la mesa."))
	add_child(HSeparator.new())
	var yo := Tema.fila(14)
	yo.add_child(Tema.icono("mic", 30, Tema.TINTA))
	var ly := Tema.negrita("Tu micrófono")
	yo.add_child(ly)
	_fila(yo, ly, Micro.ganancia, func(v: float): Micro.set_ganancia(v), "chapita_azul")
	_abierto = CheckBox.new()
	_abierto.text = "Que me escuchen"
	_abierto.button_pressed = Micro.abierto
	_abierto.toggled.connect(Micro.set_abierto)
	add_child(_abierto)


## Si M cambió el micrófono con esto abierto.
func actualizar() -> void:
	if is_instance_valid(_abierto):
		_abierto.set_pressed_no_signal(Micro.abierto)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	for id in _nombres:
		_nombres[id].add_theme_color_override("font_color", Tema.VERDE if Micro.suena(id) else Tema.BIROME)


func _fila(quien: Control, nombre: Label, valor: float, al_cambiar: Callable, chapita: String) -> void:
	var fila := Tema.fila(14)
	add_child(fila)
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
