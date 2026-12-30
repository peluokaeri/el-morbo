extends Node3D
## Lobby antes de jugar: los jugadores aparecen parados en fila a medida que entran.
## Cada uno cambia su personaje con las flechitas que tiene abajo.
## El host elige el minijuego (arriba) y lo arranca con EMPEZAR.
## Vive adentro de la Mesa (/root/Main/Mesa/Lobby) para que las RPC tengan el mismo camino.

const FiguraScript = preload("res://scripts/figura_lobby.gd")
const FILA_Z := 2.6          ## dónde se paran (lado de la puerta, mirando a la barra)
const SEPARACION := 0.95
const FOV := 50.0
const ANCHO_CARTEL := 184.0
const ALTO_CARTEL := 112.0   ## del piso de la figura al borde de abajo de su papelito (con lo torcido)
const TECHO_CARTELES := 158.0   ## hasta acá llegan los carteles de los minijuegos: abajo van las cabezas
const ALTO_FIGURA := 1.82

var mesa: Node3D
var figuras: Dictionary = {}   ## peer_id -> figura
var eleccion := "numero"
var maximo := 100

var _camara: Camera3D
var _ui: Lienzo
var _carteles: Dictionary = {} ## peer_id -> Control debajo de cada figura
var _tabs: Control        ## los carteles colgados, uno por minijuego
var _barra_mic: BarraVoz
var _lbl_mic: Label
var _ico_mic: TextureRect
var _vol_mic: HSlider
var _grilla_cats: GridContainer
var _pop_opciones: Control   ## opciones y volumen de cada uno
var _volumenes: UiVolumenes
var _btn_eco: Button
var _lbl_detalle: Label
var _spin_max: SpinBox
var _fila_max: Control
var _btn_eventos: Button
var _pop_eventos: Control    ## tapa la sala mientras está abierto
var _chks_eventos: Dictionary = {}
var _caja_cats: Control = null    ## impostor: categorías de famosos que el host prende o apaga
var _btn_empezar: Button
var _caja_bots: Control   ## solo desde el editor: sumar y sacar bots para probar solo
var _lbl_espera: Label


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
	_ui.resized.connect(_acomodar)
	_acomodar()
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
	_cerrar_opciones()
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
		if id != Red.mi_id():
			Micro.preparar_voz(id, Red.nombre_de(id))
	if _pop_opciones.visible:
		_volumenes.armar()
	_encuadrar()
	_actualizar_host()

## La cámara se acomoda para que entre toda la fila de costado, y para que los pies y los papelitos
## con los nombres queden siempre arriba de las comandas de abajo (con pocos, las tapaban).
func _encuadrar() -> void:
	var alto := _ui.size.y
	if alto <= 0.0:
		return
	var aspecto := _ui.size.x / alto
	var pies := alto - _alto_comandas() - ALTO_CARTEL
	# Tan lejos como haga falta para que entren las dos cosas: el ancho de la fila y el alto de las figuras
	var n := maxi(figuras.size(), 2)
	var medio_ancho := float(n) * SEPARACION / 2.0 + (0.36 if n > 6 else 0.9)
	var t := tan(deg_to_rad(FOV) / 2.0)
	var dist := maxf(medio_ancho / (t * aspecto), ALTO_FIGURA * alto / (2.0 * t * (pies - TECHO_CARTELES)))
	if dist > 5.0:   # más atrás está la barra: en pantallas cuadradas se abre el ángulo
		t *= dist / 5.0
		dist = 5.0
	dist = maxf(dist, 3.4)
	_camara.fov = rad_to_deg(2.0 * atan(t))
	var y := 1.05
	var bajo_eje := atan((pies / alto * 2.0 - 1.0) * t)
	_camara.position = Vector3(0, y, FILA_Z - dist)
	_camara.rotation = Vector3(bajo_eje - atan(y / dist), PI, 0)


## Pantallas menos anchas (16:10, 4:3): la comanda de la partida se angosta para no pisar la del código.
func _angosto() -> bool:
	return _ui.size.x < 1890.0


func _alto_comandas() -> float:
	return 290.0 if _angosto() else 258.0


## Cuánto ocupan, desde abajo, las comandas y los nombres (el chat va arriba de eso).
func alto_ocupado() -> float:
	return _alto_comandas() + ALTO_CARTEL


func _acomodar() -> void:
	_grilla_cats.columns = 2 if _angosto() else 4
	_lbl_detalle.custom_minimum_size.x = 400 if _angosto() else 480
	_encuadrar()


