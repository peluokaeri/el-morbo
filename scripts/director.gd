extends RefCounted
## Cámara 4 del espectador: un "director" que corta como en una serie.
## - Por defecto encuadra al del turno (si el minijuego tiene turnos).
## - Si alguien habla sostenido un par de segundos, corta a esa persona. Si hablan varios a la
##   vez, o nadie, plano general de la mesa.
## - A alguien se le hincha la cabeza: va ahí de una (la explosión no se la pierde nadie).
## - Cada plano dura un mínimo, y si uno dura mucho cambia para que no aburra.

const PLANO_MIN := 3.5        ## segundos mínimos antes de cortar
const PLANO_MAX := 11.0       ## después de esto busca otro plano
const HABLA_SOSTENIDA := 1.2  ## segundos hablando para que la cámara lo siga
const UMBRAL_BOCA := 0.15

var mesa: Node = null
var _plano := {"tipo": "", "id": 0}
var _t := 0.0                 ## tiempo en el plano actual
var _habla := {}              ## id -> segundos hablando (con olvido)
var _lado := 1.0              ## de qué lado del personaje se pone la cámara (variedad)
var _inflados_vistos := {}
var _ang := 0.0


func _init(m: Node) -> void:
	mesa = m


func reiniciar() -> void:
	_plano = {"tipo": "", "id": 0}
	_t = 0.0


## Nombre del plano para el cartel ("Pelu", "la mesa").
func descripcion() -> String:
	if _plano["tipo"] == "persona":
		return Red.nombre_de(_plano["id"])
	return "la mesa"


func actualizar(delta: float, cam: Camera3D) -> void:
	_t += delta
	_ang += delta * 0.04
	var personajes: Dictionary = mesa.personajes
	for id in personajes:
		var p = personajes[id]
		var hablando: bool = p._boca_voz > UMBRAL_BOCA and not p.explotado
		_habla[id] = (_habla.get(id, 0.0) + delta) if hablando else maxf(_habla.get(id, 0.0) - delta * 1.5, 0.0)
	# Urgente: alguien se está inflando
	for id in personajes:
		var p = personajes[id]
		if p._inflando >= 0.0 and not p.explotado and not _inflados_vistos.has(id):
			_inflados_vistos[id] = true
			_cortar({"tipo": "explota", "id": id})
		elif p._inflando < 0.0 and not p.explotado:
			_inflados_vistos.erase(id)
	if _plano["tipo"] == "explota" and _t < 5.0:
		_encuadrar(cam, delta)
		return
	var deseado := _elegir(personajes)
	if _plano["tipo"] == "" or (_t >= PLANO_MIN and deseado != _plano) or _t >= PLANO_MAX:
		if _t >= PLANO_MAX and deseado == _plano:
			# Mucho tiempo en lo mismo: plano general o alguien al azar, para que respire
			deseado = {"tipo": "general", "id": 0} if _plano["tipo"] == "persona" else _alguien_al_azar(personajes)
		if deseado != _plano or _plano["tipo"] == "":
			_cortar(deseado)
		else:
			_t = 0.0
	_encuadrar(cam, delta)


func _elegir(personajes: Dictionary) -> Dictionary:
	var hablan: Array = []
	for id in _habla:
		if _habla[id] >= HABLA_SOSTENIDA and personajes.has(id):
			hablan.append(id)
	if hablan.size() == 1:
		return {"tipo": "persona", "id": hablan[0]}
	if hablan.size() >= 2:
		return {"tipo": "general", "id": 0}
	var mj = mesa.minijuego
	if mj != null and mj.has_method("jugador_de_turno"):
		var t: int = mj.jugador_de_turno()
		if t != 0 and personajes.has(t) and not personajes[t].explotado:
			return {"tipo": "persona", "id": t}
	return {"tipo": "general", "id": 0} if _plano["tipo"] != "general" or _t < PLANO_MAX else _alguien_al_azar(personajes)


func _alguien_al_azar(personajes: Dictionary) -> Dictionary:
	var vivos: Array = []
	for id in personajes:
		if not personajes[id].explotado and id != _plano["id"]:
			vivos.append(id)
	if vivos.is_empty():
		return {"tipo": "general", "id": 0}
	return {"tipo": "persona", "id": vivos.pick_random()}


func _cortar(nuevo: Dictionary) -> void:
	_plano = nuevo
	_t = 0.0
	_lado = -_lado
	mesa._actualizar_controles()


func _encuadrar(cam: Camera3D, _delta: float) -> void:
	var p = mesa.personajes.get(_plano["id"])
	if _plano["tipo"] in ["persona", "explota"] and p != null:
		var ojos: Vector3 = p.posicion_ojos()
		var al_centro := Vector3(-ojos.x, 0.0, -ojos.z).normalized()
		var costado := al_centro.cross(Vector3.UP)
		# Acercamiento lento durante el plano (y más abierto si va a explotar)
		var lejos := 1.9 if _plano["tipo"] == "explota" else lerpf(1.7, 1.45, clampf(_t / 8.0, 0.0, 1.0))
		var pos := ojos + al_centro * lejos + costado * (0.38 * _lado) + Vector3(0, 0.06, 0)
		cam.global_transform = Transform3D(Basis(), pos).looking_at(ojos - Vector3(0, 0.12, 0), Vector3.UP)
		cam.fov = 42.0
	else:
		# Plano general: vuelta lenta alrededor de la mesa, desde arriba
		var a := _ang + 0.6
		var pos := Vector3(sin(a) * 3.1, 2.35, cos(a) * 3.0)
		cam.global_transform = Transform3D(Basis(), pos).looking_at(Vector3(0, 0.75, 0), Vector3.UP)
		cam.fov = 55.0
