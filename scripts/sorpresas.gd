class_name Sorpresas
extends Node
## Premios sorpresa: además de la cerveza y los maníes, al que gana el bartender le trae una cosa al azar de
## las siete de NOMBRES (pelu, 2027-01-01; en período de prueba). Lo entrega scripts/premios.gd; las manos y
## las poses están en scripts/sorpresa_mano.gd y los modelos en scripts/premio_modelos.gd.
##
## - El host sortea: a cada uno no se le repite una hasta que le tocaron las demás, en toda la noche.
## - Se usan con C mirando a alguien (el silbato suma X y Z). El host avisa a todos y cada PC lo anima igual.
## - Duran hasta que termina la partida. Si la ganó sobre el final (en la ruleta y el impostor, siempre), le
##   queda para la próxima.
## - La coima no la ve nadie más que el que la tiene, y nadie se entera de a quién se la tiró.

# Para probar con qué frecuencia salen:
const CADA := 1                  ## una sorpresa cada tantas partidas ganadas (1 = siempre)
const CHANCE := 1.0              ## y con qué probabilidad esa vez (1 = seguro)
const MIN_USO_SEG := 60.0        ## si la tuvo menos que esto cuando terminó la partida, le queda para la próxima

const NOMBRES := {
	"pucho": ["Puchito y cenicero", "C: le tirás el humo en la cara al que mirás"],
	"coima": ["Coima al mozo", "C: el próximo evento le cae al que mirás. Nadie se entera"],
	"laser": ["Puntero láser", "Mantené C: apuntás adonde mirás"],
	"habano": ["Habano y anteojos negros", "C: una pitada. Te escuchan con voz de capo"],
	"billetes": ["Fajo de billetes", "C: le tirás plata al que mirás"],
	"camara": ["Cámara descartable", "C: le sacás una foto y queda pegada en la pared"],
	"silbato": ["Silbato y tarjetas", "Z: silbato   X: amarilla   C: roja"],
}
const ESPERA := {"pucho": 5.5, "habano": 5.0, "billetes": 3.4, "camara": 4.0, "silbato": 3.0, "laser": 0.1}   ## entre uso y uso
const FOTOS := 12                ## las que entran en la pared; después se tapan las más viejas
const BILLETES_MAX := 160
const VUELO_HUMO_SEG := 1.5

var mesa: Node3D

# --- Host ---
var _tiene: Dictionary = {}      ## id -> {tipo, desde (ms, -1 = todavía no se la dieron)}
var _guardadas: Dictionary = {}  ## nombre -> tipo: la ganó sobre el final, se la damos al empezar la próxima
var _salieron: Dictionary = {}   ## nombre -> [tipos que ya le tocaron esta noche]
var _ganadas: Dictionary = {}    ## nombre -> partidas ganadas (para CADA)
var _libre_en: Dictionary = {}   ## id -> ms desde el que puede usarla de nuevo
var _amarillas: Dictionary = {}  ## id -> tiene una amarilla de esta partida
var _bot_en: Dictionary = {}
var _gen := 0
var forzar := ""                 ## desarrollo: la próxima que sale (panel F10)

# --- Todos ---
var _laseres: Dictionary = {}    ## id -> {punto, rayo}
var _billetes: Array = []        ## [{pos, vel, giro, eje, ang, quieto, vida}]
var _mm: MultiMeshInstance3D
var _fotos: Array = []           ## nodos pegados en la pared, en orden
var _fotos_datos: Array = []     ## [{de, a, yaw, pitch}] para el que entra después

# --- Local ---
var _mi_tipo := ""               ## la mía (la coima solo figura acá y en el host)
var _mi_espera := 0.0
var _apretando := false
var _capa: CanvasLayer
var _velo: ColorRect             ## humo en la cara / resplandor del láser / flash
var _velo_mat: ShaderMaterial
var _humo := 0.0
var _rojo := 0.0
var _flash := 0.0
var _oscuro := 0.0
var _billete_coima: Node3D


func _ready() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 1   # abajo de los carteles: molesta, pero no tapa lo que hay que leer
	add_child(_capa)
	_velo = ColorRect.new()
	_velo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_velo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_velo_mat = ShaderMaterial.new()
	_velo_mat.shader = preload("res://shaders/sorpresa_velo.gdshader")
	_velo.material = _velo_mat
	_velo.visible = false
	_capa.add_child(_velo)


func _p(id: int):
	return mesa.personaje_de(id) if mesa and not mesa.en_lobby() else null


func _quien() -> int:
	var id := Red.remitente()
	return 1 if id == 0 else id


# --- Host: el sorteo -----------------------------------------------------------------------