func _process(_delta: float) -> void:
	if not visible:
		return
	if _barra_mic:
		var supera := Micro.nivel > Micro.UMBRAL_HABLA
		_barra_mic.se_oye = supera
		_barra_mic.nivel = Micro.nivel
		if not Micro.activo:
			_lbl_mic.text = "Está apagado (ver Opciones)"
		elif not Micro.abierto:
			_lbl_mic.text = "Estás muteado (M)"
		elif Micro.satura > 0.0:
			_lbl_mic.text = "Muy fuerte: bajalo en Windows"
		else:
			_lbl_mic.text = "Te escuchan bien" if supera else "Probá el micrófono"
		var mudo := not Micro.activo or not Micro.abierto
		_lbl_mic.add_theme_color_override("font_color", Tema.ROJO if mudo else Tema.TINTA)
		_ico_mic.texture = preload("res://datos/ui/mic_no.png") if mudo else preload("res://datos/ui/mic.png")
		_ico_mic.modulate = Tema.ROJO if mudo else Tema.TINTA
	for id in _carteles:
		var f = figuras.get(id)
		if f == null:
			continue
		var c: Control = _carteles[id]
		var p := _ui.a_lienzo(_camara.unproject_position(f.global_position + Vector3(0, -0.02, 0)))
		c.position = p + Vector2(0, 14)


## El papelito con el nombre, abajo de cada figura. El tuyo tiene flechas para cambiar de personaje.
func _crear_cartel(id: int) -> Control:
	var todo := Control.new()   # el origen queda en el medio, a los pies de la figura
	todo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(todo)
	_ui.move_child(todo, 0)
	var papel := Tema.papelito(8, 5)
	papel.position.x = -ANCHO_CARTEL / 2.0
	papel.custom_minimum_size = Vector2(ANCHO_CARTEL, 86)
	Tema.torcer(papel, [-1.2, 1.0, -0.6, 1.4][id % 4])
	todo.add_child(papel)
	var caja := Tema.columna(-8)
	caja.alignment = BoxContainer.ALIGNMENT_CENTER
	papel.add_child(caja)
	var nom := Tema.mano("", 32)
	nom.name = "Nombre"
	var pj := Tema.label("", 24)
	pj.name = "Personaje"
	for l in [nom, pj]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.custom_minimum_size.x = ANCHO_CARTEL - 16
		caja.add_child(l)
	if id == Red.mi_id():
		for paso in [-1, 1]:
			var f := TextureButton.new()
			f.texture_normal = load("res://datos/ui/%s.png" % ("izq" if paso < 0 else "der"))
			f.ignore_texture_size = true
			f.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
			f.size = Vector2(44, 56)
			f.position = Vector2(paso * (ANCHO_CARTEL / 2.0 + 24) - 22, 16)
			f.tooltip_text = "Cambiar de personaje"
			f.mouse_entered.connect(func(): f.modulate = Color(1.25, 1.2, 1.1))
			f.mouse_exited.connect(func(): f.modulate = Color.WHITE)
			f.pressed.connect(_cambiar_personaje.bind(paso))
			todo.add_child(f)
	return todo


func _actualizar_cartel(id: int) -> void:
	var c: Control = _carteles.get(id)
	if c == null:
		return
	var pj: Label = c.find_child("Personaje", true, false)
	var nom: Label = c.find_child("Nombre", true, false)
	pj.text = Catalogo.nombre(Red.personaje_de(id))
	nom.text = Red.nombre_de(id)
	nom.add_theme_font_size_override("font_size", clampi(330 / maxi(nom.text.length(), 1), 18, 32))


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
	Juego.iniciar_minijuego(eleccion, {"minimo": 1, "maximo": maximo})


