class_name BarVivo
extends Node3D
## Lo que hace que el bodegón esté vivo sin poner gente: la calle con lluvia y el colectivo que pasa,
## la cocina prendida atrás del pasaplatos, la guirnalda, el humo bajo la lámpara, los sonidos
## y el ánimo del lugar (las luces acompañan la partida: tensión, muerte, ganador).
## Cuelga de Bodegon y es puro decorado: cada PC lo anima por su cuenta. Lo único compartido es si llueve.

const SH_CALLE := preload("res://shaders/calle.gdshader")
const SH_NEON := preload("res://shaders/neon.gdshader")
const SH_COCINA := preload("res://shaders/cocina.gdshader")
const SH_HUMO := preload("res://shaders/humo.gdshader")
const SH_HAZ := preload("res://shaders/haz.gdshader")

const COLECTIVO_SEG := 4.8       ## lo que tarda en cruzar la vidriera
const COLECTIVO_CADA := Vector2(25.0, 55.0)
const PARTIDO_CADA := Vector2(35.0, 80.0)

## Cuánto queda de cada cosa según el ánimo: luz de la mesa, resto de las luces, luz ambiente, rojo, guirnalda.
const ANIMOS := {
	"normal": [1.0, 1.0, 1.0, 0.0, 1.0],
	"tension": [0.9, 0.12, 0.3, 0.0, 0.05],
	"muerte": [0.74, 0.2, 0.45, 1.0, 0.0],
	"gana": [1.1, 1.5, 1.35, 0.0, 2.6],
}
const ROJO := Color(1.0, 0.25, 0.18)
const BRILLO_FOCO := 1.15

static var _imagenes := {}

var bodegon: Bodegon
var animo := "normal"
var _animo_resta := 0.0          ## segundos hasta volver a "normal" (0 = queda hasta que lo cambien)
var _k: Array = [1.0, 1.0, 1.0, 0.0, 1.0]
var _luces: Array = []           ## [luz, energía de base]
var _env: Environment
var _ambiente_base := 0.0
var _luz_mesa: SpotLight3D
var _color_mesa: Color
var _lampara: Node3D
var _hamaca := -1.0              ## segundos desde que la explosión movió la lámpara (-1 = quieta)
var _t := 0.0
var _con_t: Array = []           ## materiales que usan el reloj "t"
var _vidrios: Array = []         ## materiales de la calle (vidriera y puerta)
var _focos: Array = []           ## [material, desfase] de la guirnalda
var _solo_media: Array = []      ## humo: no se dibuja en calidad baja
var _neon: ShaderMaterial
var _faros: SpotLight3D
var _marcos: Texture2D            ## sombra de los marcos de la vidriera, que proyectan los focos de la calle
var _farola: SpotLight3D
var _luz_cocina: OmniLight3D
var _colectivo := -8.0           ## negativo = segundos que faltan; positivo = cruzando
var _colectivo_sono := false
var _partido := 20.0
var _s_lluvia: AudioStreamPlayer3D
var _s_colectivo: AudioStreamPlayer3D
var _s_partido: AudioStreamPlayer3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 21
	_calle()
	_rincon()
	_guirnalda()
	_humo_lampara()
	_sonidos()
	_registrar_luces()
	aplicar_calidad(Ajustes.calidad)
	Geo.juntar(bodegon, _no_juntar)
	Geo.juntar(bodegon.find_child("Comida", true, false), func(_n): return false)
	_rng.randomize()
	_colectivo = -_rng.randf_range(8.0, 20.0)


## Lo que se mueve, se cae, se esconde o se retoca tiene que seguir siendo una pieza aparte.
func _no_juntar(n: Node) -> bool:
	return n == bodegon._ventilador or n.name in ["LamparaPivote", "MesaCentral", "Metegol", "Radio"] \
		or n.is_in_group("temblor_cae") or n.is_in_group("temblor_tuerce")


# --- API ----------------------------------------------------------------------

