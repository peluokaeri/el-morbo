extends Node3D
## La mesa del bodegón: personajes en sus sillas, cámara en primera persona y
## sincronización de hacia dónde mira cada uno (y su boca).
## Sin UI en pantalla: solo los controles chiquitos arriba a la izquierda,
## la tabla de puntos mientras mantenés TAB y un menú de pausa con ESC.
## Los minijuegos se agregan como hijo con el nombre "Minijuego".

const PersonajeScript = preload("res://scripts/personaje.gd")
const RADIO_SILLAS := 1.42
const PITCH_BASE := -0.22        ## la vista arranca mirando un poco hacia la mesa
const SENSIBILIDAD := 0.0025
const ENVIOS_POR_SEG := 15.0

var personajes: Dictionary = {}  ## peer_id -> Personaje
var minijuego: Minijuego = null

var _camara: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _yaw_base := 0.0
var _ojos := Vector3(0, 1.27, 1.5)
var _envio := 0.0

# UI mínima
var _ui: Control
var _controles: Label
var _tabla: PanelContainer
var _lbl_tabla: Label
var _pausa: PanelContainer
var _chk_micro: CheckBox
var _chk_abierto: CheckBox


func _ready() -> void:
	Juego.mesa = self
	add_child(Bodegon.new())
	_camara = Camera3D.new()
	_camara.fov = 72
	_camara.near = 0.03
	add_child(_camara)
	_camara.make_current()
	_armar_ui()
	Red.jugadores_cambiaron.connect(_actualizar_jugadores)
	Juego.puntajes_cambiaron.connect(_actualizar_tabla)
	Juego.minijuego_empezo.connect(func(_c): _actualizar_controles())
	Juego.minijuego_termino.connect(func(_p): _actualizar_controles())
	Micro.estado_cambio.connect(_actualizar_controles)
	_actualizar_jugadores()
	_capturar_mouse(true)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Juego.mesa == self:
		Juego.mesa = null


# --- API para minijuegos ---------------------------------------------------

func agregar_minijuego(mj: Minijuego) -> void:
	sacar_minijuego()
	minijuego = mj
	mj.mesa = self
	add_child(mj)


func sacar_minijuego() -> void:
	if minijuego:
		remove_child(minijuego)
		minijuego.queue_free()
		minijuego = null
	for p in personajes.values():
		p.set_cartel("")
		p.set_resaltado(false)


func set_cartel(id: int, texto: String, color: Color = Color(0.12, 0.1, 0.35)) -> void:
	if personajes.has(id):
		personajes[id].set_cartel(texto, color)


func resaltar_turno(id: int) -> void:
	for pid in personajes:
		personajes[pid].set_resaltado(pid == id)


func celebrar(id: int) -> void:
	if personajes.has(id):
		personajes[id].celebrar()


func personaje_de(id: int) -> Node3D:
	return personajes.get(id)


func camara() -> Camera3D:
	return _camara


func mouse_libre() -> bool:
	return Input.mouse_mode != Input.MOUSE_MODE_CAPTURED


# --- Jugadores -------------------------------------------------------------

func _actualizar_jugadores() -> void:
	var ids := Red.ids_por_asiento()
	for id in personajes.keys():
		if not ids.has(id):
			personajes[id].queue_free()
			personajes.erase(id)
	var n := ids.size()
	for i in n:
		var id: int = ids[i]
		var p = personajes.get(id)
		if p == null:
			p = PersonajeScript.new()
			add_child(p)
			personajes[id] = p
		# Sentido horario visto desde arriba = ángulo decreciente.
		var ang := -float(i) * TAU / float(maxi(n, 2))
		p.position = Vector3(sin(ang), 0, cos(ang)) * RADIO_SILLAS
		p.look_at(Vector3(0, 0, 0), Vector3.UP)
		p.configurar(id, Red.nombre_de(id), Red.personaje_de(id), id == Red.mi_id())
	var yo = personajes.get(Red.mi_id())
	if yo != null:
		_ojos = yo.posicion_ojos()
		_yaw_base = yo.global_rotation.y
	_aplicar_camara()
	_actualizar_tabla()
	_actualizar_controles()


func _aplicar_camara() -> void:
	# Yaw y pitch absolutos, sin roll: el horizonte siempre queda derecho.
	_camara.global_transform = Transform3D(Basis.from_euler(Vector3(PITCH_BASE + _pitch, _yaw_base + _yaw, 0.0)), _ojos)


func _process(delta: float) -> void:
	var yo = personajes.get(Red.mi_id())
	if yo != null:
		yo.set_mirada(_yaw, PITCH_BASE + _pitch)
		yo.set_boca(Micro.nivel)
	_envio -= delta
	if _envio <= 0.0 and Red.en_partida():
		_envio = 1.0 / ENVIOS_POR_SEG
		Red.enviar_estado(_yaw, PITCH_BASE + _pitch, Micro.nivel)


