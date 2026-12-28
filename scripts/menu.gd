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
var _contenido: PanelContainer
var _paneles: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Tema.obtener()
	var fondo := ColorRect.new()
	fondo.color = Color(0.09, 0.045, 0.022)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)
	# El bodegón de fondo (en vivo), oscurecido a la izquierda para que se lean los botones
	if DisplayServer.get_name() != "headless":
		add_child(preload("res://scripts/fondo_menu.gd").new())
	Catalogo.precargar()
	var degrade := TextureRect.new()
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.gradient.colors = PackedColorArray([Color(0.06, 0.03, 0.015, 0.92), Color(0.06, 0.03, 0.015, 0.55), Color(0, 0, 0, 0.15)])
	g.fill_from = Vector2(0.0, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	degrade.texture = g
	degrade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	degrade.stretch_mode = TextureRect.STRETCH_SCALE
	degrade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(degrade)

	var margen := MarginContainer.new()
	margen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 56)
	add_child(margen)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 48)
	margen.add_child(fila)

	# Columna izquierda: logo y botones
	var izq := VBoxContainer.new()
	izq.alignment = BoxContainer.ALIGNMENT_CENTER
	izq.custom_minimum_size.x = 360
	izq.add_theme_constant_override("separation", 12)
	fila.add_child(izq)
	var logo := Tema.titulo("LA CUENTA, POR FAVOR", 60)
	izq.add_child(logo)
	var sub := Tema.label("bodegón de minijuegos  ·  alfa 0.1." + Red.VERSION.get_slice(".", 2), 18, Color(1, 0.9, 0.75, 0.7))
	izq.add_child(sub)
	var esp := Control.new()
	esp.custom_minimum_size.y = 26
	izq.add_child(esp)
	for b in [["JUGAR", "jugar"], ["PERSONAJES", "personajes"], ["MODOS DE JUEGO", "modos"], ["OPCIONES", "opciones"], ["SALIR", "salir"]]:
		var boton := Button.new()
		boton.text = b[0]
		boton.alignment = HORIZONTAL_ALIGNMENT_LEFT
		boton.add_theme_font_override("font", Tema.fuente_titulo())
		boton.add_theme_font_size_override("font_size", 30)
		boton.custom_minimum_size = Vector2(320, 60)
		boton.pressed.connect(_abrir.bind(b[1]))
		izq.add_child(boton)

	# Derecha: lo que se abre
	_contenido = PanelContainer.new()
	_contenido.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contenido.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fila.add_child(_contenido)

	_paneles["jugar"] = _panel_jugar()
	_paneles["personajes"] = _panel_personajes()
	_paneles["modos"] = _panel_modos()
	var op = preload("res://scripts/panel_opciones.gd").new()
	op.cerrar.connect(_abrir.bind("jugar"))
	_paneles["opciones"] = op
	for p in _paneles.values():
		p.visible = false
		_contenido.add_child(p)
	_abrir("jugar")
	Red.error_conexion.connect(_on_error)
	Red.progreso.connect(mostrar_estado)
	Red.version_distinta.connect(_on_version_distinta)


func _abrir(que: String) -> void:
	if que == "salir":
		get_tree().quit()
		return
	Sonidos.tocar("click")
	for k in _paneles:
		_paneles[k].visible = k == que


func mostrar_estado(texto: String) -> void:
	_abrir("jugar")
	_estado.text = texto
	if _btn_descarga:
		_btn_descarga.visible = false


# --- Jugar: nombre, crear partida o unirse ---------------------------------------

