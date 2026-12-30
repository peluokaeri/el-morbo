class_name Bodegon
extends Node3D
## El bodegón, armado por código hasta que exista el escenario modelado en Blender.
## Salón con baldosas calcáreas, paredes con boiserie, mostrador con botellas,
## pizarrón con el menú, tele con fútbol, ventilador de techo y la mesa redonda del medio
## con mantel cuadrillé y comida. Lo que se mueve (calle, cocina, guirnalda, humo) y cómo
## reacciona el lugar a la partida está en bar_vivo.gd.

const RADIO_MESA := 1.1
const ALTO_MESA := 0.76
const ANCHO := 9.0   # X
const LARGO := 8.0   # Z
const ALTO := 3.3

const SH_BALDOSAS := preload("res://shaders/baldosas.gdshader")
const SH_REVOQUE := preload("res://shaders/revoque.gdshader")
const SH_MANTEL := preload("res://shaders/mantel.gdshader")
const SH_PIZARRON := preload("res://shaders/pizarron.gdshader")
const SH_AZULEJOS := preload("res://shaders/azulejos.gdshader")
const SH_TELE := preload("res://shaders/tele.gdshader")

var _ventilador: Node3D
static var atenuar := 1.0   ## evento "La luz se hizo pichí" (1 = normal)
var _luz_tele: OmniLight3D
var _luz_neon: OmniLight3D
var vivo: BarVivo                  ## calle, cocina, guirnalda, sonidos y ánimo del lugar
var ventana: Node3D                ## la vidriera de la calle (de ahí vienen la sirena y las luces)
var _policia := 0.0                ## 0 = nada, 1 = patrullero en la puerta (sube y baja suave)
var _policia_meta := 0.0
var _luz_roja: OmniLight3D
var _luz_azul: OmniLight3D
var destello := Vector3.ZERO       ## color del patrullero sobre el vidrio (lo dibuja la calle)
var _t := 0.0

# Materiales compartidos
var m_madera_osc: Material
var m_madera_mesa: Material
var m_madera_clara: Material
var m_metal: Material
var m_ceramica: Material
var m_vidrio: Material
var m_piso: ShaderMaterial


## Imágenes, letra y sonidos de datos/. Quedan cargados: así la mesa no los vuelve a pedir
## mientras otro hilo carga los personajes.
static var _recursos := {}


static func recurso(nombre: String) -> Resource:
	if not _recursos.has(nombre):
		_recursos[nombre] = load("res://datos/" + nombre)
	return _recursos[nombre]


func _ready() -> void:
	add_to_group("bodegon")
	m_madera_osc = Geo.madera(Color(0.26, 0.13, 0.06), Color(0.12, 0.05, 0.02), 1, 0.4, 1.0)
	m_madera_mesa = Geo.madera(Color(0.38, 0.2, 0.09), Color(0.18, 0.08, 0.03), 0, 0.3, 1.0)
	m_madera_clara = Geo.madera(Color(0.55, 0.36, 0.18), Color(0.32, 0.18, 0.07), 0, 0.55, 1.5)
	m_metal = Geo.mat(Color(0.65, 0.63, 0.6), 0.3, 0.9)
	m_ceramica = Geo.mat(Color(0.78, 0.76, 0.72), 0.2)
	m_vidrio = Geo.vidrio(Color(0.85, 0.92, 0.9, 0.25))
	_ambiente()
	_salon()
	_mesa_central()
	_mostrador()
	_paredes_decoradas()
	_luces()
	_detalles()
	_polvo()
	vivo = BarVivo.new()
	vivo.name = "BarVivo"
	vivo.bodegon = self
	add_child(vivo)


func _process(delta: float) -> void:
	_t += delta
	if _ventilador:
		_ventilador.rotate_y(delta * 2.2)
	if _policia > 0.0 or _policia_meta > 0.0:
		_policia = move_toward(_policia, _policia_meta, delta * 0.8)
		# Destellos alternados rojo y azul, de a dos golpes cada uno
		var c := fmod(_t, 0.8)
		var roja := 1.0 if (c < 0.08 or (c > 0.16 and c < 0.24)) else 0.0
		var azul := 1.0 if (c > 0.4 and c < 0.48) or (c > 0.56 and c < 0.64) else 0.0
		_luz_roja.light_energy = roja * 4.0 * _policia * atenuar
		_luz_azul.light_energy = azul * 7.0 * _policia * atenuar
		destello = (Vector3(1.6, 0.15, 0.1) * roja + Vector3(0.2, 0.45, 1.8) * azul) * _policia


## Temblor: la lámpara se hamaca, se caen botellas de los estantes y se tuercen los cuadros.
## Lo que se cae queda en el piso hasta volver al lobby (reacomodar).
var _caidos: Array = []      ## [nodo, transform original]
var _temblando_hasta := 0.0  ## segundos de _t: hasta ahí la lámpara la mueve el temblor
func temblor(semilla: int, dur: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = semilla
	_temblando_hasta = _t + dur + 4.4
	var piv := get_node_or_null("LamparaPivote") as Node3D
	if piv:
		var tl := create_tween()
		var amp := 0.22
		var paso := 0.0
		while paso < dur + 3.0:
			var lado := 1.0 if int(paso / 0.6) % 2 == 0 else -1.0
			var a := amp * (1.0 if paso < dur else exp(-(paso - dur) * 1.2))
			tl.tween_property(piv, "rotation", Vector3(a * lado * 0.6, 0, a * lado), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			paso += 0.6
		tl.tween_property(piv, "rotation", Vector3.ZERO, 0.8).set_trans(Tween.TRANS_SINE)
	# Botellas: cada una tiene su momento para caerse
	var botellas := get_tree().get_nodes_in_group("temblor_cae")
	for b in botellas:
		if not is_instance_valid(b) or b.has_meta("caida") or rng.randf() > 0.45:
			continue
		b.set_meta("caida", true)
		_caidos.append([b, b.transform])
		var cuando := rng.randf_range(0.4, dur - 0.5)
		var adelante := rng.randf_range(0.25, 0.75)
		var giro := rng.randf_range(-PI, PI)
		var rompe := rng.randf() < 0.5
		get_tree().create_timer(cuando).timeout.connect(_caer_botella.bind(b, adelante, giro, rompe))
	# Cuadros, reloj y pizarrón: se tuercen (alguno queda bien torcido)
	for c in get_tree().get_nodes_in_group("temblor_tuerce"):
		if not is_instance_valid(c):
			continue
		if not c.has_meta("caida"):
			c.set_meta("caida", true)
			_caidos.append([c, c.transform])
		var final: float = c.rotation.z + rng.randf_range(-0.45, 0.45)
		var tc := create_tween()
		for k in int(dur / 0.25):
			tc.tween_property(c, "rotation:z", c.rotation.z + rng.randf_range(-0.12, 0.12), 0.25)
		tc.tween_property(c, "rotation:z", final, 0.3).set_trans(Tween.TRANS_BACK)


func _caer_botella(b: Node3D, adelante: float, giro: float, rompe: bool) -> void:
	if not is_instance_valid(b):
		return
	var desde := b.position
	var hasta := Vector3(desde.x + randf_range(-0.1, 0.1), 0.04, desde.z + adelante)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(b, "position:x", hasta.x, 0.55)
	t.tween_property(b, "position:z", hasta.z, 0.55)
	t.tween_property(b, "position:y", hasta.y, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(b, "rotation", Vector3(PI / 2, giro, 0), 0.55)
	t.chain().tween_callback(func():
		if rompe:
			Sonidos.tocar_en("vidrios", b.global_position, -6.0)
			b.scale *= Vector3(1.0, 0.55, 1.0)   # aplastada: queda rota en el piso
		else:
			Sonidos.tocar_en("mani_cae", b.global_position, -2.0))


## Vuelve todo a su lugar (al volver al lobby).
func reacomodar() -> void:
	for par in _caidos:
		var n = par[0]
		if is_instance_valid(n):
			n.transform = par[1]
			n.remove_meta("caida")
	_caidos.clear()


func temblando() -> bool:
	return _t < _temblando_hasta


# Las llaman los minijuegos con call_group("bodegon", ...). Ver bar_vivo.gd.
func set_animo(cual: String, segundos: float = 0.0) -> void:
	vivo.set_animo(cual, segundos)


func set_lluvia(si: bool) -> void:
	vivo.set_lluvia(si)


func aplicar_calidad(calidad: int) -> void:
	vivo.aplicar_calidad(calidad)


## Patrullero en la puerta: luces azul y roja que entran por la vidriera.
func policia(activa: bool) -> void:
	_policia_meta = 1.0 if activa else 0.0
	if activa:
		_policia = maxf(_policia, 0.01)


# --- Ambiente ----------------------------------------------------------------

func _ambiente() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.015, 0.01)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.41, 0.46)
	env.ambient_light_energy = 0.36
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.12
	env.ssao_enabled = true
	env.ssao_radius = 0.8
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.9, 0.8, 0.7)
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	Ajustes.aplicar_entorno(env)


