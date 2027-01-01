extends Node3D
## Crazy Music, el bartender: atrás del mostrador lava vasos, sirve tragos, camina y mira a la mesa.
## Cuando a alguien le explota la cabeza se caga de risa mirándolo y después se pone a hacer otra cosa.
## Lo que hace solo es decorado (cada PC lo anima por su cuenta). Cuando alguien gana, el host
## le pide una entrega (entregar): sale con la cerveza en una mano y el plato de maníes en la otra, da la
## vuelta por afuera de las sillas, se los alcanza por el hueco que queda a la derecha del que ganó (que los
## agarra y los apoya) y vuelve, con el mismo recorrido y tiempos en todas las PCs, así todos lo ven igual.

signal entrega_terminada

const ESCENA := "res://personajes/crazy_music.glb"
const ESCALA := 1.65
const VEL_CAMINAR := 0.55
const PROPS := {
	"limpiar_vaso": ["prop_vaso", "prop_trapo"],
	"servir_trago": ["prop_coctelera"],
}

const VEL_ENTREGA := 1.9         ## m/s caminando con las cosas
const PASO_ENTREGA := 2.2        ## velocidad de la animación para que los pies no patinen a VEL_ENTREGA
const PREPARAR_SEG := 1.9        ## va hasta la punta del mostrador y saca las cosas de abajo
const X_PREPARA := 0.95          ## la punta del mostrador, de adentro: ahí saca las cosas
const X_SALIDA := 2.02           ## por dónde sale de atrás del mostrador (sin rozar la punta)
const RADIO_VUELTA := 2.45       ## camina alrededor de la mesa a esta distancia del centro (afuera de sillas y colas)
const Z_BARRA := 1.88            ## del lado de la barra no se aleja más que esto (en Z), para no meterse en ella
const HUECO := PI / 8.0          ## el hueco entre dos sillas con la mesa llena (8): a la derecha del que ganó

var x_min := -2.5
var x_max := -0.2

var _modelo: Node3D
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _mod: MiradaModifier
var _malla: MeshInstance3D
var _props: Dictionary = {}

var _estado := "idle"
var _t := 0.0
var _dur := 3.0
var _x_obj := 0.0
var _mirar_a := Vector3.INF
var _mirada := Vector2.ZERO
var _t_mirar := 0.0
var _parpadeo := 0.0
var _prox_parpadeo := 2.0

# Atender: si alguien lo mira y le habla (o le hace un gesto), reacciona. Nunca trae nada.
const MIRAR_ANGULO := 0.3        ## radianes: qué tan derecho lo tenés que mirar
const MIRAR_SEG := 0.5           ## cuánto lo tenés que mirar antes de que te dé bola
const HABLAR_SEG := 0.9          ## cuánto le tenés que hablar mirándolo
const ESPERA_MISMO := 12.0       ## no le contesta dos veces seguidas al mismo
const ESPERA_TODOS := 3.5
var _mirando_t: Dictionary = {}  ## id -> segundos que lo viene mirando
var _hablando_t: Dictionary = {} ## id -> segundos que le viene hablando mirándolo
var _gesto_visto: Dictionary = {}
var _espera: Dictionary = {}     ## id -> segundos hasta poder contestarle otra vez
var _espera_todos := 0.0
var _respuestas := 0
var _sacude := 0.0               ## niega con la cabeza
var _asiente := 0.0              ## dice que sí
var _espalda := 0.0              ## se da vuelta y se hace el boludo

# Entrega
var _ruta: PackedVector3Array = PackedVector3Array()
var _ruta_i := 0
var _al_ofrecer: Callable        ## (cual: "vaso" | "plato", dónde) cuando se lo pone al alcance
var _al_soltar: Callable         ## (cual, dónde) cuando el otro ya lo agarró
var _vigente: Callable           ## -> bool: ¿sigue siendo para él? (si explotó o cayó en cana, se vuelve con todo)
var _hueco_ang := 0.0            ## ángulo (desde el centro de la mesa) del hueco por donde sirve
var _frente: Node3D              ## el cuerpo mirando a -Z, como los personajes (lo pide MiradaModifier)
var _lleva: Dictionary = {}      ## "vaso" y "plato": los nodos que trae en las manos
var _en_mano: Dictionary = {}    ## cual -> true mientras lo tiene él
var _cerca := 0.0                ## 1 = las cosas pegadas al pecho (parado entre los respaldos)
var _guardado := 1.0             ## 1 = manos abajo, atrás del mostrador; 0 = adelante del pecho
var _espera_paso := 0.0
var _z_casa := 0.0
var _desde_prep := Vector3.ZERO