## Le toca una al que acaba de ganar. Devuelve cuál ("" = esta vez no hay).
func sortear(id: int) -> String:
	var quien := Red.nombre_de(id)
	_ganadas[quien] = int(_ganadas.get(quien, 0)) + 1
	if forzar == "" and (int(_ganadas[quien]) % CADA != 0 or randf() > CHANCE):
		return ""
	var ya: Array = _salieron.get(quien, [])
	var quedan: Array = NOMBRES.keys().filter(func(t): return not ya.has(t))
	if quedan.is_empty():
		ya = []
		quedan = NOMBRES.keys()
	# Si se puede, que no haya dos iguales en la mesa.
	var en_uso: Array = _tiene.values().map(func(d): return d.tipo)
	var libres: Array = quedan.filter(func(t): return not en_uso.has(t))
	if not libres.is_empty():
		quedan = libres
	var tipo: String = forzar if forzar != "" else quedan.pick_random()
	forzar = ""
	if not ya.has(tipo):
		ya.append(tipo)
	_salieron[quien] = ya
	_tiene[id] = {"tipo": tipo, "desde": -1}
	_guardadas.erase(quien)
	return tipo


## Host: ya la tiene en la mano.
func entregada(id: int) -> void:
	if not _tiene.has(id):
		return
	_tiene[id].desde = Time.get_ticks_msec()
	_bot_en[id] = Time.get_ticks_msec() + 5000
	if _tiene[id].tipo == "coima":
		_sacar.rpc(id)   # si le quedaba otra de la partida anterior
		_poner_coima(id)


## Host: se la sacan (la policía).
func quitar(id: int) -> void:
	_tiene.erase(id)
	_sacar.rpc(id)


func _poner_coima(id: int) -> void:
	if id == Red.mi_id():
		_coima_tuya()
	elif Red.alcanzable(id):
		_coima_tuya.rpc_id(Red.par(id))


@rpc("authority", "call_remote", "reliable")
func _coima_tuya() -> void:
	_me_toco("coima")
	var p = _p(Red.mi_id())
	if p and _billete_coima == null:
		_billete_coima = Catalogo.objeto("res://modelos/premios/billete.glb")
		p.add_child(_billete_coima)
		_billete_coima.position = p.sorpresa.lugar() + Vector3(0, 0.006, 0)
		_billete_coima.rotation.y = 0.35


@rpc("authority", "call_local", "reliable")
func _sacar(id: int) -> void:
	var p = _p(id)
	if p:
		quitar_de(p)
	if id == Red.mi_id():
		_mia_no()


func _mia_no() -> void:
	_mi_tipo = ""
	_apretando = false
	if is_instance_valid(_billete_coima):
		_billete_coima.queue_free()
	_billete_coima = null
	_refrescar_ayuda()


static func quitar_de(p) -> void:
	if not p.has_method("esconder_lentes"):
		return   # las figuras del lobby
	p.esconder_lentes(false)
	p.sorpresa.sacar()
	Micro.set_capo(p.peer_id, false)


## Todos: la tiene en la mano (se la acaba de dar el bartender) o ya apoyada en la mesa.
func poner(id: int, tipo: String) -> void:
	var p = _p(id)
	if p == null or p.explotado or tipo == "" or tipo == "coima":
		return
	quitar_de(p)
	p.sorpresa.poner(tipo)
	if not p.sorpresa.momento.is_connected(_momento):
		p.sorpresa.momento.connect(_momento.bind(id))
	if tipo == "habano":
		Micro.set_capo(id, true)
	if id == Red.mi_id():
		_me_toco(tipo)


@rpc("authority", "call_local", "reliable")
func _poner_ya(id: int, tipo: String) -> void:
	poner(id, tipo)


func _me_toco(tipo: String) -> void:
	_mi_tipo = tipo
	_mi_espera = 1.5
	mesa.aviso_temporal("Te tocó: %s" % NOMBRES[tipo][0])
	_refrescar_ayuda()


## Lo que dice abajo a la derecha, con la cerveza y los maníes.
func ayuda() -> String:
	var p = _p(Red.mi_id())
	if _mi_tipo == "" or p == null or p.explotado:
		return ""
	return "%s. %s" % [NOMBRES[_mi_tipo][0], NOMBRES[_mi_tipo][1]]


func _refrescar_ayuda() -> void:
	if mesa and mesa.premios:
		mesa.premios._aviso_local()


# --- Usarla --------------------------------------------------------------------------------

func _puedo() -> bool:
	if mesa == null or mesa.en_lobby() or mesa.espectador or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or _mi_tipo == "":
		return false
	var p = _p(Red.mi_id())
	return p != null and not p.sorpresa.impedido() and not mesa._ruleta.visible and not (mesa.chat and mesa.chat.escribiendo) \
			and not _lavando()


func _lavando() -> bool:
	return mesa.eventos != null and mesa.eventos.juntos != null and mesa.eventos.juntos.corriendo == "platos" \
			and mesa.eventos.juntos._platos_de == Red.mi_id()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or event.echo:
		return
	if event.keycode == KEY_C and not event.pressed:
		_soltar_laser()
		return
	if not event.pressed or not (event.keycode in [KEY_C, KEY_X, KEY_Z]) or not _puedo():
		return
	var que := _mi_tipo
	if _mi_tipo == "silbato":
		que = {KEY_Z: "silbato", KEY_X: "tarjeta_amarilla", KEY_C: "tarjeta_roja"}[event.keycode]
	elif event.keycode != KEY_C:
		return
	get_viewport().set_input_as_handled()
	if _mi_espera > 0.0:
		return
	var a := a_quien_miro()
	if que == "laser":
		_apretando = true
		_srv_laser.rpc_id(1, true)
		return
	if a == 0 and que in ["coima", "tarjeta_amarilla", "tarjeta_roja"]:
		mesa.aviso_temporal("Mirá a alguien y apretá de nuevo")
		return
	_mi_espera = float(ESPERA.get(_mi_tipo, 1.0))
	_srv_usar.rpc_id(1, que, a)


