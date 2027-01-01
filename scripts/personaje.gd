extends Node3D
## Personaje sentado a la mesa, con su modelo de Blender (ver Catalogo).
## Mira hacia -Z (hacia el centro de la mesa), +X es su derecha.
##
## - La cabeza gira hacia donde mira el jugador (MiradaModifier, sincronizado por red).
## - Las manos van quietas, apoyadas en la mesa a los costados (IK), para no tapar el anotador.
## - En primera persona (jugador local) no se dibujan cabeza ni cuello y la cámara va un
##   poco adelante, así te ves el cuerpo y las manos sin cosas raras. Los demás te ven entero.
## - Adelante suyo, sobre la mesa, tiene un anotador. Para adivinar agarra la hoja
##   con la mano derecha y se la pone adelante de la cara (todos lo ven).
## - El papelito con el número va pegado a la frente (hueso "head").
## - Boca (jaw_open) con la voz, parpadeo y caras. La voz sale de su cabeza.

const SILLA_Z := 0.12           ## cuánto más atrás que el personaje está su silla
const MESA_Y := 0.805          ## altura de las muñecas apoyadas en el mantel

var peer_id := 0
var es_local := false
var ladeo := 0.0          ## evento "La silla coja": cuánto se inclina (radianes, + a su derecha)
var caido := 0.0          ## 0 a 1: se cayó de la silla y mira desde el piso
var caido_lado := 1.0     ## para qué lado se cae (+1 a su derecha, -1 a su izquierda)
var _t_piso := -1.0       ## segundos desde que tocó el piso (el rebote)
var _cadera_piso := Vector3(0.24, 0.0, 0.3)   ## dónde le queda la cadera
var _hacia_piso := Vector3.BACK   ## hacia dónde le queda la cabeza en el piso (elegido al caer)
var sueno := 0.0          ## 0 a 1: "Modorra", cabeza que se va para abajo
var parpados := 0.0       ## 0 a 1: "Modorra", párpados que se le van cerrando (lo ven todos)
var clave := ""

var _modelo: Node3D = null
var _skeleton: Skeleton3D = null
var _malla: MeshInstance3D = null
var _anim: AnimationPlayer = null
var _mod: MiradaModifier = null
var _cabeza_att: BoneAttachment3D = null
var _papel: Node3D
var _lbl_numero: Label3D
var _lbl_nombre: Label3D
var _confeti: GPUParticles3D
var _silla: Node3D
var _voz: AudioStreamPlayer3D
var _voz_cola: VozCola = null

# Anotador y hoja
var _anotador: Node3D
var _lbl_anotador: Label3D
var _lbl_intentos: Label3D
var _prompt: Label3D
var _hoja: Node3D
var _lbl_hoja_frente: Label3D
var _lbl_hoja_dorso: Label3D
var _estado_papel := ""        ## "", "agarrando", "leyendo", "mostrando", "dejando"
var _t_papel := 0.0

# Manos
const MANO_X := 0.34           ## qué tan abiertas quedan las manos sobre la mesa
const HOMBRO_NORMAL := 0.25   ## qué tan lejos del medio están los hombros de la mayoría (Gustavo: 0,32)
const MANO_MUERTO_X := 0.40   ## muerto sobre la mesa: qué tan abiertas quedan las manos
const ESPOSAS_X := 0.055       ## esposado: muñecas a esta distancia del centro
const ESPOSAS_ESCALA := 1.5    ## el mismo tamaño que el ítem de la ruleta
var esposado := false
var _esposas: Node3D
const DEDOS_MESA := [0.25, 0.3, 0.35, 0.4, 0.15]    ## relajados, apoyados en la mesa
const DEDOS_PAPEL := [0.55, 0.9, 1.0, 1.1, 0.45]    ## pinza: índice y pulgar agarran la hoja
const CAMARA_ADELANTE := 0.1
const HOJA := Vector2(0.24, 0.17)  ## tamaño de la hoja que se agarra   ## primera persona: la cámara va adelante de la cara
var _mano_r := Vector3.ZERO
var _mano_l := Vector3.ZERO
var _codo_r := Vector3.ZERO
var _codo_l := Vector3.ZERO
var _ojos_local := Vector3(0, 1.25, -0.05)
var _ojos_hueso := Vector3(0, 0.14, 0.1)   ## ojos relativos al hueso head (catálogo: "ojos")
var _z_mano := -0.38
var _z_pecho := -0.22
var _t := 0.0

var _mirada_obj := Vector2.ZERO

# Gestos con las manos (ruleta T). Posiciones de la muñeca en el marco de la mirada: x derecha, y arriba,
# z adelante. Con "estira": la posición sale del hombro: x e y en metros, z = fracción del largo del brazo
# (brazo casi derecho hacia adonde mirás, que se vea bien desde enfrente). dir = hacia dónde apuntan los dedos (el dorso de la mano), palma = hacia dónde mira la palma.
# dedos (índice, medio, anular, meñique, pulgar): número = cuánto se cierra todo el dedo, o [base, medio, punta].
# Los dedos parten estirados (no de la pose de la mesa). abre = separa el dedo hacia el meñique (negativo: hacia el pulgar).
const GESTO_SEG := 2.8
const PUNIO := [1.45, 1.55, 1.1]
const PULGAR_CRUZADO := [0.49, 0.25, 0.25]   ## el pulgar apoyado por delante de los dedos cerrados
const PULGAR_CRUZADO_ABRE := 1.05
const GESTO_YAW_MAX := 1.2   ## hasta dónde (radianes a cada lado) el gesto sigue a la cabeza
const GESTOS := {
	"fuck": {"nombre": "Fuck you",
		"r": {"pos": Vector3(0.05, -0.02, 0.9), "estira": true, "dir": Vector3(0, 1, 0.15), "palma": Vector3(0, 0, -1), "dedos": [PUNIO, 0.0, PUNIO, PUNIO, PULGAR_CRUZADO], "abre": [0.0, 0.0, 0.0, 0.0, PULGAR_CRUZADO_ABRE], "sube": 0.02}},
	"coger": {"nombre": "Ñaca ñaca", "contacto": "anillo",
		# Izquierda: el "OK" (índice y pulgar hacen el agujerito, los otros tres arriba), de costado a los demás.
		# En tu propia vista (primera persona) la mano va inclinada hacia la otra: si no, se ve el dorso y el
		# agujerito queda escondido atrás, con el índice y el pulgar como doblados para adentro.
		"l": {"pos": Vector3(-0.05, -0.06, 0.0), "dir": Vector3(-0.05, 1.0, 0.0), "palma": Vector3(0.6, 0.0, 0.8), "palma_1p": Vector3(0.566, -0.566, 0.6), "dir_1p": Vector3(0.42, 0.71, 0.55),
			"dedos": [[1.05, 1.6, 0.7], [0.1, 0.1, 0.05], [0.12, 0.1, 0.05], [0.15, 0.1, 0.05], [-0.1, 1.04, 0.42]], "abre": [0.12, 0.0, 0.12, 0.25, 0.91]},
		# Derecha: puño con el índice estirado. El índice apunta al centro del agujerito y entra y sale.
		"r": {"pos": Vector3(0.16, -0.04, -0.02), "dir": Vector3(-1.0, 0.0, 0.0), "palma": Vector3(0.0, -1.0, 0.0),
			"dedos": [0.0, PUNIO, PUNIO, PUNIO, PULGAR_CRUZADO], "abre": [0.0, 0.0, 0.0, 0.0, PULGAR_CRUZADO_ABRE]}},
	"like": {"nombre": "Joya",
		"r": {"pos": Vector3(0.04, 0.0, 0.9), "estira": true, "dir": Vector3(-0.35, 0.1, 0.94), "palma": Vector3(-0.94, 0, -0.35),
			# En tu vista la mano va cruzada: si no, la tapa el propio antebrazo y no se ve el pulgar.
			"dir_1p": Vector3(-0.75, 0.15, 0.66), "palma_1p": Vector3(-0.66, 0, -0.75),
			"dedos": [PUNIO, PUNIO, PUNIO, PUNIO, [-0.35, -0.1, -0.05]], "abre": [0.0, 0.0, 0.0, 0.0, -0.75], "sube": 0.015}},
	"saludo": {"nombre": "Saludar",
		"r": {"pos": Vector3(0.12, 0.14, 0.8), "estira": true, "dir": Vector3(0, 1, 0), "palma": Vector3(0, 0, 1), "dedos": [0.1, 0.05, 0.1, 0.15, 0.1], "abre": [-0.05, 0.0, 0.08, 0.16, 0.0], "agita": 0.45}},
	"manito": {"nombre": "¿Qué querés?",
		# El montoncito: la palma ahuecada, las cinco puntas juntas para arriba, y se sacude. Va de perfil,
		# que es como se entiende. "ahueca" corre la base de cada dedo (ver MiradaModifier.ahueca_r).
		"r": {"pos": Vector3(0.05, -0.07, 0.85), "estira": true, "dir": Vector3(-0.1, 0.88, 0.45), "palma": Vector3(-0.95, 0.1, -0.25),
			"dir_1p": Vector3(0.12, 0.95, 0.3), "palma_1p": Vector3(-1.0, 0.1, -0.12),
			"dedos": [[0.38, 0.65, 0.53], [0.39, 0.68, 0.55], [0.45, 0.58, 0.44], [0.82, 0.1, 0.02], [0.33, 0.0, 0.0]], "abre": [0.5, 0.15, -0.28, -0.5, 1.1],
			"ahueca": [Vector3(-0.007, 0, 0.012), Vector3(0, 0, 0.002), Vector3(0.001, 0, 0.005), Vector3(0.012, 0.002, 0.018), Vector3(-0.004, 0.024, 0.012)], "sacude": 0.03}},
	"senalar": {"nombre": "Señalar",
		# Foto de pelu: índice estirado para adelante, los otros tres doblados para abajo
		# y el pulgar recogido por debajo, apoyado contra el mayor.
		"r": {"pos": Vector3(-0.03, 0.04, 0.9), "estira": true, "dir": Vector3(-0.05, 0.05, 1.0), "palma": Vector3(-0.55, -0.85, 0.0),
			"dir_1p": Vector3(-0.35, 0.35, 0.87), "palma_1p": Vector3(-0.75, -0.6, 0.0),   # si no, en tu vista el índice queda atrás del antebrazo
			"dedos": [0.0, PUNIO, PUNIO, PUNIO, PULGAR_CRUZADO], "abre": [0.0, 0.0, 0.0, 0.0, PULGAR_CRUZADO_ABRE]}},
	"cuernos": {"nombre": "Rock",
		# Foto de pelu: índice y meñique estirados y algo abiertos, mayor y anular doblados del todo,
		# pulgar estirado para afuera. Los demás ven el dorso.
		"r": {"pos": Vector3(0.05, -0.02, 0.9), "estira": true, "dir": Vector3(0, 1, 0.1), "palma": Vector3(0, 0, -1), "dedos": [0.0, PUNIO, PUNIO, 0.0, [0.0, 0.05, 0.05]], "abre": [-0.22, 0.0, 0.0, 0.3, -0.15], "sube": 0.02}},
}
const ORDEN_GESTOS := ["fuck", "coger", "like", "saludo", "manito", "senalar", "cuernos"]
var _gesto := ""
var nombre_voz := ""            ## nombre con el que se guardó el volumen de su voz
var _tono := 1.0                ## tono de su voz (se pone aguda mientras se infla)
var _apretar_t := -1.0          ## >= 0 mientras aprieta el botón de turno
# Premio del ganador (cerveza + maníes), en pedo y rebote por maní
var _premio: Node3D = null
var _vaso: Node3D = null
var _vaso_partes: Dictionary = {}  ## {nodo, liquido, espuma}, ver PremioModelos
var _plato_mani: Node3D = null
var _manies: Array = []          ## los maníes del platito (se esconden cuando se terminan)
var _borde_vaso: MeshInstance3D = null
var _cartel_vaso: Label3D = null
var _sorbos := 0
var _tomar_t := -1.0
var _sorbos_despues := 0
var en_pedo := 0.0               ## segundos que le quedan en pedo
var _pedo_total := 1.0
var _cachetes: Array = []
var _burbujas: CPUParticles3D = null
var sorpresa: SorpresaMano = null   ## el premio sorpresa (lo que tiene y lo que hace con eso)
var _rebote_t := -1.0
var _rebote_dir := Vector3.ZERO
var _tiro_t := -1.0
# Ruleta rusa: revólver en la mano derecha y tiros que recibe
var arma_modo := ""              ## "" (no la tiene), "baja", "apunta", "sien"
var arma_blanco := Vector3.ZERO  ## global: a dónde apunta (modo "apunta")
var arma_transform := Transform3D()   ## global: dónde dibujar el revólver
var _arma_peso := 0.0
var _arma_dir := Vector3(0, 0, -1)
var _retroceso := 0.0
var _herido_t := -1.0
const ESCALA_REVOLVER_MANO := 1.9
# Mano izquierda llevando un objeto (ítems de la ruleta)
var _izq_pos := Vector3.ZERO
var _izq_t := 0.0
var _izq_peso := 0.0
var _izq_radio := -1.0       ## > 0: agarre de costado (vaso)
var _izq_basis := Basis()
var _apretar_pos := Vector3.ZERO
var _hombros := {"r": Vector3(0.2, 1.1, -0.1), "l": Vector3(-0.2, 1.1, -0.1)}   ## espacio del personaje
var _alcance := 0.6   ## largo del brazo (hombro a muñeca)
var _k_mano := 0.0   ## tamaño de la mano comparado con la del Tano (los gestos se calcularon con la suya)
var _t_gesto := 0.0
var _contacto := {}           ## puntas de los dedos medidas (espacio del personaje), para gestos de dos manos
var _corr := {"r": Vector3.ZERO, "l": Vector3.ZERO}   ## corrección de las muñecas para que los dedos se toquen
var _gesto_fijo := false     ## true: se mantiene hasta que lo suelten (señalar para votar)
## Primera persona: mientras hacés un gesto, tus brazos (que solo ves vos) se pueden estirar para que
## las manos lleguen adelante de la cámara. Los demás ven tu copia con los brazos normales.
const ESTIRA_1P := 1.7
var _mats_1p: Array[BaseMaterial3D] = []   ## materiales del cuerpo propio que se desvanecen cerca de la cámara
var _corte_1p := -1.0
var _mirada := Vector2.ZERO
var _boca_obj := 0.0
var _boca_voz := 0.0
var _boca := 0.0
var _proximo_parpadeo := 2.0
var _parpadeo := 0.0
var _doble_parpadeo := -1.0     ## >= 0: segundo parpadeo en camino
var _sobresalto := 0.0          ## 1 = recién se asustó (la cabeza salta), baja solo
var _sobresalto_dir := Vector2.ZERO
var _expresion_luego := ""      ## cara que pone después de la del susto (por ejemplo, risa morbosa)
var _expresion_luego_t := 0.0
var _semilla_vida := randf() * 100.0
var _expresion := ""
var _expresion_t := 0.0
var _formas: Dictionary = {}

# Explosión (cuando pierde)
const INFLADO_SEG := 2.4
var _inflando := -1.0          ## >= 0 mientras se hincha
var explotado := false
var _desplome_k := 1.0   ## muerto: cuánto se tira sobre la mesa (catálogo), para que el cuello quede apoyado
var _y_base := 0.12   ## altura del modelo sobre la silla (alto + silla del catálogo)
var _escala_base := 1.0
var _t_muerto := 0.0
var _munon: MeshInstance3D = null      ## el cuello cortado (cuando le explota la cabeza)
var _munon_modelo := false             ## el glb trae su propio cuello cortado (Z_munon)
var _tapados: Array = []               ## [malla, superficie, material que tenía] de la cabeza oculta
var _chorro: GPUParticles3D = null     ## sangre que sale del cuello
var _anclas: Dictionary = {}           ## hueso -> BoneAttachment3D para las manchas
var _manchas_propias: Array = []


func configurar(id: int, nombre: String, personaje: String, local: bool) -> void:
	peer_id = id
	es_local = local
	if _papel == null:
		_armar_fijo()
	if personaje != clave:
		clave = personaje
		_cargar_modelo()
	_lbl_nombre.text = nombre
	_lbl_nombre.visible = not local and not explotado
	if _mod:
		_mod.ocultar_cabeza = local
	if local:
		_cuerpo_primera_persona()
	if not local and id != 0:
		_voz.bus = Micro.bus_jugador(id)
		Micro.sumar_al_tono(id)
		if nombre != nombre_voz:
			nombre_voz = nombre
			Micro.set_volumen_jugador(id, nombre, Micro.volumen_jugador(nombre), false)


## Se le cortó: el cuerpo queda en su silla, quieto, hasta que vuelva.
func set_desconectado(si: bool) -> void:
	if si:
		_lbl_nombre.text = Red.nombre_de(peer_id) + "\n(desconectado)"
		_boca_obj = 0.0


## Mi propio cuerpo visto desde adentro: sin caras traseras y con lo que está a menos de
## DIST_CORTE_1P de los ojos invisible, así al mirar para abajo no se ve el cuello ni la capucha.
const DIST_CORTE_1P := 0.31


## Foto grupal: tu propio personaje se ve entero (con cabeza y sin desvanecerse), como lo ven
## los demás, y nadie muestra el nombre arriba de la cabeza.
var _local_antes_foto := false
var _en_foto := false
func modo_foto(si: bool) -> void:
	if si == _en_foto:
		return
	_en_foto = si
	if si:
		_local_antes_foto = es_local
		es_local = false
	else:
		es_local = _local_antes_foto
	if _mod:
		_mod.ocultar_cabeza = es_local
	_lbl_nombre.visible = not si and not es_local
	for mt in _mats_1p:
		mt.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED if si else BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER


## Esconde (o vuelve a mostrar) las superficies de la cabeza: materiales que terminan en "__cabeza".
func _tapar_cabeza(si: bool) -> void:
	if not si:
		for t in _tapados:
			if is_instance_valid(t[0]):
				(t[0] as MeshInstance3D).set_surface_override_material(t[1], t[2])
		_tapados.clear()
		return
	if _modelo == null or not _tapados.is_empty():
		return
	_juntar_lentes()
	var nada := _mat_nada()
	for m in _modelo.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null or mi == _munon:
			continue
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i)
			if base and "__cabeza" in base.resource_name:
				_tapados.append([mi, i, mi.get_surface_override_material(i)])
				mi.set_surface_override_material(i, nada)


static var _gris_munon: StandardMaterial3D
static func _mat_munon_gris() -> StandardMaterial3D:
	if _gris_munon == null:
		_gris_munon = StandardMaterial3D.new()
		_gris_munon.albedo_color = Color(0.12, 0.1, 0.1)
		_gris_munon.roughness = 0.9
	return _gris_munon


func _cuerpo_primera_persona() -> void:
	if _modelo == null or _modelo.has_meta("primera_persona"):
		return
	_modelo.set_meta("primera_persona", true)
	for m in _modelo.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null or mi.name == "Z_munon":
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat is BaseMaterial3D:
				var copia := mat.duplicate() as BaseMaterial3D
				copia.cull_mode = BaseMaterial3D.CULL_BACK
				# Lo que queda pegado a los ojos (cuello, capucha, mentón) se desvanece con tramado.
				# Las manos no: tienen que verse aunque acerques el vaso a la boca.
				var nombre_mat := mat.resource_name.to_lower()
				if nombre_mat.begins_with("mano") or nombre_mat.begins_with("unia") or nombre_mat.ends_with("_manos"):
					mi.set_surface_override_material(i, copia)
					continue
				copia.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
				copia.distance_fade_min_distance = DIST_CORTE_1P
				copia.distance_fade_max_distance = DIST_CORTE_1P + 0.06
				mi.set_surface_override_material(i, copia)
				_mats_1p.append(copia)


# --- Papelito en la frente ---------------------------------------------------

## Texto del papelito de la frente. Vacío = sin papelito.
func set_cartel(texto: String, color: Color = Color(0.12, 0.1, 0.35)) -> void:
	_papel.visible = texto != "" and not es_local and not explotado
	_ajustar(_lbl_numero, texto, 110, 176, 100)
	_lbl_numero.modulate = color


## Texto que entra en un papel: elige en cuántos renglones partirlo (1, 2 o 3, cortando solo entre
## palabras) y el tamaño de letra más grande con el que entra entero en ancho_px x alto_px.
func _ajustar(l: Label3D, texto: String, grande: int, ancho_px: int, alto_px: int = 0) -> void:
	if alto_px <= 0:
		alto_px = int(ancho_px * 0.55)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.width = 500
	var fuente: Font = l.font if l.font != null else ThemeDB.fallback_font
	var palabras := texto.strip_edges().split(" ", false)
	if palabras.size() == 0:
		l.text = texto
		l.font_size = grande
		return
	var mejor_txt := texto
	var mejor_tam := 0.0
	for renglones in range(1, mini(3, palabras.size()) + 1):
		var partes := _partir(palabras, renglones)
		var ancho := 0.0
		for r in partes:
			ancho = maxf(ancho, fuente.get_string_size(r, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x)
		var alto := fuente.get_height(100) * renglones
		var tam := minf(100.0 * ancho_px / maxf(ancho, 1.0), 100.0 * alto_px / maxf(alto, 1.0))
		tam = minf(tam, grande)
		if tam > mejor_tam + 2.0:   # un renglón más solo si la letra queda claramente más grande
			mejor_tam = tam
			mejor_txt = "\n".join(partes)
	l.text = mejor_txt
	l.font_size = maxi(int(mejor_tam), 12)


## Parte las palabras en n renglones lo más parejos posible (por cantidad de letras).
static func _partir(palabras: PackedStringArray, n: int) -> PackedStringArray:
	if n <= 1:
		return PackedStringArray([" ".join(palabras)])
	var total := " ".join(palabras).length()
	var out := PackedStringArray()
	var actual := ""
	var objetivo := float(total) / n
	for i in palabras.size():
		var w: String = palabras[i]
		var quedan := palabras.size() - i
		var faltan := n - out.size() - 1
		if actual != "" and (actual.length() + 1 + w.length() / 2.0 > objetivo or quedan <= faltan) and out.size() < n - 1:
			out.append(actual)
			actual = w
		else:
			actual = w if actual == "" else actual + " " + w
	out.append(actual)
	return out


## Antes prendía un foco arriba; quemaba la imagen, así que no hace nada.
func set_resaltado(_activo: bool) -> void:
	pass


func set_mirada(yaw: float, pitch: float) -> void:
	_mirada_obj = Vector2(yaw, pitch)


func celebrar() -> void:
	_confeti.restart()
	_confeti.emitting = true
	set_expresion("smile", 3.0)
	if is_inside_tree():
		get_tree().call_group("bodegon", "set_animo", "gana", 5.0)


## Los ojos sentado derecho, pase lo que pase con el cuerpo ahora.
func ojos_sentado() -> Vector3:
	return global_transform * _ojos_local


func posicion_ojos() -> Vector3:
	if caido > 0.0 and _mod and _mod.tirado > 0.0:
		return global_transform * (_mod.cabeza_final * _ojos_hueso)   # en el piso: donde quedó la cabeza
	if _skeleton:
		var i := _skeleton.find_bone("head")
		if i >= 0:
			var rest := _skeleton.get_bone_global_rest(i)
			var ojos := _skeleton.global_transform * (rest.origin + _ojos_hueso)
			if es_local:
				ojos += global_basis * Vector3(0, 0, -CAMARA_ADELANTE)
			return ojos
	return global_transform * Vector3(0, 1.25, -0.05)


# --- Anotador y hoja -----------------------------------------------------------

func posicion_anotador() -> Vector3:
	return _anotador.global_position


var _sin_anotador := false   ## modos sin papel en la mesa (impostor)


func set_anotador_visible(si: bool) -> void:
	_sin_anotador = not si
	_anotador.visible = si


## Dónde va el botón rojo de turno: sobre la mesa, a tu izquierda, entre la mano y el anotador
## (un poco más allá de los dedos, para que se lea el "PASO").
func transform_boton() -> Transform3D:
	return global_transform * Transform3D(Basis(), Vector3(-0.2, _anotador.position.y, _z_mano - 0.165))


## La mano izquierda va, aprieta el botón con el índice y vuelve (dura ~1 s).
func apretar_boton(pos_global: Vector3) -> void:
	if explotado:
		return
	_apretar_pos = global_transform.affine_inverse() * pos_global
	_apretar_t = 0.0


## Texto del anotador: intentos que quedan (lo ven todos).
func set_intentos(restantes: int, maximo: int) -> void:
	if maximo <= 0:
		_lbl_intentos.text = ""
		return
	var t := ""
	for i in maximo:
		t += "● " if i < restantes else "○ "
	_lbl_intentos.text = t.strip_edges()


func set_texto_anotador(texto: String, color: Color = Color(0.15, 0.12, 0.35)) -> void:
	_ajustar(_lbl_anotador, texto, 40, 132, 64)
	_lbl_anotador.modulate = color


func mostrar_prompt(visible_: bool) -> void:
	_prompt.visible = visible_ and es_local


func puede_agarrar() -> bool:
	return _estado_papel == ""


func agarrar_papel() -> void:
	var a := _hoja.get_node_or_null("Ayuda")
	if a:
		a.text = "[Enter] confirmar      [Esc] soltar"
		a.visible = es_local
	_estado_papel = "agarrando"
	_t_papel = 0.0
	_lbl_hoja_frente.text = "_"
	_lbl_hoja_frente.modulate = Color(0.12, 0.1, 0.35)
	_lbl_hoja_dorso.text = ""
	_lbl_hoja_dorso.modulate = Color(0.1, 0.1, 0.3)
	_hoja.visible = true
	_hoja.position = _anotador.position + Vector3(0, 0.014, 0)
	_hoja.rotation = Vector3(-PI / 2 + 0.15, 0, 0)


## Lo que el jugador va escribiendo (solo lo ve él: está del lado de adentro de la hoja).
func escribir(texto: String) -> void:
	_ajustar(_lbl_hoja_frente, texto if texto != "" else "_", 120, 210, 120)


## Resultado con texto (¿Quién soy?): lo ven todos del lado de atrás de la hoja.
func mostrar_resultado_texto(texto: String, acerto: bool) -> void:
	if not acerto:
		_mostrar_fallo()
		return
	var txt := "%s: sí" % texto
	_ajustar(_lbl_hoja_dorso, txt, 120, 210, 120)
	_ajustar(_lbl_hoja_frente, txt, 120, 210, 120)
	_lbl_hoja_dorso.modulate = Color(0.05, 0.45, 0.1)
	_lbl_hoja_frente.modulate = Color(0.05, 0.45, 0.1)
	_estado_papel = "mostrando"
	_t_papel = 0.0
	_hoja.visible = true
	celebrar()


## Erró: los demás no ven lo que escribió (pelu, 2026-12-28: "prefiero que no diga nada"). Solo el que
## escribió ve "No era" en su lado de la hoja; si quiere contar qué puso, lo dice él.
func _mostrar_fallo() -> void:
	_lbl_hoja_dorso.text = ""
	_ajustar(_lbl_hoja_frente, "No era", 120, 210, 120)
	_lbl_hoja_frente.modulate = Color(0.75, 0.08, 0.05)
	_estado_papel = "mostrando"
	_t_papel = 0.0
	_hoja.visible = true
	set_expresion("angry" if randf() < 0.5 else "frown", 2.5)


## El impostor: agarra la hoja y la lee. El texto solo lo pone la PC del dueño (los demás ven la hoja en blanco).
func ver_papel(texto: String, ayuda: String = "[E] / [Esc] dejarla") -> void:
	agarrar_papel()
	_lbl_hoja_frente.modulate = Color(0.12, 0.1, 0.35)
	_ajustar(_lbl_hoja_frente, texto, 120, 210, 120)
	_lbl_hoja_dorso.text = ""
	var a := _hoja.get_node_or_null("Ayuda")
	if a:
		a.text = ayuda


func inflando() -> bool:
	return _inflando >= 0.0


func sostiene_papel() -> bool:
	return _estado_papel in ["agarrando", "leyendo"]


func mostrar_resultado(valor: int, acerto: bool) -> void:
	if not acerto:
		_mostrar_fallo()
		return
	var txt := "%d: sí" % valor
	_lbl_hoja_dorso.text = txt
	_lbl_hoja_dorso.modulate = Color(0.05, 0.45, 0.1)
	_lbl_hoja_frente.text = txt
	_lbl_hoja_frente.modulate = Color(0.05, 0.45, 0.1)
	_estado_papel = "mostrando"
	_t_papel = 0.0
	_hoja.visible = true
	celebrar()


func soltar_papel() -> void:
	if _estado_papel != "":
		_estado_papel = "dejando"
		_t_papel = 0.0


# --- Perder: se le hincha la cabeza, explota y el cuerpo cae sobre la mesa -------

func explotar() -> void:
	if explotado or _inflando >= 0.0 or _modelo == null:
		return
	_inflando = 0.0
	soltar_papel()
	poner_esposas(false)
	Sonidos.tocar("inflar", -2.0)
	get_tree().call_group("bodegon", "set_animo", "tension", 6.0)


## Vuelve a estar entero (ronda nueva o lobby).
func revivir() -> void:
	_inflando = -1.0
	_herido_t = -1.0
	explotado = false
	_t_muerto = 0.0
	_lbl_nombre.visible = not es_local
	if _mod:
		_mod.escala_cabeza = Vector3.ONE
		_mod.sin_cabeza = false
		_mod.desplome = 0.0
		_mod.cachete = 0.0
	if _munon:
		_munon.visible = false
	_tapar_cabeza(false)
	if _chorro:
		_chorro.emitting = false
	for m in _manchas_propias:
		if is_instance_valid(m):
			m.queue_free()
	_manchas_propias.clear()
	_anotador.visible = not _sin_anotador


func _inflar(delta: float) -> void:
	if explotado and _mod:
		# Muerto: el cuerpo cae sobre la mesa (con un rebotecito) y queda ahí.
		_t_muerto += delta
		var t := clampf(_t_muerto / 0.55, 0.0, 1.0)
		var caida := t * t
		if t >= 1.0:
			caida = 1.0 + sin(minf(_t_muerto - 0.55, 0.3) / 0.3 * PI) * 0.06
		_mod.desplome = caida * _desplome_k
		# Las manos las pone solo _manos_muerto: acá también las tiraba a otro lado y entre los dos
		# lerps (uno por cuadro, otro por delta) temblaban cuando el FPS variaba (microespasmos).
		return
	if _inflando < 0.0 or _mod == null:
		return
	_inflando += delta
	var t := clampf(_inflando / INFLADO_SEG, 0.0, 1.0)
	var hinchado := 1.0 + t * t * 1.4
	var ondula := sin(_inflando * (10.0 + t * 34.0))
	_mod.escala_cabeza = hinchado * Vector3(1.0 + ondula * 0.06 * t, 1.0 - ondula * 0.05 * t, 1.0 + ondula * 0.06 * t)
	_expresion = "eyes_wide"
	_expresion_t = 1.0
	_boca_obj = 0.6 + ondula * 0.3
	if _inflando >= INFLADO_SEG:
		_reventar()


## Mientras se infla la cabeza, la voz se pone cada vez más aguda (hasta que revienta y se corta).
func _tono_voz() -> void:
	if es_local or peer_id == 0:
		return
	var obj := 1.0
	if _inflando >= 0.0:
		var t := clampf(_inflando / INFLADO_SEG, 0.0, 1.0)
		obj = 1.0 + t * 1.1
	if en_pedo > 0.0:
		var w := clampf(en_pedo / 2.0, 0.0, 1.0) * clampf((_pedo_total - en_pedo) / 1.5, 0.0, 1.0)
		obj *= 1.0 + w * (0.2 * sin(_t * 1.5) + 0.1 * sin(_t * 4.3 + 1.0))
	if absf(obj - _tono) > 0.02 or (obj == 1.0 and _tono != 1.0):
		_tono = obj
		Micro.set_tono(peer_id, _tono)


func _reventar() -> void:
	get_tree().call_group("bartender", "reaccionar_explosion", global_position)
	get_tree().call_group("bodegon", "set_animo", "muerte", 3.5)
	_quedar_sin_cabeza()
	var cabeza := posicion_ojos()
	var frente := -global_basis.z
	var mesa = Juego.mesa
	var sangre: Node3D = mesa.contenedor_sangre() if mesa else get_parent()
	var color: Color = Catalogo.datos(clave).get("color", Color(0.8, 0.6, 0.5))
	Gore.explotar(sangre, cabeza, frente, color)
	if _chorro and Gore.nivel() < 2:
		_chorro.amount = 220 if Gore.nivel() == 0 else 50
		_chorro.restart()
		_chorro.emitting = true
		get_tree().create_timer(4.0).timeout.connect(func():
			if is_instance_valid(_chorro):
				_chorro.emitting = false)
	# A los de al lado los salpica (la sangre se les va con el tiempo) y les mancha la cámara
	if mesa:
		for p in mesa.personajes.values():
			if p == self or p.explotado:
				continue
			var dist: float = p.global_position.distance_to(global_position)
			p.manchar(cabeza, clampf(1.6 - dist * 0.35, 0.35, 1.0))
			p.reaccionar("explosion", cabeza)
	Sonidos.tocar("explosion", 2.0)


## Ya había perdido cuando entraste (o volviste): el cuerpo caído, sin la explosión.
func quedar_muerto() -> void:
	if explotado or _mod == null:
		return
	_quedar_sin_cabeza()
	_t_muerto = 10.0


func _quedar_sin_cabeza() -> void:
	_inflando = -1.0
	explotado = true
	if caido > 0.0 or ladeo != 0.0:   # le explotó en el piso: el cuerpo queda en su lugar, sobre la mesa
		caido = 0.0
		ladeo = 0.0
		_modelo.transform = _pose_modelo()
	_t_muerto = 0.0
	# Con el cuello cortado del modelo la cabeza no se achica (eso juntaba el cuello en un punto):
	# se esconden sus materiales (los que terminan en "__cabeza").
	_mod.sin_cabeza = not _munon_modelo
	_mod.escala_cabeza = Vector3.ONE
	_mod.cachete = 0.0
	_ojos_golpe = _ojos_cuerpo()
	if _ojos_golpe.distance_to(_ojos_local) > 0.25:   # venía del piso o de estar caído sobre la mesa
		_ojos_golpe = _ojos_local
	if _munon_modelo:
		_tapar_cabeza(true)
	_papel.visible = false
	_lbl_nombre.visible = false
	_hoja.visible = false
	_boca_obj = 0.0
	# Muñón
	var n_sangre := Gore.nivel()
	if _munon:
		_munon.visible = true
		if _munon_modelo:
			# Sangre "Nada": el corte gris oscuro, sin carne.
			_munon.material_override = _mat_munon_gris() if n_sangre >= 2 else null
		else:
			(_munon.material_override as StandardMaterial3D).albedo_color = Color(0.5, 0.02, 0.03) if n_sangre < 2 else Color(0.12, 0.1, 0.1)


## Le salta sangre desde "origen": manchas que siguen su cabeza y pecho y se van solas.
## Si es el jugador local, también se le ensucia la cámara un ratito.
func manchar(origen: Vector3, fuerza: float) -> void:
	if _skeleton == null or Gore.nivel() == 2:
		return
	if Gore.nivel() == 1:
		fuerza *= 0.4
	for hueso in ["head", "chest"]:
		var att: BoneAttachment3D = _anclas.get(hueso)
		if att == null:
			att = BoneAttachment3D.new()
			att.bone_name = hueso
			_skeleton.add_child(att)
			_anclas[hueso] = att
		for i in ((3 if hueso == "chest" else 2) if Gore.nivel() == 0 else 1):
			var d := Gore.mancha_personaje(origen, att.global_position + Vector3(randf_range(-0.12, 0.12), randf_range(-0.1, 0.12), randf_range(-0.1, 0.1)), fuerza)
			att.add_child(d)
			d.global_transform = d.get_meta("destino")
			_manchas_propias.append(d)
			var tw := d.create_tween()
			tw.tween_interval(randf_range(6.0, 9.0))
			tw.tween_property(d, "modulate:a", 0.0, 6.0)
			tw.tween_callback(d.queue_free)
	if es_local and Juego.mesa:
		Juego.mesa.salpicar_camara(fuerza)


# --- Voz y cara ------------------------------------------------------------

## Cuánto está hablando (sirve para el tuyo y para los demás).
func nivel_habla() -> float:
	return maxf(_boca_obj, _boca_voz)


## Hacia dónde mira la cabeza (en el mundo).
func direccion_mirada() -> Vector3:
	var giro := Basis(Vector3.UP, _mirada.x) * Basis(Vector3.RIGHT, _mirada.y)
	return (global_transform.basis * giro * Vector3(0, 0, -1)).normalized()


func set_boca(apertura: float) -> void:
	_boca_obj = clampf(apertura, 0.0, 1.0)


func empujar_voz(frames: PackedVector2Array, nivel: float, perdidos: int = 0) -> void:
	if _voz_cola == null:
		_voz.play()
		_voz_cola = VozCola.new(_voz.get_stream_playback(), Micro.FRECUENCIA_VOZ)
	_voz_cola.empujar(frames, perdidos)
	_boca_voz = maxf(_boca_voz, nivel)


## smile, frown, angry, sad, eyes_wide, squint
func set_expresion(nombre: String, duracion: float = 2.0) -> void:
	_expresion = nombre
	_expresion_t = duracion


# --- Cada frame ----------------------------------------------------------------

func _process(delta: float) -> void:
	if _papel == null:
		return
	_t += delta
	_mirada = _mirada.lerp(_mirada_obj, 1.0 - exp(-delta * 10.0))
	if _voz_cola:
		_voz_cola.actualizar(delta)
	_boca_voz = move_toward(_boca_voz, 0.0, delta * 3.0)
	_boca = lerpf(_boca, maxf(_boca_obj, _boca_voz), 1.0 - exp(-delta * 20.0))
	_cara(delta)
	_inflar(delta)
	_tono_voz()
	_gestos(delta)
	_papel_en_mano(delta)
	_aplicar_gesto(delta)
	_apretar(delta)
	_alcanza = 0.0
	_tomar(delta)
	_recibir(delta)
	sorpresa.posar(delta)   # lo que hace con el premio sorpresa
	_estirarse()
	_tirar(delta)
	_arma(delta)
	_mano_izq(delta)
	if _mod:
		var vida := Vector2.ZERO if explotado or es_local else _vida_cabeza()
		_mod.yaw = 0.0 if explotado else _mirada.x + vida.x
		_mod.pitch = 0.0 if explotado else _mirada.y + vida.y
		_borracho(delta)
		_rebotar(delta)
		_herida(delta)
		# Silla coja: las manos y los codos se van con el cuerpo (si no, los brazos se estiran hasta
		# la mesa mientras el cuerpo se ladea o está en el piso).
		_en_el_piso(delta)
		var dv := Transform3D()
		if (ladeo != 0.0 or caido > 0.0) and _modelo and not explotado:
			var quieto := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * _escala_base), Vector3(0, _y_base, 0))
			dv = _modelo.transform * quieto.affine_inverse()
		_mod.mano_r = dv * _mano_r
		_mod.mano_l = dv * _mano_l
		_mod.codo_r = dv * _codo_r
		_mod.codo_l = dv * _codo_l