func _ready() -> void:
	add_to_group("bartender")
	var escena: PackedScene = Catalogo.modelo(ESCENA)
	if escena == null:
		return
	_modelo = escena.instantiate()
	_modelo.scale = Vector3.ONE * ESCALA
	add_child(_modelo)
	_anim = _modelo.find_child("AnimationPlayer", true, false)
	_skel = _modelo.find_child("Skeleton3D", true, false)
	for c in _modelo.find_children("*", "MeshInstance3D", true, false):
		if c.get_parent() == _skel:
			_malla = c
	for nombre in ["prop_vaso", "prop_trapo", "prop_coctelera"]:
		var n := _modelo.find_child(nombre, true, false)
		if n:
			_props[nombre] = n
			n.visible = false
	if _anim:
		for a in _anim.get_animation_list():
			_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	if _skel:
		_mod = MiradaModifier.new()
		_mod.usar_ik = false
		_frente = Node3D.new()
		add_child(_frente)
		_mod.personaje = _frente
		_skel.add_child(_mod)
		_k_mano = _medir_mano()
	_z_casa = position.z
	_cambiar("idle")


## Todavía le falta entregar algo (cuando ya vuelve, no).
func trayendo() -> bool:
	return _estado in ["preparar", "ir", "dejar"]


func sirviendo() -> bool:
	return _estado in ["preparar", "ir", "dejar", "volver"]


## Le lleva la cerveza (y los maníes) al que ganó. adentro: del centro de la mesa hacia él.
## vigente() dice si todavía corresponde; al_ofrecer(cual, dónde) cuando estira el brazo y
## al_soltar(cual, dónde) cuando suelta cada cosa.
## sorpresa: lo que saca del delantal después de la cerveza y los maníes ("" = nada, ver Sorpresas).
func entregar(adentro: Vector3, con_plato: bool, vigente: Callable, al_ofrecer: Callable, al_soltar: Callable, sorpresa: String = "") -> void:
	# El hueco a la derecha del que ganó: con 8 en la mesa es la mitad justa entre las dos sillas.
	_hueco_ang = wrapf(atan2(adentro.x, adentro.z) + HUECO, -PI, PI)
	if _modelo == null or _skel == null:
		if vigente.call():
			al_soltar.call("vaso", _punto_entrega())
			if con_plato:
				al_soltar.call("plato", _punto_entrega())
			if sorpresa != "":
				al_soltar.call("sorpresa", _punto_entrega())
		get_tree().create_timer(0.1).timeout.connect(func(): entrega_terminada.emit())
		return
	_al_ofrecer = al_ofrecer
	_al_soltar = al_soltar
	_vigente = vigente
	_en_mano = {"vaso": true}
	if con_plato:
		_en_mano["plato"] = true
	_armar_lleva()
	if _lleva.has("sorpresa"):
		_lleva.sorpresa.queue_free()
		_lleva.erase("sorpresa")
	if sorpresa != "":
		_en_mano["sorpresa"] = true
		_lleva["sorpresa"] = PremioModelos.sorpresa(self, sorpresa).raiz
		_lleva.sorpresa.top_level = true
		_lleva.sorpresa.visible = false
	_guardado = 1.0
	_mod.peso_ik_r = 0.0
	_mod.peso_ik_l = 0.0
	var frente := Vector3(X_SALIDA, 0, -2.0)
	_ruta = PackedVector3Array([Vector3(X_SALIDA, 0, _z_casa), frente])
	# Va por el lado que no pasa entre la barra y los respaldos (nunca cruza el ángulo PI).
	var a0 := atan2(frente.x, frente.z)
	# Empieza por la mano que ya le queda del lado de la mesa: así gira poco y no barre las sillas con la cola.
	_orden = ["vaso", "plato"] if _hueco_ang > a0 else ["plato", "vaso"]
	var pasos := maxi(int(absf(_hueco_ang - a0) / 0.12), 1)
	for i in range(1, pasos + 1):
		var a := lerpf(a0, _hueco_ang, float(i) / float(pasos))
		_ruta.append(_en_vuelta(a, RADIO_VUELTA))
	_ruta.append(_en_vuelta(_hueco_ang, RADIO_SERVIR, Z_BARRA + 0.12))
	_desde_prep = position
	_cambiar("preparar")