# --- Piso, paredes y techo -------------------------------------------------

func _salon() -> void:
	var piso := PlaneMesh.new()
	piso.size = Vector2(ANCHO, LARGO)
	m_piso = Geo.shader(SH_BALDOSAS)
	Geo.malla(self, piso, m_piso, Vector3.ZERO)

	var revoque := Geo.shader(SH_REVOQUE)
	var boiserie := Geo.madera(Color(0.3, 0.14, 0.06), Color(0.15, 0.06, 0.02), 1, 0.35, 1.0)
	var moldura := Geo.madera(Color(0.22, 0.1, 0.04), Color(0.1, 0.04, 0.01), 0, 0.3, 1.0)
	var paredes := [
		[Vector3(0, ALTO / 2, -LARGO / 2), Vector3(ANCHO, ALTO, 0.1), 0.0],
		[Vector3(0, ALTO / 2, LARGO / 2), Vector3(ANCHO, ALTO, 0.1), PI],
		[Vector3(-ANCHO / 2, ALTO / 2, 0), Vector3(LARGO, ALTO, 0.1), PI / 2],
		[Vector3(ANCHO / 2, ALTO / 2, 0), Vector3(LARGO, ALTO, 0.1), -PI / 2],
	]
	for p in paredes:
		var centro: Vector3 = p[0]
		var tam: Vector3 = p[1]
		var giro: float = p[2]
		var pared := Node3D.new()
		pared.position = Vector3(centro.x, 0, centro.z)
		pared.rotation.y = giro
		add_child(pared)
		Geo.caja(pared, tam, Vector3(0, ALTO / 2, 0), revoque)
		# Boiserie de madera hasta 1.1 m con tablas verticales
		Geo.caja(pared, Vector3(tam.x, 1.1, 0.03), Vector3(0, 0.55, 0.065), boiserie)
		var tablas := int(tam.x / 0.5)
		for i in tablas:
			var x := -tam.x / 2 + (float(i) + 0.5) * tam.x / float(tablas)
			Geo.caja(pared, Vector3(0.015, 1.0, 0.012), Vector3(x, 0.55, 0.085), moldura)
		Geo.caja(pared, Vector3(tam.x, 0.06, 0.06), Vector3(0, 1.13, 0.08), moldura)  # guarda
		Geo.caja(pared, Vector3(tam.x, 0.12, 0.04), Vector3(0, 0.06, 0.08), moldura)  # zócalo
		Geo.caja(pared, Vector3(tam.x, 0.1, 0.08), Vector3(0, ALTO - 0.05, 0.08), moldura)  # cornisa

	# Techo con vigas
	Geo.caja(self, Vector3(ANCHO, 0.05, LARGO), Vector3(0, ALTO + 0.02, 0), Geo.mat(Color(0.32, 0.27, 0.22), 1.0))
	var viga := Geo.madera(Color(0.2, 0.1, 0.05), Color(0.08, 0.03, 0.01), 0, 0.7, 0.8)
	for i in 5:
		var z := -LARGO / 2 + 0.8 + float(i) * (LARGO - 1.6) / 4.0
		Geo.caja(self, Vector3(ANCHO, 0.18, 0.16), Vector3(0, ALTO - 0.09, z), viga)


# --- Mesa del medio --------------------------------------------------------

func _mesa_central() -> void:
	var mesa := Node3D.new()
	mesa.name = "MesaCentral"
	add_child(mesa)
	# Tapa, pie y base
	Geo.cilindro(mesa, RADIO_MESA, RADIO_MESA, 0.04, Vector3(0, ALTO_MESA - 0.02, 0), m_madera_mesa, Vector3.ZERO, 48)
	Geo.malla(mesa, Geo.torneado(PackedVector2Array([
		Vector2(0, 0), Vector2(0.42, 0), Vector2(0.42, 0.03), Vector2(0.2, 0.07), Vector2(0.09, 0.12),
		Vector2(0.06, 0.2), Vector2(0.08, 0.35), Vector2(0.06, 0.5), Vector2(0.06, 0.68),
		Vector2(0.15, 0.72), Vector2(0, 0.72)]), 24), m_madera_osc, Vector3.ZERO)
	# Mantel con caída
	var r := RADIO_MESA
	Geo.malla(mesa, Geo.torneado(PackedVector2Array([
		Vector2(0, 0.022), Vector2(r + 0.02, 0.022), Vector2(r + 0.06, 0.0), Vector2(r + 0.09, -0.08),
		Vector2(r + 0.1, -0.22), Vector2(r + 0.11, -0.26)]), 64),
		Geo.shader(SH_MANTEL), Vector3(0, ALTO_MESA, 0))
	var comida := Node3D.new()
	comida.name = "Comida"   # la ruleta rusa la esconde para dejar la mesa limpia
	mesa.add_child(comida)
	_comida(comida)
	_restos(comida)


func _comida(mesa: Node3D) -> void:
	var y := ALTO_MESA + 0.023
	# Platos frente a cada lugar se ponen al lado de los jugadores; acá la comida compartida.
	_pinguino(mesa, Vector3(0.18, y, 0.12), 0.6)
	_sifon(mesa, Vector3(-0.15, y, -0.18))
	_botella(mesa, Vector3(-0.28, y, 0.08), Color(0.03, 0.02, 0.015), "FERNET")
	_botella(mesa, Vector3(0.05, y, -0.32), Color(0.08, 0.16, 0.06), "TINTO")
	_panera(mesa, Vector3(0.0, y, 0.42))
	# Fuente de milanesas con papas
	var fuente := Geo.malla(mesa, _perfil_plato(0.19), m_ceramica, Vector3(-0.42, y, -0.05), Vector3(0, 0, 0), Vector3(1.0, 1.0, 0.7))
	for i in 3:
		_milanesa(mesa, Vector3(-0.47 + float(i) * 0.06, y + 0.016 + float(i) * 0.008, -0.05 + float(i) * 0.02), randf() * TAU)
	var papa := Geo.mat(Color(0.95, 0.72, 0.3), 0.6)
	for i in 14:
		var p := Vector3(-0.32 + randf_range(-0.05, 0.05), y + 0.025, -0.05 + randf_range(-0.07, 0.07))
		Geo.caja(mesa, Vector3(0.012, 0.012, 0.07), p, papa, Vector3(randf_range(-0.3, 0.3), randf() * TAU, randf_range(-0.2, 0.2)))
	fuente.name = "Fuente"
	# Vasos con vino repartidos (lejos del borde: ahí van las manos y el anotador)
	for i in 6:
		var a := float(i) * TAU / 6.0 + 0.4
		var pos := Vector3(sin(a), 0, cos(a)) * (RADIO_MESA - 0.5) + Vector3(0, y, 0)
		_vaso(mesa, pos, randf() < 0.6)
	# Servilletero y salero
	Geo.caja(mesa, Vector3(0.1, 0.07, 0.05), Vector3(0.3, y + 0.035, -0.12), m_metal)
	Geo.caja(mesa, Vector3(0.09, 0.06, 0.02), Vector3(0.3, y + 0.06, -0.12), Geo.mat(Color(0.95, 0.95, 0.92), 0.9))
	Geo.malla(mesa, Geo.torneado(PackedVector2Array([
		Vector2(0, 0), Vector2(0.018, 0), Vector2(0.02, 0.05), Vector2(0.016, 0.07), Vector2(0, 0.075)]), 12),
		Geo.vidrio(Color(0.95, 0.95, 0.95, 0.6)), Vector3(0.38, y, 0.02))


