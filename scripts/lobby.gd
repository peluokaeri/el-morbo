extends Node3D
## Lobby antes de jugar: los jugadores aparecen parados en fila a medida que entran.
## Cada uno cambia su personaje con las flechitas que tiene abajo.
## El host elige el minijuego (arriba) y lo arranca con EMPEZAR.
## Vive adentro de la Mesa (/root/Main/Mesa/Lobby) para que las RPC tengan el mismo camino.

const FiguraScript = preload("res://scripts/figura_lobby.gd")
const FILA_Z := 2.6          ## dónde se paran (lado de la puerta, mirando a la barra)
const SEPARACION := 0.95
const FOV := 50.0

var mesa: Node3D
var figuras: Dictionary = {}   ## peer_id -> figura
var eleccion := "numero"
var maximo := 100

var _camara: Camera3D
var _ui: Control
var _carteles: Dictionary = {} ## peer_id -> Control debajo de cada figura
var _tabs: HBoxContainer
var _barra_mic: ProgressBar
var _lbl_mic: Label
var _btn_eco: Button
var _lbl_detalle: Label
var _spin_max: SpinBox
var _caja_cats: Control = null    ## impostor: categorías de famosos que el host prende o apaga
var _btn_empezar: Button
var _caja_bots: Control   ## solo desde el editor: sumar y sacar bots para probar solo
var _lbl_espera: Label
var _lbl_info: Label


func _ready() -> void:
	_camara = Camera3D.new()
	_camara.fov = FOV
	add_child(_camara)
	_camara.make_current()
	var cfg := ConfigFile.new()
	cfg.load("user://config.cfg")
	maximo = int(cfg.get_value("partida", "maximo", 100))
	_armar_ui()
	Red.jugadores_cambiaron.connect(actualizar)
	Micro.estado_cambio.connect(_actualizar_info)
	actualizar()
	if Red.soy_host():
		_enviar_eleccion()


func activar() -> void:
	visible = true
	_ui.visible = true
	_camara.make_current()
	actualizar()


func desactivar() -> void:
	visible = false
	_ui.visible = false
	if _btn_eco and _btn_eco.button_pressed:
		_btn_eco.button_pressed = false


func figura_de(id: int) -> Node3D:
	return figuras.get(id)


# --- Jugadores en fila ---------------------------------------------------------

func actualizar() -> void:
	var ids := Red.ids_por_asiento()
	for id in figuras.keys():
		if not ids.has(id):
			figuras[id].queue_free()
			figuras.erase(id)
			_carteles[id].queue_free()
			_carteles.erase(id)
	var n := ids.size()
	for i in n:
		var id: int = ids[i]
		var f = figuras.get(id)
		if f == null:
			f = FiguraScript.new()
			add_child(f)
			figuras[id] = f
			_carteles[id] = _crear_cartel(id)
		f.position = Vector3(-(float(i) - float(n - 1) / 2.0) * SEPARACION, 0, FILA_Z)  # el host a la izquierda
		f.rotation = Vector3.ZERO   # la figura mira a -Z: hacia la cámara
		f.configurar(id, Red.personaje_de(id))
		f._ready()
		_actualizar_cartel(id)
	# La cámara se aleja según cuántos haya
	var ancho := float(maxi(n, 2)) * SEPARACION
	var fov_h := 2.0 * atan(tan(deg_to_rad(FOV) / 2.0) * 16.0 / 9.0)
	var dist := clampf((ancho / 2.0 + 0.9) / tan(fov_h / 2.0), 3.4, 5.0)
	_camara.global_position = global_transform * Vector3(0, 1.05, FILA_Z - dist)
	_camara.look_at(global_transform * Vector3(0, 0.72, FILA_Z), Vector3.UP)
	_actualizar_host()
	_actualizar_info()


func _process(_delta: float) -> void:
	if not visible:
		return
	if _barra_mic:
		_barra_mic.value = Micro.nivel
		var supera := Micro.nivel > Micro.UMBRAL_HABLA
		_barra_mic.modulate = Color(0.55, 1.0, 0.5) if supera else Color(1, 1, 1, 0.8)
		if not Micro.activo:
			_lbl_mic.text = "Micrófono apagado (Opciones > Micrófono)"
		elif not Micro.abierto:
			_lbl_mic.text = "Estás muteado (M). Igual podés probar acá."
		else:
			_lbl_mic.text = "Así te escuchan" if supera else "Hablá: la barra se pone verde cuando te escuchan"
	for id in _carteles:
		var f = figuras.get(id)
		if f == null:
			continue
		var c: Control = _carteles[id]
		var p := _camara.unproject_position(f.global_position + Vector3(0, -0.02, 0))
		c.position = p - Vector2(c.size.x / 2.0, -6.0)