func _en_vuelta(ang: float, radio: float, z_barra: float = Z_BARRA) -> Vector3:
	# En la esquina de la barra pasa más abierto: ahí gira, y la cola barría la silla de al lado.
	radio += 0.4 * smoothstep(0.7, 0.15, absf(ang - 2.2)) if radio >= RADIO_VUELTA else 0.0
	if cos(ang) < 0.0:
		radio = minf(radio, z_barra / maxf(-cos(ang), 0.01))
	return Vector3(sin(ang), 0, cos(ang)) * radio


func cancelar_entrega() -> void:
	if sirviendo():
		_al_ofrecer = Callable()
		_al_soltar = Callable()
		_ruta = PackedVector3Array()
		position = Vector3(clampf(position.x, x_min, x_max), 0, _z_casa)
		_soltar_todo()
		_cambiar("idle")


# --- Las manos cuando lleva las cosas --------------------------------------------------------
# Lo que lleva sigue un camino marcado y la mano va con eso: el vaso agarrado de costado, el plato
# sobre la palma. Al estirarse entra solo un brazo por el hueco: el cuerpo queda atrás de las sillas.

const LADO := {"plato": 1, "vaso": -1}   ## con qué mano: 1 derecha, -1 izquierda (el jugador agarra del otro costado)
const RADIO_SERVIR := 2.2        ## dónde se para a servir
const GIRO_SERVIR := 1.3         ## de costado, con el hombro del brazo que estira para el lado de la mesa
const ENTREGA_R := 1.22          ## dónde se lo alcanza: a esta distancia del centro de la mesa,
const ENTREGA_LADO := -0.04      ## apenas para el lado del que ganó,
const HUECO_R := 1.72             ## por acá pasa la mano al entrar y al salir
const ENTREGA_Y := 1.1           ## por arriba de los brazos apoyados
const ESTIRA_SEG := 0.8          ## estirar el brazo
const SUELTA_SEG := 0.55         ## lo sostiene hasta que lo agarran (personaje.RECIBE_AGARRA)
const RETIRA_SEG := 0.7
const GIRAR_SEG := 0.5           ## acomodarse antes de estirar cada brazo
const SACA_SEG := 0.9            ## la sorpresa: mete la mano en el bolsillo del delantal y la saca
const ENTRE_COSAS_SEG := 1.1     ## del momento en que suelta una cosa a estirar el otro brazo: lo retira, recién ahí gira

var _k_mano := 1.0


func _medir_mano() -> float:
	var a := _skel.find_bone("hand.R")
	var b := _skel.find_bone("indice_03.R")
	if a < 0 or b < 0:
		return 1.0
	return (_skel.get_bone_global_rest(b).origin - _skel.get_bone_global_rest(a).origin).length() * ESCALA / (0.268 * 1.15)


func _armar_lleva() -> void:
	if _lleva.is_empty():
		_lleva = {"vaso": PremioModelos.vaso(self).nodo, "plato": PremioModelos.plato(self).nodo}
		for n in _lleva.values():
			n.top_level = true
	for n in _lleva.values():
		n.visible = false


func _soltar_todo() -> void:
	_en_mano = {}
	for n in _lleva.values():
		n.visible = false
	if _mod:
		_mod.usar_ik = false


## Lugar de cada cosa cuando la lleva caminando (espacio de _frente: -Z adelante, +X su derecha).
func _pos_llevar(cual: String) -> Vector3:
	var lado: float = LADO[cual]
	var arriba := Vector3(lado * 0.17, 1.1, -0.43 + 0.07 * _cerca)
	if _guardado <= 0.0:
		return arriba + Vector3(0, 0.008 * sin(_t * 8.5 + lado), 0)
	# De abajo del mostrador: primero sube pegado al cuerpo y después lo adelanta.
	var abajo := Vector3(lado * 0.34, 0.72, -0.14)
	var medio := Vector3(lado * 0.3, 1.12, -0.2)
	var k := 1.0 - _guardado
	return abajo.lerp(medio, minf(k * 1.6, 1.0)).lerp(arriba, smoothstep(0.55, 1.0, k))


func _punto_entrega() -> Vector3:
	return _en_hueco(ENTREGA_R, ENTREGA_LADO, ENTREGA_Y)


## Punto en el hueco por donde sirve: a r del centro de la mesa, corrido de costado (+ = hacia el vecino).
func _en_hueco(r: float, costado: float, alto: float) -> Vector3:
	var g := Vector3(sin(_hueco_ang), 0, cos(_hueco_ang))
	var p := g * r + Vector3(g.z, 0, -g.x) * costado + Vector3(0, alto, 0)
	return get_parent().to_global(p) if get_parent() is Node3D else p


