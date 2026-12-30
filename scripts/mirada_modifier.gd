class_name MiradaModifier
extends SkeletonModifier3D
## Pose del personaje encima de la animación "sentado_idle":
## - Gira pecho, cuello y cabeza hacia donde mira el jugador.
## - Pone las manos donde diga el personaje (IK de dos huesos: brazo y antebrazo),
##   así quedan apoyadas sobre la mesa o agarrando el papel.
## - Dobla los dedos (apoyados en la mesa, o en pinza sosteniendo la hoja).
## - Puede achicar cuello y cabeza a casi nada (jugador local en primera persona).
##
## Los objetivos de las manos vienen en coordenadas del Personaje (que mira a -Z).
## El modelo de Blender mira a +Z, por eso el pitch va invertido.

const DEDOS := ["indice", "medio", "anular", "menique", "pulgar"]
const FALANGES := [1.0, 1.1, 0.8]   ## cuánto se dobla cada falange (de la base a la punta)

var personaje: Node3D = null
var yaw := 0.0
## Gestos: cuánto gira el pecho junto con la mirada (0 = casi nada, 1 = los hombros miran adonde mirás),
## así el brazo sale derecho para adelante aunque mires al costado.
var giro_torso := 0.0
var pitch := 0.0
var ocultar_cabeza := false
## Muerte: la cabeza se hincha (escala), después desaparece y el cuerpo se desploma sobre la mesa.
var escala_cabeza := Vector3.ONE
var sin_cabeza := false
const BAJA_CORTE := 0.35    ## sin cabeza: dónde queda lo que era la cabeza (0 = base del cuello, 1 = arriba)
var desplome := 0.0            ## 0 = sentado derecho, 1 = tirado sobre la mesa

## Objetivos de las muñecas y de los codos (espacio del personaje).
var usar_ik := true
## Cuánto manda el IK sobre la animación en cada brazo (el bartender lo usa solo cuando lleva algo).
var peso_ik_r := 1.0
var peso_ik_l := 1.0
## Inclinar el tronco: hacia dónde (espacio del modelo, X y Z) y cuánto (largo, radianes). La cabeza queda derecha.
var inclina := Vector2.ZERO
var mano_r := Vector3.ZERO
var mano_l := Vector3.ZERO
var codo_r := Vector3(0.5, 0.5, 0.3)
var codo_l := Vector3(-0.5, 0.5, 0.3)
## Dedos (índice, medio, anular, meñique, pulgar): cuánto se cierran hacia la palma (radianes por falange).
var dedos_r := [0.0, 0.0, 0.0, 0.0, 0.0]
var dedos_l := [0.0, 0.0, 0.0, 0.0, 0.0]
## Orientación forzada de cada mano (gestos), en espacio del personaje: columna Y = hacia dónde apuntan
## los dedos, Z = hacia dónde mira la palma (el pulgar queda en +X en la derecha y en -X en la izquierda).
var orient_r := Basis()
var orient_l := Basis()
var peso_orient_r := 0.0
var peso_orient_l := 0.0
## Gestos: cuánto se parte de los dedos estirados (pose de reposo) en vez de la animación (0..1),
## y cuánto se abre cada dedo hacia el meñique (radianes, negativo = hacia el pulgar).
## Un valor de dedos_r/l puede ser un número (se reparte en las 3 falanges) o un Vector3 (una por falange).
var dedos_abs_r := 0.0
var dedos_abs_l := 0.0
var abre_r := [0.0, 0.0, 0.0, 0.0, 0.0]
var abre_l := [0.0, 0.0, 0.0, 0.0, 0.0]
## Ahuecar la mano derecha: cuánto se corre la base de cada dedo (metros del modelo, ejes de la mano: X hacia
## el pulgar, Y hacia los dedos, Z afuera de la palma). Vacío = nada. Sin esto, la palma queda plana como una
## tabla y las cinco puntas no llegan a juntarse (el montoncito).
var ahueca_r: Array = []

## Dónde quedó de verdad la muñeca derecha (espacio del personaje), por si el brazo no llega.
var mano_final_r := Vector3.ZERO
## Pinza de la mano derecha (pose de "agarrar_papel" del modelo): hueso -> rotación, y cuánto se aplica.
var pose_pinza: Dictionary = {}
var peso_pinza := 0.0
## Punto entre la punta del pulgar y la del índice derecho (espacio del personaje).
var pinza_final_r := Vector3.ZERO

var _huesos := {}


## Primera persona: cuánto se pueden estirar los brazos propios (solo los ve el que juega) para que
## un gesto quede adelante de la cámara aunque el personaje tenga brazos cortos. 1 = nada.
var estira_brazos := 1.0


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for n in ["spine", "chest", "neck", "head", "upper_arm.R", "forearm.R", "hand.R", "upper_arm.L", "forearm.L", "hand.L"]:
		_huesos[n] = sk.find_bone(n)
	for lado in ["R", "L"]:
		for d in DEDOS:
			for f in 3:
				var n := "%s_0%d.%s" % [d, f + 1, lado]
				_huesos[n] = sk.find_bone(n)


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _huesos.get("head", -1) < 0:
		return
	if absf(desplome) > 0.001:
		_girar(sk, _huesos.get("spine", -1), 0.0, -0.6 * desplome)
		_girar(sk, _huesos["chest"], 0.0, -0.55 * desplome)
		_girar(sk, _huesos["neck"], 0.0, -0.4 * desplome)
	if inclina.length_squared() > 0.000001:
		var eje := Vector3.UP.cross(Vector3(inclina.x, 0, inclina.y).normalized())
		_volcar(sk, _huesos.get("spine", -1), eje, inclina.length() * 0.55)
		_volcar(sk, _huesos["chest"], eje, inclina.length() * 0.45)
		_volcar(sk, _huesos["neck"], eje, inclina.length() * -0.8)
	var y_cabeza := clampf(yaw, -1.3, 1.3)
	var extra := clampf(giro_torso, 0.0, 1.0) * 0.5
	_girar(sk, _huesos["chest"], clampf(yaw, -1.6, 1.6) * 0.22 + clampf(yaw, -1.2, 1.2) * extra, pitch * 0.1)
	_girar(sk, _huesos["neck"], y_cabeza * (0.4 - extra), pitch * 0.4)
	_girar(sk, _huesos["head"], y_cabeza * 0.5, pitch * 0.55)
	if sin_cabeza or escala_cabeza != Vector3.ONE:
		var gh := sk.get_bone_global_pose(_huesos["head"])
		# Sin cabeza: antes se achicaba a un punto arriba del cuello y los vértices del cuello que también
		# siguen a la cabeza se estiraban hasta ahí (un embudo con la textura estirada). Ahora el punto va
		# adentro del cuello: esos vértices se meten para adentro y el muñón de sangre tapa el agujero.
		var esc := Vector3.ONE * 0.001 if sin_cabeza else escala_cabeza
		var donde := gh.origin
		if sin_cabeza and _huesos.get("neck", -1) >= 0:
			donde = sk.get_bone_global_pose(_huesos["neck"]).origin.lerp(gh.origin, BAJA_CORTE)
		sk.set_bone_global_pose(_huesos["head"], Transform3D(gh.basis * Basis.from_scale(esc), donde))
	if usar_ik and personaje != null:
		var a_skel := sk.global_transform.affine_inverse() * personaje.global_transform
		if peso_ik_r > 0.001:
			var final_r := _brazo(sk, "R", a_skel * mano_r, a_skel * codo_r, peso_ik_r)
			mano_final_r = a_skel.affine_inverse() * final_r
		if peso_ik_l > 0.001:
			_brazo(sk, "L", a_skel * mano_l, a_skel * codo_l, peso_ik_l)
		_orientar(sk, "hand.R", a_skel.basis, orient_r, peso_orient_r)
		_orientar(sk, "hand.L", a_skel.basis, orient_l, peso_orient_l)
	for i in DEDOS.size():
		_dedo(sk, DEDOS[i], "R", dedos_r[i], dedos_abs_r, abre_r[i])
		if not ahueca_r.is_empty():
			var base: int = _huesos.get(DEDOS[i] + "_01.R", -1)
			if base >= 0:
				sk.set_bone_pose_position(base, sk.get_bone_pose_position(base) + (ahueca_r[i] as Vector3) * dedos_abs_r)
		_dedo(sk, DEDOS[i], "L", dedos_l[i], dedos_abs_l, -abre_l[i])
	if peso_pinza > 0.001:
		for i in pose_pinza:
			sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(pose_pinza[i], peso_pinza))
	if personaje != null:
		var punta_i := _punta(sk, "indice")
		var punta_p := _punta(sk, "pulgar")
		if punta_i != Vector3.INF and punta_p != Vector3.INF:
			var a_pers := personaje.global_transform.affine_inverse() * sk.global_transform
			pinza_final_r = a_pers * ((punta_i + punta_p) * 0.5)
	if ocultar_cabeza:
		# Primera persona: desaparece la cabeza (no el cuello). Antes se achicaba el cuello y la franja
		# del cuello de la ropa (mitad pecho, mitad cuello) se estiraba hasta un punto: quedaba un embudo.
		# Ahora la cabeza se achica a nada y se mete en la base del cuello, adentro del cuerpo.
		var cabeza: int = _huesos.get("head", -1)
		if cabeza >= 0:
			var base := sk.get_bone_global_pose(cabeza).origin
			var cuello: int = _huesos.get("neck", -1)
			if cuello >= 0:
				base = sk.get_bone_global_pose(cuello).origin
			var gp := sk.get_bone_global_pose(cabeza)
			sk.set_bone_global_pose(cabeza, Transform3D(gp.basis * Basis.from_scale(Vector3.ONE * 0.001), base))