## "normal", "tension", "muerte" o "gana". Con segundos, después vuelve solo a "normal".
func set_animo(cual: String, segundos: float = 0.0) -> void:
	if not ANIMOS.has(cual):
		return
	animo = cual
	_animo_resta = segundos
	if cual == "muerte":
		_hamaca = 0.0
	elif cual == "gana" and _s_partido and not _s_partido.playing:
		_s_partido.play()


func set_lluvia(si: bool) -> void:
	for m in _vidrios:
		m.set_shader_parameter("lluvia", 1.0 if si else 0.0)
	if bodegon.m_piso:
		bodegon.m_piso.set_shader_parameter("mojado", 1.0 if si else 0.0)
	if _s_lluvia and _s_lluvia.playing != si:
		_s_lluvia.playing = si


## Calidad gráfica (0 baja, 1 media, 2 alta): la sombra de la calle y el humo son lo que más pesa.
func aplicar_calidad(calidad: int) -> void:
	# Godot no dibuja una luz con dibujo proyectado si no tiene sombra: sin sombra va sin los marcos.
	for l in [_farola, _faros]:
		l.shadow_enabled = calidad == 2
		l.light_projector = _marcos if calidad == 2 else null
	for n in _solo_media:
		n.visible = calidad >= 1


# --- Cada cuadro ----------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	for m in _con_t:
		m.set_shader_parameter("t", _t)
	_mover_colectivo(delta)
	_partido -= delta
	if _partido <= 0.0:
		_partido = _rng.randf_range(PARTIDO_CADA.x, PARTIDO_CADA.y)
		if animo == "normal" and not _s_partido.playing:
			_s_partido.play()
	if _animo_resta > 0.0:
		_animo_resta -= delta
		if _animo_resta <= 0.0:
			animo = "normal"
	_aplicar_luces(delta)
	_mover_lampara(delta)


func _aplicar_luces(delta: float) -> void:
	var meta: Array = ANIMOS[animo]
	var vel := 1.0 - exp(-delta * (9.0 if animo == "muerte" else 3.5))
	for i in _k.size():
		_k[i] = lerpf(_k[i], meta[i], vel)
	var apagon := Bodegon.atenuar
	for par in _luces:
		var l: Light3D = par[0]
		var e: float = par[1] * (_k[0] if l == _luz_mesa else _k[1]) * apagon
		if l == bodegon._luz_tele:
			e *= 0.7 + 0.3 * sin(_t * 7.0) * sin(_t * 2.3) + randf() * 0.1
		elif l == bodegon._luz_neon:
			var falla := fmod(_t, 9.0) < 0.25 and fmod(_t * 20.0, 2.0) <= 1.0
			e *= 0.2 if falla else 1.0
			_neon.set_shader_parameter("energia", (0.25 if falla else 1.0) * lerpf(0.35, 1.0, minf(_k[1], 1.0)) * apagon)
		elif l == _luz_cocina:
			e *= 1.0 + 0.16 * sin(_t * 1.3)
		elif l == _faros:
			e *= sin(clampf(_colectivo / COLECTIVO_SEG, 0.0, 1.0) * PI)
		l.light_energy = e
	_luz_mesa.light_color = _color_mesa.lerp(ROJO, _k[3])
	_env.ambient_light_energy = _ambiente_base * _k[2] * apagon
	var titila := animo == "gana"
	for f in _focos:
		var b: float = _k[4]
		if titila and int(_t * 4.0 + f[1]) % 2 == 1:
			b *= 0.12
		(f[0] as StandardMaterial3D).emission_energy_multiplier = BRILLO_FOCO * b * apagon
	for m in _vidrios:
		m.set_shader_parameter("patrulla", bodegon.destello)


## La onda de la explosión hamaca la lámpara unos segundos (si no la está moviendo el temblor).
func _mover_lampara(delta: float) -> void:
	if _hamaca < 0.0:
		return
	_hamaca += delta
	if bodegon.temblando():
		_hamaca = -1.0
		return
	var a := 0.24 * exp(-_hamaca * 0.75) * sin(_hamaca * 5.2)
	if _hamaca > 7.0:
		_hamaca = -1.0
		a = 0.0
	_lampara.rotation = Vector3(a * 0.5, 0, a)


