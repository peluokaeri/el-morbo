extends Node3D
## La mesa del bodegón: ambiente, personajes en sus sillas, cámara en primera persona
## y el "lobby" (lista de jugadores, puntajes y botón del host para arrancar minijuegos).
## Los minijuegos se agregan como hijo con el nombre "Minijuego".

const PersonajeScript = preload("res://scripts/personaje.gd")
const RADIO_MESA := 1.1
const RADIO_SILLAS := 1.55
const COLORES := [
	Color(0.85, 0.7, 0.2), Color(0.45, 0.32, 0.22), Color(0.6, 0.6, 0.62), Color(0.75, 0.45, 0.35),
	Color(0.3, 0.3, 0.3), Color(0.9, 0.85, 0.75), Color(0.55, 0.4, 0.15), Color(0.5, 0.55, 0.4),
]

var personajes: Dictionary = {}  ## peer_id -> Personaje
var minijuego: Minijuego = null

var _camara: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _base := Transform3D.IDENTITY

# Lobby
var _lobby: Control
var _lbl_jugadores: Label
var _lbl_resultado: Label
var _controles_host: Control
var _lbl_espera: Label
var _spin_max: SpinBox
var _spin_tiempo: SpinBox


func _ready() -> void:
	Juego.mesa = self
	_armar_ambiente()
	_camara = Camera3D.new()
	_camara.fov = 75
	add_child(_camara)
	_camara.make_current()
	_armar_lobby()
	Red.jugadores_cambiaron.connect(_actualizar_jugadores)
	Juego.puntajes_cambiaron.connect(_actualizar_lobby)
	Juego.minijuego_termino.connect(_on_minijuego_termino)
	_actualizar_jugadores()


func _exit_tree() -> void:
	if Juego.mesa == self:
		Juego.mesa = null


# --- API para minijuegos ---------------------------------------------------

func agregar_minijuego(mj: Minijuego) -> void:
	sacar_minijuego()
	minijuego = mj
	mj.mesa = self
	add_child(mj)
	_lobby.visible = false


func sacar_minijuego() -> void:
	if minijuego:
		remove_child(minijuego)
		minijuego.queue_free()
		minijuego = null
	for p in personajes.values():
		p.set_cartel("")
		p.set_resaltado(false)
	if _lobby:
		_lobby.visible = true


func set_cartel(id: int, texto: String) -> void:
	if personajes.has(id):
		personajes[id].set_cartel(texto)


func resaltar_turno(id: int) -> void:
	for pid in personajes:
		personajes[pid].set_resaltado(pid == id)


func personaje_de(id: int) -> Node3D:
	return personajes.get(id)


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
	_ubicar_camara()
	_actualizar_lobby()


func _ubicar_camara() -> void:
	var yo = personajes.get(Red.mi_id())
	if yo == null:
		_base = Transform3D.IDENTITY.translated(Vector3(0, 2.6, 3.2))
		_base = _base.looking_at(Vector3(0, 0.8, 0), Vector3.UP)
	else:
		var ojos: Vector3 = yo.posicion_ojos()
		_base = Transform3D(Basis.IDENTITY, ojos).looking_at(Vector3(0, 0.95, 0), Vector3.UP)
	_aplicar_camara()


func _aplicar_camara() -> void:
	var b := _base.basis * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	_camara.global_transform = Transform3D(b, _base.origin)


## Click derecho apretado + mover el mouse = mirar alrededor.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		_yaw = clampf(_yaw - event.relative.x * 0.004, deg_to_rad(-110), deg_to_rad(110))
		_pitch = clampf(_pitch - event.relative.y * 0.004, deg_to_rad(-60), deg_to_rad(50))
		_aplicar_camara()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and event.pressed:
		_yaw = 0.0
		_pitch = 0.0
		_aplicar_camara()


# --- Lobby -----------------------------------------------------------------