var _orden := ["plato", "vaso"]
var _sirve := false              ## al llegar todavía correspondía
var _empieza: Dictionary = {}    ## cual -> en qué segundo de "dejar" arranca
var _ofrecido: Dictionary = {}


func _manos(delta: float) -> void:
	if _mod == null:
		return
	if not sirviendo():
		_mod.usar_ik = false
		return
	_frente.rotation.y = _modelo.rotation.y + PI
	_mod.usar_ik = true
	_cerca = move_toward(_cerca, 1.0 if _estado == "dejar" or (_estado == "ir" and _ruta_i >= _ruta.size() - 2) else 0.0, delta * 3.0)
	for mano in LADO:
		var lado: int = LADO[mano]
		var cual: String = mano
		var pos := _pos_llevar(mano)
		var saca := _t - float(_empieza.get("sorpresa", 99.0)) + SACA_SEG if _estado == "dejar" and _sirve else -1.0
		if saca >= 0.0 and mano == _orden[1]:
			cual = "sorpresa"
			pos = pos.lerp(Vector3(lado * 0.1, 0.86, -0.27), sin(PI * smoothstep(0.0, 1.0, saca / SACA_SEG)) if saca < SACA_SEG else 0.0)
		var estira := 0.0
		var abre := 0.0
		var base := Basis()
		var u := _t - float(_empieza.get(cual, 99.0)) if _estado == "dejar" and _sirve else -1.0
		if u >= 0.0:
			var hasta := _punto_entrega()
			estira = smoothstep(0.0, 1.0, u / ESTIRA_SEG)
			if u > ESTIRA_SEG + SUELTA_SEG:
				estira = 1.0 - smoothstep(0.0, 1.0, (u - ESTIRA_SEG - SUELTA_SEG) / RETIRA_SEG)
				abre = 1.0
			var h := _hombro(lado)
			var dir := _frente.to_local(hasta) - h
			dir.y = 0.0
			base = Basis().slerp(Basis.looking_at(dir.normalized(), Vector3.UP), estira)
			# Entra y sale derecho por el medio del hueco: en línea recta desde el pecho le pasaba por el hombro al vecino.
			var boca := _frente.to_local(_en_hueco(HUECO_R, 0.0, ENTREGA_Y))
			var k := estira * 2.0
			pos = pos.lerp(boca, minf(k, 1.0)) if k < 1.0 else boca.lerp(_frente.to_local(hasta), k - 1.0)
			if u >= ESTIRA_SEG and not _ofrecido.has(cual) and _vigente.call():
				_ofrecido[cual] = true
				_al_ofrecer.call(cual, hasta)
			if u >= ESTIRA_SEG + SUELTA_SEG and _en_mano.has(cual) and _ofrecido.has(cual) and _vigente.call():
				_en_mano.erase(cual)
				_lleva[cual].visible = false
				_al_soltar.call(cual, hasta)
		if _en_mano.has(cual):
			var n: Node3D = _lleva[cual]
			n.visible = _guardado < 1.0 and (cual != "sorpresa" or saca > SACA_SEG * 0.5)
			var giro := _frente.global_basis.orthonormalized()
			var a := Vector3(sin(_hueco_ang - HUECO), 0, cos(_hueco_ang - HUECO))
			giro = giro.slerp(Basis.looking_at(-a, Vector3.UP), estira)   # como lo va a tener el jugador
			n.global_transform = Transform3D(giro, _frente.to_global(pos))
		# La mano suelta vuelve de a poco a la animación.
		var peso := 0.0
		# Al lado de la barra no deja colgando los brazos libres: le entraban en el mostrador.
		var apretado := _estado in ["dejar", "volver"] and position.z < -1.5 and position.x < 1.4
		if (_en_mano.has(cual) and (_estado != "preparar" or _t > 1.0)) or (u > 0.0 and estira > 0.3) or apretado:
			peso = 1.0
		var actual: float = _mod.peso_ik_r if lado > 0 else _mod.peso_ik_l
		_agarrar(cual, lado, pos, base, move_toward(actual, peso, delta * 2.5), abre, estira)


func _hombro(lado: int) -> Vector3:
	var h := _skel.find_bone("upper_arm.R" if lado > 0 else "upper_arm.L")
	return _frente.to_local(_skel.global_transform * _skel.get_bone_global_rest(h).origin)