func _mover_colectivo(delta: float) -> void:
	_colectivo += delta
	if _colectivo > -0.7 and not _colectivo_sono:
		_colectivo_sono = true
		_s_colectivo.play()
	if _colectivo >= COLECTIVO_SEG:
		_colectivo = -_rng.randf_range(COLECTIVO_CADA.x, COLECTIVO_CADA.y)
		_colectivo_sono = false
	_faros.visible = _colectivo > 0.0   # apagados no gastan sombra
	var paso := _colectivo / COLECTIVO_SEG
	for m in _vidrios:
		m.set_shader_parameter("paso", paso if paso > 0.0 else -1.0)
	if paso > 0.0:
		_faros.look_at_from_position(_faros.position, Vector3(-4.0, 1.7, lerpf(6.5, -6.5, paso)))


func _registrar_luces() -> void:
	_env = (bodegon.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment).environment
	_ambiente_base = _env.ambient_light_energy
	_lampara = bodegon.get_node("LamparaPivote")
	_luz_mesa = _lampara.find_child("LuzMesa", true, false)
	_color_mesa = _luz_mesa.light_color
	for l in bodegon.find_children("*", "Light3D", true, false):
		l.add_to_group("luz_bar")
		if l != bodegon._luz_roja and l != bodegon._luz_azul:   # el patrullero lo maneja Bodegon
			_luces.append([l, l.light_energy])


# --- La calle -------------------------------------------------------------------

func _calle() -> void:
	var vid := bodegon.ventana
	_vidrio(vid, Vector2(2.6, 1.6), Vector2.ZERO, Vector3(0, 1.95, 0.022))
	_vidrio(vid, Vector2(0.62, 1.1), Vector2(2.0, -0.1), Vector3(2.3, 1.5, 0.1))
	# Neón con el nombre del bar
	_neon = Geo.shader(SH_NEON, {"dibujo": _con_mipmaps("bar/neon.png")})
	var cartel := QuadMesh.new()
	cartel.size = Vector2(2.35, 0.94)
	_sin_sombra(Geo.malla(vid, cartel, _neon, Vector3(0, 2.33, 0.13)))
	# Visillo a media altura
	Geo.cilindro(vid, 0.012, 0.012, 2.6, Vector3(0, 1.565, 0.13), Geo.mat(Color(0.55, 0.42, 0.2), 0.3, 0.9), Vector3(0, 0, PI / 2))
	var tela := Geo.mat(Color(0.62, 0.58, 0.5, 0.86), 1.0)
	tela.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tela.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sin_sombra(Geo.malla(vid, _malla_visillo(2.54, 0.36), tela, Vector3(0, 1.375, 0.125)))
	# Luz de la calle que entra con el dibujo de los marcos, y faros del colectivo
	_marcos = _dibujo_marcos()
	_farola = _foco_calle(Color(0.5, 0.72, 1.0), 2.1, 42.0, Vector3(0.6, 0.2, -0.2), 2.75)
	_farola.spot_range = 9.5
	_farola.spot_attenuation = 0.6
	_farola.light_volumetric_fog_energy = 1.2
	_faros = _foco_calle(Color(1.0, 0.95, 0.82), 7.0, 34.0, Vector3(-4, 1.7, 0), 1.9)
	_faros.spot_range = 10.0
	_faros.spot_attenuation = 0.5


func _vidrio(padre: Node3D, tam: Vector2, corre: Vector2, pos: Vector3) -> void:
	var m := Geo.shader(SH_CALLE, {"tam": tam, "corre": corre,
		"img_bus": _con_mipmaps("bar/colectivo.png"), "img_calle": _con_mipmaps("bar/calle.png")})
	_con_t.append(m)
	_vidrios.append(m)
	var q := QuadMesh.new()
	q.size = tam
	_sin_sombra(Geo.malla(padre, q, m, pos))


