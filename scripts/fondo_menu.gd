extends SubViewportContainer
## Fondo del menú principal: el bodegón de verdad, con el barman y algunos personajes
## sentados a la mesa mirando para todos lados, y la cámara que da una vuelta lenta.

const PersonajeScript := preload("res://scripts/personaje.gd")
const RADIO_SILLAS := 1.42
const CUANTOS := 5

var _vista: SubViewport
var _cam: Camera3D
var _t := 0.0
var _sentados: Array = []
var _miradas: Array = []   # [yaw, pitch, objetivo_yaw, objetivo_pitch, espera] por personaje
var _listo := false
## Al volver al menú se rearmaba todo el bar de nuevo y el fondo se trababa un par de segundos
## (pelu, 2026-12-29). Ahora el bar armado se guarda al irse del menú y se vuelve a poner.
static var _guardado: Dictionary = {}


## La pantalla de carga (la dibuja el hilo de la interfaz). Solo la primera vez que se abre el juego.
const PANTALLA_CARGA := "res://scripts/pantalla_carga.gd"
static var _ya_cargo := false


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v = _guardado.get("vista")
	if v != null and is_instance_valid(v):
		_vista = v
		_cam = _guardado["cam"]
		_sentados = _guardado["sentados"]
		_miradas = _guardado["miradas"]
		_t = _guardado["t"]
		_guardado = {}
		add_child(_vista)
		_listo = true
		return
	_vista = SubViewport.new()
	_vista.own_world_3d = true
	_vista.msaa_3d = Viewport.MSAA_2X
	add_child(_vista)
	Catalogo.esperar_bar = true
	_armar()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _listo and is_instance_valid(_vista) and _vista.get_parent() == self:
		remove_child(_vista)
		_guardado = {"vista": _vista, "cam": _cam, "sentados": _sentados, "miradas": _miradas, "t": _t}


## Arma el bar de a poco, un paso por cuadro, y espera a que cada modelo termine de cargarse en
## otro hilo antes de sentarlo: así la ventana no se tilda al abrir (pelu, 2026-12-28) y la
## pantalla de carga puede animarse mientras tanto.
func _armar() -> void:
	var carga: Node = null
	if not _ya_cargo and ResourceLoader.exists(PANTALLA_CARGA):
		carga = (load(PANTALLA_CARGA) as GDScript).new()
		get_tree().root.add_child.call_deferred(carga)
		# Si se sale del menú antes de terminar (entrar directo a una sala), la carga se cierra igual.
		tree_exiting.connect(func():
			if is_instance_valid(carga) and carga.has_method("terminar"):
				carga.terminar())
	_ya_cargo = true
	var arbol := get_tree()
	var claves: Array = Catalogo.ORDEN.duplicate()
	claves.shuffle()
	var n := mini(CUANTOS, claves.size())
	var total := 3.0 + n
	var hecho := 0.0
	await arbol.process_frame
	await arbol.process_frame
	if not is_inside_tree():
		Catalogo.esperar_bar = false
		return
	_vista.add_child(Bodegon.new())
	hecho += 1.0
	_progreso(carga, hecho / total)
	await arbol.process_frame
	# Recién ahora, con el bar armado: si los modelos se cargan en otro hilo mientras se arma, a veces se cuelga.
	Catalogo.esperar_bar = false
	Catalogo.precargar()
	await _esperar_modelo("res://personajes/crazy_music.glb", carga, hecho / total)
	if not is_inside_tree():
		return
	var barman := preload("res://scripts/bartender.gd").new()
	barman.position = Vector3(-1.4, 0, -Bodegon.LARGO / 2.0 + 1.25 - 0.62)
	_vista.add_child(barman)
	hecho += 1.0
	_progreso(carga, hecho / total)
	_cam = Camera3D.new()
	_cam.fov = 46
	_vista.add_child(_cam)
	_mover_camara()
	# Unos cuantos personajes al azar, cada uno en su silla
	for i in n:
		await _esperar_modelo(Catalogo.datos(claves[i])["escena"], carga, hecho / total)
		if not is_inside_tree():
			break
		var p = PersonajeScript.new()
		_vista.add_child(p)
		var ang := -float(i) * TAU / float(n) + 0.4
		p.position = Vector3(sin(ang), 0, cos(ang)) * RADIO_SILLAS
		p.look_at(Vector3.ZERO, Vector3.UP)
		p.configurar(0, "", claves[i], false)
		_sentados.append(p)
		_miradas.append([0.0, 0.0, 0.0, 0.0, randf_range(0.5, 3.0)])
		hecho += 1.0
		_progreso(carga, hecho / total)
	# Unos cuadros más para que se compilen los materiales con todo a la vista, tapado por la carga.
	for k in 8:
		await arbol.process_frame
	if not is_inside_tree():
		return
	_progreso(carga, 1.0)
	_listo = true
	if carga and is_instance_valid(carga) and carga.has_method("terminar"):
		carga.terminar()
	Catalogo.precargar_eventos()


func _esperar_modelo(ruta: String, carga: Node, p: float) -> void:
	var arbol := get_tree()
	var limite := Time.get_ticks_msec() + 15000
	while arbol and not Catalogo.cargado(ruta) and Time.get_ticks_msec() < limite:
		_progreso(carga, p)
		await arbol.process_frame


func _progreso(carga: Node, p: float) -> void:
	if carga and is_instance_valid(carga) and carga.has_method("poner_progreso"):
		carga.poner_progreso(p)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	_mover_camara()
	# Miran para un lado y para el otro, cada tanto
	for i in _sentados.size():
		var m: Array = _miradas[i]
		m[4] -= delta
		if m[4] <= 0.0:
			m[2] = randf_range(-0.9, 0.9)
			m[3] = randf_range(-0.25, 0.15)
			m[4] = randf_range(1.5, 4.5)
		var k := 1.0 - exp(-delta * 3.0)
		m[0] = lerpf(m[0], m[2], k)
		m[1] = lerpf(m[1], m[3], k)
		var p = _sentados[i]
		if is_instance_valid(p):
			p.set_mirada(m[0], m[1])


## Vuelta lenta alrededor de la mesa, a la altura de alguien parado, mirando al centro.
func _mover_camara() -> void:
	if _cam == null:
		return
	var ang := 0.6 + _t * 0.05
	var pos := Vector3(sin(ang) * 3.5, 1.95, cos(ang) * 3.3)
	_cam.transform = Transform3D(Basis(), pos).looking_at(Vector3(0, 0.9, 0), Vector3.UP)