func _actualizar_host() -> void:
	if _tabs == null:
		return
	for b in _tabs.get_children():
		var activo: bool = b.get_meta("clave") == eleccion
		b.button_pressed = activo
		b.disabled = not Red.soy_host() and not activo
		b.position.y = 52 if activo else 42   # el elegido cuelga un poco más abajo
	match eleccion:
		"numero":
			_lbl_detalle.text = "Turnos de 1 minuto y 2 intentos para adivinar."
		"quien":
			_lbl_detalle.text = "Un famoso en cada frente. Turnos de 1 minuto y 2 intentos."
		"impostor":
			var faltan: int = int(Juego.MINIJUEGOS["impostor"]["minimo"]) - Red.jugadores.size()
			_lbl_detalle.text = "Se juega de 3 para arriba: falta%s %d." % ["n" if faltan > 1 else "", faltan] if faltan > 0 else "Una palabra cada uno, y después se vota."
		"ruleta":
			_lbl_detalle.text = "3 vidas, balas de verdad y de fogueo, e ítems para zafar."
	_fila_max.visible = Red.soy_host() and eleccion == "numero"
	if _caja_cats:
		_caja_cats.visible = Red.soy_host() and eleccion == "impostor"
	_spin_max.set_value_no_signal(maximo)
	_btn_empezar.visible = Red.soy_host()
	if _caja_bots:
		_caja_bots.visible = Red.soy_host()
	if _btn_eventos:
		_btn_eventos.visible = Red.soy_host()
	var minimo := int(Juego.MINIJUEGOS[eleccion].get("minimo", 1))
	_btn_empezar.disabled = Red.jugadores.size() < minimo
	_lbl_espera.visible = not Red.soy_host()
	_lbl_espera.text = "Arranca cuando\nquiera %s" % Red.nombre_de(1)


func _armar_ui() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 2
	add_child(capa)
	_ui = Lienzo.new()
	capa.add_child(_ui)

	# Arriba: los minijuegos, en carteles colgados del techo (el host elige)
	_tabs = Control.new()
	_tabs.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_tabs)
	for clave in Juego.MINIJUEGOS:
		_colgar_cartel(clave, String(Juego.MINIJUEGOS[clave]["nombre"]))

	var salir := Tema.boton_texto("Salir", 30, Tema.CREMA, true)
	salir.position = Vector2(48, 34)
	salir.pressed.connect(Red.salir)
	_ui.add_child(salir)
	var op := Tema.boton_texto("Opciones", 30, Tema.CREMA, true)
	op.position = Vector2(150, 34)
	op.pressed.connect(_abrir_opciones)
	_ui.add_child(op)

	_armar_microfono()
	_armar_codigo()
	_armar_partida()
	_armar_opciones()


func _colgar_cartel(clave: String, nombre: String) -> void:
	var total := Juego.MINIJUEGOS.size()
	var i := _tabs.get_child_count()
	var b := Button.new()
	b.text = nombre
	b.toggle_mode = true
	b.set_meta("clave", clave)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size = Vector2(282, 90)
	b.position = Vector2((i - total / 2.0) * 296 + 7, 42)
	b.add_theme_font_override("font", Tema.FILETEADA)
	b.add_theme_font_size_override("font_size", 32)
	b.add_theme_constant_override("line_spacing", -8)
	Tema.sombra(b, 2)
	var apagado := EstiloChapa.crear(Color("#4d100e"), Color("#8a6220"), 16, 6, true)
	b.add_theme_stylebox_override("normal", apagado)
	b.add_theme_stylebox_override("disabled", apagado)
	b.add_theme_stylebox_override("hover", EstiloChapa.crear(Color("#6b1613"), Color("#b88430"), 16, 6, true))
	for e in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(e, EstiloChapa.crear(Tema.BORDO, EstiloChapa.DORADO, 16, 6, true, 1.0))
	for c in ["font_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(c, Color("#a58d68"))
	for c in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Tema.DORADO)
	b.pressed.connect(_elegir.bind(clave))
	for x in [40, 238]:
		var hilo := ColorRect.new()
		hilo.color = Color("#17110d")
		hilo.position = Vector2(x, -80)
		hilo.size = Vector2(4, 80)
		hilo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(hilo)
	_tabs.add_child(b)


## Una comanda apoyada en el borde de abajo, a tantos píxeles de la izquierda.
func _comanda_abajo(x: float, ancho: float, grados: float) -> VBoxContainer:
	var papel := Tema.comanda()
	var estilo := Tema.estilo_comanda()
	estilo.content_margin_top = 22
	estilo.content_margin_bottom = 24
	papel.add_theme_stylebox_override("panel", estilo)
	papel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	papel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	papel.offset_left = x
	papel.offset_right = x
	papel.offset_top = -34
	papel.offset_bottom = -34
	papel.custom_minimum_size.x = ancho
	Tema.torcer(papel, grados)
	_ui.add_child(papel)
	var caja := Tema.columna(6)
	papel.add_child(caja)
	return caja