## Llega por Red: hacia dónde mira otro jugador y cuánto abre la boca.
func recibir_estado(id: int, yaw: float, pitch: float, boca: float) -> void:
	var p = personajes.get(id)
	if p != null:
		p.set_mirada(yaw, pitch)
		p.set_boca(boca)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw = clampf(_yaw - event.relative.x * SENSIBILIDAD, deg_to_rad(-120), deg_to_rad(120))
		_pitch = clampf(_pitch - event.relative.y * SENSIBILIDAD, deg_to_rad(-55), deg_to_rad(75))
		_aplicar_camara()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_capturar_mouse(true)
	elif event.is_action_pressed("ui_cancel"):
		_capturar_mouse(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
	elif event is InputEventKey and not event.echo:
		match event.keycode:
			KEY_TAB:
				_tabla.visible = event.pressed
			KEY_M:
				if event.pressed:
					Micro.alternar_mute()
			KEY_R:
				if event.pressed and Red.soy_host() and minijuego == null:
					_empezar_ronda()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_inside_tree():
		_capturar_mouse(false)


func _capturar_mouse(capturar: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capturar else Input.MOUSE_MODE_VISIBLE
	if _pausa:
		_pausa.visible = not capturar


func _empezar_ronda() -> void:
	var cfg := ConfigFile.new()
	cfg.load("user://config.cfg")
	Juego.iniciar_minijuego("numero", {"minimo": 1, "maximo": int(cfg.get_value("partida", "maximo", 100))})


# --- UI mínima ---------------------------------------------------------------

func _armar_ui() -> void:
	var capa := CanvasLayer.new()
	add_child(capa)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.theme = Tema.obtener()
	capa.add_child(_ui)

	_controles = Tema.label("", 13, Color(1, 0.95, 0.85, 0.6))
	_controles.add_theme_constant_override("outline_size", 3)
	_controles.position = Vector2(10, 8)
	_ui.add_child(_controles)

	# Puntos (solo mientras mantenés TAB)
	_tabla = PanelContainer.new()
	_tabla.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_tabla.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tabla.grow_vertical = Control.GROW_DIRECTION_BOTH
	_tabla.visible = false
	_ui.add_child(_tabla)
	var ct := VBoxContainer.new()
	_tabla.add_child(ct)
	ct.add_child(Tema.titulo("Puntos de la noche", 24))
	_lbl_tabla = Tema.label("", 18)
	ct.add_child(_lbl_tabla)

	# Pausa (ESC)
	_pausa = PanelContainer.new()
	_pausa.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_pausa.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pausa.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pausa.visible = false
	_ui.add_child(_pausa)
	var cp := VBoxContainer.new()
	cp.add_theme_constant_override("separation", 8)
	cp.custom_minimum_size.x = 320
	_pausa.add_child(cp)
	cp.add_child(Tema.titulo("Pausa", 26))
	var seguir := Button.new()
	seguir.text = "Seguir"
	seguir.pressed.connect(_capturar_mouse.bind(true))
	cp.add_child(seguir)
	cp.add_child(Tema.label("Personaje (entre rondas):", 15))
	var fila := HBoxContainer.new()
	cp.add_child(fila)
	for c in Catalogo.ORDEN:
		var b := Button.new()
		b.text = Catalogo.nombre(c)
		b.pressed.connect(Red.elegir_personaje.bind(c))
		fila.add_child(b)
	_chk_micro = CheckBox.new()
	_chk_micro.text = "Micrófono"
	_chk_micro.button_pressed = Micro.activo
	_chk_micro.toggled.connect(Micro.set_activo)
	cp.add_child(_chk_micro)
	_chk_abierto = CheckBox.new()
	_chk_abierto.text = "Que me escuchen  [M]"
	_chk_abierto.button_pressed = Micro.abierto
	_chk_abierto.toggled.connect(Micro.set_abierto)
	cp.add_child(_chk_abierto)
	var salir := Button.new()
	salir.text = "Salir de la mesa"
	salir.pressed.connect(Red.salir)
	cp.add_child(salir)


func _actualizar_controles() -> void:
	if _controles == null:
		return
	var lineas: Array = ["Mouse: mirar   ·   E: adivinar (mirando tu anotador)   ·   M: mutear   ·   TAB: puntos   ·   ESC: pausa"]
	if Red.soy_host():
		var ips := Red.mis_ips()
		var ip: String = ips[0] if not ips.is_empty() else "?"
		lineas.append(("R: nueva ronda" if minijuego == null else "Ronda en juego") + "   ·   Tu IP: " + ip)
	var mic := "Micrófono apagado"
	if Micro.activo:
		mic = "MUTEADO" if not Micro.abierto else ("● hablando" if Micro.hablando else "micrófono abierto")
	lineas.append(mic)
	_controles.text = "\n".join(PackedStringArray(lineas))
	if _chk_abierto:
		_chk_abierto.set_pressed_no_signal(Micro.abierto)


func _actualizar_tabla() -> void:
	if _lbl_tabla == null:
		return
	var ids := Red.ids_por_asiento()
	ids.sort_custom(func(a, b): return Juego.puntajes.get(a, 0) > Juego.puntajes.get(b, 0))
	var lineas: Array = []
	for id in ids:
		var vos := "  (vos)" if id == Red.mi_id() else ""
		lineas.append("%d   %s%s" % [Juego.puntajes.get(id, 0), Red.nombre_de(id), vos])
	lineas.append("\nRonda %d" % Juego.ronda)
	_lbl_tabla.text = "\n".join(PackedStringArray(lineas))
