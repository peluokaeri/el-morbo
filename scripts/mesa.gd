extends Node3D
## La mesa del bodegón: personajes en sus sillas, cámara en primera persona,
## sincronización de hacia dónde mira cada uno (y su boca), y el "lobby"
## (jugadores, puntajes y botón del host para arrancar minijuegos).
## Los minijuegos se agregan como hijo con el nombre "Minijuego".

const PersonajeScript = preload("res://scripts/personaje.gd")
const RADIO_SILLAS := 1.5
const PITCH_BASE := -0.22        ## la vista arranca mirando un poco hacia la mesa
const SENSIBILIDAD := 0.0025
const ENVIOS_POR_SEG := 15.0
const COLORES := [
	Color(0.85, 0.7, 0.2), Color(0.45, 0.32, 0.22), Color(0.6, 0.6, 0.62), Color(0.75, 0.45, 0.35),
	Color(0.3, 0.3, 0.3), Color(0.9, 0.85, 0.75), Color(0.55, 0.4, 0.15), Color(0.5, 0.55, 0.4),
]

var personajes: Dictionary = {}  ## peer_id -> Personaje
var minijuego: Minijuego = null

var _camara: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _yaw_base := 0.0
var _ojos := Vector3(0, 1.27, 1.5)
var _envio := 0.0

# UI
var _ui: Control
var _lobby: PanelContainer
var _lbl_jugadores: Label
var _lbl_resultado: Label
var _controles_host: Control
var _lbl_espera: Label
var _spin_max: SpinBox
var _spin_tiempo: SpinBox
var _mira: Control
var _ayuda: Label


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
	Juego.puntajes_cambiaron.connect(_actualizar_lobby)
	Juego.minijuego_termino.connect(_on_minijuego_termino)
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
	_actualizar_visibilidad_lobby()


func sacar_minijuego() -> void:
	if minijuego:
		remove_child(minijuego)
		minijuego.queue_free()
		minijuego = null
	for p in personajes.values():
		p.set_cartel("")
		p.set_resaltado(false)
	_actualizar_visibilidad_lobby()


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


## Para que la UI de un minijuego sepa si el mouse está libre.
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
		var asiento: int = Red.jugadores[id]["asiento"]
		p.configurar(id, Red.nombre_de(id), COLORES[asiento % COLORES.size()], id == Red.mi_id())
		# Sentido horario visto desde arriba = ángulo decreciente.
		var ang := -float(i) * TAU / float(maxi(n, 2))
		p.position = Vector3(sin(ang), 0, cos(ang)) * RADIO_SILLAS
		p.look_at(Vector3(0, 0, 0), Vector3.UP)
	var yo = personajes.get(Red.mi_id())
	if yo != null:
		_ojos = yo.posicion_ojos()
		_yaw_base = yo.global_rotation.y
	_aplicar_camara()
	_actualizar_lobby()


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