func _armar_microfono() -> void:
	var caja := _comanda_abajo(44, 450, -0.6)
	var arriba := Tema.fila(12)
	_ico_mic = Tema.icono("mic", 30)
	arriba.add_child(_ico_mic)
	_lbl_mic = Tema.negrita("")
	_lbl_mic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_mic.clip_text = true   # el papel no cambia de ancho con el texto (con M tapaba al de al lado)
	arriba.add_child(_lbl_mic)
	caja.add_child(arriba)
	_barra_mic = BarraVoz.new()
	caja.add_child(_barra_mic)
	var fila := Tema.fila(14)
	caja.add_child(fila)
	fila.add_child(Tema.label("Tu volumen", 24))
	var vol := HSlider.new()
	vol.min_value = 0.0
	vol.max_value = 2.0
	vol.step = 0.05
	vol.value = Micro.ganancia
	vol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vol.value_changed.connect(func(v): Micro.set_ganancia(v))
	fila.add_child(vol)
	_vol_mic = vol
	_btn_eco = Tema.boton_texto("Escucharme", 24, Tema.TINTA, true)
	_btn_eco.toggle_mode = true
	_btn_eco.tooltip_text = "Te devuelve tu propia voz. Usá auriculares."
	_btn_eco.toggled.connect(func(on):
		Micro.set_eco(on)
		_btn_eco.text = "Cortar" if on else "Escucharme")
	fila.add_child(_btn_eco)
	var otros := Tema.boton_texto("Volumen de los demás", 24, Tema.TINTA, true)
	otros.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	otros.pressed.connect(_abrir_opciones)
	caja.add_child(otros)


func _armar_codigo() -> void:
	if Red.codigo_sala != "":
		# Código de la sala: tapado (si alguien transmite, la gente del stream podría entrar).
		# Copiar no lo muestra; el ojito lo muestra un momento.
		var caja := _comanda_abajo(524, 290, 0.8)
		var tapado := Red.PREFIJO_CODIGO + "••••"
		caja.add_child(Tema.label("Código de la mesa", 24))
		var cod := Tema.mano(tapado, 38)
		caja.add_child(cod)
		var fila := Tema.fila(24)
		caja.add_child(fila)
		var copiar := Tema.boton_texto("Copiar", 26, Tema.TINTA, true)
		copiar.tooltip_text = "Lo copia sin mostrarlo. Pasalo por privado."
		copiar.pressed.connect(func():
			DisplayServer.clipboard_set(Red.codigo_sala)
			_avisar(copiar, "Copiado", "Copiar"))
		fila.add_child(copiar)
		var ver := Tema.boton_texto("Ver", 26, Tema.TINTA, true)
		ver.tooltip_text = "Lo muestra 3 segundos (ojo si estás transmitiendo)"
		ver.pressed.connect(func():
			cod.text = Red.codigo_sala
			get_tree().create_timer(3.0).timeout.connect(func():
				if is_instance_valid(cod):
					cod.text = tapado))
		fila.add_child(ver)
	elif Red.soy_host():
		# Por IP: tu IP no se muestra nunca, solo se copia
		var caja := _comanda_abajo(524, 290, 0.8)
		caja.add_child(Tema.label("Mesa por IP", 24))
		var cip := Tema.boton_texto("Copiar mi IP", 26, Tema.TINTA, true)
		cip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		cip.tooltip_text = "La copia sin mostrarla. Pasala por privado."
		cip.pressed.connect(func():
			var ips := Red.mis_ips()
			if not ips.is_empty():
				DisplayServer.clipboard_set(ips[0])
			_avisar(cip, "No encontré tu IP" if ips.is_empty() else "Copiada", "Copiar mi IP"))
		caja.add_child(cip)


## Cambia el texto de un botón un momento y lo devuelve.
func _avisar(b: Button, texto: String, vuelve: String) -> void:
	b.text = texto
	get_tree().create_timer(1.8).timeout.connect(func():
		if is_instance_valid(b):
			b.text = vuelve)