func _soltar_laser() -> void:
	if _apretando:
		_apretando = false
		_srv_laser.rpc_id(1, false)


func a_quien_miro() -> int:
	var cam: Camera3D = mesa.camara()
	return _mirado(Red.mi_id(), cam.global_position, -cam.global_basis.z)


func _mirado(yo: int, desde: Vector3, dir: Vector3) -> int:
	var mejor := 0.28
	var r := 0
	for id in mesa.personajes:
		var q = mesa.personajes[id]
		if id == yo or q.explotado or not q.visible:
			continue
		var ang: float = dir.angle_to(q.posicion_ojos() + Vector3(0, -0.08, 0) - desde)
		if ang < mejor:
			mejor = ang
			r = id
	return r


@rpc("any_peer", "call_local", "reliable")
func _srv_usar(que: String, a: int) -> void:
	if multiplayer.is_server():
		_host_usar(_quien(), que, a)


func _host_usar(id: int, que: String, a: int) -> void:
	if not _tiene.has(id) or int(_tiene[id].desde) < 0:
		return
	var tipo: String = _tiene[id].tipo
	if que != tipo and not (tipo == "silbato" and que in ["tarjeta_amarilla", "tarjeta_roja"]):
		return
	var p = _p(id)
	var t := Time.get_ticks_msec()
	if p == null or p.sorpresa.impedido() or t < int(_libre_en.get(id, 0)):
		return
	if a != 0 and (_p(a) == null or _p(a).explotado or a == id):
		a = 0
	if tipo == "coima":
		if a == 0:
			return
		mesa.eventos.coima = a
		_tiene.erase(id)
		if id == Red.mi_id():
			_coima_lista(a)
		elif Red.alcanzable(id):
			_coima_lista.rpc_id(Red.par(id), a)
		return
	_libre_en[id] = t + int((float(ESPERA[tipo]) - 0.4) * 1000.0)
	if que.begins_with("tarjeta"):
		if a == 0:
			return
		if que == "tarjeta_amarilla" and _amarillas.has(a):
			_usar.rpc(id, que, a, "segunda")   # dos amarillas: después viene la roja
			_amarillas.erase(a)
			return
		if que == "tarjeta_amarilla":
			_amarillas[a] = true
	_usar.rpc(id, que, a, "")


@rpc("authority", "call_remote", "reliable")
func _coima_lista(a: int) -> void:
	_mia_no()
	Sonidos.tocar("hum_si", -6.0)
	mesa.aviso_temporal("El mozo se guardó el billete. El próximo le cae a %s" % Red.nombre_de(a))


@rpc("authority", "call_local", "reliable")
func _usar(id: int, que: String, a: int, extra: String) -> void:
	var p = _p(id)
	if p == null or p.sorpresa.tipo == "":
		return
	var q = _p(a) if a != 0 else null
	p.sorpresa.usar(que, q.posicion_ojos() if q else Vector3.INF)
	p.sorpresa.set_meta("a", a)
	p.sorpresa.set_meta("extra", extra)
	if extra == "segunda":
		var gen := _gen
		get_tree().create_timer(SorpresaMano.DUR.tarjeta_amarilla + 0.15).timeout.connect(func():
			if gen == _gen and is_instance_valid(p) and p.sorpresa.tipo == "silbato" and not p.sorpresa.impedido():
				p.sorpresa.usar("tarjeta_roja", Vector3.INF)
				p.sorpresa.set_meta("extra", "doble"))


@rpc("any_peer", "call_local", "reliable")
func _srv_laser(si: bool) -> void:
	if not multiplayer.is_server():
		return
	var id := _quien()
	if _tiene.has(id) and _tiene[id].tipo == "laser" and int(_tiene[id].desde) >= 0:
		_laser.rpc(id, si)


@rpc("authority", "call_local", "reliable")
func _laser(id: int, si: bool) -> void:
	var p = _p(id)
	if p and p.sorpresa.tipo == "laser" and (not si or not p.sorpresa.impedido()):
		p.sorpresa.laser(si)