func _girar(sk: Skeleton3D, hueso: int, y: float, p: float) -> void:
	if hueso < 0:
		return
	var gp := sk.get_bone_global_pose(hueso)
	var giro := Basis(Vector3.UP, y) * Basis(Vector3.RIGHT, -p)
	sk.set_bone_global_pose(hueso, Transform3D(giro * gp.basis, gp.origin))


func _volcar(sk: Skeleton3D, hueso: int, eje: Vector3, ang: float) -> void:
	if hueso < 0:
		return
	var gp := sk.get_bone_global_pose(hueso)
	sk.set_bone_global_pose(hueso, Transform3D(Basis(eje, ang) * gp.basis, gp.origin))


## IK analítico de dos huesos (hombro-codo-muñeca) con un punto de referencia para el codo.
func _brazo(sk: Skeleton3D, lado: String, objetivo: Vector3, polo: Vector3, peso: float = 1.0) -> Vector3:
	var b1: int = _huesos["upper_arm." + lado]
	var b2: int = _huesos["forearm." + lado]
	var b3: int = _huesos["hand." + lado]
	if b1 < 0 or b2 < 0 or b3 < 0:
		return objetivo
	var g1 := sk.get_bone_global_pose(b1)
	var g2 := sk.get_bone_global_pose(b2)
	var g3 := sk.get_bone_global_pose(b3)
	if peso < 0.999:
		objetivo = g3.origin.lerp(objetivo, peso)
		polo = g2.origin.lerp(polo, peso)
	var s := g1.origin
	var l1 := s.distance_to(g2.origin)
	var l2 := g2.origin.distance_to(g3.origin)
	var al := objetivo - s
	if al.length() < 0.001:
		return objetivo
	var d := clampf(al.length(), absf(l1 - l2) + 0.001, (l1 + l2 - 0.002) * maxf(estira_brazos, 1.0))
	var sf := maxf(d / (l1 + l2 - 0.002), 1.0)
	l1 *= sf
	l2 *= sf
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
	if sf > 1.0001:
		sk.set_bone_global_pose(b2, Transform3D(g2.basis, codo))   # brazo estirado: el codo se corre
		g2 = sk.get_bone_global_pose(b2)
	g3 = sk.get_bone_global_pose(b3)
	var q2 := Quaternion((g3.origin - g2.origin).normalized(), (mano - g2.origin).normalized())
	sk.set_bone_global_pose(b2, Transform3D(Basis(q2) * g2.basis, g2.origin))
	if sf > 1.0001:
		g3 = sk.get_bone_global_pose(b3)
		sk.set_bone_global_pose(b3, Transform3D(g3.basis, mano))
	return mano