## La mano de cada cosa. El vaso, de costado (mismo agarre que usan los jugadores, ver personaje._pose_agarre).
## El plato, sobre la palma y los dedos, como lo lleva un mozo.
func _agarrar(cual: String, lado: int, pos: Vector3, b: Basis, peso: float, abre: float, estira: float) -> void:
	var dir: Vector3
	var palma: Vector3
	var muneca: Vector3
	var dedos: Array
	var separa := [0.0, 0.0, 0.0, 0.0, 0.0]
	if cual == "vaso":
		dir = (b * Vector3(-0.1 * lado, 0.1, -1.0)).normalized()
		palma = b * Vector3(-lado, 0, 0)
		palma = (palma - dir * palma.dot(dir)).normalized()
		muneca = pos + Vector3(0, PremioModelos.ALTO_VASO * 0.4, 0) + b * Vector3(lado * (PremioModelos.RADIO_VASO + 0.02 + abre * 0.03), -0.015, 0) - dir * (0.125 * _k_mano)
		dedos = [Vector3(0.75, 0.8, 0.55), Vector3(0.8, 0.8, 0.55), Vector3(0.85, 0.8, 0.55), Vector3(0.9, 0.8, 0.55), Vector3(0.45, 0.45, 0.35)]
		separa = [-0.1, -0.03, 0.05, 0.14, 0.0]
	else:
		dir = b * Vector3(0, 0, -1)
		palma = Vector3.UP
		muneca = pos + Vector3(0, -0.035 - abre * 0.03, 0) - dir * (0.16 * _k_mano)
		dedos = [Vector3(0.12, 0.1, 0.1), Vector3(0.08, 0.1, 0.1), Vector3(0.1, 0.1, 0.1), Vector3(0.16, 0.12, 0.1), Vector3(0.1, 0.1, 0.1)]
		separa = [-0.16, -0.05, 0.08, 0.2, 0.0]
	var orient := Basis(dir.cross(palma), dir, palma)
	for i in 5:
		dedos[i] = dedos[i] * peso * lerpf(1.0, 0.4, abre)
		separa[i] = separa[i] * peso
	# Estirado, el codo queda justo abajo del brazo: para el costado tocaba al vecino.
	var codo := Vector3(lado * lerpf(0.6, 0.38, _cerca), 0.7, 0.1 + 0.2 * _cerca).lerp(_hombro(lado) + dir * 0.25 + Vector3(0, -0.6, 0), estira)
	if lado > 0:
		_mod.mano_r = muneca
		_mod.codo_r = codo
		_mod.peso_ik_r = peso
		_mod.orient_r = orient
		_mod.peso_orient_r = peso
		_mod.dedos_abs_r = peso
		_mod.dedos_r = dedos
		_mod.abre_r = separa
	else:
		_mod.mano_l = muneca
		_mod.codo_l = codo
		_mod.peso_ik_l = peso
		_mod.orient_l = orient
		_mod.peso_orient_l = peso
		_mod.dedos_abs_l = peso
		_mod.dedos_l = dedos
		_mod.abre_l = separa


## Alguien tirado en el piso (silla coja) justo adelante: espera a que se levante.
func _paso_tapado() -> bool:
	var mesa = Juego.mesa
	if mesa == null or not ("personajes" in mesa) or _ruta_i >= _ruta.size():
		return false
	var hacia := (_ruta[_ruta_i] - position).normalized()
	for p in mesa.personajes.values():
		if p.caido > 0.05:
			var d: Vector3 = p.global_position - global_position
			d.y = 0.0
			if d.length() < 1.7 and d.normalized().dot(hacia) > -0.3:
				return true
	return false