## Restos de la noche en el centro de la mesa: servilletas, un truco a medio jugar, porotos y corchos.
## Va en "Comida", que la ruleta esconde. Nada a más de 0.62 del centro: ahí están manos y anotadores.
func _restos(mesa: Node3D) -> void:
	var y := ALTO_MESA + 0.024
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for k in 7:
		var a := rng.randf() * TAU
		Geo.esfera(mesa, rng.randf_range(0.016, 0.026), Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.3, 0.6) + Vector3(0, y + 0.012, 0),
			Geo.mat(Color(0.75, 0.72, 0.66), 1.0), Vector3(1.2, 0.7, 0.9))
	var palos := [Color(0.75, 0.55, 0.1), Color(0.2, 0.35, 0.6), Color(0.6, 0.1, 0.08), Color(0.15, 0.4, 0.2)]
	for k in 5:
		var carta := Node3D.new()
		carta.position = Vector3(0.14 + k * 0.05, y + 0.002 + k * 0.0012, 0.4 + sin(k * 2.0) * 0.025)
		carta.rotation.y = -0.5 + k * 0.28
		mesa.add_child(carta)
		Geo.caja(carta, Vector3(0.056, 0.001, 0.088), Vector3.ZERO, Geo.mat(Color(0.82, 0.79, 0.7), 0.6))
		Geo.caja(carta, Vector3(0.046, 0.0014, 0.078), Vector3.ZERO, Geo.mat(Color(0.74, 0.7, 0.6), 0.6))
		for z in [-0.02, 0.02]:
			Geo.cilindro(carta, 0.0095, 0.0095, 0.0022, Vector3(0, 0.0004, z), Geo.mat(palos[k % 4], 0.6))
	for k in 9:
		Geo.esfera(mesa, 0.007, Vector3(-0.2 + rng.randf_range(-0.05, 0.05), y + 0.004, 0.52 + rng.randf_range(-0.04, 0.04)),
			Geo.mat(Color(0.7, 0.66, 0.55), 0.5), Vector3(1.3, 0.8, 1))
	for k in 3:
		Geo.cilindro(mesa, 0.0095, 0.0105, 0.035, Vector3(-0.5 + k * 0.05, y + 0.01, 0.28 + k * 0.03), Geo.mat(Color(0.6, 0.42, 0.26), 0.9), Vector3(PI / 2, k * 1.4, 0))


func _perfil_plato(radio: float) -> ArrayMesh:
	var r := radio
	return Geo.torneado(PackedVector2Array([
		Vector2(0, 0), Vector2(r * 0.6, 0), Vector2(r * 0.65, 0.006), Vector2(r * 0.85, 0.01),
		Vector2(r, 0.022), Vector2(r * 0.98, 0.025), Vector2(r * 0.83, 0.014), Vector2(r * 0.6, 0.01),
		Vector2(0, 0.01)]), 32)


func _milanesa(padre: Node3D, pos: Vector3, giro: float) -> void:
	var rebozado := Geo.mat(Color(0.72, 0.45, 0.16), 0.85)
	var m := Geo.esfera(padre, 0.06, pos, rebozado, Vector3(1.4, 0.13, 1.0))
	m.rotation.y = giro
	# Napolitana: salsa y queso
	Geo.esfera(m, 0.05, Vector3(0, 0.04, 0), Geo.mat(Color(0.7, 0.12, 0.05), 0.5), Vector3(0.9, 0.5, 0.85))
	Geo.esfera(m, 0.035, Vector3(0.01, 0.08, 0.005), Geo.mat(Color(0.98, 0.86, 0.5), 0.4), Vector3(1.1, 0.5, 1.0))


func _botella(padre: Node3D, pos: Vector3, color: Color, etiqueta: String, escala: float = 1.0) -> Node3D:
	var b := Node3D.new()
	b.position = pos
	b.scale = Vector3.ONE * escala
	padre.add_child(b)
	var perfil := PackedVector2Array([
		Vector2(0, 0), Vector2(0.036, 0), Vector2(0.038, 0.006), Vector2(0.038, 0.2), Vector2(0.034, 0.23),
		Vector2(0.018, 0.26), Vector2(0.014, 0.29), Vector2(0.016, 0.3), Vector2(0.015, 0.31), Vector2(0, 0.31)])
	var vid := Geo.vidrio(Color(color.r, color.g, color.b, 0.85), 0.08)
	Geo.malla(b, Geo.torneado(perfil, 20), vid, Vector3.ZERO)
	if etiqueta != "":
		var papel := Geo.mat(Color(0.9, 0.85, 0.7), 0.9)
		var et := Geo.cilindro(b, 0.0385, 0.0385, 0.08, Vector3(0, 0.11, 0), papel, Vector3.ZERO, 20)
		et.name = "Etiqueta"
		var txt := Geo.texto(b, etiqueta, 22, Vector3(0, 0.115, -0.04), Color(0.25, 0.05, 0.03), Vector3(0, PI, 0), 0.001)
		txt.double_sided = true
	Geo.cilindro(b, 0.017, 0.017, 0.02, Vector3(0, 0.31, 0), Geo.mat(Color(0.6, 0.15, 0.08), 0.9))
	return b


func _vaso(padre: Node3D, pos: Vector3, con_vino: bool) -> void:
	Geo.malla(padre, Geo.torneado(PackedVector2Array([
		Vector2(0, 0), Vector2(0.03, 0), Vector2(0.031, 0.006), Vector2(0.037, 0.1),
		Vector2(0.034, 0.1), Vector2(0.028, 0.01), Vector2(0, 0.01)]), 20), m_vidrio, pos)
	if con_vino:
		Geo.cilindro(padre, 0.033, 0.029, 0.05, pos + Vector3(0, 0.036, 0), Geo.mat(Color(0.3, 0.02, 0.05), 0.1), Vector3.ZERO, 20)


func _sifon(padre: Node3D, pos: Vector3) -> void:
	var s := Node3D.new()
	s.position = pos
	padre.add_child(s)
	Geo.malla(s, Geo.torneado(PackedVector2Array([
		Vector2(0, 0), Vector2(0.05, 0), Vector2(0.055, 0.01), Vector2(0.055, 0.2),
		Vector2(0.045, 0.23), Vector2(0.03, 0.245), Vector2(0, 0.245)]), 24),
		Geo.vidrio(Color(0.3, 0.55, 0.8, 0.6), 0.05), Vector3.ZERO)
	# Malla de alambre del sifón
	for i in 4:
		Geo.toroide(s, 0.054, 0.058, Vector3(0, 0.04 + float(i) * 0.05, 0), m_metal)
	Geo.cilindro(s, 0.025, 0.032, 0.06, Vector3(0, 0.27, 0), m_metal)
	Geo.caja(s, Vector3(0.015, 0.012, 0.09), Vector3(0, 0.28, -0.05), m_metal, Vector3(0.15, 0, 0))  # pico
	Geo.caja(s, Vector3(0.012, 0.012, 0.1), Vector3(0, 0.31, 0.03), m_metal, Vector3(-0.35, 0, 0))   # palanca


func _pinguino(padre: Node3D, pos: Vector3, giro: float) -> void:
	var p := Node3D.new()
	p.position = pos
	p.rotation.y = giro
	padre.add_child(p)
	Geo.malla(p, Geo.torneado(PackedVector2Array([
		Vector2(0, 0), Vector2(0.06, 0), Vector2(0.075, 0.04), Vector2(0.08, 0.09), Vector2(0.07, 0.15),
		Vector2(0.05, 0.19), Vector2(0.045, 0.215), Vector2(0, 0.235)]), 28), m_ceramica, Vector3.ZERO)
	var negro := Geo.mat(Color(0.05, 0.05, 0.06), 0.2)
	Geo.esfera(p, 0.05, Vector3(0, 0.16, 0.025), negro, Vector3(1.0, 1.4, 0.9))   # capucha negra
	for x in [-0.07, 0.07]:
		Geo.esfera(p, 0.03, Vector3(x, 0.09, 0.01), negro, Vector3(0.4, 1.6, 1.0))  # aletas
	Geo.cilindro(p, 0.003, 0.02, 0.06, Vector3(0, 0.19, -0.065), Geo.mat(Color(0.95, 0.6, 0.1), 0.3), Vector3(-PI / 2 - 0.3, 0, 0))  # pico
	for x in [-0.022, 0.022]:
		Geo.esfera(p, 0.009, Vector3(x, 0.2, -0.04), m_ceramica)
		Geo.esfera(p, 0.005, Vector3(x, 0.2, -0.048), negro)
	Geo.toroide(p, 0.035, 0.045, Vector3(0, 0.11, 0.08), m_ceramica, Vector3(0, PI / 2, PI / 2))  # manija