func _armar_lobby() -> void:
	var capa := CanvasLayer.new()
	add_child(capa)
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size = Vector2(340, 0)
	capa.add_child(panel)
	_lobby = panel
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	panel.add_child(caja)

	var titulo := Label.new()
	titulo.text = "EL MORBO · La mesa"
	titulo.add_theme_font_size_override("font_size", 26)
	caja.add_child(titulo)
	if Red.soy_host():
		var ips := Red.mis_ips()
		var lbl_ip := Label.new()
		lbl_ip.text = "Pasale a tus amigos esta IP:\n" + ("\n".join(PackedStringArray(ips)) if not ips.is_empty() else "(no encontré IP)")
		lbl_ip.add_theme_color_override("font_color", Color(0.6, 0.9, 1.0))
		caja.add_child(lbl_ip)
	caja.add_child(HSeparator.new())

	_lbl_jugadores = Label.new()
	caja.add_child(_lbl_jugadores)
	_lbl_resultado = Label.new()
	_lbl_resultado.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	caja.add_child(_lbl_resultado)
	caja.add_child(HSeparator.new())

	# Controles del host
	var host := VBoxContainer.new()
	caja.add_child(host)
	_controles_host = host
	var fila1 := HBoxContainer.new()
	fila1.add_child(_texto("Número máximo:"))
	_spin_max = SpinBox.new()
	_spin_max.min_value = 5
	_spin_max.max_value = 1000
	_spin_max.value = 100
	fila1.add_child(_spin_max)
	host.add_child(fila1)
	var fila2 := HBoxContainer.new()
	fila2.add_child(_texto("Segundos por turno (0 = sin límite):"))
	_spin_tiempo = SpinBox.new()
	_spin_tiempo.min_value = 0
	_spin_tiempo.max_value = 600
	_spin_tiempo.step = 15
	_spin_tiempo.value = 90
	fila2.add_child(_spin_tiempo)
	host.add_child(fila2)
	var empezar := Button.new()
	empezar.text = "Empezar: El número en la frente"
	empezar.pressed.connect(_on_empezar_numero)
	host.add_child(empezar)

	_lbl_espera = _texto("Esperando que el host arranque...")
	caja.add_child(_lbl_espera)

	var ayuda := _texto("Click derecho + mouse: mirar · Ruedita: centrar")
	ayuda.modulate = Color(1, 1, 1, 0.6)
	caja.add_child(ayuda)
	var salir := Button.new()
	salir.text = "Salir de la mesa"
	salir.pressed.connect(Red.salir)
	caja.add_child(salir)


