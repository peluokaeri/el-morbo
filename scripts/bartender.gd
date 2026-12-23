extends Node3D
## Crazy Music, el bartender: atrás del mostrador lava vasos, sirve tragos, camina y mira a la mesa.
## Cuando a alguien le explota la cabeza se caga de risa mirándolo y después se pone a hacer otra cosa.
## Lo que hace solo es decorado (cada PC lo anima por su cuenta). Cuando alguien gana, el host
## le pide una entrega (entregar): prepara el trago, lo lleva hasta la mesa y vuelve, con el mismo
## recorrido y tiempos en todas las PCs, así todos lo ven igual.

signal entrega_terminada

const ESCENA := "res://personajes/crazy_music.glb"
const ESCALA := 1.65
const VEL_CAMINAR := 0.55
const PROPS := {
	"limpiar_vaso": ["prop_vaso", "prop_trapo"],
	"servir_trago": ["prop_coctelera"],
}

const VEL_ENTREGA := 1.3        ## m/s caminando con el trago
const PREPARAR_SEG := 2.8        ## va hasta la punta del mostrador y prepara
const DEJAR_SEG := 1.3           ## lo apoya en la mesa
const RADIO_VUELTA := 2.15       ## camina alrededor de la mesa a esta distancia del centro
const X_SALIDA := 1.45           ## por dónde sale de atrás del mostrador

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
var _al_llegar: Callable
var _destino := Vector3.ZERO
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
		_skel.add_child(_mod)
	_z_casa = position.z
	_cambiar("idle")


func sirviendo() -> bool:
	return _estado in ["preparar", "ir", "dejar", "volver"]


## Le lleva el trago al que está en `destino` (posición del vaso en la mesa, base del personaje).
## al_llegar se llama cuando lo apoya. Tiempos fijos: todos lo ven igual.
func entregar(destino: Transform3D, al_llegar: Callable) -> void:
	if _modelo == null:
		al_llegar.call()
		get_tree().create_timer(0.1).timeout.connect(func(): entrega_terminada.emit())
		return
	_al_llegar = al_llegar
	_destino = destino.origin
	var parado := destino.origin + destino.basis.x * 0.34 + destino.basis.z * 0.38
	parado.y = 0.0
	var padre := get_parent() as Node3D
	var a_local := padre.global_transform.affine_inverse() if padre else Transform3D()
	parado = a_local * parado
	var salida := Vector3(X_SALIDA, 0, _z_casa)
	var frente := Vector3(X_SALIDA, 0, _z_casa + 1.35)
	_ruta = PackedVector3Array([salida, frente])
	var a0 := atan2(frente.x, frente.z)
	var a1 := atan2(parado.x, parado.z)
	var da := wrapf(a1 - a0, -PI, PI)
	var pasos := maxi(int(absf(da) / 0.25), 1)
	for i in range(0, pasos + 1):
		var a := a0 + da * float(i) / float(pasos)
		_ruta.append(Vector3(sin(a), 0, cos(a)) * RADIO_VUELTA)
	_ruta.append(parado)
	_desde_prep = position
	_cambiar("preparar")


func cancelar_entrega() -> void:
	if sirviendo():
		_al_llegar = Callable()
		_ruta = PackedVector3Array()
		position = Vector3(clampf(position.x, x_min, x_max), 0, _z_casa)
		_cambiar("idle")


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
			anim = "servir_trago"
			_dur = PREPARAR_SEG
			_mirar_a = Vector3.INF
		"ir", "volver":
			anim = "caminar"
			_dur = 999.0
			_ruta_i = 0
			_mirar_a = Vector3.INF
		"dejar":
			anim = "servir_trago"
			_dur = DEJAR_SEG
			_mirar_a = _destino + Vector3(0, 0.3, 0)
			_t_mirar = 99.0
	for p in _props.values():
		p.visible = false
	for nombre in PROPS.get(anim, []):
		if _props.has(nombre):
			_props[nombre].visible = true
	if estado in ["ir", "dejar"] and _props.has("prop_vaso"):
		_props["prop_vaso"].visible = true
		if _props.has("prop_coctelera"):
			_props["prop_coctelera"].visible = false
	if _anim and _anim.has_animation(anim):
		_anim.play(anim, 0.3)
		_anim.speed_scale = 1.8 if estado == "reir" else 1.0


func _process(delta: float) -> void:
	if _anim == null:
		return
	_t += delta
	match _estado:
		"preparar":
			# Primero va caminando hasta la punta del mostrador, después prepara.
			var k := clampf(_t / 1.0, 0.0, 1.0)
			var obj := Vector3(X_SALIDA - 0.5, 0, _z_casa)
			position = _desde_prep.lerp(obj, k * k * (3.0 - 2.0 * k))
			var dx := obj.x - _desde_prep.x
			var giro := (signf(dx) * PI / 2.0) if k < 1.0 and absf(dx) > 0.05 else 0.0
			_modelo.rotation.y = lerp_angle(_modelo.rotation.y, giro, 1.0 - exp(-delta * 8.0))
			if _t >= _dur:
				_cambiar("ir")
		"ir", "volver":
			_seguir_ruta(delta)
		"dejar":
			var d := _destino - global_position
			_modelo.rotation.y = lerp_angle(_modelo.rotation.y, atan2(d.x, d.z) - global_rotation.y, 1.0 - exp(-delta * 8.0))
			if _t >= _dur * 0.55 and _al_llegar.is_valid():
				var f := _al_llegar
				_al_llegar = Callable()
				if _props.has("prop_vaso"):
					_props["prop_vaso"].visible = false
				Sonidos.tocar_en("vaso", _destino, -4.0)
				f.call()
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
	_cara(delta)


func _seguir_ruta(delta: float) -> void:
	if _ruta_i >= _ruta.size():
		if _estado == "ir":
			_cambiar("dejar")
		else:
			position = Vector3(X_SALIDA - 0.5, 0, _z_casa)
			_ruta = PackedVector3Array()
			_cambiar("idle")
			entrega_terminada.emit()
		return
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
		_modelo.rotation.y = lerp_angle(_modelo.rotation.y, atan2(d.x, d.z), 1.0 - exp(-delta * 10.0))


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