## El momento justo de cada cosa (lo avisa SorpresaMano, en todas las PCs).
func _momento(que: String, id: int) -> void:
	var p = _p(id)
	if p == null:
		return
	var a: int = p.sorpresa.get_meta("a", 0)
	var q = _p(a) if a != 0 else null
	match que:
		"humo":
			Sonidos.tocar_en("exhala", p.posicion_ojos(), -12.0)
			_largar_humo(p, q, a)
		"billetes":
			_largar_billetes(p, q)
		"flash":
			_sacar_foto(id, a)
		"silbato":
			Sonidos.tocar_en("silbato", p.posicion_ojos(), 1.0)
		"tarjeta":
			Sonidos.tocar_en("mani_tiro", p.posicion_ojos(), -4.0)
			if q:
				var roja: bool = p.sorpresa.anim == "tarjeta_roja"
				q.reaccionar("tension", p.posicion_ojos())
				q.set_expresion("sad" if roja else "frown", 2.5)
				var doble: bool = p.sorpresa.get_meta("extra", "") == "doble"
				mesa.aviso_temporal("%s %s a %s" % [Red.nombre_de(id), "le sacó la segunda amarilla y lo echó" if doble else ("le sacó la roja" if roja else "le sacó la amarilla"), Red.nombre_de(a)])


# --- Humo ------------------------------------------------------------------------------------

static var _nube_tex: GradientTexture2D = null


static func _nube(tam: float, color: Color) -> QuadMesh:
	if _nube_tex == null:
		_nube_tex = GradientTexture2D.new()
		_nube_tex.gradient = Gradient.new()
		_nube_tex.gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
		_nube_tex.gradient.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0)])
		_nube_tex.fill = GradientTexture2D.FILL_RADIAL
		_nube_tex.fill_from = Vector2(0.5, 0.5)
		_nube_tex.fill_to = Vector2(1.0, 0.5)
		_nube_tex.width = 64
		_nube_tex.height = 64
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/humo_sorpresa.gdshader")
	m.set_shader_parameter("nube", _nube_tex)
	m.set_shader_parameter("color", color)
	var q := QuadMesh.new()
	q.size = Vector2(tam, tam)
	q.material = m
	return q


static func _desvanece(hasta: float) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.12, hasta, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	return g


static func _crece(de: float) -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, de))
	c.add_point(Vector2(0.15, lerpf(de, 1.0, 0.4)))
	c.add_point(Vector2(0.5, lerpf(de, 1.0, 0.85)))
	c.add_point(Vector2(1, 1))
	return c


## El hilito que sube de la brasa.
static func hilo_de_humo() -> CPUParticles3D:
	var c := CPUParticles3D.new()
	c.amount = 16
	c.lifetime = 2.6
	c.local_coords = false
	c.direction = Vector3.UP
	c.spread = 7.0
	c.initial_velocity_min = 0.07
	c.initial_velocity_max = 0.11
	c.gravity = Vector3(0.012, 0.03, 0.008)
	c.scale_amount_min = 0.7
	c.scale_amount_max = 1.2
	c.scale_amount_curve = _crece(0.22)
	c.color_ramp = _desvanece(0.5)
	c.mesh = _nube(0.09, Color(0.78, 0.76, 0.74, 0.26))
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.emitting = false
	return c


func _largar_humo(p, q, a: int) -> void:
	var habano: bool = p.sorpresa.tipo == "habano"
	var desde: Vector3 = p.global_transform * p.sorpresa.boca()
	if p.es_local:
		desde = p.global_transform * (p._ojos_local + p.sorpresa._giro() * Vector3(0, -0.16, -0.16))
	var mira: Vector3 = p.direccion_mirada()
	var hasta := desde + mira * 1.9
	if habano:
		hasta = desde + (mira + Vector3(0, 0.55, 0)).normalized() * 1.1   # el habano va para arriba, de capo
	elif q:
		hasta = q.posicion_ojos() + Vector3(0, -0.04, 0)
	var d := hasta - desde
	var c := CPUParticles3D.new()
	c.one_shot = true
	c.amount = 70 if habano else 60
	c.lifetime = VUELO_HUMO_SEG * 2.0
	c.explosiveness = 0.66
	c.local_coords = false
	c.direction = d.normalized()
	c.spread = 9.0 if habano else 5.5
	# Frena justo al llegar: velocidad v y freno v²/2d hacen exactamente la distancia d.
	var v := 2.0 * d.length() / VUELO_HUMO_SEG
	c.initial_velocity_min = v * 0.9
	c.initial_velocity_max = v * 1.04
	c.damping_min = v * v / (2.0 * d.length()) * 0.98
	c.damping_max = c.damping_min * 1.05
	c.gravity = Vector3(0, 0.035, 0)
	c.angle_max = 360.0
	c.scale_amount_min = 0.65
	c.scale_amount_max = 1.25
	c.scale_amount_curve = _crece(0.2)
	c.color_ramp = _desvanece(0.55)
	c.mesh = _nube(0.6 if habano else 0.5, Color(0.72, 0.7, 0.68, 0.24))
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesa.add_child(c)
	c.global_position = desde
	c.emitting = true
	get_tree().create_timer(c.lifetime + 1.5).timeout.connect(c.queue_free)
	if habano or q == null:
		return
	var gen := _gen
	await get_tree().create_timer(VUELO_HUMO_SEG * 0.75).timeout
	if gen != _gen or not is_instance_valid(q) or q.explotado:
		return
	q.toser()
	if a == Red.mi_id():
		_humo = 1.0
		mesa.sacudir_camara(0.35)