func _crear_cartel(id: int) -> Control:
	var caja := VBoxContainer.new()
	caja.alignment = BoxContainer.ALIGNMENT_CENTER
	caja.custom_minimum_size.x = 220
	caja.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fila := HBoxContainer.new()
	fila.alignment = BoxContainer.ALIGNMENT_CENTER
	fila.add_theme_constant_override("separation", 6)
	caja.add_child(fila)
	var es_yo := id == Red.mi_id()
	if es_yo:
		var izq := Button.new()
		izq.text = "◀"
		izq.custom_minimum_size = Vector2(38, 34)
		izq.pressed.connect(_cambiar_personaje.bind(-1))
		fila.add_child(izq)
	var pj := Tema.label("", 18, Tema.DORADO)
	pj.name = "Personaje"
	pj.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pj.custom_minimum_size.x = 130
	pj.add_theme_constant_override("outline_size", 6)
	pj.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	fila.add_child(pj)
	if es_yo:
		var der := Button.new()
		der.text = "▶"
		der.custom_minimum_size = Vector2(38, 34)
		der.pressed.connect(_cambiar_personaje.bind(1))
		fila.add_child(der)
	var nom := Tema.label("", 20, Tema.CREMA)
	nom.name = "Nombre"
	nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nom.add_theme_constant_override("outline_size", 6)
	nom.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	caja.add_child(nom)
	_ui.add_child(caja)
	return caja


func _actualizar_cartel(id: int) -> void:
	var c: Control = _carteles.get(id)
	if c == null:
		return
	var pj: Label = c.find_child("Personaje", true, false)
	var nom: Label = c.find_child("Nombre", true, false)
	pj.text = Catalogo.nombre(Red.personaje_de(id))
	var extra := ""
	if id == 1:
		extra = "  (host)"
	elif Red.es_bot(id):
		extra = "  (bot)"
	nom.text = "✔ " + Red.nombre_de(id) + extra


func _cambiar_personaje(paso: int) -> void:
	var lista: Array = Catalogo.ORDEN
	var i := lista.find(Red.personaje_de(Red.mi_id()))
	i = posmod(i + paso, lista.size())
	Red.elegir_personaje(lista[i])
	Sonidos.tocar("click")


# --- Minijuego (lo elige el host) ------------------------------------------------

func _elegir(clave: String) -> void:
	if not Red.soy_host():
		return
	eleccion = clave
	Sonidos.tocar("click")
	_enviar_eleccion()


func _cambiar_maximo(v: float) -> void:
	maximo = int(v)
	var cfg := ConfigFile.new()
	cfg.load("user://config.cfg")
	cfg.set_value("partida", "maximo", maximo)
	cfg.save("user://config.cfg")
	_enviar_eleccion()


func _cambiar_categoria(prendida: bool, cat: String, chk: CheckBox) -> void:
	var apagadas: Array = Famosos.apagadas()
	if prendida:
		apagadas.erase(cat)
	elif not apagadas.has(cat):
		if apagadas.size() + 1 >= Famosos.categorias().size():
			chk.set_pressed_no_signal(true)   # tiene que quedar al menos una
			return
		apagadas.append(cat)
	var cfg := ConfigFile.new()
	cfg.load("user://config.cfg")
	cfg.set_value("partida", "categorias_apagadas", apagadas)
	cfg.save("user://config.cfg")
	Sonidos.tocar("click", -6.0)


func _enviar_eleccion() -> void:
	if Red.soy_host():
		_eleccion.rpc(eleccion, maximo)


@rpc("authority", "call_local", "reliable")
func _eleccion(clave: String, maxi_: int) -> void:
	eleccion = clave
	maximo = maxi_
	_actualizar_host()


func _empezar() -> void:
	if not Red.soy_host():
		return
	if eleccion == "noche":
		Juego.iniciar_noche({"minimo": 1, "maximo": maximo})
	else:
		Juego.iniciar_minijuego(eleccion, {"minimo": 1, "maximo": maximo})