func _panera(padre: Node3D, pos: Vector3) -> void:
	var mimbre := Geo.madera(Color(0.68, 0.5, 0.28), Color(0.45, 0.3, 0.14), 1, 0.9, 6.0)
	Geo.malla(padre, Geo.torneado(PackedVector2Array([
		Vector2(0, 0), Vector2(0.1, 0), Vector2(0.135, 0.07), Vector2(0.128, 0.072), Vector2(0.095, 0.007),
		Vector2(0, 0.007)]), 24), mimbre, pos)
	var pan := Geo.mat(Color(0.78, 0.52, 0.24), 0.8)
	for i in 4:
		var off := Vector3(cos(i * 1.7) * 0.05, 0.04 + 0.01 * i, sin(i * 1.7) * 0.05)
		var b := Geo.esfera(padre, 0.04, pos + off, pan, Vector3(1.4, 0.75, 0.95))
		b.rotation.y = i * 0.9


# --- Mostrador y estantes ----------------------------------------------------

func _mostrador() -> void:
	var z := -LARGO / 2 + 1.25
	var m := Node3D.new()
	m.name = "Mostrador"
	m.position = Vector3(-1.0, 0, z)
	add_child(m)
	Geo.caja(m, Vector3(4.0, 1.0, 0.6), Vector3(0, 0.5, 0), m_madera_osc)
	for i in 8:
		Geo.caja(m, Vector3(0.42, 0.75, 0.02), Vector3(-1.75 + float(i) * 0.5, 0.48, 0.305), Geo.madera(Color(0.32, 0.16, 0.07), Color(0.16, 0.07, 0.03), 1, 0.35))
	Geo.caja(m, Vector3(4.1, 0.04, 0.7), Vector3(0, 1.02, 0), Geo.mat(Color(0.55, 0.55, 0.53), 0.25, 0.8))  # tapa de zinc
	Geo.cilindro(m, 0.02, 0.02, 4.0, Vector3(0, 0.12, 0.36), m_metal, Vector3(0, 0, PI / 2))  # barral para los pies
	# Caja registradora vieja
	var caja_reg := Node3D.new()
	caja_reg.position = Vector3(1.3, 1.04, -0.05)
	m.add_child(caja_reg)
	var bronce := Geo.mat(Color(0.55, 0.4, 0.2), 0.35, 0.8)
	Geo.caja(caja_reg, Vector3(0.4, 0.22, 0.35), Vector3(0, 0.11, 0), bronce)
	Geo.caja(caja_reg, Vector3(0.38, 0.14, 0.15), Vector3(0, 0.28, 0.05), bronce, Vector3(-0.5, 0, 0))
	Geo.caja(caja_reg, Vector3(0.25, 0.08, 0.04), Vector3(0, 0.38, 0.12), Geo.mat(Color(0.1, 0.1, 0.1), 0.5))
	# Canilla de cerveza y frascos
	Geo.cilindro(m, 0.03, 0.03, 0.35, Vector3(0.3, 1.2, 0), m_metal)
	Geo.caja(m, Vector3(0.05, 0.05, 0.12), Vector3(0.3, 1.33, 0.06), m_metal)
	Geo.caja(m, Vector3(0.025, 0.12, 0.025), Vector3(0.3, 1.43, 0.06), Geo.mat(Color(0.1, 0.05, 0.02), 0.4))
	for i in 3:
		var fx := -1.3 + float(i) * 0.25
		Geo.malla(m, Geo.torneado(PackedVector2Array([Vector2(0, 0), Vector2(0.08, 0), Vector2(0.085, 0.2),
			Vector2(0.06, 0.24), Vector2(0, 0.24)]), 20), Geo.vidrio(Color(0.9, 0.95, 0.9, 0.3)), Vector3(fx, 1.04, 0))
		for k in 5:
			Geo.esfera(m, 0.025, Vector3(fx + randf_range(-0.03, 0.03), 1.07 + k * 0.03, randf_range(-0.03, 0.03)),
				Geo.mat(Color(0.85, 0.75, 0.3) if i == 0 else Color(0.5, 0.25, 0.1), 0.6))
	# Banquetas: dos en la punta izquierda de la barra y dos contra la pared. El tramo entre la barra y la
	# mesa queda libre: por ahí pasa el bartender cuando sirve (con las cuatro en la barra las atravesaba).
	for b in [Vector3(-1.75, 0, 0.58), Vector3(-1.2, 0, 0.58), Vector3(-3.1, 0, 2.95), Vector3(-3.1, 0, 3.55)]:
		Geo.cilindro(m, 0.2, 0.2, 0.06, b + Vector3(0, 0.72, 0), Geo.mat(Color(0.5, 0.08, 0.06), 0.5), Vector3.ZERO, 20)
		Geo.cilindro(m, 0.03, 0.03, 0.7, b + Vector3(0, 0.36, 0), m_metal)
		Geo.cilindro(m, 0.18, 0.2, 0.03, b + Vector3(0, 0.015, 0), m_metal, Vector3.ZERO, 20)

	# Azulejos atrás de la barra: las botellas se despegan del fondo
	Geo.caja(self, Vector3(4.1, 1.72, 0.02), Vector3(-1.0, 2.02, -LARGO / 2 + 0.062), Geo.shader(SH_AZULEJOS))
	# Estantes con botellas en la pared de atrás
	var pared_z := -LARGO / 2 + 0.2
	for fila in 3:
		var yy := 1.45 + float(fila) * 0.45
		Geo.caja(self, Vector3(3.6, 0.04, 0.28), Vector3(-1.0, yy, pared_z), m_madera_clara)
		var x := -2.65
		while x < 0.65:
			var colores := [Color(0.08, 0.18, 0.06), Color(0.35, 0.18, 0.04), Color(0.04, 0.03, 0.02),
				Color(0.7, 0.75, 0.7), Color(0.3, 0.04, 0.05), Color(0.6, 0.45, 0.1)]
			var etiquetas := ["", "GIN", "AMARGO", "VERMÚ", "ANÍS", "CAÑA", ""]
			var esc := randf_range(0.75, 1.15)
			var bot := _botella(self, Vector3(x, yy + 0.02, pared_z + randf_range(-0.04, 0.04)), colores[randi() % colores.size()],
				etiquetas[randi() % etiquetas.size()], esc)
			bot.add_to_group("temblor_cae")   # en el temblor se pueden caer
			Geo.juntar(bot, func(_n): return false)
			for h in bot.get_children():
				if h is GeometryInstance3D:
					h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			x += randf_range(0.11, 0.2)
	# Salames y jamón colgando de un barral
	Geo.cilindro(self, 0.015, 0.015, 2.0, Vector3(-2.0, ALTO - 0.35, pared_z + 0.6), m_metal, Vector3(0, 0, PI / 2))
	var salame := Geo.mat(Color(0.42, 0.14, 0.1), 0.7)
	var hilo := Geo.mat(Color(0.85, 0.8, 0.7), 0.9)
	for i in 7:
		var sx := -2.85 + float(i) * 0.27
		var largo := randf_range(0.25, 0.45)
		Geo.cilindro(self, 0.003, 0.003, 0.12, Vector3(sx, ALTO - 0.41, pared_z + 0.6), hilo)
		if i == 3:
			Geo.esfera(self, 0.12, Vector3(sx, ALTO - 0.62, pared_z + 0.6), Geo.mat(Color(0.55, 0.25, 0.15), 0.6), Vector3(0.9, 1.6, 0.7))
		else:
			var sal := Geo.malla(self, CapsuleMesh.new(), salame, Vector3(sx, ALTO - 0.47 - largo / 2, pared_z + 0.6))
			(sal.mesh as CapsuleMesh).radius = randf_range(0.03, 0.045)
			(sal.mesh as CapsuleMesh).height = largo
			sal.rotation.z = randf_range(-0.08, 0.08)


# --- Paredes: pizarrón, cuadros, tele, heladera, vidriera con neón ------------

