class_name Catalogo
extends RefCounted
## Los personajes que se pueden elegir. Para sumar uno nuevo: exportar el .glb desde
## Blender con el esqueleto estándar (50 huesos), las shape keys (jaw_open, smile, ...)
## y la animación "sentado_idle", ponerlo en res://personajes/ y agregarlo acá.
##
## mano_z: qué tan adelante apoya las manos en la mesa (según el largo de sus brazos).
## pecho_z: dónde queda el frente del pecho (para cruzar los brazos).
## escala: tamaño en el juego. alto: cuánto se sube el modelo para que quede bien
## sentado en la silla. papel: dónde va el papelito, relativo al hueso "head"
## (en metros del modelo, +Y arriba, +Z hacia la cara).
## silla: cuánto más alta (+) o más baja (-) es su silla, para emparejar la altura de los ojos.
## silla_atras: cuánto más atrás va su silla (ropa con volumen, para que no la atraviese el respaldo).
## beber: cuánto se corre el vaso al tomar (picos y hocicos largos: si no, queda metido en el pecho).
## ojos: dónde están los ojos relativo al hueso "head" (si no es lo de siempre).
## parpado: cuánto blink_L/R deja apenas una rendija. Los de párpado caído ya tapan el ojo bastante
## antes de 1, y en la modorra el cierre se reparte hasta acá; recién dormido llega a 1.
## boca: dónde se pone el pucho, el habano y el silbato, respecto del hueso "head" (+Z = adelante).
## camara: a qué distancia del ojo queda la cámara descartable (si no es lo de siempre).
## gafas: los anteojos negros del premio; tapa = materiales propios que esconden mientras los tiene puestos.
## lentes: materiales de los anteojos que tapan los ojos, y cuánto resbalan por la nariz en la
## modorra (metros del modelo y radianes), para que se vean los párpados.