func _actualizar_host() -> void:
	if _tabs == null:
		return
	for b in _tabs.get_children():
		var activo: bool = b.get_meta("clave") == eleccion
		b.button_pressed = activo
		b.disabled = not Red.soy_host() and not activo
	match eleccion:
		"numero":
			_lbl_detalle.text = "Números del 1 al %d   ·   turnos de 1 minuto   ·   2 intentos" % maximo
		"quien":
			_lbl_detalle.text = "Famosos en la frente   ·   turnos de 1 minuto   ·   2 intentos"
		"impostor":
			var faltan: int = int(Juego.MINIJUEGOS["impostor"]["minimo"]) - Red.jugadores.size()
			_lbl_detalle.text = "Una palabra cada uno y votación   ·   " + ("mínimo 3 jugadores (faltan %d)" % faltan if faltan > 0 else "1 impostor")
		"ruleta":
			_lbl_detalle.text = "3 vidas   ·   balas de verdad y de fogueo   ·   ítems"
		"noche":
			var juegos := "4 juegos seguidos" if Red.jugadores.size() >= 3 else "3 juegos seguidos (el Impostor necesita 3)"
			_lbl_detalle.text = juegos + "   ·   la ruleta cierra   ·   gana el que más suma   ·   foto grupal al final"
	_spin_max.visible = Red.soy_host() and eleccion in ["numero", "noche"]
	if _caja_cats:
		_caja_cats.visible = Red.soy_host() and eleccion in ["impostor", "noche"]
	_spin_max.set_value_no_signal(maximo)
	_btn_empezar.visible = Red.soy_host()
	if _caja_bots:
		_caja_bots.visible = Red.soy_host()
	var minimo := 2 if eleccion == "noche" else int(Juego.MINIJUEGOS[eleccion].get("minimo", 1))
	_btn_empezar.disabled = Red.jugadores.size() < minimo
	_lbl_espera.visible = not Red.soy_host()


func _actualizar_info() -> void:
	if _lbl_info == null:
		return
	var lineas: Array = []
	if Red.codigo_sala != "":
		lineas.append("Pasales el código por privado (no lo muestres en el stream)")
	var mic := "Micrófono apagado"
	if Micro.activo:
		mic = "MUTEADO (M)" if not Micro.abierto else ("● hablando" if Micro.hablando else "Micrófono abierto  ·  M: mutear")
	lineas.append(mic)
	lineas.append("%d jugador%s en el bodegón" % [Red.jugadores.size(), "" if Red.jugadores.size() == 1 else "es"])
	_lbl_info.text = "\n".join(PackedStringArray(lineas))