func _texto(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l


func _actualizar_lobby() -> void:
	if _lbl_jugadores == null:
		return
	var lineas: Array = ["Jugadores (%d/%d) · Ronda %d" % [Red.jugadores.size(), Red.MAX_JUGADORES, Juego.ronda]]
	for id in Red.ids_por_asiento():
		var marca := " (host)" if id == 1 else ""
		var vos := " ← vos" if id == Red.mi_id() else ""
		lineas.append("  %s%s — %d pts%s" % [Red.nombre_de(id), marca, Juego.puntajes.get(id, 0), vos])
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


func _on_minijuego_termino(puntos: Dictionary) -> void:
	if puntos.is_empty():
		_lbl_resultado.text = "Minijuego cortado, sin puntos."
		return
	var ids := puntos.keys()
	ids.sort_custom(func(a, b): return puntos[a] > puntos[b])
	var lineas: Array = ["Última ronda:"]
	for id in ids:
		lineas.append("  +%d  %s" % [puntos[id], Red.nombre_de(id)])
	_lbl_resultado.text = "\n".join(PackedStringArray(lineas))


# --- Ambiente del bodegón (placeholder hasta tener el escenario modelado) ----

func _armar_ambiente() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.03, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.3, 0.18)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Piso de baldosas
	var piso := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(10, 10)
	piso.mesh = pm
	piso.material_override = _mat_damero(Color(0.55, 0.45, 0.32), Color(0.25, 0.14, 0.08), 20.0, 0.8)
	add_child(piso)

	# Paredes: revoque amarillento gastado + zócalo de madera
	var pared := _mat(Color(0.72, 0.62, 0.42), 0.95)
	var zocalo := _mat(Color(0.3, 0.15, 0.07), 0.6)
	for i in 4:
		var ang := float(i) * PI / 2.0
		var dir := Vector3(sin(ang), 0, cos(ang))
		var muro := _caja(Vector3(10, 3.2, 0.1), dir * 5.0 + Vector3(0, 1.6, 0), pared)
		muro.rotation.y = ang
		var z := _caja(Vector3(10, 1.0, 0.12), dir * 4.95 + Vector3(0, 0.5, 0), zocalo)
		z.rotation.y = ang
	# Techo
	_caja(Vector3(10, 0.1, 10), Vector3(0, 3.2, 0), _mat(Color(0.35, 0.3, 0.25), 1.0))

	# Mesa redonda con mantel a cuadros
	var madera := _mat(Color(0.3, 0.16, 0.08), 0.6)
	_cilindro(RADIO_MESA, RADIO_MESA, 0.05, Vector3(0, 0.74, 0), madera)
	_cilindro(0.08, 0.08, 0.72, Vector3(0, 0.36, 0), madera)
	_cilindro(0.45, 0.45, 0.04, Vector3(0, 0.02, 0), madera)
	_cilindro(RADIO_MESA + 0.08, RADIO_MESA + 0.08, 0.012, Vector3(0, 0.772, 0),
		_mat_damero(Color(0.75, 0.1, 0.08), Color(0.92, 0.9, 0.85), 8.0, 0.9))

	# Cosas arriba de la mesa
	var vidrio_verde := _mat(Color(0.08, 0.22, 0.1), 0.15)
	_cilindro(0.04, 0.045, 0.3, Vector3(0.15, 0.93, 0.1), vidrio_verde)          # vino
	_cilindro(0.012, 0.02, 0.08, Vector3(0.15, 1.12, 0.1), vidrio_verde)
	var fernet := _mat(Color(0.05, 0.03, 0.02), 0.2)
	_cilindro(0.04, 0.045, 0.28, Vector3(-0.2, 0.92, -0.05), fernet)            # fernet
	var sifon := _mat(Color(0.3, 0.5, 0.75), 0.1)
	_cilindro(0.055, 0.055, 0.26, Vector3(0.05, 0.91, -0.25), sifon)            # sifón
	_cilindro(0.025, 0.025, 0.06, Vector3(0.05, 1.07, -0.25), _mat(Color(0.7, 0.7, 0.7), 0.3))
	_cilindro(0.16, 0.12, 0.07, Vector3(-0.1, 0.815, 0.3), _mat(Color(0.6, 0.45, 0.25), 0.9))  # panera
	for i in 5:
		var a := float(i) * TAU / 5.0 + 0.3
		_cilindro(0.035, 0.03, 0.1, Vector3(sin(a), 0, cos(a)) * 0.6 + Vector3(0, 0.83, 0),
			_mat(Color(0.85, 0.85, 0.8, 1), 0.1))                                 # vasos

	# Lámpara colgante: la luz principal, cálida
	_cilindro(0.005, 0.005, 1.0, Vector3(0, 2.7, 0), _mat(Color.BLACK, 1.0))
	var pantalla := _mat(Color(0.2, 0.3, 0.2), 0.5)
	pantalla.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cilindro(0.08, 0.35, 0.25, Vector3(0, 2.1, 0), pantalla)
	var foco := _mat(Color(1, 0.85, 0.6), 1.0)
	foco.emission_enabled = true
	foco.emission = Color(1, 0.8, 0.5)
	foco.emission_energy_multiplier = 4.0
	var bulbo := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	bulbo.mesh = sm
	bulbo.material_override = foco
	bulbo.position = Vector3(0, 1.98, 0)
	add_child(bulbo)
	var luz := OmniLight3D.new()
	luz.position = Vector3(0, 1.9, 0)
	luz.light_color = Color(1, 0.72, 0.42)
	luz.light_energy = 2.2
	luz.omni_range = 7.0
	luz.shadow_enabled = true
	add_child(luz)
	# Relleno tenue (como luz que entra de la cocina)
	var relleno := OmniLight3D.new()
	relleno.position = Vector3(3.5, 2.2, -3.5)
	relleno.light_color = Color(1, 0.55, 0.3)
	relleno.light_energy = 0.6
	relleno.omni_range = 6.0
	add_child(relleno)


func _mat(c: Color, rugosidad: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rugosidad
	return m


func _mat_damero(a: Color, b: Color, repeticiones: float, rugosidad: float) -> StandardMaterial3D:
	var img := Image.create(2, 2, false, Image.FORMAT_RGB8)
	img.set_pixel(0, 0, a)
	img.set_pixel(1, 1, a)
	img.set_pixel(1, 0, b)
	img.set_pixel(0, 1, b)
	var m := _mat(Color.WHITE, rugosidad)
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.uv1_scale = Vector3(repeticiones, repeticiones, 1)
	return m


func _caja(tam: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = tam
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


func _cilindro(r_arriba: float, r_abajo: float, alto: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r_arriba
	c.bottom_radius = r_abajo
	c.height = alto
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi
