class_name MiradaModifier
extends SkeletonModifier3D
## Pose del personaje encima de la animación "sentado_idle":
## - Gira pecho, cuello y cabeza hacia donde mira el jugador.
## - Pone las manos donde diga el personaje (IK de dos huesos: brazo y antebrazo),
##   así quedan apoyadas sobre la mesa, cruzadas, en el mentón o agarrando el papel.
## - Mueve los dedos (golpecitos en la mesa).
## - Puede achicar la cabeza a casi nada (jugador local en primera persona).
##
## Los objetivos de las manos vienen en coordenadas del Personaje (que mira a -Z).
## El modelo de Blender mira a +Z, por eso el pitch va invertido.

const DEDOS := ["indice", "medio", "anular", "menique"]

var personaje: Node3D = null
var yaw := 0.0
var pitch := 0.0
var ocultar_cabeza := false

## Objetivos de las muñecas y de los codos (espacio del personaje).
var usar_ik := true
var mano_r := Vector3.ZERO
var mano_l := Vector3.ZERO
var codo_r := Vector3(0.5, 0.5, 0.3)
var codo_l := Vector3(-0.5, 0.5, 0.3)
## Dedos: valor por dedo (positivo = baja la punta, negativo = la levanta)
var dedos_r := [0.0, 0.0, 0.0, 0.0]
var dedos_l := [0.0, 0.0, 0.0, 0.0]

var _huesos := {}


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for n in ["chest", "neck", "head", "upper_arm.R", "forearm.R", "hand.R", "upper_arm.L", "forearm.L", "hand.L"]:
		_huesos[n] = sk.find_bone(n)
	for lado in ["R", "L"]:
		for d in DEDOS:
			_huesos["%s.%s" % [d, lado]] = sk.find_bone("%s.%s" % [d, lado])


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _huesos.get("head", -1) < 0:
		return
	var y_cabeza := clampf(yaw, -1.3, 1.3)
	_girar(sk, _huesos["chest"], yaw * 0.22, pitch * 0.1)
	_girar(sk, _huesos["neck"], y_cabeza * 0.4, pitch * 0.4)
	_girar(sk, _huesos["head"], y_cabeza * 0.5, pitch * 0.55)
	if usar_ik and personaje != null:
		var a_skel := sk.global_transform.affine_inverse() * personaje.global_transform
		_brazo(sk, "R", a_skel * mano_r, a_skel * codo_r)
		_brazo(sk, "L", a_skel * mano_l, a_skel * codo_l)
	for i in DEDOS.size():
		_dedo(sk, "%s.R" % DEDOS[i], dedos_r[i])
		_dedo(sk, "%s.L" % DEDOS[i], dedos_l[i])
	if ocultar_cabeza:
		var gp := sk.get_bone_global_pose(_huesos["head"])
		sk.set_bone_global_pose(_huesos["head"], Transform3D(gp.basis * Basis.from_scale(Vector3.ONE * 0.001), gp.origin))


func _girar(sk: Skeleton3D, hueso: int, y: float, p: float) -> void:
	if hueso < 0:
		return
	var gp := sk.get_bone_global_pose(hueso)
	var giro := Basis(Vector3.UP, y) * Basis(Vector3.RIGHT, -p)
	sk.set_bone_global_pose(hueso, Transform3D(giro * gp.basis, gp.origin))


## IK analítico de dos huesos (hombro-codo-muñeca) con un punto de referencia para el codo.
func _brazo(sk: Skeleton3D, lado: String, objetivo: Vector3, polo: Vector3) -> void:
	var b1: int = _huesos["upper_arm." + lado]
	var b2: int = _huesos["forearm." + lado]
	var b3: int = _huesos["hand." + lado]
	if b1 < 0 or b2 < 0 or b3 < 0:
		return
	var g1 := sk.get_bone_global_pose(b1)
	var g2 := sk.get_bone_global_pose(b2)
	var g3 := sk.get_bone_global_pose(b3)
	var s := g1.origin
	var l1 := s.distance_to(g2.origin)
	var l2 := g2.origin.distance_to(g3.origin)
	var al := objetivo - s
	if al.length() < 0.001:
		return
	var d := clampf(al.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.002)
	var dir := al.normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var pv := polo - s
	pv = (pv - dir * pv.dot(dir)).normalized()
	var codo := s + dir * a + pv * h
	var mano := s + dir * d
	var q1 := Quaternion((g2.origin - s).normalized(), (codo - s).normalized())
	sk.set_bone_global_pose(b1, Transform3D(Basis(q1) * g1.basis, s))
	g2 = sk.get_bone_global_pose(b2)
	g3 = sk.get_bone_global_pose(b3)
	var q2 := Quaternion((g3.origin - g2.origin).normalized(), (mano - g2.origin).normalized())
	sk.set_bone_global_pose(b2, Transform3D(Basis(q2) * g2.basis, g2.origin))


func _dedo(sk: Skeleton3D, nombre: String, valor: float) -> void:
	var i: int = _huesos.get(nombre, -1)
	if i < 0 or absf(valor) < 0.001:
		return
	var gp := sk.get_bone_global_pose(i)
	sk.set_bone_global_pose(i, Transform3D(gp.basis * Basis(Vector3.BACK, valor * 0.9), gp.origin))