## Reacción a algo que pasa en la mesa (solo cara, ojos y cabeza: las manos quedan quietas).
## tipo: "tiro", "explosion", "tension" (antes del gatillo), "alivio" (era de fogueo).
func reaccionar(tipo: String, donde: Vector3) -> void:
	if explotado:
		return
	var dist := global_position.distance_to(donde)
	var fuerza := clampf(1.6 - dist * 0.45, 0.3, 1.0)
	match tipo:
		"tension":
			set_expresion("squint", 1.8)
			return
		"alivio":
			set_expresion("smile" if randf() < 0.6 else "sad", 1.6)
			return
	# Tiro o explosión: parpadeo fuerte, la cabeza salta para atrás y lejos de donde fue
	_parpadeo = 0.16
	_doble_parpadeo = 0.28 if randf() < 0.5 else -1.0
	var local := to_local(donde)
	var lado := -signf(local.x) if absf(local.x) > 0.05 else (1.0 if randf() < 0.5 else -1.0)
	_sobresalto = fuerza
	_sobresalto_dir = Vector2(lado * 0.22, 0.16)
	set_expresion("eyes_wide", 1.1 + fuerza * 0.6)
	if tipo == "explosion":
		# Después del susto: asco o risa (es La cuenta, por favor)
		_expresion_luego = ["angry", "smile", "sad", "smile"][randi() % 4]
		_expresion_luego_t = 1.4 + randf() * 0.6
	else:
		_expresion_luego = "frown" if randf() < 0.5 else ""
		_expresion_luego_t = 1.2


## Lo que se suma a la mirada del jugador: el respingo del susto y un vaivén mínimo
## (respirar, acomodarse), para que nadie parezca una estatua.
func _vida_cabeza() -> Vector2:
	var t := _t + _semilla_vida
	var vaiven := Vector2(sin(t * 0.37) * 0.6 + sin(t * 0.91) * 0.4, sin(t * 0.53) * 0.5 + sin(t * 1.3) * 0.3) * 0.022
	var k := _sobresalto * _sobresalto
	return vaiven + _sobresalto_dir * k


func _cara(delta: float) -> void:
	_proximo_parpadeo -= delta
	if _proximo_parpadeo <= 0.0:
		_parpadeo = 0.16
		_proximo_parpadeo = randf_range(2.0, 6.0)
		if randf() < 0.18:
			_doble_parpadeo = 0.25
	if _doble_parpadeo >= 0.0:
		_doble_parpadeo -= delta
		if _doble_parpadeo < 0.0:
			_parpadeo = 0.16
	_parpadeo = maxf(_parpadeo - delta, 0.0)
	_sobresalto = move_toward(_sobresalto, 0.0, delta * 1.6)
	if _expresion_luego != "":
		_expresion_luego_t -= delta
		if _expresion_luego_t <= 0.0:
			set_expresion(_expresion_luego, 2.2)
			_expresion_luego = ""
	var ojos := 1.0 - absf(_parpadeo - 0.08) / 0.08 if _parpadeo > 0.0 else 0.0
	_expresion_t = maxf(_expresion_t - delta, 0.0)
	# Con sueño parpadea desde donde tiene el párpado, y las caras (que también mueven los ojos)
	# aflojan a medida que se le cierran.
	ojos = lerpf(lerpf(parpados * _parpado, 1.0, smoothstep(0.95, 1.0, parpados)), 1.0, ojos)
	_resbalar_lentes()
	var peso := clampf(_expresion_t * 2.0, 0.0, 1.0) * (1.0 - parpados)
	_set_forma("jaw_open", _boca * 0.9)
	_set_forma("mouth_O", _boca * 0.25)
	_set_forma("blink_L", ojos)
	_set_forma("blink_R", ojos)
	for f in ["smile", "frown", "angry", "sad", "eyes_wide", "squint"]:
		_set_forma(f, peso if f == _expresion else 0.0)


# --- Anteojos que resbalan (Modorra) ---
# Jonathan y Cacho tienen los ojos tapados por los anteojos: con sueño se les caen por la nariz y se
# ven los párpados. En el modelo son parte de la malla, así que mientras dura se dibujan aparte, con
# su propia copia del Skin: correr ahí el hueso de la cabeza los mueve sin tocar nada más.
var _parpado := 1.0                       ## catálogo: "parpado"
var _lentes_cfg := {}                     ## catálogo: "lentes"
var _lentes: MeshInstance3D
var _lentes_tapados: Array = []           ## [superficie, material que tenía]
static var _mallas_lentes: Dictionary = {}   ## clave -> ArrayMesh solo con los anteojos


func _superficies_lentes(mats: Array = _lentes_cfg.get("mats", [])) -> Array:
	var r: Array = []
	for i in _malla.mesh.get_surface_count():
		var mat := _malla.mesh.surface_get_material(i)
		if mat and mat.resource_name.trim_suffix("__cabeza") in mats:
			r.append(i)
	return r


## Separa la malla de los anteojos. Se llama antes, en el cartel de reglas, para que no haya tirón.
func preparar_lentes() -> void:
	if _lentes_cfg.is_empty() or _malla == null or _mallas_lentes.has(clave):
		return
	var de := _malla.mesh as ArrayMesh
	var malla := ArrayMesh.new()
	malla.blend_shape_mode = de.blend_shape_mode
	for i in de.get_blend_shape_count():
		malla.add_blend_shape(de.get_blend_shape_name(i))
	for i in _superficies_lentes():
		malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, de.surface_get_arrays(i), de.surface_get_blend_shape_arrays(i))
		malla.surface_set_material(malla.get_surface_count() - 1, de.surface_get_material(i))
	_mallas_lentes[clave] = malla


func _resbalar_lentes() -> void:
	if _lentes_cfg.is_empty() or _malla == null:
		return
	if parpados < 0.01 or explotado or es_local or not _sin_lentes.is_empty():
		_juntar_lentes()
		return
	if _lentes == null:
		preparar_lentes()
		_lentes = MeshInstance3D.new()
		_lentes.mesh = _mallas_lentes[clave]
		_lentes.skin = _malla.skin.duplicate()
		_lentes.layers = _malla.layers
		_malla.get_parent().add_child(_lentes)
		_lentes.transform = _malla.transform
		_lentes.skeleton = _lentes.get_path_to(_skeleton)
		for i in _superficies_lentes():
			_lentes_tapados.append([i, _malla.get_surface_override_material(i)])
			_malla.set_surface_override_material(i, _mat_nada())
	for i in _malla.get_blend_shape_count():
		_lentes.set_blend_shape_value(i, _malla.get_blend_shape_value(i))
	var k := smoothstep(0.05, 0.4, parpados)
	var corre := Transform3D(Basis(Vector3.RIGHT, float(_lentes_cfg["gira"]) * k), (_lentes_cfg["baja"] as Vector3) * k)
	for b in _malla.skin.get_bind_count():
		if _malla.skin.get_bind_name(b) == "head" or _malla.skin.get_bind_bone(b) == _skeleton.find_bone("head"):
			_lentes.skin.set_bind_pose(b, corre * _malla.skin.get_bind_pose(b))


func _juntar_lentes() -> void:
	if _lentes == null:
		return
	_lentes.queue_free()
	_lentes = null
	for t in _lentes_tapados:
		_malla.set_surface_override_material(t[0], t[1])
	_lentes_tapados.clear()


## Mientras tiene puestos los anteojos negros del premio, los suyos no se ven.
var _sin_lentes: Array = []      ## [superficie, material que tenía]
func esconder_lentes(si: bool) -> void:
	if si == not _sin_lentes.is_empty() or _malla == null:
		return
	_juntar_lentes()
	if si:
		for i in _superficies_lentes(Catalogo.datos(clave).get("gafas", {}).get("tapa", _lentes_cfg.get("mats", []))):
			_sin_lentes.append([i, _malla.get_surface_override_material(i)])
			_malla.set_surface_override_material(i, _mat_nada())
	else:
		for t in _sin_lentes:
			_malla.set_surface_override_material(t[0], t[1])
		_sin_lentes.clear()


static func _mat_nada() -> StandardMaterial3D:
	var nada := StandardMaterial3D.new()
	nada.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	nada.alpha_scissor_threshold = 0.5
	nada.albedo_color = Color(0, 0, 0, 0)
	return nada


## Manos quietas sobre la mesa, bien abiertas. Solo la derecha se mueve para agarrar la hoja.
## Esposado (policía): las muñecas juntas adelante, con las esposas puestas.
func _gestos(delta: float) -> void:
	var k := 1.0 - exp(-delta * 6.0)
	if not explotado:
		if _estado_papel == "":
			_mano_r = _mano_r.lerp(_mano_esposada(1.0) if esposado else _mano_mesa(1.0), k)
			_codo_r = _codo_r.lerp(_codo_mesa(1.0), k)
		if esposado:
			_mano_l = _mano_l.lerp(_mano_esposada(-1.0), k)
		else:
			_mano_l = _mano_mesa(-1.0)
		_codo_l = _codo_mesa(-1.0)
	if _esposas:
		_esposas.position = Vector3(0.0, MESA_Y + 0.012, _z_mano + 0.05)
	if _mod:
		var sostiene := _estado_papel in ["leyendo", "mostrando"]
		var con_pinza := sostiene and not _mod.pose_pinza.is_empty()
		_mod.peso_pinza = move_toward(_mod.peso_pinza, 1.0 if con_pinza else 0.0, delta * 6.0)
		for i in 5:
			_mod.dedos_l[i] = DEDOS_MESA[i]
			if con_pinza:
				_mod.dedos_r[i] = 0.0
			else:
				_mod.dedos_r[i] = DEDOS_PAPEL[i] if sostiene else DEDOS_MESA[i]


## Empieza un gesto con las manos. fijo = se mantiene hasta terminar_gesto().
func hacer_gesto(nombre: String, fijo: bool = false) -> void:
	if not GESTOS.has(nombre) or explotado:
		return
	if _gesto != nombre:
		_corr = {"r": Vector3.ZERO, "l": Vector3.ZERO}
		_contacto = {}
	_gesto = nombre
	_gesto_fijo = fijo
	_t_gesto = 0.0


func terminar_gesto() -> void:
	if _gesto != "":
		_gesto_fijo = false
		_t_gesto = maxf(_t_gesto, GESTO_SEG - 0.3)


func gesto_actual() -> String:
	return _gesto