## Las imágenes de datos/bar se importan sin mipmaps y de lejos titilan: se los agrega una sola vez.
static func _con_mipmaps(nombre: String) -> Texture2D:
	if not _imagenes.has(nombre):
		var im: Image = (Bodegon.recurso(nombre) as Texture2D).get_image()
		if im.is_compressed():
			im.decompress()
		im.generate_mipmaps()
		_imagenes[nombre] = ImageTexture.create_from_image(im)
	return _imagenes[nombre]


func _foco_calle(color: Color, energia: float, angulo: float, hacia: Vector3, alto: float) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = color
	l.light_energy = energia
	l.spot_angle = angulo
	bodegon.add_child(l)
	l.look_at_from_position(Vector3(Bodegon.ANCHO / 2 - 0.12, alto, -0.6), hacia)
	return l


## Tela con pliegues (una sola malla).
func _malla_visillo(ancho: float, alto: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 180
	for i in n:
		var pts: Array = []
		for k in 2:
			var f := float(i + k) / float(n)
			var fase := f * TAU * 40.0
			pts.append([Vector3((f - 0.5) * ancho, 0, sin(fase) * 0.016), Vector3(-cos(fase) * 0.85, 0, 1.0).normalized()])
		var arriba := Vector3(0, alto / 2, 0)
		for v in [[0, 1], [1, 1], [1, -1], [0, 1], [1, -1], [0, -1]]:
			st.set_normal(pts[v[0]][1])
			st.add_vertex(pts[v[0]][0] + arriba * float(v[1]))
	return st.commit()


## La sombra de los marcos de la vidriera, para proyectar con los focos de la calle.
func _dibujo_marcos() -> ImageTexture:
	var n := 128
	var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / float(n)
			var v := (y + 0.5) / float(n)
			var k := 0.0
			if u > 0.14 and u < 0.86:
				var hoja := fmod((u - 0.14) / 0.24, 1.0)
				k = smoothstep(0.0, 0.06, hoja) * smoothstep(1.0, 0.94, hoja)
				k *= smoothstep(0.26, 0.3, v) * smoothstep(0.75, 0.71, v) * (1.0 - 0.9 * smoothstep(0.014, 0.004, absf(v - 0.5)))
			im.set_pixel(x, y, Color(k, k, k))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


# --- El rincón: metegol, cajones y pasaplatos ------------------------------------

func _rincon() -> void:
	_metegol(Vector3(-3.05, 0, 2.35), 0.32)
	_cajon(Vector3(-2.35, 0, 3.66), 0.05, Color(0.62, 0.42, 0.06), false)
	_cajon(Vector3(-2.33, 0.3, 3.68), -0.08, Color(0.5, 0.08, 0.06), true)
	_cajon(Vector3(-1.82, 0, 3.7), -0.12, Color(0.12, 0.25, 0.45), true)
	_pasaplatos(Vector3(-Bodegon.ANCHO / 2 + 0.055, 1.6, 2.72))
	# Servilletas hechas un bollo en el piso
	var papel := Geo.mat(Color(0.62, 0.59, 0.52), 1.0)
	for k in 26:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(1.75, 3.1)
		Geo.esfera(bodegon, _rng.randf_range(0.014, 0.03), Vector3(cos(a) * r, 0.012, sin(a) * r), papel, Vector3(1.2, 0.6, 0.9))


func _metegol(pos: Vector3, giro: float) -> void:
	var m := Node3D.new()
	m.name = "Metegol"
	m.position = pos
	m.rotation.y = giro
	bodegon.add_child(m)
	var madera := Geo.madera(Color(0.4, 0.12, 0.07), Color(0.2, 0.05, 0.03), 0, 0.4)
	Geo.caja(m, Vector3(1.3, 0.05, 0.74), Vector3(0, 0.66, 0), madera)
	for z in [-0.36, 0.36]:
		Geo.caja(m, Vector3(1.36, 0.27, 0.035), Vector3(0, 0.8, z), madera)
	for x in [-0.66, 0.66]:
		Geo.caja(m, Vector3(0.035, 0.27, 0.72), Vector3(x, 0.8, 0), madera)
		Geo.caja(m, Vector3(0.01, 0.1, 0.22), Vector3(x * 0.965, 0.77, 0), Geo.mat(Color(0.02, 0.02, 0.02), 1.0))   # arco
		for z in [-0.3, 0.3]:
			Geo.cilindro(m, 0.04, 0.028, 0.66, Vector3(x * 0.92, 0.33, z), bodegon.m_madera_osc)
	Geo.caja(m, Vector3(1.28, 0.01, 0.68), Vector3(0, 0.695, 0), Geo.mat(Color(0.12, 0.3, 0.14), 0.85))
	Geo.caja(m, Vector3(0.012, 0.012, 0.68), Vector3(0, 0.697, 0), Geo.mat(Color(0.7, 0.7, 0.62), 0.9))
	var jugadores := [1, 2, 3, 5, 5, 3, 2, 1]
	for i in 8:
		var x := -0.56 + i * 0.16
		var azul: bool = i in [0, 1, 3, 5]
		Geo.cilindro(m, 0.008, 0.008, 1.15, Vector3(x, 0.86, (-0.1 if azul else 0.1) + _rng.randf_range(-0.05, 0.05)), bodegon.m_metal, Vector3(PI / 2, 0, 0))
		Geo.cilindro(m, 0.018, 0.018, 0.11, Vector3(x, 0.86, -0.7 if azul else 0.7), Geo.mat(Color(0.05, 0.05, 0.05), 0.6), Vector3(PI / 2, 0, 0))
		var n: int = jugadores[i]
		var g := _rng.randf_range(-0.5, 0.5)
		for k in n:
			var j := Node3D.new()
			j.position = Vector3(x, 0.86, (k - (n - 1) / 2.0) * (0.62 / maxf(n, 1.6)))
			j.rotation.z = g
			m.add_child(j)
			Geo.caja(j, Vector3(0.022, 0.09, 0.04), Vector3(0, -0.035, 0), Geo.mat(Color(0.15, 0.3, 0.6) if azul else Color(0.7, 0.12, 0.1), 0.5))
			Geo.esfera(j, 0.019, Vector3(0, 0.03, 0), Geo.mat(Color(0.75, 0.55, 0.4), 0.5))
	var vaso := Catalogo.objeto_mesa("vaso_vino")
	vaso.position = Vector3(0.6, 0.935, 0.3)
	m.add_child(vaso)
	Geo.juntar(m, func(_n): return false)


func _cajon(pos: Vector3, giro: float, color: Color, con_botellas: bool) -> void:
	var c := Node3D.new()
	c.position = pos
	c.rotation.y = giro
	bodegon.add_child(c)
	var plastico := Geo.mat(color, 0.55)
	for y in [0.035, 0.14, 0.255]:
		for z in [-0.16, 0.16]:
			Geo.caja(c, Vector3(0.46, 0.06, 0.02), Vector3(0, y, z), plastico)
		for x in [-0.22, 0.22]:
			Geo.caja(c, Vector3(0.02, 0.06, 0.32), Vector3(x, y, 0), plastico)
	for x in [-0.22, 0.22]:
		for z in [-0.16, 0.16]:
			Geo.caja(c, Vector3(0.03, 0.28, 0.03), Vector3(x, 0.14, z), plastico)
	if not con_botellas:
		return
	# Adentro del cajón casi no se ven: vidrio opaco, así se juntan con el resto
	var vidrio := Geo.mat(Color(0.13, 0.055, 0.015), 0.1)
	var tapa := Geo.mat(Color(0.6, 0.15, 0.08), 0.5)
	var perfil := Geo.torneado(PackedVector2Array([Vector2(0, 0), Vector2(0.036, 0), Vector2(0.036, 0.19), Vector2(0.032, 0.22),
		Vector2(0.015, 0.26), Vector2(0.014, 0.29), Vector2(0, 0.29)]), 10)
	for i in 8:
		var p := Vector3(-0.16 + (i % 4) * 0.107, 0.02, -0.075 + floorf(i / 4.0) * 0.15)
		Geo.malla(c, perfil, vidrio, p)
		Geo.cilindro(c, 0.017, 0.017, 0.02, p + Vector3(0, 0.295, 0), tapa, Vector3.ZERO, 10)


func _pasaplatos(pos: Vector3) -> void:
	var p := Node3D.new()
	p.position = pos
	p.rotation.y = PI / 2
	bodegon.add_child(p)
	var cocina := Geo.shader(SH_COCINA)
	_con_t.append(cocina)
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 0.72)
	_sin_sombra(Geo.malla(p, q, cocina, Vector3(0, 0, 0.005)))
	var marco := Geo.madera(Color(0.24, 0.3, 0.23), Color(0.11, 0.14, 0.1), 0, 0.5)
	for y in [-0.4, 0.4]:
		Geo.caja(p, Vector3(1.28, 0.08, 0.09), Vector3(0, y, 0.04), marco)
	for x in [-0.59, 0.59]:
		Geo.caja(p, Vector3(0.08, 0.8, 0.09), Vector3(x, 0, 0.04), marco)
	Geo.caja(p, Vector3(1.3, 0.035, 0.3), Vector3(0, -0.36, 0.17), Geo.mat(Color(0.5, 0.5, 0.48), 0.3, 0.7))
	for k in 2:   # dos milanesas listas para salir
		var plato := Vector3(-0.3 + k * 0.33, -0.34, 0.18)
		var fuente := Catalogo.objeto_mesa("milanesa")
		fuente.position = plato
		fuente.rotation.y = k * 1.3
		fuente.scale = Vector3.ONE * 0.75
		p.add_child(fuente)
		_vapor(p, plato + Vector3(0, 0.34, 0.02), Vector2(0.42, 0.75), 0.38)
	Geo.esfera(p, 0.035, Vector3(0.42, -0.335, 0.2), Geo.mat(Color(0.65, 0.5, 0.2), 0.25, 0.9), Vector3(1, 0.8, 1))   # timbre
	for k in 5:   # comandas colgadas
		Geo.caja(p, Vector3(0.07, 0.12, 0.002), Vector3(-0.4 + k * 0.15, 0.31, 0.09), Geo.mat(Color(0.8, 0.77, 0.66), 0.9), Vector3(0.1, 0, _rng.randf_range(-0.12, 0.12)))
	_luz_cocina = OmniLight3D.new()
	_luz_cocina.position = Vector3(0, 0.05, 0.4)
	_luz_cocina.light_color = Color(0.86, 1.0, 0.84)
	_luz_cocina.light_energy = 0.75
	_luz_cocina.omni_range = 2.8
	p.add_child(_luz_cocina)