func _panel_jugar() -> Control:
	var caja := VBoxContainer.new()
	caja.custom_minimum_size = Vector2(480, 0)
	caja.add_theme_constant_override("separation", 10)
	caja.add_child(Tema.titulo("Jugar", 34))
	caja.add_child(Tema.label("Tu nombre", 18))
	_nombre = LineEdit.new()
	_nombre.placeholder_text = "Ej: Pelu"
	_nombre.max_length = 20
	caja.add_child(_nombre)

	# Sala con código (Epic)
	var crear := Button.new()
	crear.text = "Crear sala (te da un código para pasarle a los pibes)"
	crear.pressed.connect(_on_crear_sala)
	caja.add_child(crear)
	caja.add_child(Tema.label("O entrá a la sala de un amigo con su código", 18))
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 8)
	caja.add_child(fila)
	_codigo = LineEdit.new()
	_codigo.placeholder_text = "Código de la sala (MESA-1234)"
	_codigo.secret = true   # no se ve en pantalla (por si estás transmitiendo)
	_codigo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_codigo.text_submitted.connect(func(_t): _on_unirse_codigo())
	fila.add_child(_codigo)
	var entrar := Button.new()
	entrar.text = "  Entrar  "
	entrar.pressed.connect(_on_unirse_codigo)
	fila.add_child(entrar)

	# Por IP (Tailscale / misma PC), escondido
	var ver_ip := Button.new()
	ver_ip.flat = true
	ver_ip.text = "▸ Avanzado: jugar por IP (Tailscale / misma PC)"
	ver_ip.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		ver_ip.add_theme_color_override(c, Color(1, 0.9, 0.75, 0.8 if c == "font_color" else 1.0))
	caja.add_child(ver_ip)
	var caja_ip := VBoxContainer.new()
	caja_ip.add_theme_constant_override("separation", 8)
	caja_ip.visible = not Red.epic_configurado()
	caja.add_child(caja_ip)
	ver_ip.pressed.connect(func():
		caja_ip.visible = not caja_ip.visible
		ver_ip.text = ("▾" if caja_ip.visible else "▸") + ver_ip.text.substr(1))
	if caja_ip.visible:
		ver_ip.text = "▾" + ver_ip.text.substr(1)
	var crear_ip := Button.new()
	crear_ip.text = "Crear partida por IP (soy el host)"
	crear_ip.pressed.connect(_on_crear)
	caja_ip.add_child(crear_ip)
	var fila_ip := HBoxContainer.new()
	fila_ip.add_theme_constant_override("separation", 8)
	caja_ip.add_child(fila_ip)
	_ip = LineEdit.new()
	_ip.placeholder_text = "IP del host (o 127.0.0.1)"
	_ip.secret = true   # la IP nunca en pantalla
	_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip.text_submitted.connect(func(_t): _on_unirse())
	fila_ip.add_child(_ip)
	var unirse := Button.new()
	unirse.text = "  Unirse  "
	unirse.pressed.connect(_on_unirse)
	fila_ip.add_child(unirse)

	caja.add_child(Tema.label("El personaje y el minijuego se eligen en el lobby.", 15, Color(1, 0.9, 0.75, 0.65)))
	_estado = Label.new()
	_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_estado.add_theme_color_override("font_color", Color(1, 0.6, 0.45))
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

func _panel_personajes() -> Control:
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 10)
	caja.add_child(Tema.titulo("Personajes", 34))
	caja.add_child(Tema.label("Se eligen en el lobby, con las flechitas abajo de tu personaje.", 15, Color(1, 0.9, 0.75, 0.65)))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(612, 500)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	caja.add_child(scroll)
	var grilla := GridContainer.new()
	grilla.columns = 3
	grilla.add_theme_constant_override("h_separation", 10)
	grilla.add_theme_constant_override("v_separation", 14)
	scroll.add_child(grilla)
	for c in Catalogo.ORDEN:
		grilla.add_child(_tarjeta(c))
	return caja


func _tarjeta(clave: String) -> Control:
	var d := Catalogo.datos(clave)
	var caja := VBoxContainer.new()
	caja.custom_minimum_size.x = 190
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.custom_minimum_size = Vector2(190, 210)
	caja.add_child(cont)
	var vista := SubViewport.new()
	vista.own_world_3d = true
	vista.size = Vector2i(190, 210)
	vista.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	cont.add_child(vista)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.1, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.45, 0.3)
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
	var n := Tema.label(String(d["nombre"]), 20, Tema.DORADO)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caja.add_child(n)
	var desc := Tema.label(String(d.get("descripcion", "")), 14, Color(1, 0.92, 0.8, 0.8))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.custom_minimum_size.x = 190
	caja.add_child(desc)
	return caja


# --- Modos de juego ----------------------------------------------------------------

func _panel_modos() -> Control:
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 10)
	caja.custom_minimum_size = Vector2(640, 0)
	caja.add_child(Tema.titulo("Modos de juego", 34))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(640, 500)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	caja.add_child(scroll)
	var lista := VBoxContainer.new()
	lista.add_theme_constant_override("separation", 8)
	scroll.add_child(lista)
	var exterior := caja
	caja = lista
	for m in MODOS:
		caja.add_child(Tema.label(m["nombre"], 26, Tema.DORADO))
		var r := Tema.label(m["resumen"], 17, Tema.CREMA)
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caja.add_child(r)
		var t := Tema.label(m["texto"], 16, Color(1, 0.93, 0.82, 0.9))
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = 600
		caja.add_child(t)
	caja.add_child(Tema.label("Pronto: más minijuegos.", 15, Color(1, 0.9, 0.75, 0.6)))
	return exterior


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
		mostrar_estado("Poné el código de la sala (MESA-1234, o solo los 4 números).")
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