## Mezcla los objetivos de las manos con el gesto. Las manos siguen a la cabeza (la mirada).
func _aplicar_gesto(delta: float) -> void:
	if _mod == null:
		return
	_mod.estira_brazos = ESTIRA_1P if es_local and _gesto != "" else 1.0
	# Mientras hacés un gesto, el cuerpo propio se desvanece solo muy cerca de la cámara: así se ven
	# enteras las manos y los guantes (en algunos personajes son del mismo material que la ropa)
	if es_local and not _mats_1p.is_empty():
		var corte := 0.12 if _gesto != "" else (0.12 if caido > 0.3 else DIST_CORTE_1P)
		if not is_equal_approx(corte, _corte_1p):
			_corte_1p = corte
			for mt in _mats_1p:
				mt.distance_fade_min_distance = corte
				mt.distance_fade_max_distance = corte + 0.06
	if explotado:
		_manos_muerto(delta)
		_gesto = ""
		return
	if _gesto == "" or explotado or _estado_papel != "":
		_mod.giro_torso = move_toward(_mod.giro_torso, 0.0, delta * 4.0)
		_mod.peso_orient_r = move_toward(_mod.peso_orient_r, 0.0, delta * 5.0)
		_mod.peso_orient_l = move_toward(_mod.peso_orient_l, 0.0, delta * 5.0)
		_mod.dedos_abs_r = _mod.peso_orient_r
		_mod.dedos_abs_l = _mod.peso_orient_l
		_mod.abre_r = [0.0, 0.0, 0.0, 0.0, 0.0]
		_mod.abre_l = [0.0, 0.0, 0.0, 0.0, 0.0]
		_mod.ahueca_r = []
		if explotado or _estado_papel != "":
			_gesto = ""
		return
	_t_gesto += delta
	if _gesto_fijo:
		_t_gesto = minf(_t_gesto, 1.0)
	var peso := clampf(_t_gesto / 0.25, 0.0, 1.0) * clampf((GESTO_SEG - _t_gesto) / 0.3, 0.0, 1.0)
	peso = peso * peso * (3.0 - 2.0 * peso)
	var g: Dictionary = GESTOS[_gesto]
	# El gesto sigue a la mirada solo hasta cierto punto: mirando muy al costado (hasta 120°) o muy arriba/abajo,
	# los brazos tenían que cruzar el cuerpo o ir atrás de la cabeza y se rompían (partida 2026-12-28).
	var mira := Vector2(clampf(_mirada.x, -GESTO_YAW_MAX, GESTO_YAW_MAX), clampf(_mirada.y, -0.8, 0.5))
	var giro := Basis(Vector3.UP, mira.x) * Basis(Vector3.RIGHT, mira.y)
	var der := giro * Vector3.RIGHT
	var arr := giro * Vector3.UP
	var ade := giro * Vector3.FORWARD
	var base := _ojos_local + Vector3(0, -0.1, 0)
	if _k_mano <= 0.0:
		_k_mano = _medir_mano()
	var a_pers := func(v: Vector3) -> Vector3: return der * v.x + arr * v.y + ade * v.z
	_mod.giro_torso = peso
	# Hombros girados con el pecho (aproximado), para calcular hasta dónde llega el brazo
	_hombros_actuales()
	var giro_pecho := Basis(Vector3.UP, clampf(_mirada.x, -1.6, 1.6) * 0.22 + mira.x * 0.5 * peso)   # igual que MiradaModifier
	var centro_h: Vector3 = (_hombros["r"] + _hombros["l"]) * 0.5
	var hombros := {"r": centro_h + giro_pecho * (_hombros["r"] - centro_h), "l": centro_h + giro_pecho * (_hombros["l"] - centro_h)}
	# Dónde se hace el gesto. El que lo hace (primera persona) lo ve entero adelante de la cámara, mirando al
	# frente. Los demás lo ven en una pose natural: a la altura del pecho, adelante del cuerpo.
	var camara := _ojos_local + Vector3(0, 0, -CAMARA_ADELANTE)
	var centro: Vector3
	var a_vista: Callable = a_pers
	if not es_local:
		var vista := Basis(Vector3.UP, mira.x) * Basis(Vector3.RIGHT, clampf(mira.y, -0.4, 0.4) * 0.35)
		var vd := vista * Vector3.RIGHT
		var vu := vista * Vector3.UP
		var vf := vista * Vector3.FORWARD
		a_vista = func(v: Vector3) -> Vector3: return vd * v.x + vu * v.y + vf * v.z
	var llega_a := func(c: Vector3) -> bool:
		for lado in ["r", "l"]:
			if g.has(lado) and not g[lado].has("estira"):
				var o: Vector3 = c + a_vista.call(g[lado]["pos"] * _k_mano) + _corr[lado]
				if o.distance_to(hombros[lado]) > _alcance * (ESTIRA_1P * 0.95 if es_local else 0.97):
					return false
		return true
	if es_local:
		# Sobre la línea de la mirada, un poco abajo y lo más lejos que lleguen los brazos. Los de brazos
		# cortos lo hacen más abajo en la pantalla y más cerca, pero siempre adentro de lo que se ve.
		var hallado := false
		for baja in [0.27, 0.36, 0.46, 0.56]:
			var rayo: Vector3 = (a_pers.call(Vector3(0.0, -baja, 1.0)) as Vector3).normalized()
			var dist := 0.31
			while dist > 0.15 and not llega_a.call(camara + rayo * dist):
				dist -= 0.01
			centro = camara + rayo * dist
			if llega_a.call(centro):
				hallado = true
				break
		if not hallado:
			centro = camara + (a_pers.call(Vector3(0.0, -0.56, 1.0)) as Vector3).normalized() * 0.2
	else:
		centro = _ojos_local + a_vista.call(Vector3(0.0, -0.3, 0.34))
		# Brazos cortos: el centro se acerca al pecho hasta que las dos manos lleguen
		for i in 30:
			if llega_a.call(centro):
				break
			centro = centro.lerp(centro_h, 0.04)
	var contacto: String = g.get("contacto", "")
	if contacto != "":
		_ajustar_contacto(contacto, delta)
	for lado in ["r", "l"]:
		var orient_peso := 0.0
		if g.has(lado):
			var m: Dictionary = g[lado]
			var dir: Vector3 = m["dir_1p"] if es_local and m.has("dir_1p") else m["dir"]
			var t := _t_gesto
			var oscila := Vector3.ZERO
			if m.has("sube"):
				oscila.y += sin(t * 6.0) * float(m["sube"])
			if m.has("sacude"):
				oscila.y += sin(t * 14.0) * float(m["sacude"])
			if m.has("agita"):
				dir.x += sin(t * 9.0) * float(m["agita"])
			var obj: Vector3
			if m.has("estira"):
				# Hombros más anchos que lo normal (Gustavo): el brazo cruzaba en diagonal, la muñeca no
				# llegaba a girar y el gesto quedaba de costado (pelu, 2026-12-29). Se compensa.
				var ancho := maxf(absf(_hombros[lado].x) - HOMBRO_NORMAL, 0.0)
				var signo_h := 1.0 if lado == "r" else -1.0
				if es_local:
					# Primera persona: la mano adelante de la cámara, un poco a la derecha y abajo del centro
					# (con hombros anchos, más del lado del hombro, así el antebrazo va derecho)
					obj = camara + a_pers.call(Vector3(0.05 + ancho * 0.9, -0.15, 0.34) + oscila)
					# Si no llega (Gustavo tiene la cara más adelante que los hombros), la mano se acerca a la
					# cámara en vez de quedar con el brazo tirante, en diagonal y de costado.
					for i in 12:
						if obj.distance_to(hombros[lado]) <= _alcance * ESTIRA_1P * 0.92:
							break
						obj = camara + (obj - camara) * 0.92
				else:
					# Los demás: brazo casi estirado hacia adelante, a la altura del pecho (sin seguir del todo
					# la inclinación de la cabeza, así no queda sobre la mesa cuando mirás para abajo)
					var p1: Vector3 = m["pos"]
					obj = hombros[lado] + a_vista.call(Vector3(p1.x - ancho * 0.9 * signo_h, p1.y + 0.1, 0.0) + oscila) + (a_vista.call(Vector3(0, 0, 1)) as Vector3) * (_alcance * p1.z)
			else:
				obj = centro + a_vista.call(m["pos"] * _k_mano + oscila) + _corr[lado]
				# Ñaca ñaca: el vaivén va directo a la muñeca (sin esperar al corrector, que es lento y lo
				# dejaba blando y atrasado); la mano del agujerito acompaña un poquito al revés.
				if contacto == "anillo" and _contacto.has("eje"):
					var e := _empuje_naca()
					obj += -(_contacto["eje"] as Vector3) * e if lado == "r" else (_contacto["eje"] as Vector3) * e * 0.22
			var palma_v: Vector3 = m["palma_1p"] if es_local and m.has("palma_1p") else m["palma"]
			var y_dir: Vector3 = (a_vista.call(dir) as Vector3).normalized()
			var z_palma: Vector3 = a_vista.call(palma_v)
			if contacto == "anillo" and lado == "r" and _contacto.has("eje"):
				y_dir = -_contacto["eje"]   # el índice apunta al centro del agujerito
			z_palma = (z_palma - y_dir * z_palma.dot(y_dir)).normalized()
			var orient := Basis(y_dir.cross(z_palma), y_dir, z_palma)
			var signo := 1.0 if lado == "r" else -1.0
			var codo: Vector3 = base + a_pers.call(Vector3(0.45 * signo, -0.45, 0.05))
			var dedos: Array = m["dedos"]
			var abre: Array = m.get("abre", [0.0, 0.0, 0.0, 0.0, 0.0])
			var dr: Array = _mod.dedos_r if lado == "r" else _mod.dedos_l
			var ar: Array = _mod.abre_r if lado == "r" else _mod.abre_l
			for i in 5:
				dr[i] = _a_v3(dr[i]).lerp(_a_v3(dedos[i]), peso)
				ar[i] = lerpf(0.0, float(abre[i]), peso)
			if lado == "r":
				_mano_r = _mano_r.lerp(obj, peso)
				_codo_r = _codo_r.lerp(codo, peso)
				_mod.orient_r = orient
				_mod.ahueca_r = m.get("ahueca", [])
			else:
				_mano_l = _mano_l.lerp(obj, peso)
				_codo_l = _codo_l.lerp(codo, peso)
				_mod.orient_l = orient
			orient_peso = peso
		if lado == "r":
			_mod.peso_orient_r = orient_peso
			_mod.dedos_abs_r = orient_peso
			if orient_peso == 0.0:
				_mod.abre_r = [0.0, 0.0, 0.0, 0.0, 0.0]
		else:
			_mod.peso_orient_l = orient_peso
			_mod.dedos_abs_l = orient_peso
			if orient_peso == 0.0:
				_mod.abre_l = [0.0, 0.0, 0.0, 0.0, 0.0]
	if _t_gesto >= GESTO_SEG:
		_gesto = ""


## Muerto: las manos quedan tiradas sobre el mantel, flojas, con la palma para abajo y los dedos
## apenas doblados y algo abiertos (antes quedaban en garra, con las muñecas hundidas en la mesa).
const DEDOS_MUERTO := [Vector3(0.22, 0.28, 0.14), Vector3(0.26, 0.3, 0.16), Vector3(0.3, 0.32, 0.18), Vector3(0.34, 0.34, 0.2), Vector3(0.12, 0.18, 0.1)]
const ABRE_MUERTO := [0.08, 0.0, 0.06, 0.14, 0.35]


func _manos_muerto(delta: float) -> void:
	_mod.giro_torso = move_toward(_mod.giro_torso, 0.0, delta * 4.0)
	var w := clampf(_t_muerto / 0.5, 0.0, 1.0)
	# Brazos del que se desplomó: las manos abiertas sobre el mantel, a los costados de donde cae el
	# pecho, y los codos afuera, a la altura de la mesa. Con los codos de estar sentado (abajo, junto a
	# la cadera) quedaban debajo del mantel y los antebrazos salían sueltos (partida de 2026-12-28).
	var k := 1.0 - exp(-delta * 5.0)
	_mano_r = _mano_r.lerp(Vector3(MANO_MUERTO_X, MESA_Y + 0.01, _z_mano - 0.02), k)
	_mano_l = _mano_l.lerp(Vector3(-MANO_MUERTO_X, MESA_Y + 0.01, _z_mano - 0.02), k)
	_codo_r = _codo_r.lerp(Vector3(0.75, MESA_Y + 0.12, _z_mano + 0.15), k)
	_codo_l = _codo_l.lerp(Vector3(-0.75, MESA_Y + 0.12, _z_mano + 0.15), k)
	for lado in ["r", "l"]:
		var signo := 1.0 if lado == "r" else -1.0
		# Los dedos para adelante y un poco hacia afuera, pegados al mantel; la palma mira a la mesa.
		var y_dir := Vector3(0.38 * signo, -0.08, -1.0).normalized()
		var z_palma := Vector3.DOWN
		z_palma = (z_palma - y_dir * z_palma.dot(y_dir)).normalized()
		var orient := Basis(y_dir.cross(z_palma), y_dir, z_palma)
		var dr: Array = _mod.dedos_r if lado == "r" else _mod.dedos_l
		var ar: Array = _mod.abre_r if lado == "r" else _mod.abre_l
		for i in 5:
			dr[i] = _a_v3(dr[i]).lerp(DEDOS_MUERTO[i], w)
			ar[i] = lerpf(float(ar[i]), ABRE_MUERTO[i], w)
		if lado == "r":
			_mod.orient_r = orient
			_mod.peso_orient_r = w
			_mod.dedos_abs_r = w
		else:
			_mod.orient_l = orient
			_mod.peso_orient_l = w
			_mod.dedos_abs_l = w


## Mide (con la pose ya modificada) las puntas del índice y el pulgar de las dos manos, para los gestos
## en que las manos se tocan. Cada personaje tiene manos y brazos distintos: así el contacto sale en todos.
func _medir_contacto() -> void:
	if _gesto == "" or not GESTOS[_gesto].has("contacto") or _skeleton == null:
		return
	var ap := global_transform.affine_inverse() * _skeleton.global_transform
	var pos := func(n: String) -> Vector3:
		var i := _skeleton.find_bone(n)
		return ap * _skeleton.get_bone_global_pose(i).origin if i >= 0 else Vector3.ZERO
	var punta := func(dedo: String, l: String) -> Vector3:
		var b: Vector3 = pos.call(dedo + "_02." + l)
		var c: Vector3 = pos.call(dedo + "_03." + l)
		return c + (c - b) * 0.85
	for l in ["R", "L"]:
		var s: String = l.to_lower()
		_contacto["i" + s] = punta.call("indice", l)
		_contacto["p" + s] = punta.call("pulgar", l)
		_contacto["m" + s] = pos.call("hand." + l)
	if GESTOS[_gesto]["contacto"] == "anillo":
		# El agujerito de la izquierda: índice y pulgar forman un aro. Centro = promedio, eje = normal (Newell).
		var aro: Array = [pos.call("indice_01.L"), pos.call("indice_02.L"), pos.call("indice_03.L"), _contacto["il"],
			_contacto["pl"], pos.call("pulgar_03.L"), pos.call("pulgar_02.L")]
		var c := Vector3.ZERO
		var n := Vector3.ZERO
		for i in aro.size():
			var a: Vector3 = aro[i]
			var b: Vector3 = aro[(i + 1) % aro.size()]
			c += a / aro.size()
			n += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
		if n.length() < 0.0001:
			return
		n = n.normalized()
		if n.dot(_contacto["mr"] - c) < 0.0:
			n = -n
		_contacto["centro"] = c
		_contacto["eje"] = n


## Cuánto entra el índice en el agujerito ahora (negativo = afuera). Unas 2 idas y vueltas por segundo:
## entra rápido y sale un poco más lento, como un empujón.
const NACA_HZ := 2.0
func _empuje_naca() -> float:
	var f := fposmod(_t_gesto * NACA_HZ, 1.0)
	var u := smoothstep(0.0, 0.38, f) if f < 0.38 else 1.0 - smoothstep(0.38, 1.0, f)
	return lerpf(-0.022, 0.042, u) * _k_mano


## Corrige las muñecas (y la inclinación) para que los dedos se toquen donde tienen que tocarse.
func _ajustar_contacto(tipo: String, delta: float) -> void:
	if not _contacto.has("ir"):
		return
	var k := clampf(delta * 6.0, 0.0, 0.2)
	if tipo == "anillo" and _contacto.has("centro"):
		# El índice derecho entra y sale del agujerito, siempre por el medio
		var deseado: Vector3 = _contacto["centro"] - _contacto["eje"] * _empuje_naca()
		_corr["r"] += (deseado - _contacto["ir"]) * k
	for l in ["r", "l"]:
		_corr[l] = (_corr[l] as Vector3).limit_length(0.25)


## Dónde están los hombros ahora (pose sentado de la animación, antes de girar el pecho).
func _hombros_actuales() -> void:
	var sk: Skeleton3D = _mod.get_skeleton() if _mod else null
	if sk == null:
		return
	var a_pers := global_transform.affine_inverse() * sk.global_transform
	for lado in ["r", "l"]:
		var h := sk.find_bone("upper_arm." + lado.to_upper())
		if h >= 0:
			_hombros[lado] = a_pers * sk.get_bone_global_pose(h).origin


## Apretar el botón: la mano izquierda con el índice estirado para abajo.
func _apretar(delta: float) -> void:
	if _apretar_t < 0.0 or _mod == null:
		return
	_apretar_t += delta
	var t := _apretar_t
	var peso := clampf(t / 0.3, 0.0, 1.0) * clampf((1.15 - t) / 0.3, 0.0, 1.0)
	peso = peso * peso * (3.0 - 2.0 * peso)
	if _k_mano <= 0.0:
		_k_mano = _medir_mano()
	# Bajar: arriba del botón, después hasta la tapa (0.35-0.55 s), y vuelve
	var baja := clampf((t - 0.25) / 0.17, 0.0, 1.0) * clampf((0.75 - t) / 0.15, 0.0, 1.0)
	var adelante := Vector3(0, 0, -1)
	var dir := (adelante * 0.45 + Vector3.DOWN).normalized()
	# El índice no está en el eje de la mano: sin correrla, el dedo caía al costado del botón (medido en los ocho)
	var punta := _apretar_pos + Vector3(-0.07, 0.058, 0.01) + Vector3(0, 0.1 * (1.0 - baja), 0)
	var largo := 0.31 * _k_mano
	var muneca := punta - dir * largo
	var palma := (Vector3(0, 0, 1) - dir * Vector3(0, 0, 1).dot(dir)).normalized()
	_mano_l = _mano_l.lerp(muneca, peso)
	_codo_l = _codo_l.lerp(Vector3(-0.5, 0.75, -0.05), peso)
	_mod.orient_l = Basis(dir.cross(palma), dir, palma)
	_mod.peso_orient_l = maxf(_mod.peso_orient_l, peso)
	_mod.dedos_abs_l = maxf(_mod.dedos_abs_l, peso)
	var objetivo := [0.05, PUNIO, PUNIO, PUNIO, PULGAR_CRUZADO]
	_mod.abre_l[4] = lerpf(float(_mod.abre_l[4]), PULGAR_CRUZADO_ABRE, peso)
	for i in 5:
		_mod.dedos_l[i] = _a_v3(_mod.dedos_l[i]).lerp(_a_v3(objetivo[i]), peso)
	if t >= 1.15:
		_apretar_t = -1.0


# --- Premio: cerveza y maníes -----------------------------------------------------

## Dónde quedan sobre la mesa, en polares desde el centro (0 rad = el jugador, + = su derecha). Es el espacio
## libre medido con 8 sentados: antes el vaso quedaba metido entre su mano y la del vecino.
const CERVEZA_R := 0.77
const CERVEZA_ANG := 0.39
const MANI_R := 0.76
const MANI_ANG := 0.21
const Y_PREMIO := 0.779
const ALTO_VASO := PremioModelos.ALTO_VASO
const TOMAR_SEG := 2.6


func _en_mesa(r: float, ang: float) -> Vector3:
	return Vector3(sin(ang) * r, Y_PREMIO, cos(ang) * r - Vector2(position.x, position.z).length())


func _pos_cerveza_local() -> Vector3:
	return _en_mesa(CERVEZA_R, CERVEZA_ANG)


func _pos_mani_local() -> Vector3:
	return _en_mesa(MANI_R, MANI_ANG)


## Dónde apoya el bartender cada cosa.
func lugares_premio() -> Dictionary:
	return {
		"vaso": Transform3D(global_basis, global_transform * _pos_cerveza_local()),
		"plato": Transform3D(global_basis, global_transform * _pos_mani_local()),
	}


func posicion_cerveza() -> Vector3:
	if _vaso:
		return _vaso.global_position + global_basis.y * ALTO_VASO * 0.5
	return global_transform * _pos_cerveza_local()


func tiene_cerveza() -> bool:
	return _vaso != null and _vaso.visible and _sorbos > 0


func sorbos_cerveza() -> int:
	return _sorbos


func tomando() -> bool:
	return _tomar_t >= 0.0 or _recibe != "" or sorpresa.usando()


func tiene_manies() -> bool:
	return _plato_mani != null and _plato_mani.visible


func _armar_premio() -> void:
	if _premio:
		return
	_premio = Node3D.new()
	_premio.name = "Premio"
	add_child(_premio)
	_vaso_partes = PremioModelos.vaso(_premio)
	_vaso = _vaso_partes.nodo
	_vaso.position = _pos_cerveza_local()
	var plato := PremioModelos.plato(_premio)
	_plato_mani = plato.nodo
	_plato_mani.position = _pos_mani_local()
	_manies = plato.manies
	# Reborde que se prende cuando lo mirás (solo en tu PC) + cartelito "E: tomar"
	var borde := StandardMaterial3D.new()
	borde.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	borde.albedo_color = Color(1.0, 0.85, 0.25)
	borde.cull_mode = BaseMaterial3D.CULL_FRONT
	_borde_vaso = Geo.cilindro(_vaso, 0.047, 0.04, ALTO_VASO + 0.014, Vector3(0, ALTO_VASO / 2.0, 0), borde)
	_borde_vaso.visible = false
	_cartel_vaso = Label3D.new()
	_cartel_vaso.text = "E: tomar"
	_cartel_vaso.font_size = 44
	_cartel_vaso.pixel_size = 0.001
	_cartel_vaso.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_cartel_vaso.no_depth_test = true
	_cartel_vaso.modulate = Color(1.0, 0.9, 0.4)
	_cartel_vaso.outline_size = 10
	_cartel_vaso.outline_modulate = Color(0, 0, 0)
	_cartel_vaso.position = Vector3(0, ALTO_VASO + 0.06, 0)
	_cartel_vaso.visible = false
	_vaso.add_child(_cartel_vaso)
	_vaso.visible = false
	_plato_mani.visible = false


func _nivel_cerveza(sorbos: float) -> void:
	PremioModelos.nivel(_vaso_partes, sorbos)


## El bartender le deja un vaso lleno.
func poner_cerveza(sorbos: int) -> void:
	_armar_premio()
	if _recibe == "vaso":
		_recibe = ""
	_sorbos = sorbos
	_tomar_t = -1.0
	_vaso.visible = true
	_vaso.position = _pos_cerveza_local()
	_vaso.rotation = Vector3.ZERO
	_nivel_cerveza(float(sorbos))


func poner_manies(si: bool) -> void:
	_armar_premio()
	_plato_mani.visible = si
	set_manies_llenos(true)


## Platito con maníes o vacío (mientras se recargan).
func set_manies_llenos(si: bool) -> void:
	for m in _manies:
		m.visible = si


## Solo en la PC del dueño: reborde y "E: tomar" cuando mira el vaso.
func resaltar_cerveza(si: bool) -> void:
	if _borde_vaso:
		_borde_vaso.visible = si
		_cartel_vaso.visible = si


func sacar_premio() -> void:
	if _premio:
		_vaso.visible = false
		_plato_mani.visible = false
	_sorbos = 0
	_tomar_t = -1.0
	_recibe = ""
	en_pedo = 0.0
	_aplicar_pedo_visual(0.0)


# --- El bartender le alcanza las cosas ------------------------------------------------
# Con la mesa llena el bartender no llega a la mesa sin meterse adentro de alguien: estira el brazo por el
# hueco entre las dos sillas y el que ganó agarra cada cosa de su mano y la apoya en su lugar.

const RECIBE_AGARRA := 0.55      ## segundos hasta que la mano llega a lo que le alcanzan
const RECIBE_SEG := 1.75         ## la apoya y vuelve
var _recibe := ""                ## "vaso", "plato" o "sorpresa" mientras lo está agarrando
var _recibe_t := 0.0
var _recibe_desde := Vector3.ZERO   ## dónde se lo ofrecen (espacio del personaje)
var _beber := Vector3.ZERO   ## corrimiento del vaso al tomar (picos largos)
var _alcanza := 0.0              ## 0 a 1: cuánto se inclina para llegar a lo que está lejos sobre la mesa


## El bartender le ofrece algo (base del objeto en pos). La mano va a buscarlo; el bartender lo suelta
## a los RECIBE_AGARRA segundos llamando a poner_cerveza/poner_manies y después a llevar_a_la_mesa.
func recibir(cual: String, pos: Vector3) -> void:
	_armar_premio()
	_recibe = cual
	_recibe_t = 0.0
	_recibe_desde = to_local(pos)


## Ya es suyo: arranca desde donde estaba en la mano del bartender.
func llevar_a_la_mesa(cual: String, pos: Vector3) -> void:
	_recibe = cual
	_recibe_t = RECIBE_AGARRA
	_recibe_desde = to_local(pos)
	_cosa(cual).position = _recibe_desde


func _cosa(cual: String) -> Node3D:
	return _vaso if cual == "vaso" else (_plato_mani if cual == "plato" else sorpresa.piezas.raiz)


func _recibir(delta: float) -> void:
	if _recibe == "" or _mod == null:
		return
	if explotado:
		_recibe = ""
		return
	_recibe_t += delta
	var t := _recibe_t
	var es_vaso := _recibe == "vaso"
	if _recibe == "sorpresa" and t >= RECIBE_AGARRA and sorpresa.tipo == "":
		_recibe = ""   # se la sacaron mientras la agarraba
		return
	var destino := _pos_cerveza_local() if es_vaso else _pos_mani_local()
	var en_mesa := 1.0
	if _recibe == "sorpresa":
		destino = sorpresa.lugar()
		if sorpresa.tipo == "habano":   # se los lleva a la cara
			destino = _ojos_sin_camara() + Vector3(0, -0.06, -0.2)
			en_mesa = 0.0
	var k := smoothstep(0.0, 1.0, clampf((t - RECIBE_AGARRA - 0.05) / 0.65, 0.0, 1.0))
	# Primero hacia adentro y recién después para abajo, por arriba de las manos del vecino.
	var pos := _recibe_desde.lerp(destino, minf(k * 1.5, 1.0))
	pos.y = lerpf(_recibe_desde.y, destino.y, smoothstep(0.45, 1.0, k))
	if t >= RECIBE_AGARRA:
		_cosa(_recibe).position = pos
	var suelta := clampf((RECIBE_SEG - t) / 0.4, 0.0, 1.0)
	var peso := smoothstep(0.0, 1.0, minf(clampf(t / (RECIBE_AGARRA * 0.9), 0.0, 1.0), suelta))
	_alcanza = maxf(_alcanza, k * suelta * en_mesa)
	# El plato, del borde de su lado: al costado va el vaso.
	var giro := Basis() if _recibe != "plato" else Basis(Vector3.UP, -1.05 * k)
	var radio := PremioModelos.RADIO_VASO if es_vaso else (PremioModelos.RADIO_PLATO if _recibe == "plato" else 0.045)
	_agarre_en_mesa(pos + Vector3(0, ALTO_VASO * 0.6 if es_vaso else 0.025, 0), giro,
		radio, peso, k * en_mesa)
	if t >= RECIBE_SEG:
		_cosa(_recibe).position = destino
		if _recibe == "sorpresa" and sorpresa.tipo == "habano":
			sorpresa._ponerse()
		_recibe = ""


## Agarra o suelta algo que está sobre la mesa (en_mesa = 1) viniendo desde arriba: con la mesa llena, a la
## altura del mantel la mano se llevaba puestos los dedos del vecino.
func _agarre_en_mesa(centro: Vector3, b: Basis, radio: float, peso: float, en_mesa: float) -> void:
	_pose_agarre(1, centro, b * Basis(Vector3.RIGHT, -0.65 * en_mesa), radio, peso)
	_mano_r.y += 0.16 * sin(PI * peso)
	_codo_r = _codo_r.lerp(Vector3(0.33, 1.6, -0.1), peso * en_mesa)   # codo para arriba, no para el vecino


## El vaso y los maníes están más lejos que las manos: se tira un poco para adelante para llegar. En primera
## persona el tronco no se mueve (taparía la cámara): se estira el brazo, como en los gestos.
func _estirarse() -> void:
	if _mod == null:
		return
	if es_local:
		if _alcanza > 0.0:
			_mod.estira_brazos = maxf(_mod.estira_brazos, lerpf(1.0, 1.5, _alcanza))
		_mod.inclina = Vector2.ZERO
	else:
		if _k_mano <= 0.0:
			_k_mano = _medir_mano()
		# Los de brazos cortos se inclinan más.
		_mod.inclina = Vector2(0.0, clampf(0.55 + (0.5 - _alcance) * 3.0, 0.3, 0.85) * _alcanza)


## Un sorbo: agarra el vaso con la derecha, se lo lleva a la boca y lo vuelve a apoyar.
func tomar_cerveza(quedan: int) -> void:
	if _vaso == null or explotado:
		return
	_sorbos_despues = quedan
	_tomar_t = 0.0
	get_tree().create_timer(1.1).timeout.connect(func():
		if is_instance_valid(self) and not explotado:
			Sonidos.tocar_en("sorbo", posicion_ojos(), -6.0))


func _tomar(delta: float) -> void:
	if _tomar_t < 0.0 or _mod == null or _vaso == null:
		return
	_tomar_t += delta
	var t := _tomar_t
	if _k_mano <= 0.0:
		_k_mano = _medir_mano()
	var mesa_pos := _pos_cerveza_local()
	var boca := _ojos_sin_camara() + Vector3(0.02, -0.15, -0.17)
	if es_local:
		boca += Vector3(0.02, -0.1, -0.12)   # en primera persona, un poco más abajo para que se vea el vaso
	else:
		boca += _beber
	# 0-0.5 va al vaso · 0.5-1.0 lo sube · 1.0-1.7 toma · 1.7-2.2 lo baja · 2.2-2.6 suelta
	var sube := clampf((t - 0.5) / 0.5, 0.0, 1.0) * clampf((2.2 - t) / 0.5, 0.0, 1.0)
	sube = sube * sube * (3.0 - 2.0 * sube)
	var inclina := clampf((t - 0.85) / 0.35, 0.0, 1.0) * clampf((1.85 - t) / 0.3, 0.0, 1.0)
	var pos_vaso := mesa_pos.lerp(boca - Vector3(0, ALTO_VASO * 0.85, -0.03), sube)
	_vaso.position = pos_vaso
	_vaso.rotation = Vector3(inclina * 1.05, 0, 0)
	var nivel := float(_sorbos)
	if t > 1.0:
		nivel = lerpf(float(_sorbos), float(_sorbos_despues), clampf((t - 1.0) / 0.7, 0.0, 1.0))
	_nivel_cerveza(nivel)
	var peso := clampf(t / 0.45, 0.0, 1.0) * clampf((TOMAR_SEG - t) / 0.4, 0.0, 1.0)
	peso = peso * peso * (3.0 - 2.0 * peso)
	var b_vaso := Basis.from_euler(Vector3(inclina * 1.05, 0, 0))
	_alcanza = maxf(_alcanza, peso * (1.0 - sube))
	_agarre_en_mesa(_vaso.transform * Vector3(0, ALTO_VASO * 0.6, 0), b_vaso, PremioModelos.RADIO_VASO, peso, 1.0 - sube)
	if t >= TOMAR_SEG:
		_tomar_t = -1.0
		_sorbos = _sorbos_despues
		_vaso.position = mesa_pos
		_vaso.rotation = Vector3.ZERO
		_nivel_cerveza(float(_sorbos))
		if _sorbos <= 0:
			# vaso vacío: queda la espuma pegada un ratito y desaparece
			get_tree().create_timer(4.0).timeout.connect(func():
				if is_instance_valid(self) and _sorbos <= 0 and _vaso:
					_vaso.visible = false)


## Los ojos en espacio del personaje, sin el corrimiento de la cámara en primera persona.
func _ojos_sin_camara() -> Vector3:
	var o := _ojos_local
	if es_local:
		o -= Vector3(0, 0, -CAMARA_ADELANTE)
	return o


## Cabeza para atrás mientras toma (la pisa en el modifier).
func _inclinar_tomando() -> float:
	if _tomar_t < 0.0:
		return 0.0
	return clampf((_tomar_t - 0.8) / 0.3, 0.0, 1.0) * clampf((1.9 - _tomar_t) / 0.3, 0.0, 1.0)


# --- En pedo ------------------------------------------------------------------------

## Se pone en pedo: se balancea, cachetes colorados, burbujitas y la voz sube y baja.
func emborrachar(segundos: float) -> void:
	en_pedo = maxf(en_pedo, segundos)
	_pedo_total = en_pedo
	if not es_local:
		get_tree().create_timer(0.6).timeout.connect(func():
			if is_instance_valid(self) and en_pedo > 0.0:
				Sonidos.tocar_en("hipo", posicion_ojos(), -4.0))


## 0 a 1: qué tan en pedo está ahora (entra y sale suave).
func nivel_pedo() -> float:
	if en_pedo <= 0.0:
		return 0.0
	return clampf(en_pedo / 2.5, 0.0, 1.0) * clampf((_pedo_total - en_pedo) / 1.5, 0.0, 1.0)


func _borracho(delta: float) -> void:
	if en_pedo > 0.0:
		en_pedo = maxf(en_pedo - delta, 0.0)
		if randf() < delta * 0.12 and not es_local:
			Sonidos.tocar_en("hipo", posicion_ojos(), -6.0)
	var w := nivel_pedo()
	if not explotado:
		_mod.yaw += w * (0.32 * sin(_t * 1.1) + 0.08 * sin(_t * 2.9))
		_mod.pitch += w * (0.14 * sin(_t * 0.8 + 1.0) - 0.08) + _inclinar_tomando() * 0.45
		_mod.pitch -= sueno * 0.75
		if _modelo:
			_modelo.transform = _pose_modelo(w)
	_aplicar_pedo_visual(w)