const PERSONAJES := {
	"tano": {
		"nombre": "El Tano",
		"descripcion": "Pingüino mafioso. Sombrero, monóculo y anillos de oro.",
		"escena": "res://personajes/tano.glb",
		"desplome": 1.08,   ## muerto: el cuello cortado queda apoyado sobre la mesa (medido 2026-12-29)
		"escala": 1.15,
		"alto": 0.12,
		"parpado": 0.66,
		"camara": 0.3, "boca": Vector3(-0.045, -0.022, 0.32), "gafas": {"pos": Vector3(0, 0.135, 0.325), "escala": Vector3(2.3, 2.3, 1.5), "tapa": ["oro", "vidrio_monoculo"]},
		"mano_z": -0.44,
		"pecho_z": -0.27,
		"papel": Vector3(0, 0.34, 0.17),
		"papel_giro": -0.05,
		"silla_atras": 0.06,   ## la espalda se comía el respaldo
		"beber": Vector3(0, 0.06, -0.26),
		"color": Color(0.15, 0.15, 0.18),
	},
	"don_mono": {
		"nombre": "Don Mario",
		"descripcion": "Mono amarillo cuadrado. Carnicero, cara de canchero.",
		"escena": "res://personajes/don_mono.glb",
		"desplome": 0.91,   ## muerto: el cuello cortado queda apoyado sobre la mesa (medido 2026-12-29)
		"escala": 1.15,
		"alto": 0.12,
		"parpado": 0.55,
		"boca": Vector3(0, -0.045, 0.23), "gafas": {"pos": Vector3(0, 0.13, 0.235), "escala": Vector3(1.9, 1.9, 1.5)},
		"mano_z": -0.38,
		"pecho_z": -0.28,
		"papel": Vector3(0, 0.25, 0.24),
		"papel_giro": -0.2,
		"beber": Vector3(0, 0.06, -0.08),
		"color": Color(0.9, 0.75, 0.3),
	},
	"beto": {
		"nombre": "Beto",
		"descripcion": "Gato siamés con vestido de mucama.",
		"escena": "res://personajes/beto.glb",
		"desplome": 0.96,   ## muerto: el cuello cortado queda apoyado sobre la mesa (medido 2026-12-29)
		"escala": 1.15,
		"alto": 0.12,
		"parpado": 0.55,
		"boca": Vector3(0, -0.015, 0.205), "gafas": {"pos": Vector3(0, 0.105, 0.235), "escala": Vector3(2, 2, 1.5)},
		"mano_z": -0.37,
		"pecho_z": -0.21,
		"papel": Vector3(0, 0.24, 0.18),   ## pegado a la frente del modelo nuevo (2026-12-29)
		"papel_giro": -0.45,
		"silla_atras": 0.1,   ## la pollera y el moño quedaban atravesados por el respaldo
		"beber": Vector3(0, 0.05, -0.03),
		"color": Color(0.85, 0.78, 0.65),
	},
	"trapstar": {
		"nombre": "Jonathan Quilates",
		"descripcion": "Cebra trapera con cresta verde, anteojos rosas y cadenas de oro.",
		"escena": "res://personajes/trapstar.glb",
		"desplome": 0.93,   ## muerto: el cuello cortado queda apoyado sobre la mesa (medido 2026-12-29)
		"escala": 1.15,
		"alto": 0.12,
		"parpado": 0.52,
		"camara": 0.2, "boca": Vector3(0, -0.035, 0.32), "gafas": {"pos": Vector3(0, 0.165, 0.235), "escala": Vector3(1.85, 1.85, 1.5)},
		"lentes": {"mats": ["lentes_rosa"], "baja": Vector3(0, -0.035, 0.05), "gira": 0.11},
		"mano_z": -0.37,
		"pecho_z": -0.22,
		"papel": Vector3(0, 0.28, 0.17),   ## apoyado en la frente, asomando por arriba de los anteojos (2026-12-29)
		"papel_giro": -0.3,
		"beber": Vector3(0, 0.07, -0.18),
		"color": Color(0.92, 0.92, 0.9),
	},
	"cacapoop": {
		"nombre": "Cacho Glamour",
		"descripcion": "Gatito rosa de traje rosa. Ojos de botón, cara de no entender nada.",
		"escena": "res://personajes/cacapoop.glb",
		"desplome": 0.87,   ## muerto: el cuello cortado queda apoyado sobre la mesa (medido 2026-12-29)
		"escala": 1.15,
		"alto": 0.12,
		"parpado": 0.70,
		"camara": 0.19, "boca": Vector3(0, -0.012, 0.22), "gafas": {"pos": Vector3(0, 0.125, 0.215), "escala": Vector3(1.8, 1.8, 1.5)},
		"lentes": {"mats": ["marco_metal_rosa", "cristales_negros"], "baja": Vector3(0, -0.045, 0.045), "gira": 0.15},
		"mano_z": -0.37,
		"pecho_z": -0.24,
		"papel": Vector3(0, 0.24, 0.195),
		"papel_giro": -0.2,
		"beber": Vector3(0, 0.06, -0.04),
		"color": Color(0.95, 0.6, 0.7),
	},
	"drowned": {
		"nombre": "Drowned",
		"descripcion": "Pelo azul, buzo blanco y una sonrisa pintada que da miedo.",
		"escena": "res://personajes/drowned.glb",
		"escala": 1.15,
		"alto": 0.12,
		"mano_z": -0.37,
		"pecho_z": -0.21,
		"papel": Vector3(0, 0.2, 0.2),
		"papel_giro": -0.2,
		"color": Color(0.95, 0.92, 0.88),
	},
	"gustavo": {
		"nombre": "Gustavo Chupete",
		"descripcion": "Sapo sin cuello, remera a rayas y gorrito con hélice.",
		"escena": "res://personajes/gustavo.glb",
		"desplome": 1.13,   ## muerto: el cuello cortado queda apoyado sobre la mesa (medido 2026-12-29)
		"escala": 1.15,
		"alto": 0.12,
		"parpado": 0.45,
		"boca": Vector3(0, 0.06, 0.2), "gafas": {"pos": Vector3(0, 0.2, 0.195), "escala": Vector3(2.3, 2.3, 1.5)},
		"mano_z": -0.37,
		"pecho_z": -0.24,
		"papel": Vector3(0, 0.21, 0.17),
		"papel_giro": -0.2,
		"beber": Vector3(0, 0.1, -0.14),
		"color": Color(0.45, 0.7, 0.35),
		"silla": 0.15,
	},
	"tito": {
		"nombre": "Tito",
		"descripcion": "Oso marrón re buena onda. Gorra para atrás y remera amarilla.",
		"escena": "res://personajes/tito.glb",
		"desplome": 0.93,   ## muerto: el cuello cortado queda apoyado sobre la mesa (medido 2026-12-29)
		"escala": 1.15,
		"alto": 0.12,
		"parpado": 0.88,
		"camara": 0.17, "boca": Vector3(0, 0.075, 0.265), "gafas": {"pos": Vector3(0, 0.235, 0.2), "escala": Vector3(1.65, 1.65, 1.5)},
		"mano_z": -0.37,
		"pecho_z": -0.24,
		"papel": Vector3(0, 0.355, 0.185),   ## apoyado en la gorra, para que se le vean las cejas (2026-12-30)
		"papel_giro": -0.1,
		"ojos": Vector3(0, 0.23, 0.1),
		"beber": Vector3(0, 0.07, -0.1),
		"color": Color(0.45, 0.27, 0.15),
	},
	"coneja": {
		"nombre": "Camila-chan",   ## nombre elegido por pelu 2026-12-29
		"descripcion": "Coneja emo: peluca negra y rosa, pollera escocesa, borcegos y mochila con pines.",
		"escena": "res://personajes/coneja.glb",
		"desplome": 1.08,   ## muerto: el cuello cortado queda apoyado sobre la mesa
		"escala": 1.15,
		"alto": 0.12,
		"parpado": 0.50,
		"boca": Vector3(0, 0.045, 0.195), "gafas": {"pos": Vector3(0, 0.175, 0.22), "escala": Vector3(1.9, 1.9, 1.5)},
		"mano_z": -0.37,
		"pecho_z": -0.24,
		"papel": Vector3(0, 0.25, 0.25),   ## más adelante: el flequillo tapaba el número
		"papel_giro": -0.15,
		"beber": Vector3(0, 0.08, -0.01),
		"color": Color(0.93, 0.88, 0.82),
		"silla": 0.08,   ## más chiquita: con esto tiene los ojos a la altura del resto
	},
	"marselo": {
		"nombre": "Marselo",
		"descripcion": "Carpincho barril con cara de Chad, rastas rubias y cadena AURA.",
		"escena": "res://personajes/marselo.glb",
		"escala": 1.15,
		"alto": 0.12,
		"mano_z": -0.4,
		"pecho_z": -0.26,
		"papel": Vector3(0, 0.27, 0.25),
		"papel_giro": -0.3,
		"color": Color(0.85, 0.6, 0.4),
	},
	"lil_jirafa": {
		"nombre": "Lil Jirafa",
		"descripcion": "Jirafa canchera de Miami: chomba blanca, anteojos marrones y reloj.",
		"escena": "res://personajes/lil_jirafa.glb",
		"escala": 1.15,
		"alto": 0.12,
		"mano_z": -0.4,
		"pecho_z": -0.26,
		"papel": Vector3(0, 0.3, 0.13),
		"papel_giro": -0.2,
		"ojos": Vector3(0, 0.17, 0.08),
		"color": Color(0.9, 0.7, 0.35),
		"silla": -0.09,
	},
}

