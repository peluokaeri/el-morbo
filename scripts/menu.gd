extends Control
## Menú principal (versión alfa): logo, Jugar, Personajes, Modos de juego, Opciones y Salir.
## El personaje se elige en el lobby, no acá.

const RUTA_CFG := "user://config.cfg"

const MODOS := [
	{
		"nombre": "El número en la frente",
		"resumen": "Adiviná el número que tenés pegado en la frente. Todos lo ven menos vos.",
		"texto": """• Cada uno tiene un papelito en la frente con un número (por ejemplo, del 1 al 100). Ves el de los demás solo cuando te miran; el tuyo nunca.
• Turnos en sentido del reloj, de 1 minuto. En tu turno hacés UNA pregunta para acercarte ("¿es más de 50?", "¿es par?") y los demás contestan… o mienten. Para pasar el turno: mirás el botón rojo y apretás E (o Enter).
• O en vez de preguntar, adivinás: mirás tu anotador sobre la mesa y apretás E. Tu personaje agarra la hoja y todos ven que te vas a jugar. Escribís el número y Enter. Con Esc la soltás sin gastar intento. Adivinar usa tu turno.
• Tenés 2 intentos. Si le pegás, ganaste: seguís en la mesa mirando y hablando.
• Si errás los dos, te explota la cabeza. Pasás a espectador (3 cámaras desde arriba) y los muertos no hablan: solo escuchan.
• Mano a mano: si quedan dos y uno adivina, el otro tiene 1 minuto para preguntar y jugarse (con los intentos que le queden). Si no adivina a tiempo, explota.
• Si te quedás solo y los demás están todos muertos, nadie te puede ayudar: tenés una última chance, un solo intento.
• La partida termina cuando ya nadie puede adivinar. El primero en adivinar suma más puntos.""",
	},
	{
		"nombre": "¿Quién soy?",
		"resumen": "Tenés un famoso en la frente (o alguien del Discord). Averiguá quién sos preguntando.",
		"texto": """• Hay turnos, en el sentido del reloj. En tu turno tenés 1 minuto para hacer UNA pregunta de sí o no; los demás contestan y apretás ENTER para pasar.
• O en vez de preguntar, adivinás: mirás tu anotador, E, escribís el nombre y Enter. Adivinar usa tu turno.
• 2 intentos. Si le pegás, te quedás en la mesa contestándole al resto. Si errás los dos, te explota la cabeza.
• Mano a mano y última chance: igual que en el del número (1 minuto para jugarte).""",
	},
	{
		"nombre": "El impostor",
		"resumen": "Todos tienen el mismo famoso menos uno: el impostor. Descubrilo.",
		"texto": """• Al empezar agarrás tu hoja: dice un famoso, o IMPOSTOR. Tenés 15 segundos para leerla y nadie ve la tuya (después la podés volver a mirar con E en tu anotador).
• Arranca alguien al azar y en el sentido del reloj cada uno dice UNA palabra que tenga que ver con el famoso (1 minuto, ENTER para pasar). El impostor tiene que chamuyar.
• Después, votación de 2 minutos: mirás a quien sospechás y apretás E para señalarlo. Al más votado le explota la cabeza (si hay empate, no se va nadie).
• Si era el impostor, ganan los inocentes. Si no, otra vuelta. Si quedan el impostor y uno más, gana el impostor. Mínimo 3 jugadores.""",
	},
	{
		"nombre": "Ruleta rusa",
		"resumen": "Un revólver, balas de verdad y de fogueo, 3 vidas. Gana el último que queda.",
		"texto": """• Al cargar se ve cuántas balas son de verdad y cuántas de fogueo. Entran mezcladas: tenés que acordarte.
• En tu turno: mirás a alguien y E para dispararle, o F para dispararte a vos. Si te tirás a vos y era de fogueo, seguís jugando.
• Cada uno tiene 3 vidas (los corazones arriba de la cabeza). Si te quedan, caés sobre la mesa y te levantás. Con la última, te explota la cabeza.
• Con cada carga se reparten 2 ítems (1-6 para usarlos): anteojos, sifón, fernet, esposas, facón, llamada anónima, moneda trucha, mano larga y empanada dudosa.""",
	},
	{
		"nombre": "Noche completa",
		"resumen": "Todos los juegos seguidos, con un puntaje de la noche. Gana el que más suma y al final hay foto grupal.",
		"texto": """• El número, ¿Quién soy? y el Impostor (si son 3 o más) en orden al azar, y la ruleta rusa cierra la noche.
• Cada juego reparte sus puntos de siempre y se van sumando. Entre juego y juego aparece la tabla de cómo va la noche.
• Al final todos vuelven a la mesa (los que explotaron también), miran a la cámara y se saca la foto grupal con el ganador coronado. La foto se guarda en Imágenes/La cuenta, por favor.""",
	},
]