## Abajo a la derecha: cómo es la partida, y empezar (host) o esperar (los demás).
func _armar_partida() -> void:
	var papel := Tema.comanda()
	var estilo := Tema.estilo_comanda()
	estilo.content_margin_top = 22
	estilo.content_margin_bottom = 24
	papel.add_theme_stylebox_override("panel", estilo)
	papel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	papel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	papel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	papel.offset_left = -44
	papel.offset_right = -44
	papel.offset_top = -34
	papel.offset_bottom = -34
	Tema.torcer(papel, -0.6)
	Tema.a_medida(papel)
	_ui.add_child(papel)
	var fila := Tema.fila(36)
	papel.add_child(fila)
	var izq := Tema.columna(8)
	izq.alignment = BoxContainer.ALIGNMENT_CENTER
	fila.add_child(izq)
	_lbl_detalle = Tema.label("", 26)
	_lbl_detalle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_detalle.custom_minimum_size.x = 480
	izq.add_child(_lbl_detalle)
	_fila_max = Tema.fila(14)
	izq.add_child(_fila_max)
	_fila_max.add_child(Tema.negrita("Números hasta el"))
	_spin_max = SpinBox.new()
	_spin_max.min_value = 10
	_spin_max.max_value = 1000
	_spin_max.step = 10
	_spin_max.value = maximo
	_spin_max.custom_minimum_size.x = 150
	_spin_max.value_changed.connect(_cambiar_maximo)
	_fila_max.add_child(_spin_max)
	# Impostor: qué categorías de famosos entran (lo elige el host, se guarda en su config)
	_caja_cats = Tema.columna(4)
	_caja_cats.visible = false
	izq.add_child(_caja_cats)
	_caja_cats.add_child(Tema.negrita("De qué salen los famosos"))
	var grilla := GridContainer.new()
	_grilla_cats = grilla
	grilla.columns = 4
	grilla.add_theme_constant_override("h_separation", 22)
	grilla.add_theme_constant_override("v_separation", 2)
	_caja_cats.add_child(grilla)
	var apagadas: Array = Famosos.apagadas()
	for c in Famosos.categorias():
		var chk := CheckBox.new()
		chk.text = c.split(" (")[0].trim_prefix("Los del ").replace("Argentinos famosos", "Argentinos").trim_suffix(" argentinos")
		chk.button_pressed = not apagadas.has(c)
		chk.toggled.connect(_cambiar_categoria.bind(c, chk))
		grilla.add_child(chk)

	# Eventos (pelu, 2026-12-29): el host elige cuáles pueden salir. Se guarda en su config.
	_btn_eventos = Tema.boton_texto("", 24, Tema.TINTA, true)
	_btn_eventos.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_btn_eventos.pressed.connect(_abrir_eventos)
	izq.add_child(_btn_eventos)
	_armar_eventos()

	var der := Tema.columna(10)
	der.alignment = BoxContainer.ALIGNMENT_CENTER
	fila.add_child(der)
	_btn_empezar = Tema.boton_chapa("Empezar", 46)
	_btn_empezar.pressed.connect(_empezar)
	der.add_child(_btn_empezar)
	if Red.bots_permitidos():
		_caja_bots = Tema.fila(24)
		_caja_bots.alignment = BoxContainer.ALIGNMENT_CENTER
		var mas := Tema.boton_texto("+ Bot", 24, Tema.TINTA, true)
		mas.tooltip_text = "Solo en el editor: suma un jugador de mentira para probar solo"
		mas.pressed.connect(func(): Red.agregar_bot(); Sonidos.tocar("click"))
		_caja_bots.add_child(mas)
		var menos := Tema.boton_texto("− Bot", 24, Tema.TINTA, true)
		menos.pressed.connect(func(): Red.sacar_bot(); Sonidos.tocar("click"))
		_caja_bots.add_child(menos)
		der.add_child(_caja_bots)
	_lbl_espera = Tema.mano("", 30)
	_lbl_espera.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	der.add_child(_lbl_espera)


# --- Eventos que pueden salir (lo elige el host) ------------------------------------------

const EventosScript := preload("res://scripts/eventos.gd")