func _paredes_decoradas() -> void:
	# Pizarrón con el menú (pared de atrás, a la derecha del mostrador)
	var piz := Node3D.new()
	piz.position = Vector3(2.4, 1.9, -LARGO / 2 + 0.07)
	add_child(piz)
	piz.add_to_group("temblor_tuerce")
	Geo.caja(piz, Vector3(1.4, 1.0, 0.04), Vector3.ZERO, m_madera_clara)
	var plano := QuadMesh.new()
	plano.size = Vector2(1.3, 0.9)
	Geo.malla(piz, plano, Geo.shader(SH_PIZARRON), Vector3(0, 0, 0.025))
	var tiza := Color(0.92, 0.92, 0.88)
	Geo.texto(piz, "HOY", 110, Vector3(0, 0.33, 0.03), Color(1, 0.85, 0.4))
	Geo.texto(piz, "Milanesa napo c/ fritas ........ $$$\nVacío al plato ...................... $$$\nRavioles con tuco ................. $$$\nFlan mixto .............................. $$\nVermú con soda ...................... $",
		52, Vector3(0, -0.06, 0.03), tiza)
	Geo.texto(piz, "NO SE FÍA", 46, Vector3(0.38, -0.37, 0.03), Color(1, 0.5, 0.45), Vector3(0, 0, 0.08))

	# Reloj de pared
	var reloj := Node3D.new()
	reloj.position = Vector3(0.9, 2.75, -LARGO / 2 + 0.07)
	add_child(reloj)
	reloj.add_to_group("temblor_tuerce")
	Geo.cilindro(reloj, 0.2, 0.2, 0.04, Vector3.ZERO, Geo.mat(Color(0.15, 0.1, 0.05), 0.4), Vector3(PI / 2, 0, 0), 32)
	Geo.cilindro(reloj, 0.18, 0.18, 0.045, Vector3.ZERO, Geo.mat(Color(0.92, 0.88, 0.78), 0.6), Vector3(PI / 2, 0, 0), 32)
	Geo.caja(reloj, Vector3(0.012, 0.13, 0.01), Vector3(0.03, 0.05, 0.03), Geo.mat(Color.BLACK, 0.5), Vector3(0, 0, -0.6))
	Geo.caja(reloj, Vector3(0.015, 0.09, 0.01), Vector3(-0.03, -0.02, 0.03), Geo.mat(Color.BLACK, 0.5), Vector3(0, 0, 2.2))

	# Cuadros en la pared izquierda: fotos viejas de los personajes (datos/bar/foto_*.png)
	var izq := -ANCHO / 2 + 0.07
	var cuadros := [[Vector3(izq, 1.85, -1.6), Vector2(0.7, 0.5), "mono"], [Vector3(izq, 1.75, -0.4), Vector2(0.45, 0.6), "tano"],
		[Vector3(izq, 1.9, 0.7), Vector2(0.9, 0.6), "equipo"], [Vector3(izq, 1.7, 1.9), Vector2(0.4, 0.4), "gustavo"]]
	for c in cuadros:
		var tam: Vector2 = c[1]
		var cuadro := Node3D.new()
		cuadro.position = c[0]
		cuadro.rotation = Vector3(0, PI / 2, randf_range(-0.04, 0.04))
		add_child(cuadro)
		cuadro.add_to_group("temblor_tuerce")
		Geo.caja(cuadro, Vector3(tam.x + 0.08, tam.y + 0.08, 0.03), Vector3.ZERO, Geo.madera(Color(0.35, 0.22, 0.1), Color(0.2, 0.1, 0.04)))
		_lamina(cuadro, tam, "foto_" + String(c[2]), Vector3(0, 0, 0.022))

	# Tele vieja en un soporte, en la esquina de adelante a la derecha
	var tele := Node3D.new()
	tele.position = Vector3(ANCHO / 2 - 0.62, 2.4, LARGO / 2 - 0.62)
	tele.rotation.y = PI / 4   # la pantalla (-Z) mira a la mesa
	tele.rotate_object_local(Vector3.RIGHT, -0.22)
	tele.name = "Tele"
	add_child(tele)
	var plastico := Geo.mat(Color(0.12, 0.11, 0.1), 0.5)
	Geo.caja(tele, Vector3(0.62, 0.48, 0.45), Vector3.ZERO, plastico)
	var pantalla := QuadMesh.new()
	pantalla.size = Vector2(0.48, 0.36)
	Geo.malla(tele, pantalla, Geo.shader(SH_TELE), Vector3(-0.04, 0.0, -0.226), Vector3(0, PI, 0))
	Geo.caja(tele, Vector3(0.08, 0.3, 0.08), Vector3(0, 0.38, 0.1), plastico)
	_luz_tele = OmniLight3D.new()
	_luz_tele.light_color = Color(0.55, 0.75, 1.0)
	_luz_tele.omni_range = 4.5
	_luz_tele.position = Vector3(0, 0, -0.6)
	tele.add_child(_luz_tele)
	Geo.texto(tele, "ARG 1  0 VIS   88'", 34, Vector3(0.09, 0.14, -0.232), Color(1.0, 1.0, 0.9), Vector3(0, PI, 0), 0.0011)
	for k in 2:   # perillas
		Geo.cilindro(tele, 0.022, 0.022, 0.03, Vector3(-0.26, 0.08 - k * 0.09, -0.235), m_metal, Vector3(PI / 2, 0, 0))

	# Heladera vieja (pared de adelante)
	var hel := Node3D.new()
	hel.position = Vector3(2.4, 0, LARGO / 2 - 0.45)   # el frente (-Z) mira al salón
	add_child(hel)
	var esmalte := Geo.mat(Color(0.88, 0.86, 0.78), 0.3)
	Geo.caja(hel, Vector3(0.8, 1.7, 0.7), Vector3(0, 0.85, 0), esmalte)
	Geo.caja(hel, Vector3(0.78, 0.02, 0.02), Vector3(0, 1.15, -0.36), Geo.mat(Color(0.5, 0.5, 0.48), 0.4))
	Geo.caja(hel, Vector3(0.04, 0.25, 0.05), Vector3(0.3, 1.35, -0.38), m_metal)
	Geo.texto(hel, "FRIGO-RITA", 40, Vector3(0, 1.55, -0.355), Color(0.6, 0.1, 0.08), Vector3(0, PI, 0))
	_heladera_usada(hel)

	# Vidriera con la noche afuera y el neón (pared derecha)
	var vid := Node3D.new()
	vid.position = Vector3(ANCHO / 2 - 0.06, 0, -0.6)
	vid.rotation.y = -PI / 2
	add_child(vid)
	var marco := Geo.madera(Color(0.25, 0.12, 0.05), Color(0.1, 0.04, 0.01))
	for x in [-1.3, -0.43, 0.43, 1.3]:
		Geo.caja(vid, Vector3(0.06, 1.65, 0.08), Vector3(x, 1.95, 0.05), marco)
	for yy in [1.15, 2.75]:
		Geo.caja(vid, Vector3(2.7, 0.08, 0.1), Vector3(0, yy, 0.05), marco)
	_luz_neon = OmniLight3D.new()
	_luz_neon.light_color = Color(1.0, 0.3, 0.3)
	_luz_neon.omni_range = 3.5
	_luz_neon.position = Vector3(0, 2.2, 0.6)
	vid.add_child(_luz_neon)
	ventana = vid
	_luz_roja = OmniLight3D.new()
	_luz_roja.light_color = Color(1.0, 0.12, 0.1)
	_luz_roja.omni_range = 7.0
	_luz_roja.light_energy = 0.0
	_luz_roja.position = Vector3(-0.6, 1.7, 0.4)
	vid.add_child(_luz_roja)
	_luz_azul = OmniLight3D.new()
	_luz_azul.light_color = Color(0.2, 0.35, 1.0)
	_luz_azul.omni_range = 7.0
	_luz_azul.light_energy = 0.0
	_luz_azul.position = Vector3(0.6, 1.7, 0.4)
	vid.add_child(_luz_azul)
	_puerta(vid)

	# Perchero con un saco y un piloto
	var perch := Node3D.new()
	perch.position = Vector3(-ANCHO / 2 + 0.5, 0, LARGO / 2 - 0.5)
	add_child(perch)
	Geo.cilindro(perch, 0.02, 0.025, 1.8, Vector3(0, 0.9, 0), m_madera_osc)
	Geo.cilindro(perch, 0.2, 0.22, 0.03, Vector3(0, 0.015, 0), m_madera_osc, Vector3.ZERO, 20)
	for k in 4:
		var a := k * PI / 2 + 0.6
		Geo.cilindro(perch, 0.01, 0.01, 0.18, Vector3(cos(a) * 0.09, 1.72, sin(a) * 0.09), m_madera_osc, Vector3(sin(a) * 0.9, 0, -cos(a) * 0.9))
	_abrigo(perch, Vector3(0.17, 1.66, -0.08), 0.7, Color(0.2, 0.17, 0.15), 1.0)
	_abrigo(perch, Vector3(-0.1, 1.66, -0.17), -0.5, Color(0.42, 0.34, 0.2), 1.15)
	Geo.malla(perch, Geo.torneado(PackedVector2Array([Vector2(0.19, 0), Vector2(0.18, 0.012), Vector2(0.1, 0.012), Vector2(0.095, 0.1),
		Vector2(0.05, 0.12), Vector2(0, 0.105)]), 24), Geo.mat(Color(0.14, 0.1, 0.08), 0.95), Vector3(0, 1.79, 0), Vector3(0.12, 0, 0.1))

	# Papeles al lado del pizarrón: billetes pegados y un almanaque
	var billetes := [Color(0.42, 0.3, 0.42), Color(0.3, 0.42, 0.34), Color(0.52, 0.4, 0.24), Color(0.3, 0.38, 0.5)]
	for k in 13:
		var fila := floorf(k / 3.0)
		Geo.caja(self, Vector3(0.13, 0.062, 0.002), Vector3(1.32 + (k % 3) * 0.12 + randf_range(-0.03, 0.03), 1.45 + fila * 0.1 + randf_range(-0.03, 0.03),
			-LARGO / 2 + 0.058 + k * 0.0012), Geo.mat(billetes[k % 4], 0.9), Vector3(0, 0, randf_range(-0.35, 0.35)))
	var alm := Node3D.new()
	alm.position = Vector3(3.65, 1.75, -LARGO / 2 + 0.06)
	alm.rotation.z = -0.03
	add_child(alm)
	alm.add_to_group("temblor_tuerce")
	Geo.caja(alm, Vector3(0.34, 0.5, 0.008), Vector3.ZERO, Geo.mat(Color(0.75, 0.71, 0.6), 0.9))
	Geo.caja(alm, Vector3(0.3, 0.24, 0.01), Vector3(0, 0.11, 0.001), Geo.mat(Color(0.2, 0.36, 0.42), 0.7))
	Geo.texto(alm, "DICIEMBRE", 40, Vector3(0, -0.05, 0.008), Color(0.55, 0.08, 0.06))
	Geo.texto(alm, "1  2  3  4  5  6  7\n8  9 10 11 12 13 14\n15 16 17 18 19 20 21\n22 23 24 25 26 27 28", 20, Vector3(0, -0.15, 0.008), Color(0.12, 0.1, 0.1))