# --- Láser -----------------------------------------------------------------------------------

## Dónde pega el rayo: cabezas, cuerpos, la mesa, el mostrador, el bartender o las paredes.
## Devuelve [punto, a quién le da en la cabeza (0 = a nadie)].
func impacto(de: int, desde: Vector3, dir: Vector3) -> Array:
	var d := 12.0
	var a := 0
	for id in mesa.personajes:
		var q = mesa.personajes[id]
		if id == de or not q.visible:
			continue
		if not q.explotado:
			var k := _esfera(desde, dir, _centro_cabeza(q), 0.19)
			if k < d:
				d = k
				a = id
		var k2 := _esfera(desde, dir, q.global_transform * Vector3(0, 0.82, 0.0), 0.24)
		if k2 < d:
			d = k2
			a = 0
	var b = get_tree().get_first_node_in_group("bartender")
	if b:
		for e in [[1.62, 0.15], [1.2, 0.24]]:
			var k3 := _esfera(desde, dir, b.global_position + Vector3(0, e[0], 0), e[1])
			if k3 < d:
				d = k3
				a = 0
	if dir.y < 0.0:
		var t := (0.787 - desde.y) / dir.y
		var en := desde + dir * t
		if t < d and Vector2(en.x, en.z).length() < 1.08:
			d = t
			a = 0
	for caja in [AABB(Vector3(-3.05, 0, -3.1), Vector3(4.1, 1.04, 0.7))]:
		var en = (caja as AABB).intersects_ray(desde, dir)
		if en != null and desde.distance_to(en) < d:
			d = desde.distance_to(en)
			a = 0
	# Adentro del salón: la pared, el piso o el techo que toque primero.
	for eje in 3:
		var medio: float = [Bodegon.ANCHO / 2.0 - 0.05, Bodegon.ALTO, Bodegon.LARGO / 2.0 - 0.05][eje]
		var limite := (0.01 if dir.y < 0.0 else medio) if eje == 1 else medio * signf(dir[eje])
		if absf(dir[eje]) > 0.0001:
			var t := (limite - desde[eje]) / dir[eje]
			if t > 0.0 and t < d:
				d = t
				a = 0
	return [desde + dir * d, a]


static func _centro_cabeza(q) -> Vector3:
	return q.global_transform * (q.sorpresa._cabeza() * (q.sorpresa._cabeza_ojos() + Vector3(0, -0.02, -0.08)))


static func _esfera(o: Vector3, d: Vector3, c: Vector3, r: float) -> float:
	var oc := c - o
	var m := oc.dot(d)
	var h := r * r - (oc.length_squared() - m * m)
	if m <= 0.0 or h < 0.0:
		return INF
	return m - sqrt(h)


func _mover_laseres() -> void:
	var rojo := 0.0
	for id in mesa.personajes:
		var p = mesa.personajes[id]
		var si: bool = p.sorpresa.laser_prendido() and p.visible
		if not si:
			if _laseres.has(id):
				_laseres[id].punto.visible = false
				_laseres[id].rayo.visible = false
			continue
		if not _laseres.has(id):
			_laseres[id] = _armar_laser()
		var l: Dictionary = _laseres[id]
		var ojos: Vector3 = p.posicion_ojos()
		var r := impacto(id, ojos, p.direccion_mirada())
		var punto: Vector3 = r[0] + Vector3(sin(p._t * 9.0), cos(p._t * 11.0), sin(p._t * 7.0)) * 0.0035   # el pulso
		l.punto.visible = true
		l.rayo.visible = true
		l.punto.global_position = punto
		var punta: Vector3 = p.sorpresa.punta_laser()
		var largo := punta.distance_to(punto)
		l.rayo.global_transform = Transform3D(Basis.looking_at((punto - punta).normalized(), Vector3.UP if absf((punto - punta).normalized().y) < 0.98 else Vector3.RIGHT).scaled_local(Vector3(1, 1, largo)), punta.lerp(punto, 0.5))
		p.sorpresa.blanco = punto
		if r[1] == Red.mi_id() and not mesa.espectador:
			rojo = 1.0
			var cam: Camera3D = mesa.camara()
			if not cam.is_position_behind(punta):
				var en: Vector2 = cam.unproject_position(punta) / cam.get_viewport().get_visible_rect().size - Vector2(0.5, 0.5)
				_velo_mat.set_shader_parameter("foco", en.clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5)))
			l.punto.visible = false   # en la propia cara taparía todo: lo que ve es el resplandor
	_rojo = lerpf(_rojo, rojo, 0.35)


func _armar_laser() -> Dictionary:
	var punto := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.1, 0.1)
	punto.mesh = q
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/laser_punto.gdshader")
	punto.material_override = m
	punto.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesa.add_child(punto)
	var rayo := MeshInstance3D.new()
	var c := BoxMesh.new()
	c.size = Vector3(0.0022, 0.0022, 1.0)
	rayo.mesh = c
	var mr := StandardMaterial3D.new()
	mr.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mr.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mr.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mr.albedo_color = Color(1.0, 0.05, 0.03, 0.16)
	rayo.material_override = mr
	rayo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesa.add_child(rayo)
	return {"punto": punto, "rayo": rayo}