func _aplicar_pedo_visual(w: float) -> void:
	if w > 0.0 and _cachetes.is_empty() and _cabeza_att and not es_local:
		var rojo := Geo.mat(Color(1.0, 0.12, 0.15, 0.55), 0.9)
		rojo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rojo.emission_enabled = true
		rojo.emission = Color(0.6, 0.0, 0.05)
		rojo.emission_energy_multiplier = 0.4
		var z := _papel.position.z * 0.9 if _papel else 0.18
		for lado in [-1.0, 1.0]:
			var c := Geo.esfera(_cabeza_att, 0.04, Vector3(0.085 * lado, 0.08, z), rojo, Vector3(1.0, 0.6, 0.35))
			_cachetes.append(c)
		_burbujas = CPUParticles3D.new()
		_burbujas.amount = 10
		_burbujas.lifetime = 1.6
		_burbujas.direction = Vector3(0, 1, 0.3)
		_burbujas.spread = 25.0
		_burbujas.initial_velocity_min = 0.12
		_burbujas.initial_velocity_max = 0.25
		_burbujas.gravity = Vector3(0, 0.05, 0)
		_burbujas.scale_amount_min = 0.5
		_burbujas.scale_amount_max = 1.3
		var bm := SphereMesh.new()
		bm.radius = 0.012
		bm.height = 0.024
		bm.radial_segments = 8
		bm.rings = 4
		var bmat := Geo.vidrio(Color(0.85, 0.95, 1.0, 0.45))
		bmat.emission_enabled = true
		bmat.emission = Color(0.4, 0.5, 0.6)
		bm.material = bmat
		_burbujas.mesh = bm
		_burbujas.position = Vector3(0.06, 0.32, 0.05)
		_burbujas.emitting = false
		_cabeza_att.add_child(_burbujas)
	for c in _cachetes:
		c.visible = w > 0.02 and not explotado
		c.transparency = 1.0 - w
	if _burbujas:
		_burbujas.emitting = w > 0.3 and not explotado


# --- Maníes ---------------------------------------------------------------------------

func posicion_mano_tiro() -> Vector3:
	return global_transform * (_ojos_local + Vector3(0.18, -0.2, -0.3))


## Movimiento rápido de la mano derecha al tirar un maní.
func tirar_mani() -> void:
	_tiro_t = 0.0


func _tirar(delta: float) -> void:
	if _tiro_t < 0.0 or _mod == null:
		return
	_tiro_t += delta
	var t := _tiro_t
	var peso := sin(clampf(t / 0.45, 0.0, 1.0) * PI)
	var obj := _ojos_local + Vector3(0.2, -0.3, -0.25 - 0.1 * clampf(t / 0.2, 0.0, 1.0))
	_mano_r = _mano_r.lerp(obj, peso * 0.8)
	_codo_r = _codo_r.lerp(Vector3(0.5, 0.8, 0.0), peso * 0.8)
	if t >= 0.45 and _tomar_t < 0.0:
		_tiro_t = -1.0


## Le tiraron humo en la cara.
func toser() -> void:
	set_expresion("squint", 2.6)
	_sobresalto = 1.0
	_sobresalto_dir = Vector2(0.0, -0.5)
	Sonidos.tocar_en("tos", posicion_ojos(), -3.0)


## Le pegó un maní: la cabeza rebota como resorte (cómico, cortito).
func rebote(desde: Vector3) -> void:
	_rebote_t = 0.0
	var d := global_transform.affine_inverse().basis * (posicion_ojos() - desde)
	_rebote_dir = Vector3(d.x, 0, d.z).normalized()


func _rebotar(delta: float) -> void:
	if _rebote_t < 0.0 or explotado:
		return
	_rebote_t += delta
	var t := _rebote_t
	var resorte := sin(t * 26.0) * exp(-t * 5.5)
	if _inflando < 0.0:
		_mod.escala_cabeza = Vector3(1.0 + 0.13 * resorte, 1.0 - 0.16 * resorte, 1.0 + 0.13 * resorte)
	_mod.yaw += -_rebote_dir.x * 0.35 * resorte
	_mod.pitch += 0.25 * absf(resorte)
	if t >= 1.0:
		_rebote_t = -1.0
		if _inflando < 0.0:
			_mod.escala_cabeza = Vector3.ONE


# --- Ruleta rusa ---------------------------------------------------------------------

## El tiro le pega y le quedan vidas: cabeza para atrás, cae sobre la mesa ~3 s, se cura y se
## levanta de golpe, mareado. dir: hacia dónde iba la bala (la cabeza cae para ese lado).
func recibir_tiro(dir: Vector3 = Vector3.ZERO) -> void:
	if explotado:
		return
	_herido_t = 0.0
	_golpe_lado = _lado_del_golpe(dir)
	_preparar_contorno()
	if _mod:
		_mod.cachete = _golpe_lado
		_ojos_golpe = _ojos_cuerpo()
	_expresion = "eyes_wide"
	_expresion_t = 0.4


func herido() -> bool:
	return _herido_t >= 0.0


func _herida(delta: float) -> void:
	if _herido_t < 0.0 or explotado:
		return
	_herido_t += delta
	var t := _herido_t
	var d := 0.0
	if t < 0.1:
		d = -0.55 * (t / 0.1)                     # latigazo para atrás
	elif t < 0.45:
		var k := (t - 0.1) / 0.35
		d = lerpf(-0.55, 1.0, k * k)              # se va de jeta a la mesa
	elif t < 3.0:
		d = 1.0 + sin(minf(t - 0.45, 0.25) / 0.25 * PI) * 0.06
		_expresion = "squint"
		_expresion_t = 0.3
	elif t < 3.25:
		var k := (t - 3.0) / 0.25
		d = lerpf(1.0, -0.12, k)                  # se levanta de golpe
	elif t < 3.6:
		d = lerpf(-0.12, 0.0, (t - 3.25) / 0.35)
	else:
		_herido_t = -1.0
		_mod.desplome = 0.0
		_mod.cachete = 0.0
		emborrachar(3.5)                          # queda mareado
		return
	_mod.desplome = d * (1.0 - clampf(caido, 0.0, 1.0))   # si ya estaba en el piso, se queda ahí
	if d > 0.3:
		var k := 1.0 - exp(-delta * 8.0)
		_mano_r = _mano_r.lerp(Vector3(0.26, MESA_Y, _z_mano - 0.14), k)
		_mano_l = _mano_l.lerp(Vector3(-0.26, MESA_Y, _z_mano - 0.14), k)


## Dónde está el modelo: sentado derecho, ladeado (silla coja, + = a su derecha) o en el piso, boca
## arriba y medio de costado, con la cabeza para el lado de caido_lado y para atrás (lejos de la mesa
## y del de al lado). La pose floja y el apoyo en el piso los hace MiradaModifier._aflojar.
func _pose_modelo(pedo: float = 0.0) -> Transform3D:
	var base := Basis(Vector3.UP, PI)
	var lado := Basis(Vector3.FORWARD, ladeo * (1.0 - caido) + pedo * 0.06 * sin(_t * 0.9))
	var sentado := lado * base
	var origen := Vector3(0, _y_base, 0)
	if caido > 0.0:
		var e := _suave_caida()
		# Acostado: +Y del modelo (la cabeza) hacia _hacia_piso, el frente para arriba y algo hacia la mesa
		var al_costado := Vector3.UP.cross(_hacia_piso) * caido_lado
		var frente := (Vector3.UP * cos(PISO_ROLIDO) + al_costado * sin(PISO_ROLIDO)).normalized()
		var acostado := Basis(_hacia_piso.cross(frente), _hacia_piso, frente)
		sentado = Basis(Quaternion(sentado).slerp(Quaternion(acostado), e))
		# La cadera hace una curva: primero se va para el costado y después baja
		var final := _cadera_piso
		origen = Vector3(final.x * sin(e * PI / 2.0), lerpf(_y_base, 0.0, e), final.z * sin(e * PI / 2.0))
	return Transform3D(sentado.scaled_local(Vector3.ONE * _escala_base), origen)


const PISO_ROLIDO := 0.4      ## radianes: cuánto queda girado hacia la mesa (0 = bien boca arriba)
const PISO_LARGO := 1.75      ## lo que ocupa acostado, desde la cadera hasta las orejas


## La caída acelera, como cualquier cosa que se cae.
func _suave_caida() -> float:
	var c := clampf(caido, 0.0, 1.0)
	return c * c


const PISO_ANGULOS := [0.64, 0.8, 0.95, 1.1, 1.25, 1.4, 1.5, 0.45, 0.25, 0.05]
const BARRA_Z := -2.08        ## más allá están las banquetas y la barra
const METEGOL := Vector2(-3.05, 2.35)   ## BarVivo._rincon
const METEGOL_RADIO := 1.2    ## con las varillas y el ancho de un cuerpo


## Para dónde cae: atrás y al costado. Si ahí están la barra, el metegol o una pared, prueba otro ángulo.
func _elegir_piso() -> void:
	for vuelta in 2:
		for cadera in [Vector2(0.24, 0.3), Vector2(0.4, 0.12)]:   # la segunda, más pegado a la mesa
			_cadera_piso = Vector3(cadera.x * caido_lado, 0, cadera.y)
			for ang in PISO_ANGULOS:
				_hacia_piso = Vector3(sin(ang) * caido_lado, 0, cos(ang))
				if _piso_libre(_hacia_piso):
					return
		caido_lado = -caido_lado   # de este lado no hay lugar (la barra): cae para el otro
	_hacia_piso = Vector3(sin(1.45) * caido_lado, 0, cos(1.45))


func _piso_libre(hacia: Vector3) -> bool:
	for k in [0.6, 0.8, 1.0]:
		var q: Vector3 = global_transform * (_cadera_piso + hacia * PISO_LARGO * k)
		if absf(q.x) > Bodegon.ANCHO / 2.0 - 0.4 or absf(q.z) > Bodegon.LARGO / 2.0 - 0.4:
			return false
		if q.x < 1.5 and q.z < BARRA_Z:
			return false
		if Vector2(q.x, q.z).distance_to(METEGOL) < METEGOL_RADIO:
			return false
	return true


## Mientras está en el piso: la silla volcada, el golpe y qué manos están sueltas.
func _en_el_piso(delta: float) -> void:
	if caido <= 0.0:
		if _mod.tirado > 0.0:
			_mod.tirado = 0.0
			_mod.sacude = 0.0
			_t_piso = -1.0
			_volcar_silla(0.0)
		return
	if _mod.tirado <= 0.0:
		_elegir_piso()
		_preparar_contorno()
		terminar_gesto()
	var e := _suave_caida()
	if caido >= 1.0:
		if _t_piso < 0.0:
			_t_piso = 0.0
		_t_piso += delta
	_mod.tirado = maxf(smoothstep(0.15, 1.0, e), 0.002)
	_mod.tirado_lado = caido_lado
	_mod.sacude = sin(clampf(_t_piso / 0.32, 0.0, 1.0) * PI) if _t_piso >= 0.0 else 0.0
	# Tirado mira apenas para los costados: la cabeza está apoyada en el piso
	_mod.yaw *= lerpf(1.0, 0.45, e)
	_mod.pitch *= lerpf(1.0, 0.25, e)
	var ocupada_r := sorpresa.usando() or _arma_peso > 0.05 or _estado_papel != "" or _tomar_t >= 0.0 or _tiro_t >= 0.0 or _gesto != "" or esposado
	var ocupada_l := _izq_peso > 0.05 or _apretar_t >= 0.0 or _gesto != "" or esposado
	_mod.suelta_r = move_toward(_mod.suelta_r, 0.0 if ocupada_r else 1.0, delta * 5.0)
	_mod.suelta_l = move_toward(_mod.suelta_l, 0.0 if ocupada_l else 1.0, delta * 5.0)
	_volcar_silla(e)


## La silla se vuelca para atrás y para el otro lado, y queda tirada al costado.
func _volcar_silla(e: float) -> void:
	if not _silla.has_meta("parada"):
		_silla.set_meta("parada", _silla.transform)
	var parada: Transform3D = _silla.get_meta("parada")
	if e <= 0.0:
		_silla.transform = parada
		_silla.remove_meta("parada")
		return
	var k := smoothstep(0.0, 0.85, e)
	# Acostada sobre el respaldo (el respaldo está del lado +Z)
	var giro := Basis(Vector3.UP, -0.75 * caido_lado * k) * Basis(Vector3.RIGHT, 1.5 * k + sin(k * PI) * 0.12)
	var o := parada.origin + Vector3(-0.38 * caido_lado, 0.0, -0.1) * k
	o.y = lerpf(o.y, 0.19, k)   # apoyada en el borde del asiento
	_silla.transform = Transform3D(giro * parada.basis, o)


## Los bordes del cuerpo de cada modelo, para apoyarlo en el piso o en la mesa sin números a mano.
## Se mide una sola vez por personaje, con la malla que tenga.
static var _contornos: Dictionary = {}
const CONTORNO_PARTES := ["hips", "spine", "chest", "head", "jaw", "hat", "thigh.R", "thigh.L", "foot.R", "foot.L"]
const CONTORNO_RADIO_CABEZA := 0.32   ## orejas y pelo largo no cuentan: son blandos


func _preparar_contorno() -> void:
	if _mod == null or not _mod.contorno.is_empty():
		return
	if not _contornos.has(clave):
		_contornos[clave] = _medir_contorno()
	_mod.contorno = _contornos[clave]


func _medir_contorno() -> Dictionary:
	var nubes := {}
	for n in CONTORNO_PARTES:
		nubes[n] = []
	for m in _modelo.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null or mi.skin == null or mi.name == "Z_munon":
			continue
		var nombres := []
		for b in mi.skin.get_bind_count():
			var n := String(mi.skin.get_bind_name(b))
			nombres.append(n if n != "" else _skeleton.get_bone_name(mi.skin.get_bind_bone(b)))
		for su in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(su)
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var huesos: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var pesos: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			if vs.is_empty() or huesos.is_empty():
				continue
			var c := huesos.size() / vs.size()
			for v in range(0, vs.size(), maxi(vs.size() / 1000, 1)):
				var mejor := v * c
				for q in range(v * c + 1, v * c + c):
					if pesos[q] > pesos[mejor]:
						mejor = q
				var n: String = nombres[huesos[mejor]]
				if not nubes.has(n):
					continue
				var p: Vector3 = mi.skin.get_bind_pose(huesos[mejor]) * vs[v]
				if n == "head" and p.distance_to(Vector3(0, 0.12, 0.03)) > (CONTORNO_RADIO_CABEZA if absf(p.x) > 0.12 else 0.42):
					continue
				nubes[n].append(p)
	var out := {}
	for n in nubes:
		var nube: Array = nubes[n]
		if nube.is_empty():
			continue
		if n in ["hips", "spine", "chest"]:
			# La cola y los moños también siguen a estos huesos, pero no sostienen al cuerpo
			var anchos := nube.map(func(p: Vector3): return absf(p.x))
			anchos.sort()
			var tope: float = anchos[int(anchos.size() * 0.9)]
			nube = nube.filter(func(p: Vector3): return absf(p.z) <= tope)
		var bordes := {}
		for i in 40:   # direcciones repartidas en una esfera
			var y := 1.0 - 2.0 * (i + 0.5) / 40.0
			var d := Vector3(cos(i * 2.39996) * sqrt(1.0 - y * y), y, sin(i * 2.39996) * sqrt(1.0 - y * y))
			var mejor: Vector3 = nube[0]
			for p: Vector3 in nube:
				if p.dot(d) > mejor.dot(d):
					mejor = p
			bordes[mejor] = true
		out[n] = PackedVector3Array(bordes.keys())
	return out


# --- La cámara va con el cuerpo ----------------------------------------------------------
# En primera persona, cuando te pegan un tiro, te explota la cabeza o te caés de la silla, la cámara
# hace lo mismo que la cabeza. Antes se quedaba en el aire, a la altura de estar sentado.

var _golpe_lado := 1.0             ## de qué cachete cae sobre la mesa (+1 / -1)
var _ojos_golpe := Vector3.ZERO    ## dónde estaban los ojos cuando empezó el golpe
const CAM_ALTO_MESA := 0.10        ## lo más cerca del mantel que llega la cámara
const CAM_ALTO_PISO := 0.16


func _lado_del_golpe(dir: Vector3) -> float:
	var x := (global_basis.inverse() * dir).x
	if absf(x) > 0.05:
		return signf(x)
	return 1.0 if peer_id % 2 == 0 else -1.0   # de frente: siempre el mismo lado en todas las PC


