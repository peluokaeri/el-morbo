extends PanelContainer
## Opciones: sonido (volúmenes y dispositivo), micrófono (dispositivo y push to talk) y pantalla. Se usa en el menú principal y en la pausa.

signal cerrar

var _btn_tecla: Button
var _esperando_tecla := false
var _caja: VBoxContainer
var _solapas: HBoxContainer
var _hojas: Control


func _ready() -> void:
	add_theme_stylebox_override("panel", EstiloPizarron.crear(42, 26))
	custom_minimum_size = Vector2(1000, 0)
	var todo := Tema.columna(16)
	add_child(todo)
	_solapas = Tema.fila(56)
	_solapas.alignment = BoxContainer.ALIGNMENT_CENTER
	todo.add_child(_solapas)
	_hojas = Control.new()
	_hojas.custom_minimum_size.y = 560
	todo.add_child(_hojas)

	# --- Sonido
	_caja = _pestania("Sonido")
	_slider("General", "Master")
	_slider("Voces", Micro.BUS_VOCES)
	_slider("Efectos", Micro.BUS_EFECTOS)
	_slider("Radio del bodegón", Micro.BUS_MUSICA)
	_slider("Ruido del salón", Micro.BUS_AMBIENTE)
	_selector_dispositivo("salida")

	# --- Micrófono
	_caja = _pestania("Micrófono")
	_selector_dispositivo("entrada")
	var usar := _tilde("Usar el micrófono")
	usar.button_pressed = Micro.activo
	usar.toggled.connect(Micro.set_activo)
	_caja.add_child(usar)
	var ruido := _tilde("Sacar el ruido de fondo (ventilador, teclado)")
	ruido.button_pressed = Micro.sin_ruido and Micro.hay_filtro()
	ruido.disabled = not Micro.hay_filtro()
	ruido.toggled.connect(Micro.set_sin_ruido)
	_caja.add_child(ruido)
	var ptt := _tilde("Hablar solo mientras aprieto una tecla")
	ptt.button_pressed = Micro.push_to_talk
	ptt.toggled.connect(func(v):
		Micro.set_push_to_talk(v)
		_btn_tecla.disabled = not v)
	_caja.add_child(ptt)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 10)
	_caja.add_child(fila)
	fila.add_child(Tema.tiza("Tecla para hablar", 32))
	_btn_tecla = _boton_tiza("")
	_btn_tecla.custom_minimum_size.x = 260
	_btn_tecla.disabled = not Micro.push_to_talk
	_btn_tecla.pressed.connect(func():
		_esperando_tecla = true
		_btn_tecla.text = "Apretá una tecla…")
	fila.add_child(_btn_tecla)
	_texto_tecla()
	_caja.add_child(Tema.tiza("Con M te muteás en cualquier momento.", 26, Tema.TIZA_GRIS))

	# --- Pantalla
	_caja = _pestania("Pantalla")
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
	var vs := _tilde("Sincronía vertical (VSync)")
	vs.button_pressed = Ajustes.vsync
	_caja.add_child(vs)
	var aplicar := func(_x = null):
		Ajustes.set_pantalla(modo.selected, Ajustes.RESOLUCIONES[res.selected], vs.button_pressed)
	modo.item_selected.connect(aplicar)
	res.item_selected.connect(aplicar)
	vs.toggled.connect(aplicar)
	_caja.add_child(Tema.tiza("F11 o Alt+Enter: pantalla completa en cualquier momento.", 26, Tema.TIZA_GRIS))

	var volver := Tema.boton_chapa("Listo")
	volver.size_flags_horizontal = Control.SIZE_SHRINK_END
	volver.pressed.connect(func(): cerrar.emit())
	todo.add_child(volver)
	_mostrar(0)


func _pestania(nombre: String) -> VBoxContainer:
	var caja := Tema.columna(14)
	caja.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hojas.add_child(caja)
	var b := _boton_tiza(nombre, 44)
	b.pressed.connect(func():
		Sonidos.tocar("click")
		_mostrar(caja.get_index()))
	_solapas.add_child(b)
	return caja