## Los que se juegan (pelu, 2026-12-28). Drowned, Marselo y Lil Jirafa quedan definidos abajo pero fuera
## del juego: no se eligen, no salen en la galería ni en el menú, y quien los tenía guardados pasa a otro.
const ORDEN := ["tano", "don_mono", "beto", "trapstar", "cacapoop", "gustavo", "tito", "coneja"]


## Modelos pedidos en segundo plano (ruta -> PackedScene, o null mientras carga).
## Con las texturas cada .glb tarda ~0,4 s en cargar: así no se traba cuando alguien entra.
static var _modelos := {}


## Empieza a cargar en otro hilo todos los modelos (personajes y bartender). Se llama desde el menú.
static var esperar_bar := false   ## el fondo del menú lo prende mientras arma el bar (precargar espera)


static func precargar() -> void:
	if esperar_bar:
		return
	var rutas: Array = ["res://personajes/crazy_music.glb"]
	for c in ORDEN:
		rutas.append(PERSONAJES[c]["escena"])
	for r in rutas:
		if not _modelos.has(r) and ResourceLoader.load_threaded_request(r) == OK:
			_modelos[r] = null


## Lo que aparece de golpe en los eventos. Si se carga recién ahí, el juego se queda clavado casi un
## segundo (pelu, 2026-12-30: "cuando le dan los platos se tilda"). Se pide en segundo plano, con el bar
## ya armado (ver precargar).
const DE_EVENTOS := [
	"res://modelos/eventos/lavar_platos/plato_sucio_1.glb", "res://modelos/eventos/lavar_platos/plato_sucio_2.glb",
	"res://modelos/eventos/lavar_platos/plato_sucio_3.glb", "res://modelos/eventos/lavar_platos/plato_sucio_4.glb",
	"res://modelos/eventos/lavar_platos/esponja.glb", "res://modelos/eventos/cuenta.glb",
	"res://modelos/eventos/torta.glb", "res://modelos/eventos/tortazo.glb", "res://modelos/eventos/rata_vendedora.glb",
]