## Dónde están los ojos ahora según el hueso de la cabeza (espacio del personaje), con el mismo
## corrimiento para adelante que usa la cámara.
func _ojos_cuerpo() -> Vector3:
	return _mod.cabeza_final * (_ojos_hueso + Vector3(0, 0, CAMARA_ADELANTE / _escala_base))


func cuerpo_mueve_camara() -> bool:
	return _mod != null and (explotado or _herido_t >= 0.0 or (caido > 0.0 and _mod.tirado > 0.0))


## vista: hacia dónde mira el jugador (sin contar el golpe). giro: su mouse (yaw, pitch) desde el
## frente. ojos: los ojos sentado derecho.
func camara_del_cuerpo(vista: Basis, giro: Vector2, ojos: Vector3) -> Transform3D:
	var gb := global_basis.orthonormalized()
	if explotado or caido <= 0.0:
		var pos := ojos + gb * (_ojos_cuerpo() - _ojos_golpe)
		var d := _mod.desplome / (_desplome_k if explotado else 1.0)
		if not explotado and _herido_t > 3.25:
			pos = pos.lerp(ojos, smoothstep(3.25, 3.6, _herido_t))
		var w := smoothstep(0.1, 1.0, d)
		pos.y = maxf(pos.y, global_position.y + lerpf(0.0, _mod.y_mesa + CAM_ALTO_MESA, w))
		# De cachete contra el mantel: el mundo queda de costado. Con el mouse mirás apenas.
		var mira := Basis(Vector3.UP, giro.x * 0.3 - _golpe_lado * 0.35) * Basis(Vector3.RIGHT, 0.1 + giro.y * 0.25)
		var acostada := gb * mira * Basis(Vector3.BACK, -_golpe_lado * 1.25)
		var latigazo := Basis(Vector3.RIGHT, maxf(-d, 0.0) * 1.1)
		return Transform3D(Basis(Quaternion(vista * latigazo).slerp(Quaternion(acostada), w)), pos)
	var e := _suave_caida()
	var pos := ojos.lerp(global_transform * _ojos_cuerpo(), smoothstep(0.0, 0.25, e))
	pos.y = maxf(pos.y + 0.09 * e, global_position.y + CAM_ALTO_PISO)   # apenas más arriba: si no, tu panza tapa la mesa
	var con_cuerpo := Basis(Quaternion(desvio().basis.orthonormalized())) * vista
	# Ya en el piso: mira hacia la mesa desde donde quedó la cabeza, un poco torcido
	var a_mesa := global_transform.affine_inverse() * pos
	var hacia := Vector2(a_mesa.x, a_mesa.z + global_position.length())
	var tirada := Basis(Vector3.UP, atan2(hacia.x, hacia.y)) * vista * Basis(Vector3.RIGHT, 0.2) \
			* Basis(Vector3.BACK, (0.3 + _mod.sacude * 0.15) * -caido_lado)
	return Transform3D(Basis(Quaternion(con_cuerpo).slerp(Quaternion(tirada), smoothstep(0.1, 0.9, e))), pos)


## Cuánto se movió el modelo desde sentado derecho, en el mundo: la cámara en primera persona
## lo sigue (posición y giro), así ves lo mismo que hace tu cuerpo.
func desvio() -> Transform3D:
	if _modelo == null:
		return Transform3D()
	var quieto := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * _escala_base), Vector3(0, _y_base, 0))
	var d := _modelo.transform * quieto.affine_inverse()
	return global_transform * d * global_transform.affine_inverse()


## La última bala: la cabeza explota en el acto (sin inflarse).
func reventar_ya(dir: Vector3 = Vector3.ZERO) -> void:
	if explotado or _modelo == null:
		return
	_golpe_lado = _lado_del_golpe(dir)
	_herido_t = -1.0
	_inflando = -1.0
	soltar_papel()
	_reventar()


## Dónde llevarse algo a la boca. En primera persona queda abajo y adelante de la cámara,
## para que lo veas.
func posicion_boca() -> Vector3:
	var o := _ojos_sin_camara()
	if es_local:
		return global_transform * (o + Vector3(0.02, -0.2, -0.42))
	return global_transform * (o + Vector3(0.0, -0.13, -0.17))


## Al lado de la oreja izquierda (para el teléfono).
func posicion_oreja() -> Vector3:
	var o := _ojos_sin_camara()
	if es_local:
		return global_transform * (o + Vector3(-0.16, -0.05, -0.18))
	return global_transform * (o + Vector3(-0.1, -0.04, 0.02))


## Delante de la cara, a la altura de los ojos (anteojos).
func posicion_cara() -> Vector3:
	var o := _ojos_sin_camara()
	if es_local:
		return global_transform * (o + Vector3(0.0, 0.0, -0.13))
	return global_transform * (o + Vector3(0.0, 0.01, -0.14))


## Entre las dos manos apoyadas en la mesa (esposas).
func posicion_munecas() -> Vector3:
	var a := _anotador.position
	return global_transform * Vector3(0.0, a.y + 0.04, _z_mano - 0.12)


## La mano izquierda va hacia un punto (hay que llamarla cada frame mientras dure).
func mano_izq_hacia(pos_global: Vector3) -> void:
	_izq_pos = to_local(pos_global)
	_izq_t = 0.15
	_izq_radio = -1.0


## La mano izquierda agarra de costado un vaso/botella (base en pos_global, con su orientación).
func mano_izq_agarra(base_global: Transform3D, alto: float, radio: float) -> void:
	var b := (global_basis.orthonormalized().inverse() * base_global.basis.orthonormalized())
	_izq_pos = to_local(base_global.origin) + b * Vector3(0, alto, 0)
	_izq_basis = b
	_izq_radio = radio
	_izq_t = 0.15


## Agarre de costado, como se agarra un vaso: la palma contra el costado, los dedos
## rodeando el frente y el pulgar del lado de atrás. lado 1 = derecha, -1 = izquierda.
## centro y b en espacio del personaje.
func _pose_agarre(lado: int, centro: Vector3, b: Basis, radio: float, peso: float) -> void:
	if _k_mano <= 0.0:
		_k_mano = _medir_mano()
	var k := maxf(_k_mano, 0.5)
	var dir := (b * Vector3(-0.1 * lado, 0.1, -1.0)).normalized()
	var palma := b * Vector3(-lado, 0, 0)
	palma = (palma - dir * palma.dot(dir)).normalized()
	# la palma (entre la muñeca y los nudillos) contra el costado; los nudillos quedan adelante del vaso
	var muneca := centro + b * Vector3(lado * (radio + 0.02), -0.015, 0) - dir * (0.125 * k)
	var orient := Basis(dir.cross(palma), dir, palma)
	var dedos := [[0.75, 0.8, 0.55], [0.8, 0.8, 0.55], [0.85, 0.8, 0.55], [0.9, 0.8, 0.55], [0.45, 0.45, 0.35]]
	# Foto de pelu con la lata: los cuatro dedos un poco separados entre sí, apoyados en el costado
	var abre := [-0.1, -0.03, 0.05, 0.14, 0.0]
	var ab: Array = _mod.abre_r if lado > 0 else _mod.abre_l
	for i in 5:
		ab[i] = lerpf(float(ab[i]), abre[i], peso)
	if lado > 0:
		_mano_r = _mano_r.lerp(muneca, peso)
		_codo_r = _codo_r.lerp(Vector3(0.55, 0.75, 0.05), peso)
		_mod.orient_r = orient
		_mod.peso_orient_r = maxf(_mod.peso_orient_r, peso)
		_mod.dedos_abs_r = maxf(_mod.dedos_abs_r, peso)
		for i in 5:
			_mod.dedos_r[i] = _a_v3(_mod.dedos_r[i]).lerp(_a_v3(dedos[i]), peso)
	else:
		_mano_l = _mano_l.lerp(muneca, peso)
		_codo_l = _codo_l.lerp(Vector3(-0.55, 0.75, 0.05), peso)
		_mod.orient_l = orient
		_mod.peso_orient_l = maxf(_mod.peso_orient_l, peso)
		_mod.dedos_abs_l = maxf(_mod.dedos_abs_l, peso)
		for i in 5:
			_mod.dedos_l[i] = _a_v3(_mod.dedos_l[i]).lerp(_a_v3(dedos[i]), peso)


func _mano_izq(delta: float) -> void:
	if _mod == null:
		return
	_izq_t -= delta
	_izq_peso = move_toward(_izq_peso, 1.0 if _izq_t > 0.0 and not explotado and not herido() else 0.0, delta * 5.0)
	if _izq_peso <= 0.0:
		return
	var peso := _izq_peso * _izq_peso * (3.0 - 2.0 * _izq_peso)
	if _izq_radio > 0.0:
		_pose_agarre(-1, _izq_pos, _izq_basis, _izq_radio, peso)
		return
	# en primera persona la mano queda abajo del objeto para no tapar la pantalla
	_mano_l = _mano_l.lerp(_izq_pos + (Vector3(-0.02, -0.09, 0.02) if es_local else Vector3(0.0, 0.03, 0.08)), peso)
	_codo_l = _codo_l.lerp(Vector3(-0.5, 0.8, 0.05), peso)
	_mod.dedos_abs_l = maxf(_mod.dedos_abs_l, peso)
	var objetivo := [[0.5, 0.5, 0.4], [0.55, 0.55, 0.4], [0.6, 0.55, 0.4], [0.65, 0.55, 0.4], [0.3, 0.3, 0.2]]
	for i in 5:
		_mod.dedos_l[i] = _a_v3(_mod.dedos_l[i]).lerp(_a_v3(objetivo[i]), peso)


## Después de posar el esqueleto: el revólver va en el puño de la mano derecha.
## Hueso de la mano: Y = hacia los dedos, Z = sale de la palma, X = lado del pulgar.
## La culata queda atravesando el puño, el caño sigue a los nudillos (Y) y el martillo
## mira al lado del pulgar.
func _pegar_arma() -> void:
	if _arma_peso <= 0.0 or _skeleton == null:
		return
	var i := _skeleton.find_bone("hand.R")
	if i < 0:
		return
	var g := _skeleton.global_transform * _skeleton.get_bone_global_pose(i)
	var b := g.basis.orthonormalized()
	var xh := b.x
	var yh := b.y
	var zh := b.z
	var k := maxf(_k_mano, 0.5)
	var puno := g.origin + yh * (0.075 * k) + zh * (0.03 * k)
	var base := Basis(-zh, xh, -yh)
	# punto de la culata en el modelo del revólver (ver ruleta.gd, ESCALA_REVOLVER)
	var culata_local := Vector3(0, -0.045, 0.045) * ESCALA_REVOLVER_MANO
	arma_transform = Transform3D(base, puno - base * culata_local)


func tiene_arma_en_mano() -> bool:
	return _arma_peso > 0.35


## Patada del revólver al disparar.
func retroceso() -> void:
	_retroceso = 1.0


## Mano derecha con el revólver: apoyada en la mesa, apuntando a alguien o en la sien.
func _arma(delta: float) -> void:
	if _mod == null:
		return
	var obj := 0.0 if arma_modo == "" or explotado or herido() else 1.0
	_arma_peso = move_toward(_arma_peso, obj, delta * 3.0)
	_retroceso = maxf(_retroceso - delta * 4.0, 0.0)
	if _arma_peso <= 0.0:
		return
	if _k_mano <= 0.0:
		_k_mano = _medir_mano()
	var peso := _arma_peso * _arma_peso * (3.0 - 2.0 * _arma_peso)
	var hombro: Vector3 = _hombros["r"]
	var dir := Vector3(0, -0.15, -1).normalized()
	var muneca := Vector3(0.2, MESA_Y + 0.05, _z_mano - 0.05)
	match arma_modo:
		"apunta":
			var b := to_local(arma_blanco)
			dir = (b - hombro).normalized()
			muneca = hombro + dir * _alcance * 0.92
		"sien":
			# La boca del caño contra la sien: la mano queda al costado, a un caño de distancia.
			var sien := _ojos_sin_camara() + Vector3(0.08, 0.01, 0.07)
			var largo := 0.075 * _k_mano + 0.29 * ESCALA_REVOLVER_MANO / 1.6
			var desde := Vector3(1.0, -0.25, -0.35).normalized()
			muneca = sien + desde * largo
			dir = -desde
	var k := 1.0 - exp(-delta * 10.0)
	_arma_dir = _arma_dir.lerp(dir, k).normalized()
	var d := _arma_dir
	# retroceso: la mano salta para arriba y para atrás
	var patada := sin(clampf(1.0 - _retroceso, 0.0, 1.0) * PI) * _retroceso
	d = (d + Vector3(0, 0.6 * patada, 0)).normalized()
	muneca += Vector3(0, 0.05, 0.06) * patada
	var palma := Vector3.UP.cross(d)
	if palma.length() < 0.1:
		palma = Vector3(-1, 0, 0)
	palma = palma.normalized()
	_mano_r = _mano_r.lerp(muneca, peso)
	_codo_r = _codo_r.lerp(Vector3(0.55, 0.85, 0.1), peso)
	_mod.orient_r = Basis(d.cross(palma), d, palma)
	_mod.peso_orient_r = maxf(_mod.peso_orient_r, peso)
	_mod.dedos_abs_r = maxf(_mod.dedos_abs_r, peso)
	# Fotos de pelu: mayor, anular y meñique envuelven la culata; el pulgar va arriba, estirado
	# para adelante y apenas doblado (donde está el martillo); el índice estirado a lo largo del
	# costado, fuera del gatillo. Recién al disparar se dobla sobre el gatillo.
	var gatillo := clampf(_retroceso * 3.0, 0.0, 1.0)
	var indice := Vector3(0.12, 0.05, 0.02).lerp(Vector3(0.8, 0.9, 0.5), gatillo)
	var objetivo := [indice, PUNIO, PUNIO, PUNIO, [0.2, 0.2, 0.15]]
	var abre := [0.08, 0.0, 0.0, 0.0, 0.25]
	for i in 5:
		_mod.dedos_r[i] = _a_v3(_mod.dedos_r[i]).lerp(_a_v3(objetivo[i]), peso)
		_mod.abre_r[i] = lerpf(float(_mod.abre_r[i]), abre[i], peso)
	# El revólver se acomoda al hueso de la mano ya posado (ver _pegar_arma).


## Largo de la mano (muñeca a punta del índice) relativo al del Tano.
func _medir_mano() -> float:
	var sk: Skeleton3D = _mod.get_skeleton() if _mod else null
	if sk == null:
		return 1.0
	var a := sk.find_bone("hand.R")
	var b := sk.find_bone("indice_03.R")
	if a < 0 or b < 0:
		return 1.0
	var esc := sk.global_transform.basis.get_scale().x
	var largo := (sk.get_bone_global_rest(b).origin - sk.get_bone_global_rest(a).origin).length() * esc
	var a_pers := global_transform.affine_inverse() * sk.global_transform
	for lado in ["r", "l"]:
		var h := sk.find_bone("upper_arm." + lado.to_upper())
		var c := sk.find_bone("forearm." + lado.to_upper())
		var m := sk.find_bone("hand." + lado.to_upper())
		if h >= 0 and c >= 0 and m >= 0:
			var oh := sk.get_bone_global_rest(h).origin
			_hombros[lado] = a_pers * oh
			_alcance = ((sk.get_bone_global_rest(c).origin - oh).length() + (sk.get_bone_global_rest(m).origin - sk.get_bone_global_rest(c).origin).length()) * esc
	var largo_tano := 0.268 * 1.15
	return clampf(largo / largo_tano, 0.5, 1.3) if largo > 0.0 else 1.0


## Curvatura de un dedo como Vector3 (una por falange), venga como número o como [base, medio, punta].
static func _a_v3(v) -> Vector3:
	if v is Vector3:
		return v
	if v is Array:
		return Vector3(v[0], v[1], v[2])
	var f := float(v)
	return Vector3(f * MiradaModifier.FALANGES[0], f * MiradaModifier.FALANGES[1], f * MiradaModifier.FALANGES[2])


func _mano_esposada(lado: float) -> Vector3:
	return Vector3(ESPOSAS_X * lado, MESA_Y, _z_mano + 0.05)


## Policía: le pone (o le saca) las esposas. Las ven todos; las manos se juntan sobre la mesa.
func poner_esposas(si: bool) -> void:
	esposado = si
	if si and _esposas == null:
		var ruta := "res://modelos/ruleta/esposas.glb"
		if ResourceLoader.exists(ruta):
			_esposas = (load(ruta) as PackedScene).instantiate()
			_esposas.scale = Vector3.ONE * ESPOSAS_ESCALA
			add_child(_esposas)
			_esposas.position = Vector3(0.0, MESA_Y + 0.012, _z_mano + 0.05)
	elif not si and _esposas:
		_esposas.queue_free()
		_esposas = null


func _mano_mesa(lado: float) -> Vector3:
	return Vector3(MANO_X * lado, MESA_Y, _z_mano + 0.04)


func _codo_mesa(lado: float) -> Vector3:
	return Vector3(0.6 * lado, 0.3, 0.6)