## Cada jugador manda a todos hacia dónde mira y cuánto abre la boca (llega por Red).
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
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_capturar_mouse(true)  # click en el bodegón = volver a mirar
	elif event.is_action_pressed("ui_cancel"):
		_capturar_mouse(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
	elif event is InputEventKey and event.keycode == KEY_TAB and not event.echo:
		_actualizar_visibilidad_lobby(event.pressed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_inside_tree():
		_capturar_mouse(false)


func _capturar_mouse(capturar: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capturar else Input.MOUSE_MODE_VISIBLE
	if _mira:
		_mira.visible = capturar
	if _ayuda:
		_ayuda.text = ("Mouse: mirar alrededor   ·   ESC: mostrar el cursor para tocar botones   ·   TAB: puntajes" if capturar
			else "Click en el bodegón o ESC: volver a mirar con el mouse")


# --- UI --------------------------------------------------------------------

func _armar_ui() -> void:
	var capa := CanvasLayer.new()
	add_child(capa)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.theme = Tema.obtener()
	capa.add_child(_ui)

	# Mira (puntito en el centro)
	_mira = ColorRect.new()
	_mira.color = Color(1, 0.95, 0.85, 0.7)
	_mira.size = Vector2(4, 4)
	_mira.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_mira.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_mira)

	# Ayuda abajo
	_ayuda = Tema.label("", 15, Color(1, 0.95, 0.85, 0.75))
	_ayuda.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_ayuda.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_ayuda.position.y -= 28
	_ayuda.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui.add_child(_ayuda)

	_lobby = PanelContainer.new()
	_lobby.position = Vector2(18, 18)
	_lobby.custom_minimum_size = Vector2(360, 0)
	_ui.add_child(_lobby)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	_lobby.add_child(caja)

	caja.add_child(Tema.titulo("EL MORBO", 34))
	caja.add_child(Tema.label("Bodegón · la mesa de esta noche", 15, Color(1, 0.9, 0.75, 0.7)))
	if Red.soy_host():
		var ips := Red.mis_ips()
		var txt := "\n".join(PackedStringArray(ips)) if not ips.is_empty() else "(no encontré IP)"
		caja.add_child(Tema.label("Pasale a tus amigos esta IP:", 16))
		caja.add_child(Tema.label(txt, 20, Color(0.6, 0.9, 1.0)))
	caja.add_child(HSeparator.new())

	_lbl_jugadores = Tema.label("", 18)
	caja.add_child(_lbl_jugadores)
	_lbl_resultado = Tema.label("", 17, Tema.DORADO)
	caja.add_child(_lbl_resultado)
	caja.add_child(HSeparator.new())

	# Controles del host
	var host := VBoxContainer.new()
	host.add_theme_constant_override("separation", 6)
	caja.add_child(host)
	_controles_host = host
	host.add_child(Tema.label("El número en la frente", 20, Tema.DORADO))
	var fila1 := HBoxContainer.new()
	fila1.add_child(Tema.label("Números del 1 al"))
	_spin_max = SpinBox.new()
	_spin_max.min_value = 5
	_spin_max.max_value = 1000
	_spin_max.value = 100
	fila1.add_child(_spin_max)
	host.add_child(fila1)
	var fila2 := HBoxContainer.new()
	fila2.add_child(Tema.label("Segundos por turno (0 = libre)"))
	_spin_tiempo = SpinBox.new()
	_spin_tiempo.min_value = 0
	_spin_tiempo.max_value = 600
	_spin_tiempo.step = 15
	_spin_tiempo.value = 90
	fila2.add_child(_spin_tiempo)
	host.add_child(fila2)
	var empezar := Button.new()
	empezar.text = "¡Empezar ronda!"
	empezar.add_theme_font_size_override("font_size", 22)
	empezar.pressed.connect(_on_empezar_numero)
	host.add_child(empezar)

	_lbl_espera = Tema.label("Esperando que el host arranque la ronda...", 17, Color(1, 0.9, 0.75, 0.8))
	caja.add_child(_lbl_espera)
	caja.add_child(HSeparator.new())

	var micro := CheckBox.new()
	micro.text = "Mover la boca con mi micrófono"
	micro.button_pressed = Micro.activo
	micro.toggled.connect(Micro.set_activo)
	caja.add_child(micro)
	var salir := Button.new()
	salir.text = "Salir de la mesa"
	salir.pressed.connect(Red.salir)
	caja.add_child(salir)


func _actualizar_visibilidad_lobby(tab_apretado: bool = false) -> void:
	if _lobby:
		_lobby.visible = minijuego == null or tab_apretado


func _actualizar_lobby() -> void:
	if _lbl_jugadores == null:
		return
	var lineas: Array = ["Jugadores (%d/%d)   ·   Ronda %d" % [Red.jugadores.size(), Red.MAX_JUGADORES, Juego.ronda]]
	var ids := Red.ids_por_asiento()
	for id in ids:
		var marca := "  (host)" if id == 1 else ""
		var vos := "   ← vos" if id == Red.mi_id() else ""
		lineas.append("   %s%s — %d pts%s" % [Red.nombre_de(id), marca, Juego.puntajes.get(id, 0), vos])
	_lbl_jugadores.text = "\n".join(PackedStringArray(lineas))
	var host := Red.soy_host()
	_controles_host.visible = host
	_lbl_espera.visible = not host


func _on_empezar_numero() -> void:
	_lbl_resultado.text = ""
	Juego.iniciar_minijuego("numero", {
		"minimo": 1,
		"maximo": int(_spin_max.value),
		"tiempo_turno": float(_spin_tiempo.value),
	})
	_capturar_mouse(true)


func _on_minijuego_termino(puntos: Dictionary) -> void:
	_capturar_mouse(false)
	if puntos.is_empty():
		_lbl_resultado.text = "Ronda cortada, sin puntos."
		return
	var ids := puntos.keys()
	ids.sort_custom(func(a, b): return puntos[a] > puntos[b])
	var lineas: Array = ["Última ronda:"]
	for id in ids:
		lineas.append("   +%d   %s" % [puntos[id], Red.nombre_de(id)])
	_lbl_resultado.text = "\n".join(PackedStringArray(lineas))