func _orientar(sk: Skeleton3D, hueso: String, a_skel: Basis, orient: Basis, peso: float) -> void:
	var i: int = _huesos.get(hueso, -1)
	if i < 0 or peso < 0.001:
		return
	peso = clampf(peso, 0.0, 1.0)
	var lado := hueso.right(1)
	var gp := sk.get_bone_global_pose(i)
	var actual := gp.basis.orthonormalized()
	var obj := (a_skel.orthonormalized() * orient).orthonormalized()
	# Lo que falta girar = torsión (sobre el eje del antebrazo) y después doblez de la muñeca.
	var q := Quaternion(obj * actual.inverse()).normalized()
	var eje := actual.y.normalized()   # el hueso de la mano apunta por Y (hacia los dedos)
	var tors := 2.0 * atan2(Vector3(q.x, q.y, q.z).dot(eje), q.w)
	# Desde la palma para abajo, el brazo gira media vuelta larga para un lado (palma para arriba, el
	# pulgar para afuera) y muy poco para el otro. Se elige la vuelta que haría un brazo de verdad.
	var signo := 1.0 if lado == "R" else -1.0
	tors = wrapf(tors * signo, -TORSION_ADENTRO, TAU - TORSION_ADENTRO)
	if tors > TORSION_AFUERA:
		tors = TORSION_AFUERA if tors - TORSION_AFUERA < TAU - TORSION_ADENTRO - tors else -TORSION_ADENTRO
	tors *= signo
	var doblez := _recortar((q * Quaternion(eje, tors).inverse()).normalized(), DOBLEZ_MAX)
	tors *= peso
	doblez = Quaternion().slerp(doblez, peso)
	# La muñeca sola gira hasta TORSION_MAX: con más, la piel quedaba como un hilo (Gustavo saludando,
	# partida de 2026-12-28). Lo que pasa de ahí lo giran el antebrazo y el brazo, como en una persona.
	# Antes se perdía: la palma quedaba al revés y los gestos mostraban la mano de atrás (pelu, 2026-12-30).
	var resto := tors - clampf(tors, -TORSION_MAX, TORSION_MAX)
	if absf(resto) > 0.0001:
		var b1: int = _huesos["upper_arm." + lado]
		var b2: int = _huesos["forearm." + lado]
		var g1 := sk.get_bone_global_pose(b1)
		var g2 := sk.get_bone_global_pose(b2)
		var eje1 := (g2.origin - g1.origin).normalized()
		var eje2 := (gp.origin - g2.origin).normalized()
		sk.set_bone_global_pose(b1, Transform3D(Basis(eje1, resto * TORSION_BRAZO) * g1.basis, g1.origin))
		sk.set_bone_global_pose(b2, Transform3D(Basis(eje2, resto) * g2.basis, g2.origin))
	sk.set_bone_global_pose(i, Transform3D(Basis(doblez * Quaternion(eje, tors)) * gp.basis, gp.origin))


const TORSION_MAX := 0.8        ## giro de la muñeca sola sobre el eje del antebrazo (rad)
const TORSION_AFUERA := 3.3     ## giro de todo el brazo desde la palma para abajo hasta la palma para arriba
const TORSION_ADENTRO := 1.2    ## ídem para el otro lado
const TORSION_BRAZO := 0.45     ## qué parte de lo que gira el antebrazo arranca ya desde el hombro
const DOBLEZ_MAX := 1.3         ## doblar la mano para arriba/abajo/los costados (rad)


func _recortar(q: Quaternion, maximo: float) -> Quaternion:
	if q.w < 0.0:
		q = -q
	var ang := 2.0 * acos(clampf(q.w, -1.0, 1.0))
	if ang <= maximo or ang < 1e-5:
		return q
	return Quaternion(q.get_axis().normalized(), maximo)


## Punta aproximada de un dedo derecho (espacio del esqueleto).
func _punta(sk: Skeleton3D, dedo: String) -> Vector3:
	var b2: int = _huesos.get("%s_02.R" % dedo, -1)
	var b3: int = _huesos.get("%s_03.R" % dedo, -1)
	if b2 < 0 or b3 < 0:
		return Vector3.INF
	var o2 := sk.get_bone_global_pose(b2).origin
	var o3 := sk.get_bone_global_pose(b3).origin
	return o3 + (o3 - o2) * 0.8


## Dobla las 3 falanges de un dedo sobre su eje X local (positivo cierra hacia la palma).
## absoluto = cuánto se parte de la pose de reposo (dedo estirado) en vez de la animación.
## abre = giro de la primera falange sobre su Z (abre o junta el dedo con los de al lado).
func _dedo(sk: Skeleton3D, dedo: String, lado: String, valor, absoluto: float, abre: float) -> void:
	var curl: Vector3 = Vector3(float(valor) * FALANGES[0], float(valor) * FALANGES[1], float(valor) * FALANGES[2]) if not (valor is Vector3) else valor
	if curl.length_squared() < 0.000001 and absoluto < 0.001 and absf(abre) < 0.001:
		return
	for f in 3:
		var i: int = _huesos.get("%s_0%d.%s" % [dedo, f + 1, lado], -1)
		if i < 0:
			continue
		var pose := sk.get_bone_pose_rotation(i)
		if absoluto > 0.001:
			pose = pose.slerp(sk.get_bone_rest(i).basis.get_rotation_quaternion(), clampf(absoluto, 0.0, 1.0))
		if f == 0 and absf(abre) > 0.001:
			pose = pose * Quaternion(Vector3.BACK, abre)
		sk.set_bone_pose_rotation(i, pose * Quaternion(Vector3.RIGHT, curl[f]))