# --- Humo y guirnalda ---------------------------------------------------------------

func _vapor(padre: Node3D, pos: Vector3, tam: Vector2, fuerza: float) -> void:
	var m := Geo.shader(SH_HUMO, {"fuerza": fuerza})
	_con_t.append(m)
	var q := QuadMesh.new()
	q.size = tam
	var mi := Geo.malla(padre, q, m, pos)
	_sin_sombra(mi)
	_solo_media.append(mi)


## Haz de la lámpara: un cono con ruido que gira, sin partículas. Se borra si la cámara está cerca.
func _humo_lampara() -> void:
	var c := CylinderMesh.new()
	c.top_radius = 0.34
	c.bottom_radius = 1.25
	c.height = 1.2
	c.radial_segments = 48
	c.cap_top = false
	c.cap_bottom = false
	var m := Geo.shader(SH_HAZ)
	_con_t.append(m)
	var mi := Geo.malla(bodegon.get_node("LamparaPivote"), c, m, Vector3(0, 2.04 - Bodegon.ALTO - 0.6, 0))
	_sin_sombra(mi)
	_solo_media.append(mi)


func _guirnalda() -> void:
	var cable := Geo.mat(Color(0.02, 0.02, 0.02), 0.8)
	var calido := Color(1.0, 0.72, 0.36)
	var colores := [calido, calido, calido, Color(1.0, 0.3, 0.18), Color(0.4, 0.85, 0.5), Color(0.45, 0.65, 1.0)]
	# Un material por color y por tiempo (así titilan alternados con pocos materiales)
	var mats := {}
	var n := 15
	for tramo in [[Vector3(-4.4, 3.0, 2.2), Vector3(4.4, 3.0, 2.2)], [Vector3(-4.4, 3.0, -1.9), Vector3(4.4, 3.0, -1.9)],
			[Vector3(-4.35, 2.95, -1.9), Vector3(-4.35, 2.95, 2.2)]]:
		var desde: Vector3 = tramo[0]
		var anterior := desde
		for i in range(1, n + 1):
			var f := float(i) / n
			var p := desde.lerp(tramo[1], f) - Vector3(0, 0.38 * sin(f * PI) * (0.55 + 0.45 * absf(cos(f * TAU))), 0)
			var medio := (anterior + p) / 2.0
			var c := Geo.cilindro(bodegon, 0.004, 0.004, anterior.distance_to(p), medio, cable, Vector3.ZERO, 6)
			c.look_at_from_position(medio, p, Vector3.UP)
			c.rotate_object_local(Vector3.RIGHT, PI / 2)
			anterior = p
			if i == n:
				continue
			Geo.cilindro(bodegon, 0.012, 0.012, 0.035, p - Vector3(0, 0.02, 0), cable, Vector3.ZERO, 8)
			var cual := _rng.randi() % colores.size()
			var foco := p - Vector3(0, 0.06, 0)
			if _rng.randf() < 0.12:   # alguna está quemada
				Geo.esfera(bodegon, 0.027, foco, Geo.mat(Color(0.1, 0.08, 0.06), 0.2), Vector3(1, 1.25, 1))
				continue
			var clave := "%d_%d" % [cual, i % 2]
			if not mats.has(clave):
				var m := Geo.mat((colores[cual] as Color).darkened(0.5), 0.3)
				m.emission_enabled = true
				m.emission = colores[cual]
				m.emission_energy_multiplier = BRILLO_FOCO
				mats[clave] = m
				_focos.append([m, i % 2])
			_sin_sombra(Geo.esfera(bodegon, 0.027, foco, mats[clave], Vector3(1, 1.25, 1)))


func _sin_sombra(mi: MeshInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- Sonidos (datos/audio/generar_bar.py) ------------------------------------------

func _sonidos() -> void:
	var calle := bodegon.ventana.position + Vector3(-0.2, 1.8, 0)
	_s_lluvia = _sonido("lluvia", calle, -13.0, true)
	_s_lluvia.play()
	_s_colectivo = _sonido("colectivo", calle, -6.0, false)
	_sonido("cocina", Vector3(-Bodegon.ANCHO / 2 + 0.3, 1.5, 2.72), -12.0, true).play()
	_s_partido = _sonido("partido", (bodegon.get_node("Tele") as Node3D).position, -12.0, false)


func _sonido(archivo: String, pos: Vector3, db: float, repite: bool) -> AudioStreamPlayer3D:
	var s := AudioStreamPlayer3D.new()
	var audio: AudioStream = Bodegon.recurso("audio/%s.ogg" % archivo)
	if audio is AudioStreamOggVorbis:
		audio.loop = repite
	s.stream = audio
	s.bus = Micro.BUS_AMBIENTE
	s.volume_db = db
	s.max_db = 0.0
	s.unit_size = 4.0
	s.position = pos
	bodegon.add_child(s)
	return s