## Una imagen de datos/bar pegada en un plano (fotos, cartel).
func _lamina(padre: Node3D, tam: Vector2, archivo: String, pos: Vector3) -> void:
	var m := Geo.mat(Color(0.95, 0.93, 0.9), 0.35)
	m.albedo_texture = recurso("bar/%s.png" % archivo)
	var q := QuadMesh.new()
	q.size = tam
	Geo.malla(padre, q, m, pos)


func _heladera_usada(hel: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var oxido := Geo.mat(Color(0.33, 0.15, 0.06), 0.95)
	for k in 5:
		Geo.caja(hel, Vector3(rng.randf_range(0.03, 0.12), rng.randf_range(0.015, 0.05), 0.004), Vector3(rng.randf_range(-0.34, 0.34), rng.randf_range(0.01, 0.05), -0.3505), oxido)
	var imanes := [Color(0.8, 0.15, 0.1), Color(0.95, 0.8, 0.2), Color(0.15, 0.45, 0.25), Color(0.2, 0.35, 0.7)]
	for k in 8:
		Geo.caja(hel, Vector3(rng.randf_range(0.05, 0.1), rng.randf_range(0.04, 0.09), 0.008), Vector3(rng.randf_range(-0.32, 0.15), rng.randf_range(1.05, 1.42), -0.356),
			Geo.mat(imanes[k % 4], 0.6), Vector3(0, 0, rng.randf_range(-0.2, 0.2)))
	Geo.caja(hel, Vector3(0.24, 0.28, 0.004), Vector3(-0.12, 0.82, -0.354), Geo.mat(Color(0.85, 0.83, 0.74), 0.9), Vector3(0, 0, 0.05))
	Geo.texto(hel, "NO\nABRIR\n(gotea)", 34, Vector3(-0.12, 0.82, -0.36), Color(0.15, 0.15, 0.4), Vector3(0, PI, -0.05), 0.0016)
	var arriba := [Color(0.03, 0.02, 0.015), Color(0.08, 0.16, 0.06), Color(0.35, 0.18, 0.04), Color(0.08, 0.16, 0.06)]
	for k in 4:
		_botella(hel, Vector3(-0.28 + k * 0.13, 1.7, 0.05 * (k % 2)), arriba[k], "")


## Puerta de la calle, al lado de la vidriera. El vidrio lo dibuja bar_vivo.gd.
func _puerta(vid: Node3D) -> void:
	var verde := Geo.madera(Color(0.2, 0.27, 0.2), Color(0.09, 0.12, 0.09), 1, 0.5)
	for x in [1.8, 2.8]:
		Geo.caja(vid, Vector3(0.1, 2.3, 0.12), Vector3(x, 1.15, 0.07), verde)
	Geo.caja(vid, Vector3(1.1, 0.1, 0.12), Vector3(2.3, 2.27, 0.07), verde)
	Geo.caja(vid, Vector3(0.9, 2.2, 0.04), Vector3(2.3, 1.1, 0.075), verde)
	for x in [1.96, 2.64]:
		Geo.caja(vid, Vector3(0.05, 1.2, 0.05), Vector3(x, 1.5, 0.1), verde)
	for y in [0.92, 2.08]:
		Geo.caja(vid, Vector3(0.7, 0.05, 0.05), Vector3(2.3, y, 0.1), verde)
	Geo.caja(vid, Vector3(0.72, 0.5, 0.02), Vector3(2.3, 0.5, 0.1), Geo.madera(Color(0.26, 0.33, 0.25), Color(0.13, 0.17, 0.12), 1, 0.5))
	Geo.caja(vid, Vector3(0.8, 0.16, 0.012), Vector3(2.3, 0.1, 0.102), Geo.mat(Color(0.5, 0.38, 0.18), 0.4, 0.8))
	Geo.cilindro(vid, 0.014, 0.014, 0.4, Vector3(1.99, 1.05, 0.17), Geo.mat(Color(0.6, 0.45, 0.2), 0.3, 0.9))
	Geo.caja(vid, Vector3(0.3, 0.15, 0.01), Vector3(2.3, 1.75, 0.125), Geo.mat(Color(0.75, 0.7, 0.58), 0.8), Vector3(0, 0, 0.04))
	Geo.texto(vid, "CERRADO", 40, Vector3(2.3, 1.75, 0.132), Color(0.5, 0.06, 0.05), Vector3(0, 0, 0.04), 0.0014)
	Geo.cilindro(vid, 0.002, 0.002, 0.16, Vector3(2.3, 1.9, 0.125), m_metal)
	# Felpudo y paragüero
	Geo.caja(self, Vector3(0.55, 0.015, 0.85), Vector3(3.95, 0.01, 1.7), Geo.mat(Color(0.12, 0.09, 0.06), 1.0), Vector3(0, 0.07, 0))
	Geo.cilindro(self, 0.11, 0.09, 0.45, Vector3(4.25, 0.225, 2.45), Geo.mat(Color(0.3, 0.22, 0.12), 0.4, 0.7))
	for k in 2:
		var par := Node3D.new()
		par.position = Vector3(4.22 + k * 0.05, 0.1, 2.44 + k * 0.03)
		par.rotation = Vector3(0.1 - k * 0.2, 0, 0.1)
		add_child(par)
		Geo.cilindro(par, 0.012, 0.045, 0.55, Vector3(0, 0.42, 0), Geo.mat([Color(0.05, 0.05, 0.07), Color(0.4, 0.07, 0.08)][k], 0.7))
		Geo.toroide(par, 0.03, 0.045, Vector3(0.035, 0.76, 0), m_madera_osc, Vector3(PI / 2, 0, 0))


func _abrigo(perchero: Node3D, pos: Vector3, giro: float, color: Color, largo: float) -> void:
	var a := Node3D.new()
	a.position = pos
	a.rotation.y = giro
	perchero.add_child(a)
	var tela := Geo.mat(color, 0.95)
	tela.cull_mode = BaseMaterial3D.CULL_DISABLED
	Geo.malla(a, Geo.torneado(PackedVector2Array([Vector2(0, 0), Vector2(0.05, -0.01), Vector2(0.15, -0.09), Vector2(0.17, -0.2), Vector2(0.155, -0.45),
		Vector2(0.19, -0.85 * largo), Vector2(0.17, -0.85 * largo)]), 20), tela, Vector3.ZERO, Vector3.ZERO, Vector3(1.15, 1, 0.45))
	for lado in [-1, 1]:
		var manga := CapsuleMesh.new()
		manga.radius = 0.05
		manga.height = 0.66
		Geo.malla(a, manga, tela, Vector3(lado * 0.21, -0.4, 0.01), Vector3(0.05, 0, lado * 0.1))
		Geo.caja(a, Vector3(0.05, 0.28, 0.01), Vector3(lado * 0.045, -0.17, -0.075), Geo.mat(color.darkened(0.35), 0.9), Vector3(0, 0, lado * 0.28))


## Silla de bodegón (madera torneada). La usa también cada personaje.
static func silla(mat_madera: Material, asiento_alto: float = 0.46) -> Node3D:
	var s := Node3D.new()
	var dy := asiento_alto - 0.46
	Geo.cilindro(s, 0.22, 0.21, 0.035, Vector3(0, asiento_alto, 0), mat_madera, Vector3.ZERO, 24)
	var pata := Geo.torneado(PackedVector2Array([Vector2(0, 0), Vector2(0.016, 0), Vector2(0.02, 0.15),
		Vector2(0.016, 0.3), Vector2(0.022, 0.4), Vector2(0.018, asiento_alto - 0.02), Vector2(0, asiento_alto - 0.02)]), 10)
	for a in [0.785, 2.356, 3.927, 5.498]:
		Geo.malla(s, pata, mat_madera, Vector3(cos(a) * 0.16, 0, sin(a) * 0.16), Vector3(0, 0, 0))
	Geo.toroide(s, 0.14, 0.155, Vector3(0, 0.2 + dy * 0.5, 0), mat_madera)
	# Respaldo curvo (detrás = +Z)
	for x in [-0.15, 0.15]:
		Geo.cilindro(s, 0.014, 0.016, 0.5, Vector3(x, asiento_alto + 0.25, 0.17), mat_madera, Vector3(-0.1, 0, 0))
	for yy in [0.68, 0.88]:
		Geo.caja(s, Vector3(0.32, 0.07, 0.02), Vector3(0, yy + dy, 0.18 + (yy - 0.68) * 0.1), mat_madera, Vector3(-0.1, 0, 0))
	return s


# --- Luces y polvo -----------------------------------------------------------

func _luces() -> void:
	# Lámpara colgante sobre la mesa: pantalla esmaltada
	# Cuelga de un pivote en el techo (así se hamaca en el temblor)
	var pivote := Node3D.new()
	pivote.name = "LamparaPivote"
	pivote.position = Vector3(0, ALTO, 0)
	add_child(pivote)
	var lampara := Node3D.new()
	lampara.position = Vector3(0, 2.05 - ALTO, 0)
	pivote.add_child(lampara)
	Geo.cilindro(lampara, 0.006, 0.006, ALTO - 2.25, Vector3(0, (ALTO - 2.05) / 2.0 + 0.1, 0), Geo.mat(Color(0.05, 0.05, 0.05), 0.8))
	var esmalte := Geo.mat(Color(0.85, 0.8, 0.68), 0.25)
	esmalte.cull_mode = BaseMaterial3D.CULL_DISABLED
	Geo.malla(lampara, Geo.torneado(PackedVector2Array([Vector2(0.36, 0), Vector2(0.35, 0.012), Vector2(0.25, 0.1),
		Vector2(0.12, 0.17), Vector2(0.05, 0.2), Vector2(0.04, 0.26), Vector2(0, 0.26)]), 40), esmalte, Vector3.ZERO)
	Geo.toroide(lampara, 0.35, 0.37, Vector3(0, 0.004, 0), Geo.mat(Color(0.2, 0.18, 0.15), 0.4))
	Geo.esfera(lampara, 0.06, Vector3(0, 0.07, 0), Geo.emisivo(Color(1.0, 0.82, 0.55), 6.0))
	var luz := SpotLight3D.new()
	luz.position = Vector3(0, 0.08, 0)
	luz.rotation.x = -PI / 2
	luz.name = "LuzMesa"
	luz.light_color = Color(1.0, 0.8, 0.56)
	luz.light_energy = 2.3
	luz.spot_range = 5.0
	luz.spot_angle = 58.0
	luz.spot_attenuation = 0.9
	luz.shadow_enabled = true
	luz.light_volumetric_fog_energy = 1.5
	lampara.add_child(luz)
	var halo := OmniLight3D.new()
	halo.position = Vector3(0, 0.15, 0)
	halo.light_color = Color(1.0, 0.75, 0.5)
	halo.light_energy = 0.62
	halo.omni_range = 4.5
	halo.light_volumetric_fog_energy = 0.2
	lampara.add_child(halo)

	# Lámparas chicas sobre el mostrador
	for x in [-2.2, -0.2]:
		var p := Node3D.new()
		p.position = Vector3(x, 2.4, -LARGO / 2 + 1.25)
		add_child(p)
		Geo.cilindro(p, 0.004, 0.004, 0.8, Vector3(0, 0.45, 0), Geo.mat(Color.BLACK))
		var vid := Geo.mat(Color(0.55, 0.25, 0.08), 0.3)
		vid.cull_mode = BaseMaterial3D.CULL_DISABLED
		Geo.malla(p, Geo.torneado(PackedVector2Array([Vector2(0.14, 0), Vector2(0.1, 0.1), Vector2(0.03, 0.15), Vector2(0, 0.15)]), 24), vid, Vector3.ZERO)
		var l := OmniLight3D.new()
		l.position = Vector3(0, -0.05, 0)
		l.light_color = Color(1.0, 0.78, 0.55)
		l.light_energy = 1.1
		l.omni_range = 2.8
		p.add_child(l)

	# Ventilador de techo
	_ventilador = Node3D.new()
	_ventilador.position = Vector3(1.8, ALTO - 0.45, -1.5)
	add_child(_ventilador)
	Geo.cilindro(self, 0.012, 0.012, 0.3, _ventilador.position + Vector3(0, 0.2, 0), m_metal)
	Geo.cilindro(_ventilador, 0.09, 0.07, 0.1, Vector3.ZERO, Geo.mat(Color(0.3, 0.25, 0.2), 0.4, 0.6))
	for i in 4:
		var aspa := Geo.caja(_ventilador, Vector3(0.55, 0.01, 0.12), Vector3.ZERO, m_madera_clara)
		aspa.rotation.y = float(i) * PI / 2
		aspa.position = Vector3(cos(-aspa.rotation.y), 0, sin(-aspa.rotation.y)) * 0.33
		aspa.rotate_object_local(Vector3.RIGHT, 0.15)


# --- Más detalle: apliques en las paredes, toneles, banderines, planta y la radio ---

func _detalles() -> void:
	# Apliques de pared: luz cálida y baja para que el fondo no quede negro
	var apliques := [
		[Vector3(-ANCHO / 2 + 0.06, 2.3, -1.0), PI / 2], [Vector3(-ANCHO / 2 + 0.06, 2.3, 1.3), PI / 2],
		[Vector3(ANCHO / 2 - 0.06, 2.3, -2.9), -PI / 2],
		[Vector3(-1.2, 2.3, LARGO / 2 - 0.06), PI], [Vector3(0.9, 2.3, LARGO / 2 - 0.06), PI]]
	for a in apliques:
		var ap := Node3D.new()
		ap.position = a[0]
		ap.rotation.y = a[1]
		add_child(ap)
		Geo.caja(ap, Vector3(0.1, 0.16, 0.03), Vector3(0, 0, 0.015), Geo.mat(Color(0.45, 0.32, 0.15), 0.35, 0.8))
		Geo.cilindro(ap, 0.008, 0.008, 0.14, Vector3(0, 0.02, 0.08), Geo.mat(Color(0.45, 0.32, 0.15), 0.35, 0.8), Vector3(PI / 2, 0, 0))
		var tulipa := Geo.mat(Color(1.0, 0.85, 0.6), 0.3)
		tulipa.emission_enabled = true
		tulipa.emission = Color(1.0, 0.7, 0.4)
		tulipa.emission_energy_multiplier = 1.6
		Geo.malla(ap, Geo.torneado(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.07, 0.02), Vector2(0.09, 0.1), Vector2(0.08, 0.12), Vector2(0, 0.12)]), 16), tulipa, Vector3(0, 0.03, 0.15))
		var l := OmniLight3D.new()
		l.position = Vector3(0, 0.1, 0.25)
		l.light_color = Color(1.0, 0.7, 0.42)
		l.light_energy = 0.55
		l.omni_range = 3.2
		l.omni_attenuation = 1.4
		l.light_volumetric_fog_energy = 0.3
		ap.add_child(l)

	# Toneles en el rincón de atrás a la izquierda
	var duela := Geo.madera(Color(0.36, 0.2, 0.09), Color(0.18, 0.09, 0.03), 1, 0.4)
	var fleje := Geo.mat(Color(0.2, 0.2, 0.2), 0.5, 0.7)
	for t in [[Vector3(-4.0, 0, -3.55), 1.0], [Vector3(-3.35, 0, -3.6), 1.0], [Vector3(-3.7, 0.8, -3.6), 0.75]]:
		var ton := Node3D.new()
		ton.position = t[0]
		ton.scale = Vector3.ONE * t[1]
		add_child(ton)
		Geo.malla(ton, Geo.torneado(PackedVector2Array([Vector2(0, 0), Vector2(0.27, 0), Vector2(0.32, 0.2), Vector2(0.34, 0.4),
			Vector2(0.32, 0.6), Vector2(0.27, 0.8), Vector2(0, 0.8)]), 24), duela, Vector3.ZERO)
		for yy in [0.08, 0.28, 0.52, 0.72]:
			var r := 0.3 if yy in [0.08, 0.72] else 0.345
			Geo.cilindro(ton, r, r, 0.025, Vector3(0, yy, 0), fleje, Vector3.ZERO, 24)
		Geo.cilindro(ton, 0.015, 0.015, 0.06, Vector3(0, 0.3, 0.33), m_metal, Vector3(PI / 2, 0, 0))

	# Banderines celestes y blancos colgando arriba del mostrador
	var n := 18
	var desde := Vector3(-3.3, ALTO - 0.2, -LARGO / 2 + 0.5)
	var hasta := Vector3(1.4, ALTO - 0.2, -LARGO / 2 + 0.5)
	var hilo := Geo.mat(Color(0.9, 0.9, 0.85), 0.8)
	for i in n:
		var f := (float(i) + 0.5) / float(n)
		var pos := desde.lerp(hasta, f) + Vector3(0, -0.28 * sin(f * PI), 0)
		var tri := PrismMesh.new()
		tri.size = Vector3(0.16, 0.2, 0.004)
		var col := Color(0.45, 0.72, 0.95) if i % 2 == 0 else Color(0.95, 0.94, 0.9)
		var b := Geo.malla(self, tri, Geo.mat(col, 0.85), pos + Vector3(0, -0.1, 0), Vector3(PI, 0, randf_range(-0.08, 0.08)))
		b.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
		if i < n - 1:
			var f2 := (float(i) + 1.5) / float(n)
			var pos2 := desde.lerp(hasta, f2) + Vector3(0, -0.28 * sin(f2 * PI), 0)
			var tramo := Geo.cilindro(self, 0.003, 0.003, pos.distance_to(pos2), (pos + pos2) / 2.0, hilo)
			tramo.look_at_from_position((pos + pos2) / 2.0, pos2, Vector3.UP)
			tramo.rotate_object_local(Vector3.RIGHT, PI / 2)

	# Planta (potus) en el rincón de atrás a la derecha
	var planta := Node3D.new()
	planta.position = Vector3(ANCHO / 2 - 0.4, 0, -LARGO / 2 + 0.4)
	add_child(planta)
	Geo.malla(planta, Geo.torneado(PackedVector2Array([Vector2(0, 0), Vector2(0.15, 0), Vector2(0.2, 0.35), Vector2(0.22, 0.36), Vector2(0, 0.36)]), 20),
		Geo.mat(Color(0.6, 0.3, 0.18), 0.8), Vector3.ZERO)
	var hoja := Geo.mat(Color(0.18, 0.4, 0.12), 0.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 22:
		var ang := rng.randf() * TAU
		var alto := rng.randf_range(0.4, 1.1)
		var afuera := rng.randf_range(0.05, 0.32)
		Geo.esfera(planta, 0.07, Vector3(cos(ang) * afuera, alto, sin(ang) * afuera), hoja, Vector3(1.0, 0.25, 1.6))

	# Pared de adelante: cartel fileteado y una camiseta enmarcada
	var cartel := Node3D.new()
	cartel.position = Vector3(-0.2, 1.82, LARGO / 2 - 0.04)
	cartel.rotation.y = PI
	add_child(cartel)
	Geo.caja(cartel, Vector3(1.95, 0.76, 0.03), Vector3.ZERO, Geo.madera(Color(0.3, 0.18, 0.08), Color(0.15, 0.08, 0.03)))
	_lamina(cartel, Vector2(1.88, 0.71), "filete", Vector3(0, 0, 0.018))
	var camiseta := Node3D.new()
	camiseta.position = Vector3(-2.6, 1.7, LARGO / 2 - 0.04)
	camiseta.rotation.y = PI
	add_child(camiseta)
	Geo.caja(camiseta, Vector3(0.7, 0.8, 0.04), Vector3.ZERO, Geo.madera(Color(0.35, 0.22, 0.1), Color(0.2, 0.1, 0.04)))
	Geo.caja(camiseta, Vector3(0.62, 0.72, 0.01), Vector3(0, 0, 0.02), Geo.mat(Color(0.85, 0.82, 0.75), 0.8))
	var tela := Geo.mat(Color(0.5, 0.75, 0.95), 0.8)
	Geo.caja(camiseta, Vector3(0.3, 0.42, 0.01), Vector3(0, -0.04, 0.03), tela)
	for lado in [-1, 1]:
		Geo.caja(camiseta, Vector3(0.14, 0.12, 0.01), Vector3(lado * 0.2, 0.1, 0.03), tela, Vector3(0, 0, lado * 0.5))
	for xx in [-0.1, 0.0, 0.1]:
		Geo.caja(camiseta, Vector3(0.045, 0.42, 0.011), Vector3(xx, -0.04, 0.031), Geo.mat(Color(0.95, 0.95, 0.92), 0.8))
	Geo.texto(camiseta, "10", 60, Vector3(0, -0.05, 0.037), Color(0.1, 0.1, 0.15))

	# Radio vieja sobre el mostrador (de acá sale la música)
	var radio := Node3D.new()
	radio.name = "Radio"
	radio.position = Vector3(-2.75, 1.04, -LARGO / 2 + 1.2)
	radio.rotation.y = 0.35
	add_child(radio)
	Geo.caja(radio, Vector3(0.34, 0.22, 0.16), Vector3(0, 0.11, 0), Geo.madera(Color(0.45, 0.25, 0.1), Color(0.25, 0.12, 0.04), 0, 0.6))
	Geo.caja(radio, Vector3(0.16, 0.14, 0.01), Vector3(-0.07, 0.11, 0.08), Geo.mat(Color(0.75, 0.68, 0.5), 0.9))
	var dial := Geo.mat(Color(1.0, 0.8, 0.45), 0.4)
	dial.emission_enabled = true
	dial.emission = Color(1.0, 0.6, 0.25)
	dial.emission_energy_multiplier = 0.8
	Geo.caja(radio, Vector3(0.1, 0.04, 0.01), Vector3(0.1, 0.15, 0.08), dial)
	for k in 2:
		Geo.cilindro(radio, 0.02, 0.02, 0.02, Vector3(0.07 + k * 0.06, 0.07, 0.085), Geo.mat(Color(0.15, 0.1, 0.05), 0.5), Vector3(PI / 2, 0, 0))
	_audio(radio)


## Música (tango propio, generado por datos/audio/generar_audio.py: sin derechos de nadie) que sale
## de la radio, y el murmullo del bodegón de fondo. Cada uno con su volumen en Opciones.
func _audio(radio: Node3D) -> void:
	var tango: AudioStream = recurso("audio/tango.ogg")
	if tango:
		if "loop" in tango:
			tango.loop = true
		var musica := AudioStreamPlayer3D.new()
		musica.name = "Musica"
		musica.stream = tango
		musica.bus = "Musica"
		musica.unit_size = 4.0
		musica.volume_db = -9.0
		musica.max_db = 0.0
		musica.position = Vector3(0, 0.12, 0)
		radio.add_child(musica)
		musica.play()
	var murmullo: AudioStream = recurso("audio/ambiente.ogg")
	if murmullo:
		if "loop" in murmullo:
			murmullo.loop = true
		var amb := AudioStreamPlayer.new()
		amb.name = "Ambiente"
		amb.stream = murmullo
		amb.bus = "Ambiente"
		amb.volume_db = -16.0
		add_child(amb)
		amb.play()


func _polvo() -> void:
	var p := GPUParticles3D.new()
	p.amount = 120
	p.lifetime = 10.0
	p.preprocess = 10.0
	p.position = Vector3(0, 1.4, 0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.3, 0.6, 1.3)
	pm.gravity = Vector3(0, -0.003, 0)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.005
	pm.initial_velocity_max = 0.02
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.3
	pm.turbulence_noise_speed_random = 0.2
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.0025, 0.0025)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.85, 0.6, 0.25)
	quad.material = mat
	p.draw_pass_1 = quad
	p.visibility_aabb = AABB(Vector3(-2, -1.5, -2), Vector3(4, 3, 4))
	add_child(p)