## Lo que aparece en la mesa en plena partida: los objetos de la ruleta y el premio del que gana.
const DE_PARTIDA := [
	"res://modelos/mesa/cerveza.glb", "res://modelos/mesa/manies.glb", "res://modelos/mesa/mani.glb",
	"res://modelos/mesa/boton.glb", "res://modelos/mesa/anotador.glb",
	"res://modelos/ruleta/anteojos.glb", "res://modelos/ruleta/sifon.glb", "res://modelos/ruleta/fernet.glb",
	"res://modelos/ruleta/esposas.glb", "res://modelos/ruleta/facon.glb", "res://modelos/ruleta/llamada.glb",
	"res://modelos/ruleta/moneda.glb", "res://modelos/ruleta/mano_larga.glb", "res://modelos/ruleta/empanada.glb",
	"res://modelos/ruleta/revolver.glb", "res://modelos/ruleta/bala_verdad.glb",
	"res://modelos/ruleta/bala_fogueo.glb", "res://modelos/ruleta/bala_misterio.glb",
	"res://modelos/premios/pucho.glb", "res://modelos/premios/cenicero.glb", "res://modelos/premios/laser.glb",
	"res://modelos/premios/habano.glb", "res://modelos/premios/gafas.glb", "res://modelos/premios/fajo.glb",
	"res://modelos/premios/billete.glb", "res://modelos/premios/camara.glb", "res://modelos/premios/silbato.glb",
	"res://modelos/premios/tarjeta_amarilla.glb", "res://modelos/premios/tarjeta_roja.glb",
]


static func precargar_eventos() -> void:
	for r in DE_EVENTOS + DE_PARTIDA:
		if not _modelos.has(r) and ResourceLoader.exists(r) and ResourceLoader.load_threaded_request(r) == OK:
			_modelos[r] = null


## Devuelve el modelo de esa ruta; si se estaba precargando, espera a que termine (o lo usa ya cargado).
static func modelo(ruta: String) -> PackedScene:
	if _modelos.has(ruta):
		if _modelos[ruta] == null:
			_modelos[ruta] = ResourceLoader.load_threaded_get(ruta)
		return _modelos[ruta]
	return load(ruta)


## Un objeto de la mesa (modelos/mesa/<nombre>.glb), ya armado y listo para colgar. El vidrio no hace
## sombra: si no, un vaso vacío deja en el mantel la misma mancha negra que uno macizo.
static func objeto_mesa(nombre_: String) -> Node3D:
	var n := objeto("res://modelos/mesa/%s.glb" % nombre_)
	if _vidrio == null:
		_vidrio = Geo.vidrio(Color(0.88, 0.93, 0.95, 0.24))   # el del glb casi no se ve: este marca el borde
	for m in n.find_children("*Vidrio*", "MeshInstance3D", true, false):
		m.material_override = _vidrio
	return n


static var _vidrio: Material = null


static func objeto(ruta: String) -> Node3D:
	var escena := modelo(ruta)
	_modelos[ruta] = escena   # queda guardado: el bar se arma dos veces (menú y mesa)
	var n: Node3D = escena.instantiate()
	for m in n.find_children("*Vidrio*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


## ¿Ya terminó de cargarse en segundo plano? (true también si nunca se pidió: modelo() la carga al toque)
static func cargado(ruta: String) -> bool:
	if not _modelos.has(ruta) or _modelos[ruta] != null:
		return true
	return ResourceLoader.load_threaded_get_status(ruta) != ResourceLoader.THREAD_LOAD_IN_PROGRESS


static func existe(clave: String) -> bool:
	return ORDEN.has(clave)


static func datos(clave: String) -> Dictionary:
	return PERSONAJES.get(clave, PERSONAJES[ORDEN[0]])


static func nombre(clave: String) -> String:
	return datos(clave)["nombre"]


static func por_defecto(asiento: int) -> String:
	return ORDEN[asiento % ORDEN.size()]