# --- Billetes --------------------------------------------------------------------------------

func _largar_billetes(p, q) -> void:
	if _mm == null:
		_armar_billetes()
	Sonidos.tocar_en("billetes", p.posicion_ojos(), -5.0)
	var desde: Vector3 = p.sorpresa.posicion_fajo()
	var hasta: Vector3 = q.posicion_ojos() + Vector3(0, 0.15, 0) if q else desde + p.direccion_mirada() * 1.7
	var d := hasta - desde
	for i in 4:
		if _billetes.size() >= BILLETES_MAX:
			_billetes.pop_front()
		var v := Vector3(d.x, 0, d.z) * randf_range(1.0, 1.9) + Vector3(randf_range(-0.5, 0.5), randf_range(1.3, 2.3) + d.y, randf_range(-0.5, 0.5))
		_billetes.append({"pos": desde, "vel": v, "base": Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU)),
			"eje": Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5).normalized(), "giro": randf_range(5.0, 11.0), "fase": randf() * TAU, "t": 0.0, "quieto": false, "mesa": false})


func _armar_billetes() -> void:
	_mm = MultiMeshInstance3D.new()
	var modelo := Catalogo.objeto("res://modelos/premios/billete.glb")
	var mi: MeshInstance3D = modelo.find_children("*", "MeshInstance3D", true, false)[0]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mi.mesh
	mm.instance_count = BILLETES_MAX
	mm.visible_instance_count = 0
	_mm.multimesh = mm
	_mm.custom_aabb = AABB(Vector3(-5, 0, -5), Vector3(10, 4, 10))
	modelo.free()
	mesa.add_child(_mm)


## Caen como papel: se frenan enseguida y bajan hamacándose. Los de la mesa se vuelan al rato, para que no
## tapen las cosas; los del piso quedan.
func _mover_billetes(delta: float) -> void:
	if _billetes.is_empty():
		if _mm:
			_mm.multimesh.visible_instance_count = 0
		return
	var n := 0
	for i in range(_billetes.size() - 1, -1, -1):
		var b: Dictionary = _billetes[i]
		b.t += delta
		if b.quieto:
			if b.mesa and b.t > 22.0:
				_billetes.remove_at(i)
			continue
		var v: Vector3 = b.vel
		v.y -= 5.5 * delta
		v *= 1.0 - minf((1.3 if b.t < 0.35 else 3.4) * delta, 0.5)
		b.vel = v
		b.pos += (v + Vector3(sin(b.t * 5.0 + b.fase), 0, cos(b.t * 4.3 + b.fase)) * 0.35 * minf(b.t, 1.0)) * delta
		b.base = Basis(b.eje, b.giro * delta * (1.0 if b.t < 0.6 else 0.45)) * b.base
		var en_mesa := Vector2(b.pos.x, b.pos.z).length() < 1.04
		var suelo := 0.785 if en_mesa and b.pos.y > 0.6 else 0.008
		b.pos.x = clampf(b.pos.x, -4.3, 4.3)
		b.pos.z = clampf(b.pos.z, -3.8, 3.8)
		if b.pos.y <= suelo + 0.004 and v.y < 0.0:
			b.pos.y = suelo + 0.004 + 0.0006 * (i % 12)
			b.quieto = true
			b.mesa = suelo > 0.5
			b.t = 0.0
			b.base = Basis(Vector3.UP, b.fase) * Basis(Vector3.RIGHT, 0.0 if i % 2 else PI)
	for b in _billetes:
		_mm.multimesh.set_instance_transform(n, Transform3D((b.base as Basis).orthonormalized(), b.pos))
		n += 1
	_mm.multimesh.visible_instance_count = n


# --- Fotos -----------------------------------------------------------------------------------

const PARED_FOTOS := Vector3(-4.2, 2.42, -3.944)   ## la pared de la barra, a la izquierda de las botellas
const FOTO_TAM := Vector2i(448, 336)
var _vp: SubViewport
var _cam_foto: Camera3D
var _cola_fotos: Array = []
var _revelando := false