func _armar_ui() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 2
	add_child(capa)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.theme = Tema.obtener()
	capa.add_child(_ui)

	# Arriba al centro: los minijuegos (el host elige)
	var arriba := VBoxContainer.new()
	arriba.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	arriba.grow_horizontal = Control.GROW_DIRECTION_BOTH
	arriba.position.y = 16
	arriba.alignment = BoxContainer.ALIGNMENT_CENTER
	_ui.add_child(arriba)
	_tabs = HBoxContainer.new()
	_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_tabs.add_theme_constant_override("separation", 14)
	arriba.add_child(_tabs)
	for clave in Juego.MINIJUEGOS:
		var b := Button.new()
		b.text = String(Juego.MINIJUEGOS[clave]["nombre"]).to_upper()
		b.toggle_mode = true
		b.set_meta("clave", clave)
		b.add_theme_font_override("font", Tema.fuente_titulo())
		b.add_theme_font_size_override("font_size", 19)
		b.custom_minimum_size = Vector2(205, 44)
		b.pressed.connect(_elegir.bind(clave))
		_tabs.add_child(b)
	# Noche completa: todos los juegos seguidos
	var bn := Button.new()
	bn.text = "★ NOCHE COMPLETA"
	bn.toggle_mode = true
	bn.set_meta("clave", "noche")
	bn.add_theme_font_override("font", Tema.fuente_titulo())
	bn.add_theme_font_size_override("font_size", 19)
	bn.custom_minimum_size = Vector2(205, 44)
	bn.pressed.connect(_elegir.bind("noche"))
	_tabs.add_child(bn)
	_lbl_detalle = Tema.label("", 16, Tema.CREMA)
	_lbl_detalle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_detalle.add_theme_constant_override("outline_size", 5)
	_lbl_detalle.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	arriba.add_child(_lbl_detalle)

	# Arriba a la izquierda: salir
	var salir := Button.new()
	salir.text = "⟵  Salir"
	salir.position = Vector2(16, 76)
	salir.pressed.connect(Red.salir)
	_ui.add_child(salir)
	var y_info := 124.0
	if Red.codigo_sala != "":
		# Código de la sala: tapado (si alguien transmite, la gente del stream podría entrar).
		# Click lo copia sin mostrarlo; el ojito lo muestra un momento.
		var cod := Button.new()
		var tapado := func() -> String: return "SALA  " + Red.PREFIJO_CODIGO + "••••   (click: copiar)"
		cod.text = tapado.call()
		cod.tooltip_text = "Copia el código sin mostrarlo en pantalla"
		cod.add_theme_font_override("font", Tema.fuente_titulo())
		cod.add_theme_font_size_override("font_size", 26)
		cod.position = Vector2(16, 122)
		cod.pressed.connect(func():
			DisplayServer.clipboard_set(Red.codigo_sala)
			cod.text = "¡Copiado! Pegáselo a tus amigos por privado"
			get_tree().create_timer(1.8).timeout.connect(func():
				if is_instance_valid(cod):
					cod.text = tapado.call()))
		_ui.add_child(cod)
		var ver := Button.new()
		ver.text = "👁"
		ver.tooltip_text = "Mostrar el código 3 segundos (ojo si estás transmitiendo)"
		ver.add_theme_font_override("font", preload("res://scripts/eventos.gd").fuente_con_emoji())
		ver.add_theme_font_size_override("font_size", 22)
		ver.position = Vector2(16, 172)
		ver.pressed.connect(func():
			cod.text = "SALA  " + Red.codigo_sala
			get_tree().create_timer(3.0).timeout.connect(func():
				if is_instance_valid(cod):
					cod.text = tapado.call()))
		_ui.add_child(ver)
		y_info = 220.0
	elif Red.soy_host():
		# Por IP: tu IP no se muestra nunca, solo se copia
		var cip := Button.new()
		cip.text = "Copiar mi IP para pasársela a mis amigos"
		cip.tooltip_text = "Se copia sin mostrarse en pantalla"
		cip.position = Vector2(16, 122)
		cip.pressed.connect(func():
			var ips := Red.mis_ips()
			if not ips.is_empty():
				DisplayServer.clipboard_set(ips[0])
				cip.text = "¡Copiada! Pegásela por privado"
			else:
				cip.text = "No encontré tu IP"
			get_tree().create_timer(1.8).timeout.connect(func():
				if is_instance_valid(cip):
					cip.text = "Copiar mi IP para pasársela a mis amigos"))
		_ui.add_child(cip)
		y_info = 170.0
	_lbl_info = Tema.label("", 14, Color(1, 0.95, 0.85, 0.75))
	_lbl_info.position = Vector2(18, y_info)
	_lbl_info.add_theme_constant_override("outline_size", 4)
	_lbl_info.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_ui.add_child(_lbl_info)

	# Abajo a la izquierda: prueba de micrófono
	var prueba := PanelContainer.new()
	prueba.add_theme_stylebox_override("panel", Tema._caja(Color(0.08, 0.05, 0.03, 0.75), Color(0.75, 0.6, 0.35, 0.6), 1, 8, 10))
	prueba.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	prueba.grow_vertical = Control.GROW_DIRECTION_BEGIN
	prueba.position += Vector2(16, -16)
	_ui.add_child(prueba)
	var caja_mic := VBoxContainer.new()
	caja_mic.custom_minimum_size.x = 330
	caja_mic.add_theme_constant_override("separation", 6)
	prueba.add_child(caja_mic)
	caja_mic.add_child(Tema.label("Probá tu micrófono", 17, Tema.DORADO))
	_barra_mic = ProgressBar.new()
	_barra_mic.max_value = 1.0
	_barra_mic.show_percentage = false
	_barra_mic.custom_minimum_size = Vector2(300, 14)
	_barra_mic.add_theme_stylebox_override("background", Tema._caja(Color(0, 0, 0, 0.55), Color(1, 0.9, 0.7, 0.35), 1, 4))
	_barra_mic.add_theme_stylebox_override("fill", Tema._caja(Color(1.0, 0.85, 0.5), Color(0, 0, 0, 0), 0, 4))
	caja_mic.add_child(_barra_mic)
	_lbl_mic = Tema.label("", 13, Color(1, 0.95, 0.85, 0.8))
	caja_mic.add_child(_lbl_mic)
	var fila_vol := HBoxContainer.new()
	fila_vol.add_child(Tema.label("Tu volumen", 13, Color(1, 0.95, 0.85, 0.8)))
	var vol := HSlider.new()
	vol.min_value = 0.0
	vol.max_value = 2.0
	vol.step = 0.05
	vol.value = Micro.ganancia
	vol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vol.value_changed.connect(func(v): Micro.set_ganancia(v))
	fila_vol.add_child(vol)
	caja_mic.add_child(fila_vol)
	_btn_eco = Button.new()
	_btn_eco.toggle_mode = true
	_btn_eco.text = "Escucharme (con auriculares)"
	_btn_eco.toggled.connect(func(on):
		Micro.set_eco(on)
		_btn_eco.text = "Dejar de escucharme" if on else "Escucharme (con auriculares)")
	caja_mic.add_child(_btn_eco)

	# Abajo a la derecha: empezar (host) o esperando (los demás)
	var abajo := VBoxContainer.new()
	abajo.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	abajo.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	abajo.grow_vertical = Control.GROW_DIRECTION_BEGIN
	abajo.position -= Vector2(24, 24)
	abajo.alignment = BoxContainer.ALIGNMENT_END
	abajo.add_theme_constant_override("separation", 8)
	_ui.add_child(abajo)
	var fila_max := HBoxContainer.new()
	fila_max.alignment = BoxContainer.ALIGNMENT_END
	abajo.add_child(fila_max)
	_spin_max = SpinBox.new()
	_spin_max.min_value = 10
	_spin_max.max_value = 1000
	_spin_max.step = 10
	_spin_max.prefix = "Hasta el"
	_spin_max.value = maximo
	_spin_max.custom_minimum_size.x = 170
	_spin_max.value_changed.connect(_cambiar_maximo)
	fila_max.add_child(_spin_max)
	# Impostor: qué categorías de famosos entran (lo elige el host, se guarda en su config)
	var cats := VBoxContainer.new()
	cats.add_theme_constant_override("separation", 0)
	var tit := Tema.label("Categorías del Impostor", 16, Tema.CREMA)
	tit.add_theme_constant_override("outline_size", 5)
	tit.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	cats.add_child(tit)
	var apagadas: Array = Famosos.apagadas()
	for c in Famosos.categorias():
		var chk := CheckBox.new()
		chk.text = c.split(" (")[0]
		chk.button_pressed = not apagadas.has(c)
		chk.toggled.connect(_cambiar_categoria.bind(c, chk))
		cats.add_child(chk)
	var panel_cats := PanelContainer.new()
	panel_cats.add_theme_stylebox_override("panel", Tema._caja(Color(0.06, 0.03, 0.015, 0.78), Color(1, 0.9, 0.7, 0.3), 1, 8))
	panel_cats.add_child(cats)
	_caja_cats = panel_cats
	panel_cats.visible = false
	abajo.add_child(panel_cats)
	if Red.bots_permitidos():
		var fila_bots := HBoxContainer.new()
		fila_bots.alignment = BoxContainer.ALIGNMENT_CENTER
		fila_bots.add_theme_constant_override("separation", 8)
		var mas := Button.new()
		mas.text = "+ Bot"
		mas.tooltip_text = "Solo en el editor: suma un jugador de mentira para probar solo"
		mas.pressed.connect(func(): Red.agregar_bot(); Sonidos.tocar("click"))
		fila_bots.add_child(mas)
		var menos := Button.new()
		menos.text = "− Bot"
		menos.pressed.connect(func(): Red.sacar_bot(); Sonidos.tocar("click"))
		fila_bots.add_child(menos)
		_caja_bots = fila_bots
		abajo.add_child(fila_bots)
	_btn_empezar = Button.new()
	_btn_empezar.text = "EMPEZAR  ▶"
	_btn_empezar.add_theme_font_override("font", Tema.fuente_titulo())
	_btn_empezar.add_theme_font_size_override("font_size", 30)
	_btn_empezar.custom_minimum_size = Vector2(240, 64)
	_btn_empezar.pressed.connect(_empezar)
	abajo.add_child(_btn_empezar)
	_lbl_espera = Tema.label("Esperando que el host arranque…", 20, Tema.CREMA)
	_lbl_espera.add_theme_constant_override("outline_size", 5)
	_lbl_espera.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	abajo.add_child(_lbl_espera)