func _mostrar(i: int) -> void:
	for h in _hojas.get_children():
		h.visible = h.get_index() == i
	for b in _solapas.get_children():
		var c: Color = Tema.TIZA_AMARILLA if b.get_index() == i else Tema.TIZA_GRIS
		b.add_theme_color_override("font_color", c)
		b.add_theme_color_override("font_focus_color", c)
		b.add_theme_stylebox_override("normal", _raya(c if b.get_index() == i else Color.TRANSPARENT, 5))


func _raya(c: Color, grosor := 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.draw_center = false
	s.border_color = c
	s.border_width_bottom = grosor
	s.set_content_margin_all(4)
	return s


func _vestir_tiza(b: Button, tam: int) -> void:
	b.add_theme_font_override("font", Tema.MANUSCRITA)
	b.add_theme_font_size_override("font_size", tam)
	b.add_theme_stylebox_override("normal", _raya(Color(Tema.TIZA, 0.6)))
	b.add_theme_stylebox_override("hover", _raya(Tema.TIZA_AMARILLA))
	b.add_theme_stylebox_override("pressed", _raya(Tema.TIZA_AMARILLA))
	b.add_theme_stylebox_override("disabled", _raya(Color(Tema.TIZA, 0.25)))
	for c in ["font_color", "font_focus_color"]:
		b.add_theme_color_override(c, Tema.TIZA)
	for c in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Tema.TIZA_AMARILLA)
	b.add_theme_color_override("font_disabled_color", Color(Tema.TIZA, 0.35))


func _boton_tiza(texto: String, tam := 32) -> Button:
	var b := Button.new()
	b.text = texto
	_vestir_tiza(b, tam)
	return b


func _tilde(texto: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = texto
	c.add_theme_font_override("font", Tema.MANUSCRITA)
	c.add_theme_font_size_override("font_size", 32)
	c.add_theme_icon_override("checked", preload("res://datos/ui/tiza_tilde.png"))
	c.add_theme_icon_override("unchecked", preload("res://datos/ui/tiza_tilde_no.png"))
	for k in ["font_color", "font_pressed_color", "font_focus_color"]:
		c.add_theme_color_override(k, Tema.TIZA)
	for k in ["font_hover_color", "font_hover_pressed_color"]:
		c.add_theme_color_override(k, Tema.TIZA_AMARILLA)
	return c


func _opcion(texto: String, items: Array, sel: int) -> OptionButton:
	var fila := Tema.fila(28)
	fila.custom_minimum_size.y = 68
	_caja.add_child(fila)
	var l := Tema.tiza(texto, 34)
	l.custom_minimum_size.x = 330
	fila.add_child(l)
	var o := OptionButton.new()
	_vestir_tiza(o, 30)
	o.alignment = HORIZONTAL_ALIGNMENT_LEFT
	o.add_theme_icon_override("arrow", preload("res://datos/ui/abajo.png"))
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for it in items:
		o.add_item(String(it))
	for i in items.size():
		o.get_popup().set_item_as_radio_checkable(i, false)
	o.select(sel)
	fila.add_child(o)
	return o


func _selector_dispositivo(cual: String) -> void:
	var lista := Ajustes.dispositivos(cual)
	var items: Array = []
	for d in lista:
		items.append("Predeterminado del sistema" if d == "Default" else d)
	var o := _opcion("Dónde escuchás" if cual == "salida" else "Micrófono", items, maxi(lista.find(Ajustes.dispositivo(cual)), 0))
	o.clip_text = true
	o.custom_minimum_size.x = 220
	o.item_selected.connect(func(i): Ajustes.set_dispositivo(cual, lista[i]))


func _slider(texto: String, bus: String) -> void:
	var fila := Tema.fila(28)
	fila.custom_minimum_size.y = 68
	_caja.add_child(fila)
	var l := Tema.tiza(texto, 34)
	l.custom_minimum_size.x = 330
	fila.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.5
	s.step = 0.05
	s.value = Micro.volumen(bus)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.add_theme_stylebox_override("slider", Tema._linea(Color(Tema.TIZA, 0.35), 4))
	s.add_theme_stylebox_override("grabber_area", Tema._linea(Color("#d9d6c8"), 8))
	s.add_theme_stylebox_override("grabber_area_highlight", Tema._linea(Tema.TIZA, 8))
	fila.add_child(s)
	var pct := Tema.tiza("", 32)
	pct.custom_minimum_size.x = 100
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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