func _sacar_foto(id: int, a: int) -> void:
	var p = _p(id)
	Sonidos.tocar_en("foto", p.posicion_ojos(), 0.0)
	var desde: Vector3 = p.posicion_ojos()
	var dir: Vector3 = p.direccion_mirada()
	# El fogonazo: se ve en todo el bar, y al que apuntaron lo deja viendo blanco.
	var luz := OmniLight3D.new()
	luz.light_color = Color(0.92, 0.96, 1.0)
	luz.light_energy = 9.0
	luz.omni_range = 5.0
	luz.omni_attenuation = 0.8
	mesa.add_child(luz)
	luz.global_position = desde + dir * 0.3 + Vector3(0, 0.05, 0)
	var tw := luz.create_tween()
	tw.tween_interval(0.07)
	tw.tween_property(luz, "light_energy", 0.0, 0.16)
	tw.tween_callback(luz.queue_free)
	var yo = _p(Red.mi_id())
	if yo and id != Red.mi_id() and not mesa.espectador:
		var cam: Camera3D = mesa.camara()
		var ve := (-cam.global_basis.z).angle_to(desde - cam.global_position) < 0.9
		_flash = maxf(_flash, 1.0 if a == Red.mi_id() else (0.45 if ve else 0.0))
	var q = _p(a) if a != 0 else null
	if q:
		q.reaccionar("tiro", desde)
	_revelar({"de": id, "a": a, "desde": desde, "dir": dir})


## Cada PC revela la misma foto: la saca de nuevo desde donde estaba la cámara (así no viaja por la red).
func _revelar(f: Dictionary) -> void:
	_fotos_datos.append(f)
	if _fotos_datos.size() > FOTOS:
		_fotos_datos.pop_front()
	_cola_fotos.append(f)
	if _revelando:
		return
	_revelando = true
	while not _cola_fotos.is_empty():
		await _revelar_una(_cola_fotos.pop_front())
	_revelando = false


func _revelar_una(f: Dictionary) -> void:
	var tex: Texture2D = null
	if DisplayServer.get_name() != "headless":
		if _vp == null:
			_vp = SubViewport.new()
			_vp.size = FOTO_TAM
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_vp.msaa_3d = Viewport.MSAA_2X
			add_child(_vp)
			_cam_foto = Camera3D.new()
			_cam_foto.near = 0.4
			_cam_foto.cull_mask = ((1 << 20) - 1) & ~SorpresaMano.CAPA_PAPEL   # sin los papelitos: cantaría el número
			_vp.add_child(_cam_foto)
		_vp.world_3d = mesa.get_world_3d()
		var q = _p(int(f.a))
		var mira: Vector3 = f.desde + f.dir
		if q:
			mira = q.posicion_ojos() + Vector3(0, -0.1, 0)
		_cam_foto.fov = clampf(rad_to_deg(2.0 * atan(0.42 / maxf(f.desde.distance_to(mira), 0.6))), 22.0, 62.0) if q else 50.0
		_cam_foto.global_transform = Transform3D(Basis.looking_at((mira - f.desde).normalized(), Vector3.UP).rotated(Vector3.UP, 0.02), f.desde)
		# El propio cuerpo no tiene cabeza en su pantalla: se la pone para la foto (lo tapa el fogonazo).
		var yo = _p(Red.mi_id())
		var local: bool = yo != null and yo.es_local and int(f.de) != Red.mi_id() and not mesa.espectador
		if local:
			if int(f.a) == Red.mi_id():
				_flash = 1.0
			yo.modo_foto(true)
			await get_tree().process_frame
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if local and is_instance_valid(yo):
			yo.modo_foto(false)
		var img := _vp.get_texture().get_image()
		img.generate_mipmaps()
		tex = ImageTexture.create_from_image(img)
	_pegar_foto(tex, int(f.a))


func _pegar_foto(tex: Texture2D, a: int) -> void:
	var i := _fotos.size()
	var lugar := i % FOTOS
	var n := Node3D.new()
	mesa.add_child(n)
	_fotos.append(n)
	var al := fmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)   # igual en todas las PCs
	n.position = PARED_FOTOS + Vector3((lugar % 3) * 0.43 + al * 0.04, -(lugar / 3) * 0.37 - al * 0.04, 0.0015 * float(i / FOTOS + 1) + 0.001 * (lugar % 3))
	n.rotation.z = al * 0.16
	Geo.caja(n, Vector3(0.4, 0.36, 0.003), Vector3(0, -0.015, 0), Geo.mat(Color(0.8, 0.77, 0.69), 0.55))
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = Color(1.0, 0.93, 0.8) if tex else Color(0.2, 0.18, 0.16)
	m.roughness = 0.35
	m.emission_enabled = true          # un poco de luz propia: ese rincón es oscuro
	m.emission_texture = tex
	m.emission_energy_multiplier = 0.32 if tex else 0.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var q := QuadMesh.new()
	q.size = Vector2(0.36, 0.27)
	Geo.malla(n, q, m, Vector3(0, 0.012, 0.003))
	if a != 0:
		var l := Geo.texto(n, Red.nombre_de(a), 44, Vector3(0, -0.158, 0.003), Color(0.12, 0.1, 0.3), Vector3.ZERO, 0.0009)
		l.font = preload("res://datos/fuentes/Kalam-Bold.ttf")
	Geo.caja(n, Vector3(0.1, 0.028, 0.001), Vector3(al * 0.05, 0.166, 0.0035), Geo.mat(Color(0.78, 0.7, 0.45), 0.6), Vector3(0, 0, al * 0.3))   # cinta
	# Aparece con un golpecito, como si la pegaran.
	n.scale = Vector3.ONE * 1.25
	n.create_tween().tween_property(n, "scale", Vector3.ONE, 0.16)
	if _fotos.size() > FOTOS * 2:
		var vieja: Node3D = _fotos[_fotos.size() - 1 - FOTOS * 2]
		if is_instance_valid(vieja):
			vieja.queue_free()