func _cambiar(estado: String) -> void:
	_estado = estado
	_t = 0.0
	var anim := "parado_idle"
	match estado:
		"idle":
			_dur = randf_range(3.0, 6.0)
			_elegir_a_quien_mirar()
		"limpiar":
			anim = "limpiar_vaso"
			_dur = randf_range(5.0, 9.0)
			_mirar_a = Vector3.INF if randf() < 0.5 else _mirar_a
		"servir":
			anim = "servir_trago"
			_dur = 3.0 * randi_range(1, 2)
			_mirar_a = Vector3.INF
		"caminar":
			anim = "caminar"
			_x_obj = randf_range(x_min, x_max)
			if absf(_x_obj - position.x) < 0.6:
				_x_obj = x_min if position.x > (x_min + x_max) / 2.0 else x_max
			_dur = 99.0
			_mirar_a = Vector3.INF
		"reir":
			anim = "hablar_cabeceo"
			_dur = 3.2
		"charlar":
			anim = "hablar_cabeceo"
			_dur = randf_range(2.0, 3.5)
			_elegir_a_quien_mirar()
		"preparar":
			anim = "caminar"
			_dur = PREPARAR_SEG
			_mirar_a = Vector3.INF
		"ir", "volver":
			anim = "caminar"
			_dur = 999.0
			_ruta_i = 0
			_espera_paso = 0.0
			_mirar_a = Vector3.INF
		"dejar":
			_sirve = _vigente.is_valid() and _vigente.call()
			_empieza = {}
			_ofrecido = {}
			var t := GIRAR_SEG
			for cual in _orden:
				if _en_mano.has(cual):
					_empieza[cual] = t
					t += ESTIRA_SEG + SUELTA_SEG + ENTRE_COSAS_SEG
			if _en_mano.has("sorpresa"):
				_empieza["sorpresa"] = t - ENTRE_COSAS_SEG + RETIRA_SEG + SACA_SEG
				t = float(_empieza["sorpresa"]) + ESTIRA_SEG + SUELTA_SEG + ENTRE_COSAS_SEG
			_dur = t + 0.15 if _sirve else 0.4
			_mirar_a = _punto_entrega()
			_t_mirar = 99.0
	for p in _props.values():
		p.visible = false
	for nombre in PROPS.get(anim, []):
		if _props.has(nombre):
			_props[nombre].visible = true
	if _anim and _anim.has_animation(anim):
		_anim.play(anim, 0.3)
		_anim.speed_scale = 1.8 if estado == "reir" else (PASO_ENTREGA if estado in ["ir", "volver"] else 1.0)


func _process(delta: float) -> void:
	if _anim == null:
		return
	_t += delta
	match _estado:
		"preparar":
			# Primero va caminando hasta la punta del mostrador; ahí saca las cosas de abajo.
			var k := clampf(_t / 0.7, 0.0, 1.0)
			var obj := Vector3(X_PREPARA, 0, _z_casa)
			position = _desde_prep.lerp(obj, k * k * (3.0 - 2.0 * k))
			var dx := obj.x - _desde_prep.x
			var giro := (signf(dx) * PI / 2.0) if k < 1.0 and absf(dx) > 0.05 else 0.0
			_modelo.rotation.y = lerp_angle(_modelo.rotation.y, giro, 1.0 - exp(-delta * 8.0))
			if k >= 1.0 and _anim.current_animation == "caminar":
				_anim.play("parado_idle", 0.3)
			_guardado = 1.0 - clampf((_t - 1.0) / 0.8, 0.0, 1.0)
			if _t >= _dur:
				_cambiar("ir")
		"ir", "volver":
			_seguir_ruta(delta)
		"dejar":
			# De costado, con el hombro del brazo que estira apuntando a la mesa.
			if _sirve:
				var cual: String = _orden[0]
				if not _empieza.has(cual) or _t > float(_empieza.get(_orden[1], 99.0)) - GIRAR_SEG:
					cual = _orden[1]
				var giro: float = _hueco_ang + PI + LADO[cual] * GIRO_SERVIR
				_modelo.rotation.y = lerp_angle(_modelo.rotation.y, giro, 1.0 - exp(-delta * 7.0))
			if _t >= _dur:
				_ruta.reverse()
				_cambiar("volver")
		"caminar":
			var dx := _x_obj - position.x
			var paso := signf(dx) * VEL_CAMINAR * delta
			# De costado: gira hacia donde camina y después vuelve a mirar al salón.
			_modelo.rotation.y = lerp_angle(_modelo.rotation.y, signf(dx) * PI / 2.0, 1.0 - exp(-delta * 8.0))
			if absf(dx) <= absf(paso):
				position.x = _x_obj
				_cambiar(_siguiente())
			else:
				position.x += paso
		_:
			if _espalda <= 0.0:
				_modelo.rotation.y = lerp_angle(_modelo.rotation.y, 0.0, 1.0 - exp(-delta * 6.0))
			if _t >= _dur:
				_cambiar(_siguiente())
	_atender(delta)
	_mirar(delta)
	_manos(delta)
	_cara(delta)


