extends VBoxContainer
## Opciones: sonido (volúmenes y dispositivo), micrófono (dispositivo y push to talk) y pantalla. Se usa en el menú principal y en la pausa.

signal cerrar

var _btn_tecla: Button
var _esperando_tecla := false
var _caja: VBoxContainer


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	custom_minimum_size = Vector2(500, 0)
	var t := Tema.titulo("Opciones", 34)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(t)
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(500, 330)
	add_child(tabs)

	# --- Sonido
	_caja = _pestania(tabs, "Sonido")
	_caja.add_child(Tema.label("Volumen", 22, Tema.DORADO))
	_slider("General", "Master")
	_slider("Voces de los demás", Micro.BUS_VOCES)
	_slider("Efectos y sonidos", Micro.BUS_EFECTOS)
	_slider("Música (la radio del bodegón)", Micro.BUS_MUSICA)
	_slider("Ambiente (gente, platos, calle)", Micro.BUS_AMBIENTE)
	_caja.add_child(Tema.label("Dónde escuchás", 22, Tema.DORADO))
	_selector_dispositivo("salida")

	# --- Micrófono
	_caja = _pestania(tabs, "Micrófono")
	_selector_dispositivo("entrada")
	var usar := CheckBox.new()
	usar.text = "Usar micrófono (chat de voz del juego)"
	usar.button_pressed = Micro.activo
	usar.toggled.connect(Micro.set_activo)
	_caja.add_child(usar)
	var ptt := CheckBox.new()
	ptt.text = "Push to talk (solo te escuchan mientras apretás la tecla)"
	ptt.button_pressed = Micro.push_to_talk
	ptt.toggled.connect(func(v):
		Micro.set_push_to_talk(v)
		_btn_tecla.disabled = not v)
	_caja.add_child(ptt)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 10)
	_caja.add_child(fila)
	fila.add_child(Tema.label("Tecla para hablar:", 18))
	_btn_tecla = Button.new()
	_btn_tecla.custom_minimum_size.x = 160
	_btn_tecla.disabled = not Micro.push_to_talk
	_btn_tecla.pressed.connect(func():
		_esperando_tecla = true
		_btn_tecla.text = "Apretá una tecla…")
	fila.add_child(_btn_tecla)
	_texto_tecla()
	_caja.add_child(Tema.label("M mutea / desmutea en cualquier momento.", 15, Color(1, 0.9, 0.75, 0.7)))

	# --- Pantalla
	_caja = _pestania(tabs, "Pantalla")
	var modo := _opcion("Modo", Ajustes.MODOS, Ajustes.modo)
	var nombres_res: Array = []
	var sel_res := 0
	for i in Ajustes.RESOLUCIONES.size():
		var r: Vector2i = Ajustes.RESOLUCIONES[i]
		nombres_res.append("%d × %d" % [r.x, r.y])
		if r == Ajustes.resolucion:
			sel_res = i
	var res := _opcion("Resolución", nombres_res, sel_res)
	var cal := _opcion("Calidad gráfica", Ajustes.CALIDADES, Ajustes.calidad)
	cal.item_selected.connect(func(i): Ajustes.set_calidad(i))
	var san := _opcion("Sangre", Ajustes.SANGRES, Ajustes.sangre)
	san.item_selected.connect(func(i): Ajustes.set_sangre(i))
	var vs := CheckBox.new()
	vs.text = "Sincronía vertical (VSync)"
	vs.button_pressed = Ajustes.vsync
	_caja.add_child(vs)
	var aplicar := func(_x = null):
		Ajustes.set_pantalla(modo.selected, Ajustes.RESOLUCIONES[res.selected], vs.button_pressed)
	modo.item_selected.connect(aplicar)
	res.item_selected.connect(aplicar)
	vs.toggled.connect(aplicar)
	_caja.add_child(Tema.label("F11 o Alt+Enter: pantalla completa en cualquier momento.", 15, Color(1, 0.9, 0.75, 0.7)))

	var volver := Button.new()
	volver.text = "Volver"
	volver.pressed.connect(func(): cerrar.emit())
	add_child(volver)


func _pestania(tabs: TabContainer, nombre: String) -> VBoxContainer:
	var margen := MarginContainer.new()
	margen.name = nombre
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 10)
	tabs.add_child(margen)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 10)
	margen.add_child(caja)
	return caja


func _opcion(texto: String, items: Array, sel: int) -> OptionButton:
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)
	_caja.add_child(fila)
	var l := Tema.label(texto, 18)
	l.custom_minimum_size.x = 160
	fila.add_child(l)
	var o := OptionButton.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for it in items:
		o.add_item(String(it))
	o.select(sel)
	fila.add_child(o)
	return o


func _selector_dispositivo(cual: String) -> void:
	var lista := Ajustes.dispositivos(cual)
	var items: Array = []
	for d in lista:
		items.append("Predeterminado del sistema" if d == "Default" else d)
	var o := _opcion("Auriculares/parlantes" if cual == "salida" else "Micrófono", items, maxi(lista.find(Ajustes.dispositivo(cual)), 0))
	o.clip_text = true
	o.custom_minimum_size.x = 220
	o.item_selected.connect(func(i): Ajustes.set_dispositivo(cual, lista[i]))


func _slider(texto: String, bus: String) -> void:
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)
	_caja.add_child(fila)
	var l := Tema.label(texto, 18)
	l.custom_minimum_size.x = 200
	fila.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.5
	s.step = 0.05
	s.value = Micro.volumen(bus)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size.x = 180
	fila.add_child(s)
	var pct := Tema.label("", 16)
	pct.custom_minimum_size.x = 52
	fila.add_child(pct)
	var mostrar := func(v: float): pct.text = "%d%%" % int(round(v * 100.0))
	mostrar.call(s.value)
	s.value_changed.connect(func(v):
		Micro.set_volumen(bus, v)
		mostrar.call(v)
		if bus != Micro.BUS_VOCES:
			Sonidos.tocar("click"))


func _texto_tecla() -> void:
	_btn_tecla.text = OS.get_keycode_string(Micro.tecla_ptt)


func _input(event: InputEvent) -> void:
	if not _esperando_tecla or not (event is InputEventKey) or not event.pressed:
		return
	_esperando_tecla = false
	if event.keycode != KEY_ESCAPE:
		Micro.set_tecla_ptt(event.keycode)
	_texto_tecla()
	get_viewport().set_input_as_handled()