# --- Siempre ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if mesa == null:
		return
	_mi_espera = maxf(_mi_espera - delta, 0.0)
	if _apretando and not _puedo():
		_soltar_laser()
	if not mesa.en_lobby():
		_mover_laseres()
	_mover_billetes(delta)
	_dibujar_velo(delta)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_bots()


func _dibujar_velo(delta: float) -> void:
	_humo = maxf(_humo - delta / 3.2, 0.0)
	_flash = maxf(_flash - delta / 1.1, 0.0)
	var yo = _p(Red.mi_id())
	var gafas: bool = yo != null and yo.sorpresa.tipo == "habano" and yo._recibe == "" and yo.es_local and not yo.explotado and not mesa.en_lobby() and not mesa.espectador
	_oscuro = move_toward(_oscuro, 1.0 if gafas else 0.0, delta * 2.5)
	if mesa.en_lobby() or (yo != null and yo.explotado):
		_humo = 0.0
		_rojo = 0.0
	_velo.visible = _humo > 0.0 or _rojo > 0.01 or _flash > 0.0 or _oscuro > 0.0
	if _velo.visible:
		_velo_mat.set_shader_parameter("humo", smoothstep(0.0, 0.55, _humo) * smoothstep(1.0, 0.94, _humo))
		_velo_mat.set_shader_parameter("rojo", _rojo)
		_velo_mat.set_shader_parameter("flash", _flash * _flash)
		_velo_mat.set_shader_parameter("gafas", _oscuro)


## Los bots (solo desarrollo) también usan la suya.
func _bots() -> void:
	var t := Time.get_ticks_msec()
	for id in _tiene.keys():
		if not Red.es_bot(id) or int(_tiene[id].desde) < 0 or t < int(_bot_en.get(id, 0)):
			continue
		_bot_en[id] = t + randi_range(6000, 14000)
		var otros: Array = mesa.personajes.keys().filter(func(o): return o != id and not mesa.personajes[o].explotado)
		if otros.is_empty() or _p(id) == null or _p(id).sorpresa.impedido():
			continue
		var tipo: String = _tiene[id].tipo
		if tipo == "laser":
			_laser.rpc(id, true)
			get_tree().create_timer(3.5).timeout.connect(func(): _laser.rpc(id, false))
		else:
			_host_usar(id, ["silbato", "tarjeta_amarilla", "tarjeta_roja"].pick_random() if tipo == "silbato" else tipo, otros.pick_random())


# --- Entrar tarde, empezar y terminar ------------------------------------------------------------

## Host: lo que hay en la mesa, para el que vuelve o entra a mirar. La coima solo se la cuenta a su dueño.
func estado(para: int) -> Dictionary:
	var t := {}
	for id in _tiene:
		if _tiene[id].tipo != "coima" or id == para:
			t[id] = _tiene[id].tipo
	return {"tienen": t, "fotos": _fotos_datos}


func restaurar(e: Dictionary) -> void:
	for id in e["tienen"]:
		if e["tienen"][id] == "coima":
			if id == Red.mi_id():
				_coima_tuya()
		else:
			poner(id, e["tienen"][id])
	if _fotos.is_empty():
		for f in e["fotos"]:
			_revelar(f)


## Host: la partida nueva ya está armada. Los que ganaron la suya sobre el final de la otra la tienen ahora.
func repartir_guardadas() -> void:
	if not multiplayer.is_server():
		return
	var gen := _gen
	await get_tree().create_timer(1.2).timeout
	if gen != _gen or mesa.en_lobby():
		return
	for id in mesa.personajes:
		var quien := Red.nombre_de(id)
		if not _guardadas.has(quien) or _tiene.has(id):
			continue
		var tipo: String = _guardadas[quien]
		_guardadas.erase(quien)
		_tiene[id] = {"tipo": tipo, "desde": Time.get_ticks_msec()}
		_bot_en[id] = Time.get_ticks_msec() + 5000
		if tipo == "coima":
			_poner_coima(id)
		else:
			_poner_ya.rpc(id, tipo)


## Termina la partida: se guardan las cosas. Las fotos quedan en la pared toda la noche.
func limpiar() -> void:
	_gen += 1
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		for id in _tiene:
			if int(_tiene[id].desde) < 0 or Time.get_ticks_msec() - int(_tiene[id].desde) < MIN_USO_SEG * 1000.0:
				_guardadas[Red.nombre_de(id)] = _tiene[id].tipo
	_tiene.clear()
	_libre_en.clear()
	_amarillas.clear()
	_billetes.clear()
	_humo = 0.0
	if mesa:
		for p in mesa.personajes.values():
			quitar_de(p)
	for l in _laseres.values():
		l.punto.queue_free()
		l.rayo.queue_free()
	_laseres.clear()
	_mia_no()