func _seguir_ruta(delta: float) -> void:
	if _ruta_i >= _ruta.size():
		if _estado == "ir":
			_cambiar("dejar")
		else:
			position = Vector3(X_PREPARA, 0, _z_casa)
			_ruta = PackedVector3Array()
			_soltar_todo()
			_cambiar("idle")
			entrega_terminada.emit()
		return
	# Si vuelve con las cosas (ya no correspondía), las baja atrás del mostrador.
	if _estado == "volver" and _ruta_i >= _ruta.size() - 1:
		_guardado = minf(_guardado + delta * 1.6, 1.0)
	if _paso_tapado() and _espera_paso < 10.0:
		_espera_paso += delta
		if _anim.current_animation != "parado_idle":
			_anim.play("parado_idle", 0.3)
		return
	if _anim.current_animation != "caminar":
		_anim.play("caminar", 0.3)
	var obj := _ruta[_ruta_i]
	var d := obj - position
	d.y = 0.0
	var paso := VEL_ENTREGA * delta
	if d.length() <= paso:
		position = obj
		_ruta_i += 1
	else:
		position += d.normalized() * paso
	if d.length() > 0.01:
		var giro := atan2(d.x, d.z)
		if _estrecho(position):
			giro = PI   # entre la barra y los respaldos pasa de costado, mirando a la barra
		_modelo.rotation.y = lerp_angle(_modelo.rotation.y, giro, 1.0 - exp(-delta * 10.0))


func _estrecho(p: Vector3) -> bool:
	return p.z < -1.5 and absf(p.x) < 0.95 and absf(_hueco_ang) > 2.85


func _siguiente() -> String:
	var r := randf()
	if r < 0.32:
		return "limpiar"
	if r < 0.5:
		return "servir"
	if r < 0.72:
		return "caminar"
	if r < 0.85:
		return "charlar"
	return "idle"


func _elegir_a_quien_mirar() -> void:
	_mirar_a = Vector3.INF
	var mesa = Juego.mesa
	if mesa == null or not ("personajes" in mesa):
		return
	var lista: Array = mesa.personajes.values()
	if lista.is_empty() or randf() < 0.2:
		return
	var p: Node3D = lista[randi() % lista.size()]
	_mirar_a = p.global_position + Vector3(0, 1.2, 0)
	_t_mirar = randf_range(1.5, 3.5)


## ¿Quién lo está llamando? Cada PC lo calcula con lo que ya sabe (adónde mira cada uno,
## si mueve la boca, qué gesto hace), así que no hace falta mandar nada por red.
func _atender(delta: float) -> void:
	_espera_todos = maxf(_espera_todos - delta, 0.0)
	for id in _espera.keys():
		_espera[id] = float(_espera[id]) - delta
	var mesa = Juego.mesa
	if mesa == null or not ("personajes" in mesa) or _skel == null:
		return
	var cab := _skel.global_transform * _skel.get_bone_global_pose(_skel.find_bone("head")).origin
	for id in mesa.personajes:
		var p = mesa.personajes[id]
		if p.explotado:
			_mirando_t.erase(id)
			continue
		var ojos: Vector3 = p.posicion_ojos()
		var hacia := (cab - ojos).normalized()
		var lo_mira: bool = p.direccion_mirada().angle_to(hacia) < MIRAR_ANGULO
		if not lo_mira:
			_mirando_t.erase(id)
			_hablando_t.erase(id)
			_gesto_visto.erase(id)
			continue
		_mirando_t[id] = float(_mirando_t.get(id, 0.0)) + delta
		if float(_mirando_t[id]) < MIRAR_SEG:
			continue
		if p.nivel_habla() > 0.15:
			_hablando_t[id] = float(_hablando_t.get(id, 0.0)) + delta
		var gesto: String = p.gesto_actual()
		var nuevo_gesto := gesto != "" and gesto != str(_gesto_visto.get(id, ""))
		_gesto_visto[id] = gesto
		if sirviendo() or _estado == "reir" or _espera_todos > 0.0 or float(_espera.get(id, 0.0)) > 0.0:
			continue
		if nuevo_gesto:
			_responder(id, p, gesto)
		elif float(_hablando_t.get(id, 0.0)) >= HABLAR_SEG:
			_responder(id, p, "")