func _armar_eventos() -> void:
	_pop_eventos = Control.new()
	_pop_eventos.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pop_eventos.visible = false
	_ui.add_child(_pop_eventos)
	# Un clic afuera del papel lo cierra
	var sombra := ColorRect.new()
	sombra.color = Color(0.04, 0.02, 0.01, 0.55)
	sombra.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sombra.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_cerrar_eventos())
	_pop_eventos.add_child(sombra)
	var papel := Tema.comanda()
	papel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	papel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	papel.grow_vertical = Control.GROW_DIRECTION_BOTH
	Tema.torcer(papel, -0.5)
	_pop_eventos.add_child(papel)
	var col := Tema.columna(14)
	papel.add_child(col)
	var arriba := Tema.fila(30)
	col.add_child(arriba)
	var tit := Tema.titulo("Lo que puede pasar", 48)
	tit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arriba.add_child(tit)
	var todos := Tema.boton_texto("Marcar todos", 26, Tema.TINTA, true)
	todos.pressed.connect(func(): _marcar_todos(true))
	arriba.add_child(todos)
	var ninguno := Tema.boton_texto("Desmarcar todos", 26, Tema.TINTA, true)
	ninguno.pressed.connect(func(): _marcar_todos(false))
	arriba.add_child(ninguno)
	col.add_child(HSeparator.new())
	var grilla := GridContainer.new()
	grilla.columns = 3
	grilla.add_theme_constant_override("h_separation", 44)
	grilla.add_theme_constant_override("v_separation", 10)
	col.add_child(grilla)
	var apagados := EventosScript.apagados()
	for clave in EventosScript.EVENTOS:
		var chk := CheckBox.new()
		chk.text = str(EventosScript.EVENTOS[clave].nombre).trim_prefix("¡").trim_suffix("!")
		chk.button_pressed = not apagados.has(clave)
		chk.toggled.connect(func(_si: bool): _guardar_eventos(); Sonidos.tocar("click", -6.0))
		grilla.add_child(chk)
		_chks_eventos[clave] = chk
	var listo := Tema.boton_chapa("Listo", 36)
	listo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	listo.pressed.connect(_cerrar_eventos)
	col.add_child(listo)
	_texto_eventos()


## Las mismas opciones del menú, y al lado el volumen de cada jugador.
func _armar_opciones() -> void:
	_pop_opciones = Control.new()
	_pop_opciones.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pop_opciones.visible = false
	_ui.add_child(_pop_opciones)
	var sombra := ColorRect.new()
	sombra.color = Color(0.04, 0.02, 0.01, 0.55)
	sombra.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sombra.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_cerrar_opciones())
	_pop_opciones.add_child(sombra)
	var fila := Tema.fila(44)
	fila.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fila.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	fila.grow_horizontal = Control.GROW_DIRECTION_BOTH
	fila.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pop_opciones.add_child(fila)
	var papel := Tema.comanda()
	papel.custom_minimum_size.x = 580
	papel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fila.add_child(papel)
	_volumenes = UiVolumenes.new()
	papel.add_child(_volumenes)
	var op = preload("res://scripts/panel_opciones.gd").new()
	op.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	op.cerrar.connect(_cerrar_opciones)
	fila.add_child(op)
	Micro.estado_cambio.connect(_volumenes.actualizar)


func _abrir_opciones() -> void:
	Sonidos.tocar("click")
	_volumenes.armar()
	_pop_opciones.move_to_front()
	_pop_opciones.visible = true


func _cerrar_opciones() -> void:
	if _pop_opciones == null or not _pop_opciones.visible:
		return
	Sonidos.tocar("click")
	_pop_opciones.visible = false
	_vol_mic.set_value_no_signal(Micro.ganancia)   # se pudo cambiar desde acá


func _abrir_eventos() -> void:
	Sonidos.tocar("click")
	_pop_eventos.move_to_front()
	_pop_eventos.visible = true


func _cerrar_eventos() -> void:
	Sonidos.tocar("click")
	_pop_eventos.visible = false


func _input(event: InputEvent) -> void:
	if _pop_eventos and _pop_eventos.is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		_cerrar_eventos()
		get_viewport().set_input_as_handled()
	elif _pop_opciones and _pop_opciones.is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		_cerrar_opciones()
		get_viewport().set_input_as_handled()


func _marcar_todos(si: bool) -> void:
	for chk in _chks_eventos.values():
		chk.set_pressed_no_signal(si)
	_guardar_eventos()
	Sonidos.tocar("click", -6.0)


func _guardar_eventos() -> void:
	var apagados: Array = []
	for clave in _chks_eventos:
		if not _chks_eventos[clave].button_pressed:
			apagados.append(clave)
	var cfg := ConfigFile.new()
	cfg.load("user://config.cfg")
	cfg.set_value("partida", "eventos_apagados", apagados)
	cfg.save("user://config.cfg")
	_texto_eventos()


func _texto_eventos() -> void:
	var n := 0
	for chk in _chks_eventos.values():
		if chk.button_pressed:
			n += 1
	var total := _chks_eventos.size()
	if n == total:
		_btn_eventos.text = "Eventos: todos"
	elif n == 0:
		_btn_eventos.text = "Eventos: ninguno"
	else:
		_btn_eventos.text = "Eventos: %d de %d" % [n, total]