var _nombre: LineEdit
var _ip: LineEdit
var _codigo: LineEdit
var _btn_descarga: Button
var _url_descarga := ""
var _estado: Label
var _botones_red: Array = []
signal cambio_panel
var _abierto := ""
var _paneles: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fondo := ColorRect.new()
	fondo.color = Color(0.09, 0.045, 0.022)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)
	# El bodegón de fondo (en vivo), apenas oscurecido a la izquierda
	if DisplayServer.get_name() != "headless":
		add_child(preload("res://scripts/fondo_menu.gd").new())
	Catalogo.precargar()
	var degrade := TextureRect.new()
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	g.gradient.colors = PackedColorArray([Color(0.04, 0.02, 0.01, 0.6), Color(0.04, 0.02, 0.01, 0.1), Color(0.04, 0.02, 0.01, 0.35)])
	g.fill_from = Vector2(0.0, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	degrade.texture = g
	degrade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	degrade.stretch_mode = TextureRect.STRETCH_SCALE
	degrade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(degrade)

	var lienzo := Lienzo.new()
	add_child(lienzo)
	lienzo.add_child(_logo())

	# El pizarrón con las opciones
	var pizarron := Tema.pizarron(34, 26)
	pizarron.position = Vector2(90, 376)
	pizarron.custom_minimum_size = Vector2(720, 0)
	Tema.torcer(pizarron, 0.5)
	lienzo.add_child(pizarron)
	var lista := Tema.columna(0)
	pizarron.add_child(lista)
	for b in [["Jugar", "jugar", "de 2 a 8"], ["Personajes", "personajes", "hay %d" % Catalogo.ORDEN.size()], ["Modos de juego", "modos", "hay %d" % MODOS.size()], ["Opciones", "opciones", "a gusto"], ["Salir", "salir", "ya fue"]]:
		lista.add_child(_renglon(b[0], b[1], b[2]))
	var fia := Tema.tiza("Hoy no se fía", 28, Color("#ef9a8b"))
	fia.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lista.add_child(fia)

	var version := Tema.suelto("alfa 0.1." + Red.VERSION.get_slice(".", 2), 24)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	version.position += Vector2(96, -70)
	lienzo.add_child(version)

	# Derecha: lo que se abre, siempre centrado de alto
	_paneles["jugar"] = _panel_jugar()
	_paneles["personajes"] = _panel_personajes()
	_paneles["modos"] = _panel_modos()
	for k in _paneles:
		var papel := Tema.comanda()
		papel.add_child(_paneles[k])
		_paneles[k] = papel
		Tema.torcer(papel, 1.0 if k == "jugar" else 0.4)
	var op = preload("res://scripts/panel_opciones.gd").new()
	op.cerrar.connect(_abrir.bind("jugar"))
	_paneles["opciones"] = op
	for p in _paneles.values():
		p.visible = false
		p.anchor_left = 1.0
		p.anchor_right = 1.0
		p.anchor_top = 0.5
		p.anchor_bottom = 0.5
		p.offset_left = -80
		p.offset_right = -80
		p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		p.grow_vertical = Control.GROW_DIRECTION_BOTH
		lienzo.add_child(p)
	_abrir("jugar")
	Red.error_conexion.connect(_on_error)
	Red.progreso.connect(mostrar_estado)
	Red.version_distinta.connect(_on_version_distinta)


## El cartel fileteado colgado del techo.
func _logo() -> Control:
	var todo := Control.new()
	todo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for x in [204, 690]:
		var cadena := ColorRect.new()
		cadena.color = Color("#5a5247")
		cadena.position = Vector2(x, -10)
		cadena.size = Vector2(6, 90)
		cadena.mouse_filter = Control.MOUSE_FILTER_IGNORE
		todo.add_child(cadena)
	var chapa := TextureRect.new()
	chapa.texture = preload("res://datos/ui/chapa.png")
	chapa.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chapa.position = Vector2(70, 54)
	chapa.size = Vector2(760, 287)
	chapa.pivot_offset = chapa.size / 2.0
	chapa.rotation_degrees = -1.2
	chapa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	todo.add_child(chapa)
	var arriba := Tema.titulo("La cuenta,", 92, Tema.DORADO)
	arriba.position = Vector2(0, 60)
	var abajo := Tema.titulo("por favor", 62, Color("#fff1cf"))
	abajo.position = Vector2(0, 152)
	for l in [arriba, abajo]:
		l.size.x = 760
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chapa.add_child(l)
	return todo


## Un renglón del pizarrón: nombre, puntitos y una acotación. El elegido va en amarillo.
func _renglon(texto: String, que: String, nota: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size.y = 70
	for e in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(e, StyleBoxEmpty.new())
	b.pressed.connect(_abrir.bind(que))
	var f := Tema.fila(14)
	f.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(f)
	var flecha := Tema.icono("puntero", 36)
	f.add_child(flecha)
	var t := Tema.tiza(texto, 46)
	f.add_child(t)
	var puntos := Tema.tiza("." .repeat(80), 30)
	puntos.clip_text = true
	puntos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	puntos.modulate.a = 0.55
	f.add_child(puntos)
	var n := Tema.tiza(nota, 30)
	f.add_child(n)
	var pintar := func():
		var prendido: bool = b.is_hovered() or b.has_focus() or _abierto == que
		flecha.modulate.a = 1.0 if prendido else 0.0
		for l in [t, puntos, n]:
			l.add_theme_color_override("font_color", Tema.TIZA_AMARILLA if prendido else Tema.TIZA)
	for senial in [b.mouse_entered, b.mouse_exited, b.focus_entered, b.focus_exited, cambio_panel]:
		senial.connect(pintar)
	pintar.call()
	return b


func _abrir(que: String) -> void:
	if que == "salir":
		get_tree().quit()
		return
	Sonidos.tocar("click")
	_abierto = que
	cambio_panel.emit()
	for k in _paneles:
		_paneles[k].visible = k == que


func mostrar_estado(texto: String) -> void:
	_abrir("jugar")
	_estado.text = texto
	if _btn_descarga:
		_btn_descarga.visible = false


# --- Jugar: nombre, crear partida o unirse ---------------------------------------

func _panel_jugar() -> Control:
	var caja := Tema.columna(10)
	caja.custom_minimum_size = Vector2(470, 0)
	var arriba := Tema.fila()
	var tit := Tema.negrita("Reservá tu mesa", 34)
	tit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arriba.add_child(tit)
	arriba.add_child(Tema.negrita("N.º %04d" % int("1" + Red.VERSION.get_slice(".", 2)), 30, Tema.ROJO))
	caja.add_child(arriba)
	caja.add_child(HSeparator.new())
	caja.add_child(Tema.label("A nombre de", 24))
	_nombre = LineEdit.new()
	_nombre.placeholder_text = "Tu nombre"
	_nombre.max_length = 20
	caja.add_child(_nombre)
	caja.add_child(_aire(8))

	# Sala con código (Epic)
	var crear := Tema.boton_chapa("Abrir una mesa")
	crear.tooltip_text = "Crea la sala y te da un código para pasarle a tus amigos"
	crear.pressed.connect(_on_crear_sala)
	caja.add_child(crear)
	caja.add_child(_aire(10))
	caja.add_child(Tema.label("¿Te pasaron un código?", 24))
	var fila := Tema.fila(16)
	caja.add_child(fila)
	_codigo = LineEdit.new()
	_codigo.placeholder_text = Red.PREFIJO_CODIGO + "1234"
	_codigo.secret = true   # no se ve en pantalla (por si estás transmitiendo)
	_codigo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_codigo.text_submitted.connect(func(_t): _on_unirse_codigo())
	fila.add_child(_codigo)
	var entrar := Button.new()
	entrar.text = "Sentarme"
	entrar.pressed.connect(_on_unirse_codigo)
	fila.add_child(entrar)

	# Por IP (Tailscale / misma PC), escondido
	var ver_ip := Tema.boton_texto("Jugar por IP", 24, Tema.TINTA, true)
	ver_ip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	caja.add_child(ver_ip)
	var caja_ip := Tema.columna(10)
	caja_ip.visible = not Red.epic_configurado()
	caja.add_child(caja_ip)
	ver_ip.pressed.connect(func(): caja_ip.visible = not caja_ip.visible)
	var crear_ip := Button.new()
	crear_ip.text = "Abrir una mesa por IP"
	crear_ip.pressed.connect(_on_crear)
	caja_ip.add_child(crear_ip)
	var fila_ip := Tema.fila(16)
	caja_ip.add_child(fila_ip)
	_ip = LineEdit.new()
	_ip.placeholder_text = "IP del que la abrió"
	_ip.secret = true   # la IP nunca en pantalla
	_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip.text_submitted.connect(func(_t): _on_unirse())
	fila_ip.add_child(_ip)
	var unirse := Button.new()
	unirse.text = "Sentarme"
	unirse.pressed.connect(_on_unirse)
	fila_ip.add_child(unirse)

	_estado = Tema.negrita("", 24, Tema.ROJO)
	_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caja.add_child(_estado)
	_btn_descarga = Button.new()
	_btn_descarga.text = "Bajar la versión nueva"
	_btn_descarga.visible = false
	_btn_descarga.pressed.connect(func(): OS.shell_open(_url_descarga))
	caja.add_child(_btn_descarga)
	_botones_red = [crear, entrar, crear_ip, unirse]
	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	_nombre.text = cfg.get_value("menu", "nombre", "")
	_ip.text = cfg.get_value("menu", "ip", "")
	_codigo.text = cfg.get_value("menu", "codigo", "")
	return caja


# --- Personajes: una fotito de cada uno ------------------------------------------

func _aire(alto: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = alto
	return c


func _panel_personajes() -> Control:
	var caja := Tema.columna(8)
	caja.add_child(Tema.titulo("Personajes", 52))
	caja.add_child(Tema.label("Elegís el tuyo cuando te sentás a una mesa, con las flechitas.", 24))
	caja.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(810, 700)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	caja.add_child(scroll)
	var grilla := GridContainer.new()
	grilla.columns = 3
	grilla.add_theme_constant_override("h_separation", 18)
	grilla.add_theme_constant_override("v_separation", 22)
	scroll.add_child(grilla)
	for c in Catalogo.ORDEN:
		grilla.add_child(_tarjeta(c))
	return caja


func _tarjeta(clave: String) -> Control:
	var d := Catalogo.datos(clave)
	var caja := VBoxContainer.new()
	caja.custom_minimum_size.x = 248
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.custom_minimum_size = Vector2(248, 262)
	var marco := Tema.papelito(5, 5)
	marco.add_child(cont)
	caja.add_child(marco)
	var vista := SubViewport.new()
	vista.own_world_3d = true
	vista.size = Vector2i(248, 262)
	vista.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	cont.add_child(vista)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#a9b7b0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.68, 0.6)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vista.add_child(we)
	var luz := DirectionalLight3D.new()
	luz.rotation = Vector3(-0.6, 0.45, 0)
	luz.light_color = Color(1, 0.88, 0.7)
	luz.light_energy = 1.3
	vista.add_child(luz)
	var escena: PackedScene = Catalogo.modelo(d["escena"])
	if escena:
		var m: Node3D = escena.instantiate()
		vista.add_child(m)
		var anim: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
		if anim:
			anim.stop()
		m.rotation.y = 0.35
	var cam := Camera3D.new()
	cam.fov = 34
	cam.transform = Transform3D(Basis(), Vector3(0, 1.0, 2.95)).looking_at(Vector3(0, 0.8, 0), Vector3.UP)
	vista.add_child(cam)
	var n := Tema.mano(String(d["nombre"]), 28)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caja.add_child(n)
	var desc := Tema.label(String(d.get("descripcion", "")), 21)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.custom_minimum_size.x = 248
	caja.add_child(desc)
	return caja


# --- Modos de juego ----------------------------------------------------------------

func _panel_modos() -> Control:
	var caja := Tema.columna(8)
	caja.add_child(Tema.titulo("Modos de juego", 52))
	caja.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(810, 730)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	caja.add_child(scroll)
	var lista := Tema.columna(8)
	lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(lista)
	for m in MODOS:
		lista.add_child(Tema.titulo(m["nombre"], 36))
		var r := Tema.negrita(m["resumen"], 26)
		var t := Tema.label(m["texto"], 24)
		for l in [r, t]:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 770
			lista.add_child(l)
		lista.add_child(_aire(14))
	return caja


# --- Conexión ------------------------------------------------------------------------

func _guardar() -> void:
	var cfg := ConfigFile.new()
	cfg.load(RUTA_CFG)
	cfg.set_value("menu", "nombre", _nombre.text.strip_edges())
	cfg.set_value("menu", "ip", _ip.text.strip_edges())
	cfg.set_value("menu", "codigo", _codigo.text.strip_edges())
	cfg.save(RUTA_CFG)


func _nombre_ok() -> bool:
	if _nombre.text.strip_edges() == "":
		mostrar_estado("Poné un nombre primero.")
		_nombre.grab_focus()
		return false
	return true


func _on_crear() -> void:
	if not _nombre_ok():
		return
	_guardar()
	Red.hostear(_nombre.text.strip_edges())


func _on_unirse() -> void:
	if not _nombre_ok():
		return
	if _ip.text.strip_edges() == "":
		mostrar_estado("Poné la IP del host.")
		return
	_guardar()
	mostrar_estado("Conectando a %s..." % _ip.text.strip_edges())
	_set_botones(false)
	Red.unirse(_ip.text, _nombre.text.strip_edges())


func _on_crear_sala() -> void:
	if not _nombre_ok():
		return
	_guardar()
	_set_botones(false)
	Red.crear_sala(_nombre.text.strip_edges())


func _on_unirse_codigo() -> void:
	if not _nombre_ok():
		return
	var codigo := Red.normalizar_codigo(_codigo.text)
	if codigo == "":
		mostrar_estado("Poné el código de la sala (%s1234, o solo los 4 números)." % Red.PREFIJO_CODIGO)
		_codigo.grab_focus()
		return
	_codigo.text = codigo
	_guardar()
	_set_botones(false)
	Red.unirse_codigo(codigo, _nombre.text.strip_edges())


func _on_version_distinta(version_host: String, url: String) -> void:
	_url_descarga = url
	_btn_descarga.visible = url != "" and version_host.naturalnocasecmp_to(Red.VERSION) > 0


func _on_error(motivo: String) -> void:
	mostrar_estado(motivo)
	_set_botones(true)


func _set_botones(activos: bool) -> void:
	for b in _botones_red:
		b.disabled = not activos