func _papel_en_mano(delta: float) -> void:
	var oy := _ojos_local.y
	var pad := _anotador.position + Vector3(0, 0.03, 0.02)
	var leer := Vector3(0.18, oy - 0.32, -0.5)
	var mostrar := Vector3(0.16, oy - 0.3, -0.5)
	var k := 1.0 - exp(-delta * 9.0)
	_t_papel += delta
	var objetivo := _mano_r
	var plano := 0.0   # 1 = hoja acostada en la mesa, 0 = parada
	match _estado_papel:
		"agarrando":
			objetivo = pad
			plano = 1.0
			if _t_papel > 0.35:
				_estado_papel = "leyendo"
				_t_papel = 0.0
		"leyendo":
			objetivo = leer
		"mostrando":
			objetivo = mostrar + Vector3(0, sin(_t_papel * 3.0) * 0.01, 0)
			if _t_papel > 3.0:
				_estado_papel = "dejando"
				_t_papel = 0.0
		"dejando":
			objetivo = pad
			plano = 1.0
			if _t_papel > 0.45:
				_estado_papel = ""
				_hoja.visible = false
		_:
			return
	_mano_r = _mano_r.lerp(objetivo, k)
	_codo_r = _codo_r.lerp(Vector3(0.55, 0.55, 0.0), k)
	# La hoja va agarrada de la esquina de abajo a la derecha, por arriba de los dedos,
	# así los dedos no tapan el número (ni para el que la sostiene ni para los demás).
	var giro := lerpf(0.0, -PI / 2, plano)
	_hoja.rotation.x = lerp_angle(_hoja.rotation.x, giro + 0.15, k)
	var destino: Vector3
	if plano < 0.5 and _mod and _mod.pinza_final_r != Vector3.ZERO:
		# Sostenida: la esquina de abajo a la derecha queda entre el pulgar y el índice.
		var esquina := Vector3(HOJA.x / 2.0 - 0.02, -HOJA.y / 2.0 + 0.02, 0.0)
		destino = _mod.pinza_final_r - _hoja.basis * esquina
	else:
		var muneca := _mod.mano_final_r if _mod and _mod.mano_final_r != Vector3.ZERO else _mano_r
		destino = muneca + Vector3(-0.05, -0.02, -0.1)
	_hoja.position = _hoja.position.lerp(destino, k * 1.5)
	# La hoja de arriba del anotador es la que agarra: mientras la tiene, no está en la mesa.
	_anotador.visible = _estado_papel in ["", "agarrando"] and not _sin_anotador


func _set_forma(nombre: String, valor: float) -> void:
	if _malla and _formas.has(nombre):
		_malla.set_blend_shape_value(_formas[nombre], valor)


# --- Armado ----------------------------------------------------------------

func _cargar_modelo() -> void:
	_k_mano = 0.0
	_papel.reparent(self, false)
	_voz.reparent(self, false)
	_lentes = null   # se va con el modelo viejo
	_lentes_tapados.clear()
	_sin_lentes.clear()
	sorpresa.sacar()
	if _modelo:
		_modelo.queue_free()
	_modelo = null
	_skeleton = null
	_malla = null
	_mod = null
	var d := Catalogo.datos(clave)
	var escena: PackedScene = Catalogo.modelo(d["escena"])
	if escena == null:
		push_error("No pude cargar el personaje " + clave)
		return
	_modelo = escena.instantiate()
	_modelo.rotation.y = PI  # el modelo mira a +Z; acá se mira a -Z
	_escala_base = float(d["escala"])
	_modelo.scale = Vector3.ONE * _escala_base
	var silla_dy := float(d.get("silla", 0.0))   ## silla más alta (+) o más baja (-) para emparejar alturas
	_modelo.position.y = float(d["alto"]) + silla_dy
	_y_base = _modelo.position.y
	_desplome_k = float(d.get("desplome", 1.0))
	add_child(_modelo)
	_z_mano = float(d.get("mano_z", -0.38))
	_ojos_hueso = d.get("ojos", Vector3(0, 0.14, 0.1))
	_parpado = float(d.get("parpado", 1.0))
	_lentes_cfg = d.get("lentes", {})
	_z_pecho = float(d.get("pecho_z", -0.22))
	_skeleton = _modelo.find_child("Skeleton3D", true, false)
	for m in _modelo.find_children("*", "MeshInstance3D", true, false):
		if m.name != "Z_munon":
			_malla = m
			break
	_formas.clear()
	if _malla and _malla.mesh:
		for i in _malla.mesh.get_blend_shape_count():
			_formas[str(_malla.mesh.get_blend_shape_name(i))] = i
	_anim = _modelo.find_child("AnimationPlayer", true, false)
	if _anim and _anim.has_animation("sentado_idle"):
		_anim.get_animation("sentado_idle").loop_mode = Animation.LOOP_LINEAR
		_anim.play("sentado_idle")
		_anim.seek(randf() * _anim.current_animation_length)
	if _skeleton:
		_mod = MiradaModifier.new()
		_mod.personaje = self
		_mod.pose_pinza = _leer_pinza()
		_skeleton.add_child(_mod)
		_skeleton.skeleton_updated.connect(_pegar_arma)
		_skeleton.skeleton_updated.connect(sorpresa.pegar)
		_skeleton.skeleton_updated.connect(_medir_contacto)
		_mod.ocultar_cabeza = es_local
		_cabeza_att = BoneAttachment3D.new()
		_cabeza_att.bone_name = "head"
		_skeleton.add_child(_cabeza_att)
		_papel.reparent(_cabeza_att, false)
		_papel.position = d["papel"]
		_beber = d.get("beber", Vector3.ZERO)
		_papel.rotation = Vector3(float(d["papel_giro"]), 0.0, 0.05)
		_voz.reparent(_cabeza_att, false)
		_voz.position = Vector3(0, 0.05, 0.1)
		var cuello := BoneAttachment3D.new()
		cuello.bone_name = "neck"
		_skeleton.add_child(cuello)
		# Cuello cortado: los modelos nuevos lo traen (Z_munon, con el ancho real del cuello). Si no,
		# el disco viejo de Gore.
		_munon = _modelo.find_child("Z_munon", true, false) as MeshInstance3D
		_munon_modelo = _munon != null
		_tapados.clear()
		if _munon == null:
			_munon = Gore.munon()
			cuello.add_child(_munon)
			# Arriba del cuello, no a una altura fija: en los de cuello largo (Lil Jirafa) quedaba adentro.
			var i_cab := _skeleton.find_bone("head")
			if i_cab >= 0 and _skeleton.get_bone_parent(i_cab) == _skeleton.find_bone("neck"):
				_munon.position.y = maxf(0.07, _skeleton.get_bone_rest(i_cab).origin.length() * 0.9)
		_munon.visible = false
		_chorro = Gore.chorro()
		cuello.add_child(_chorro)
		_anclas.clear()
		_manchas_propias.clear()
		for m in _modelo.find_children("*", "MeshInstance3D", true, false):
			m.layers = Gore.CAPA_PERSONAJES
	if absf(silla_dy) > 0.001:
		var pos_silla := _silla.position
		_silla.queue_free()
		_silla = Bodegon.silla(Geo.madera(Color(0.3, 0.15, 0.07), Color(0.13, 0.05, 0.02), 1, 0.4), 0.46 + silla_dy)
		_silla.position = pos_silla
		add_child(_silla)
	_silla.position.y = float(d["alto"]) - 0.2
	_silla.position.z = SILLA_Z + float(d.get("silla_atras", 0.0))
	_ojos_local = to_local(posicion_ojos()) if is_inside_tree() else Vector3(0, 1.25, -0.05)
	_anotador.position = Vector3(0.0, 0.779, _z_mano - 0.07)
	_mano_r = _mano_mesa(1.0)
	_mano_l = _mano_mesa(-1.0)
	_codo_r = _codo_mesa(1.0)
	_codo_l = _codo_mesa(-1.0)
	if _skeleton:
		sorpresa.medir()


## Toma la pose de los dedos derechos del final de la animación "agarrar_papel" (la pinza
## que armó el modelador), para aplicarla encima mientras sostiene la hoja.
func _leer_pinza() -> Dictionary:
	var pose := {}
	if _anim == null or not _anim.has_animation("agarrar_papel") or _skeleton == null:
		return pose
	var a := _anim.get_animation("agarrar_papel")
	for t in a.get_track_count():
		if a.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var hueso := String(a.track_get_path(t).get_concatenated_subnames())
		if not hueso.ends_with(".R") or not (hueso.begins_with("indice") or hueso.begins_with("medio") \
				or hueso.begins_with("anular") or hueso.begins_with("menique") or hueso.begins_with("pulgar")):
			continue
		var i := _skeleton.find_bone(hueso)
		if i >= 0:
			pose[i] = a.rotation_track_interpolate(t, a.length)
	return pose


func _armar_fijo() -> void:
	sorpresa = SorpresaMano.new()
	sorpresa.name = "Sorpresa"
	sorpresa.p = self
	add_child(sorpresa)
	_silla = Bodegon.silla(Geo.madera(Color(0.3, 0.15, 0.07), Color(0.13, 0.05, 0.02), 1, 0.4))
	_silla.position = Vector3(0, 0, SILLA_Z)
	add_child(_silla)

	# Papelito (post-it) de la frente. Mira a +Z (la cara del modelo).
	_papel = Node3D.new()
	var hoja := QuadMesh.new()
	hoja.size = Vector2(0.2, 0.14)
	var papel_mat := Geo.mat(Color(0.98, 0.93, 0.6), 0.95)
	papel_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	Geo.malla(_papel, hoja, papel_mat, Vector3.ZERO)
	Geo.caja(_papel, Vector3(0.2, 0.024, 0.002), Vector3(0, 0.058, -0.002), Geo.mat(Color(0.9, 0.85, 0.5), 0.9))
	_lbl_numero = _label(110, 0.001, false)
	_lbl_numero.position = Vector3(0, -0.005, 0.003)
	_papel.add_child(_lbl_numero)
	_papel.visible = false
	for n in _papel.get_children():
		n.layers = SorpresaMano.CAPA_PAPEL   # las fotos del premio sorpresa no lo muestran
	add_child(_papel)

	# Anotador sobre la mesa, con lápiz
	_anotador = Node3D.new()
	add_child(_anotador)
	_anotador.add_child(Catalogo.objeto_mesa("anotador"))
	_lbl_anotador = _label(40, 0.001, false)
	_lbl_anotador.rotation.x = -PI / 2
	_lbl_anotador.position = Vector3(0, 0.0127, 0.005)
	_lbl_anotador.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_anotador.width = 140
	_anotador.add_child(_lbl_anotador)
	_lbl_intentos = _label(34, 0.001, false)
	_lbl_intentos.rotation.x = -PI / 2
	_lbl_intentos.position = Vector3(0, 0.0127, 0.035)
	_lbl_intentos.modulate = Color(0.6, 0.1, 0.08)
	_anotador.add_child(_lbl_intentos)
	_prompt = Label3D.new()
	_prompt.text = "[E]  Adivinar"
	_prompt.font_size = 30
	_prompt.pixel_size = 0.0012
	_prompt.outline_size = 10
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.modulate = Color(1, 0.92, 0.7)
	_prompt.position = Vector3(0, 0.09, 0)
	_prompt.visible = false
	_anotador.add_child(_prompt)

	# La hoja que se agarra para adivinar
	_hoja = Node3D.new()
	add_child(_hoja)
	Geo.malla(_hoja, _malla_hoja(), _material_hoja(), Vector3.ZERO)
	_lbl_hoja_frente = _label(120, 0.001, false)
	_lbl_hoja_frente.shaded = false
	_lbl_hoja_frente.position = Vector3(0, 0.005, 0.002)        # mira al que la sostiene (+Z)
	_hoja.add_child(_lbl_hoja_frente)
	# Las teclas van afuera de la hoja, arriba, como el "[E] Adivinar" del anotador. Solo las ve el que la tiene.
	var ayuda := Label3D.new()
	ayuda.text = "[Enter] confirmar      [Esc] soltar"
	ayuda.font_size = 24
	ayuda.pixel_size = 0.0007
	ayuda.outline_size = 8
	ayuda.no_depth_test = true
	ayuda.modulate = Color(1, 0.92, 0.7)
	ayuda.position = Vector3(0, HOJA.y / 2.0 + 0.016, 0.004)
	ayuda.name = "Ayuda"
	_hoja.add_child(ayuda)
	_lbl_hoja_dorso = _label(120, 0.001, false)
	_lbl_hoja_dorso.shaded = false
	_lbl_hoja_dorso.position = Vector3(0, 0, -0.002)
	_lbl_hoja_dorso.rotation.y = PI                             # mira a los demás (-Z)
	_hoja.add_child(_lbl_hoja_dorso)
	_hoja.visible = false

	# Voz: sale de la cabeza
	_voz = AudioStreamPlayer3D.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = Micro.FRECUENCIA_VOZ
	gen.buffer_length = 0.5
	_voz.stream = gen
	_voz.bus = Micro.BUS_VOCES
	_voz.unit_size = 4.0
	_voz.max_db = 6.0
	_voz.volume_db = 4.0
	_voz.panning_strength = 0.8
	_voz.position = Vector3(0, 1.3, 0)
	add_child(_voz)

	_lbl_nombre = Label3D.new()
	_lbl_nombre.font_size = 40
	_lbl_nombre.pixel_size = 0.002
	_lbl_nombre.outline_size = 12
	_lbl_nombre.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_lbl_nombre.modulate = Color(1, 1, 1, 0.7)
	_lbl_nombre.position = Vector3(0, 1.9, 0)
	add_child(_lbl_nombre)

	_confeti = _crear_confeti()
	_confeti.position = Vector3(0, 1.6, 0)
	add_child(_confeti)


## La hoja arrancada del anotador: un poco curvada (no es una placa plana), con renglones, margen y los
## agujeritos del espiral arriba. Se ilumina con la luz del bar, con un brillo mínimo para que se lea.
func _malla_hoja() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 12
	var ny := 6
	for j in ny:
		for i in nx:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var u := float(i + q[0]) / nx
				var v := float(j + q[1]) / ny
				var x := (u - 0.5) * HOJA.x
				var y := (v - 0.5) * HOJA.y
				var z := -0.25 * x * x - 0.006 * (v - 0.5) * (v - 0.5)   # se comba un poquito
				st.set_normal(Vector3(0.5 * x, 0.0, 1.0).normalized())
				st.set_uv(Vector2(u, 1.0 - v))
				st.add_vertex(Vector3(x, y, z))
	return st.commit()


static var _tex_hoja: ImageTexture = null


func _material_hoja() -> StandardMaterial3D:
	if _tex_hoja == null:
		var w := 512
		var h := 362
		var img := Image.create(w, h, false, Image.FORMAT_RGB8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for y in h:
			for x in w:
				var n := rng.randf_range(-0.018, 0.018)
				var c := Color(0.86 + n, 0.83 + n, 0.74 + n)
				if y > 40 and (y - 40) % 26 < 4:
					c = c.lerp(Color(0.35, 0.5, 0.8), 0.75)      # renglones
				if x >= 56 and x <= 60:
					c = c.lerp(Color(0.85, 0.3, 0.3), 0.7)       # margen
				img.set_pixel(x, y, c)
		# Agujeritos del espiral y el borde arrancado de arriba
		for k in 17:
			var cx := 22 + k * 28
			for y in range(6, 20):
				for x in range(cx - 7, cx + 8):
					if Vector2(x - cx, y - 13).length() < 6.0:
						img.set_pixel(x, y, Color(0.35, 0.3, 0.26))
		for x in w:
			var corte := int(2 + 2.5 * (1.0 + sin(x * 0.9) * cos(x * 0.37)))
			for y in corte:
				img.set_pixel(x, y, Color(0.8, 0.77, 0.7))
		img.generate_mipmaps()
		_tex_hoja = ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex_hoja
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission_texture = _tex_hoja
	m.emission_energy_multiplier = 0.08
	return m


func _label(tam: int, pixel: float, doble: bool) -> Label3D:
	var l := Label3D.new()
	l.font_size = tam
	l.pixel_size = pixel
	l.outline_size = 0
	l.double_sided = doble
	l.shaded = true
	l.modulate = Color(0.12, 0.1, 0.35)
	return l


func _crear_confeti() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 2.5
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 50.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 3.5
	pm.gravity = Vector3(0, -3.5, 0)
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.angular_velocity_min = -400.0
	pm.angular_velocity_max = 400.0
	var colores := Gradient.new()
	colores.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	colores.colors = PackedColorArray([Color(1, 0.3, 0.3), Color(1, 0.85, 0.2), Color(0.3, 0.8, 1), Color(0.5, 1, 0.4), Color(1, 0.5, 0.9)])
	var tex := GradientTexture1D.new()
	tex.gradient = colores
	pm.color_initial_ramp = tex
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.03, 0.018)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = mat
	p.draw_pass_1 = quad
	return p
