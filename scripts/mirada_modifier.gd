class_name MiradaModifier
extends SkeletonModifier3D
## Gira cuello, cabeza y pecho del personaje hacia donde mira el jugador,
## encima de la animación "sentado_idle". También puede achicar la cabeza
## a casi nada (para el jugador local en primera persona, así no se ve su propia cara).
##
## yaw/pitch están en el espacio del personaje que mira hacia -Z; el modelo
## de Blender mira hacia +Z, por eso el pitch va invertido.

var yaw := 0.0
var pitch := 0.0
var ocultar_cabeza := false

var _pecho := -1
var _cuello := -1
var _cabeza := -1


func _ready() -> void:
	var sk := get_skeleton()
	if sk:
		_pecho = sk.find_bone("chest")
		_cuello = sk.find_bone("neck")
		_cabeza = sk.find_bone("head")


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _cabeza < 0:
		return
	var y_cabeza := clampf(yaw, -1.3, 1.3)
	_girar(sk, _pecho, yaw * 0.22, pitch * 0.1)
	_girar(sk, _cuello, y_cabeza * 0.4, pitch * 0.4)
	_girar(sk, _cabeza, y_cabeza * 0.5, pitch * 0.55)
	if ocultar_cabeza:
		var gp := sk.get_bone_global_pose(_cabeza)
		sk.set_bone_global_pose(_cabeza, Transform3D(gp.basis * Basis.from_scale(Vector3.ONE * 0.001), gp.origin))


func _girar(sk: Skeleton3D, hueso: int, y: float, p: float) -> void:
	if hueso < 0:
		return
	var gp := sk.get_bone_global_pose(hueso)
	var giro := Basis(Vector3.UP, y) * Basis(Vector3.RIGHT, -p)
	sk.set_bone_global_pose(hueso, Transform3D(giro * gp.basis, gp.origin))