func _responder(id: int, p: Node3D, gesto: String) -> void:
	_espera[id] = ESPERA_MISMO
	_espera_todos = ESPERA_TODOS
	_hablando_t.erase(id)
	_respuestas += 1
	# Misma "suerte" en todas las PCs para la misma persona y la misma vez
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([id, _respuestas])
	_mirar_a = p.posicion_ojos()
	_t_mirar = 3.0
	var donde := global_position + Vector3(0, 1.7, 0)
	match gesto:
		"fuck", "coger":
			# Se ofende: niega, se da vuelta y sigue con lo suyo
			_sacude = 1.2
			Sonidos.tocar_en("hum_no", donde, -4.0)
			get_tree().create_timer(1.2).timeout.connect(func(): _espalda = 3.5)
		"saludo", "like":
			_asiente = 1.0
			Sonidos.tocar_en("hum_si", donde, -6.0)
		"cuernos":
			_cambiar("charlar")
			_asiente = 2.0
			if _anim:
				_anim.speed_scale = 2.2
		"senalar", "manito":
			_cambiar("idle")
			_mirar_a = p.posicion_ojos()
			Sonidos.tocar_en("hum_que", donde, -5.0)
		_:
			# Le pidieron algo hablando: nunca trae nada.
			match rng.randi() % 4:
				0:  # "sí, sí, ya va"… y sigue limpiando el mismo vaso
					_asiente = 1.0
					Sonidos.tocar_en("hum_si", donde, -6.0)
					get_tree().create_timer(1.1).timeout.connect(func():
						if not sirviendo():
							_cambiar("limpiar"))
				1:  # no, no
					_sacude = 1.0
					Sonidos.tocar_en("hum_no", donde, -5.0)
				2:  # ¿eh? te mira como si no entendiera
					_cambiar("idle")
					_mirar_a = p.posicion_ojos()
					_t_mirar = 2.5
					Sonidos.tocar_en("hum_que", donde, -5.0)
				3:  # se hace el boludo: se da vuelta
					_espalda = 3.0
					Sonidos.tocar_en("hum_si", donde, -10.0)


func _mirar(delta: float) -> void:
	if _mod == null:
		return
	var obj := Vector2.ZERO
	if _mirar_a != Vector3.INF and _estado != "caminar":
		var cab := _skel.global_transform * _skel.get_bone_global_pose(_skel.find_bone("head")).origin
		var d := _modelo.global_transform.basis.inverse() * (_mirar_a - cab)
		obj = Vector2(clampf(atan2(d.x, d.z), -1.1, 1.1), clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.6, 0.5))
		_t_mirar -= delta
		if _t_mirar <= 0.0 and _estado in ["idle", "limpiar"]:
			_elegir_a_quien_mirar()
	if _espalda > 0.0:
		obj = Vector2.ZERO
	_mirada = _mirada.lerp(obj, 1.0 - exp(-delta * 4.0))
	var extra := Vector2.ZERO
	if _sacude > 0.0:
		_sacude = maxf(_sacude - delta, 0.0)
		extra.x = sin(_sacude * 22.0) * 0.28 * minf(_sacude * 2.0, 1.0)
	if _asiente > 0.0:
		_asiente = maxf(_asiente - delta, 0.0)
		extra.y = -absf(sin(_asiente * 12.0)) * 0.22 * minf(_asiente * 2.0, 1.0)
	_mod.yaw = _mirada.x + extra.x
	_mod.pitch = _mirada.y + extra.y
	# Darse vuelta (de espaldas a la mesa) un rato
	if _espalda > 0.0 and _estado in ["idle", "limpiar", "servir", "charlar"]:
		_espalda = maxf(_espalda - delta, 0.0)
		_modelo.rotation.y = lerp_angle(_modelo.rotation.y, PI if _espalda > 0.4 else 0.0, 1.0 - exp(-delta * 5.0))


func _cara(delta: float) -> void:
	if _malla == null:
		return
	_prox_parpadeo -= delta
	if _prox_parpadeo <= 0.0:
		_parpadeo = 0.16
		_prox_parpadeo = randf_range(2.0, 5.0)
	_parpadeo = maxf(_parpadeo - delta, 0.0)
	var ojos := 1.0 - absf(_parpadeo - 0.08) / 0.08 if _parpadeo > 0.0 else 0.0
	var riendo := 1.0 if _estado == "reir" else 0.0
	_forma("blink_L", maxf(ojos, riendo * 0.75))
	_forma("blink_R", maxf(ojos, riendo * 0.75))
	_forma("squint", riendo)


func _forma(nombre: String, valor: float) -> void:
	var i := _malla.find_blend_shape_by_name(nombre)
	if i >= 0:
		_malla.set_blend_shape_value(i, valor)


## Alguien explotó: lo mira, se ríe y después sigue con lo suyo.
func reaccionar_explosion(donde: Vector3) -> void:
	if sirviendo():
		get_tree().create_timer(0.5).timeout.connect(func(): Sonidos.tocar("risa", -4.0))
		return
	_mirar_a = donde + Vector3(0, 0.9, 0)
	_t_mirar = 99.0
	_cambiar("reir")
	get_tree().create_timer(0.5).timeout.connect(func(): Sonidos.tocar("risa", -4.0))
