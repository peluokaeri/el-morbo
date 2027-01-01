class_name PremioModelos
extends RefCounted
## La cerveza y el platito de maníes del ganador. Los arman el bartender (los trae en las manos) y el
## personaje (los tiene en la mesa): son los mismos, así cuando los apoya no cambia nada a la vista.

const ALTO_VASO := 0.13
const RADIO_VASO := 0.037
const RADIO_PLATO := 0.07


## Alto de la cerveza con el vaso lleno y a qué altura queda apoyada (el fondo del vaso es grueso).
const ALTO_LIQUIDO := 0.0955
const FONDO := 0.0135


## Devuelve {nodo, liquido, espuma}.
static func vaso(padre: Node3D) -> Dictionary:
	var n := Catalogo.objeto_mesa("cerveza")
	padre.add_child(n)
	var d := {"nodo": n, "liquido": n.find_child("Liquido", true, false), "espuma": n.find_child("Espuma", true, false)}
	if _rubia == null:
		_rubia = d.liquido.mesh.surface_get_material(0).duplicate()   # apenas encendida, como con luz atrás
		_rubia.emission_enabled = true
		_rubia.emission = Color(0.8, 0.33, 0.0)
		_rubia.emission_energy_multiplier = 0.5
	d.liquido.material_override = _rubia
	if _crema == null:
		_crema = d.espuma.mesh.surface_get_material(0).duplicate()    # el costado en sombra se veía gris
		_crema.emission_enabled = true
		_crema.emission = Color(1.0, 0.72, 0.38)
		_crema.emission_energy_multiplier = 0.42
	d.espuma.material_override = _crema
	if _cristal == null:
		_cristal = Geo.vidrio(Color(0.95, 0.97, 1.0, 0.12))   # finito: con más, la cerveza se ve gris
	n.find_child("Vidrio", true, false).material_override = _cristal
	nivel(d, 3.0)
	return d


static var _rubia: StandardMaterial3D = null
static var _crema: StandardMaterial3D = null
static var _cristal: Material = null


static func nivel(v: Dictionary, sorbos: float) -> void:
	var k := clampf(sorbos / 3.0, 0.0, 1.0)
	var liquido: Node3D = v.liquido
	var espuma: Node3D = v.espuma
	liquido.visible = k > 0.02
	# El vaso se ensancha hacia arriba: con menos cerveza, la superficie es más chica.
	var ancho := lerpf(0.86, 1.0, k)
	liquido.scale = Vector3(ancho, maxf(k, 0.01), ancho)
	liquido.position = Vector3(0, FONDO, 0)
	espuma.visible = k > 0.0
	espuma.scale = Vector3(ancho, lerpf(0.45, 1.0, k), ancho)
	espuma.position = Vector3(0, FONDO + ALTO_LIQUIDO * k - 0.001, 0)


## Devuelve {nodo, manies}.
static func plato(padre: Node3D) -> Dictionary:
	var n := Catalogo.objeto_mesa("manies")
	padre.add_child(n)
	return {"nodo": n, "manies": [n.find_child("Manies", true, false)]}


# --- Premios sorpresa (scripts/sorpresas.gd) -----------------------------------------------

## Cuánto más grandes que en la vida real, para que se entiendan desde la otra punta de la mesa.
const ESCALA := {"pucho": 1.3, "habano": 1.15, "laser": 1.5, "camara": 1.5, "fajo": 1.1, "silbato": 1.35,
	"tarjeta_amarilla": 1.25, "tarjeta_roja": 1.25, "cenicero": 1.05, "gafas": 1.0}

## Cada sorpresa tal como queda apoyada en la mesa: pieza -> [posición, giro]. El origen es el mantel y -Z el
## centro de la mesa. Los modelos miran a -Z (la brasa, el rayo y la lente) y el pucho y el habano tienen la
## boquilla en el origen.
const SORPRESAS := {
	"pucho": {"cenicero": [Vector3.ZERO, Vector3.ZERO], "pucho": [Vector3(0, 0.0305, 0.084), Vector3(-0.07, 0, 0)]},
	"laser": {"laser": [Vector3(0, 0.0105, 0), Vector3(0, 0.45, 0)]},
	"habano": {"gafas": [Vector3(0, 0.031, -0.02), Vector3.ZERO], "habano": [Vector3(-0.07, 0.0125, 0.05), Vector3(0, -1.2, 0)]},
	"billetes": {"fajo": [Vector3.ZERO, Vector3(0, PI / 2 + 0.15, 0)]},
	"camara": {"camara": [Vector3.ZERO, Vector3(0, 0.15, 0)]},
	"silbato": {"tarjeta_amarilla": [Vector3(0.012, 0.0012, 0.06), Vector3(-PI / 2, 0.22, 0)],
		"tarjeta_roja": [Vector3(0.036, 0.003, 0.055), Vector3(-PI / 2, -0.12, 0)],
		"silbato": [Vector3(-0.075, 0.012, 0.03), Vector3(0, 0.3, PI / 2)]},
}


## Arma una sorpresa: {"raiz": nodo, "<pieza>": nodo...}. La usan el bartender (la trae en la mano) y el que ganó.
static func sorpresa(padre: Node3D, tipo: String) -> Dictionary:
	var d := {"raiz": Node3D.new()}
	padre.add_child(d.raiz)
	for pieza in SORPRESAS[tipo]:
		var n := Catalogo.objeto("res://modelos/premios/%s.glb" % pieza)
		n.name = pieza
		d.raiz.add_child(n)
		n.transform = en_mesa(tipo, pieza)
		d[pieza] = n
		if pieza.begins_with("tarjeta"):   # que se lea el color aunque le dé la luz de atrás
			var mt := n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
			var c := mt.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
			c.emission_enabled = true
			c.emission = Color(0.9, 0.02, 0.01) if pieza == "tarjeta_roja" else Color(0.9, 0.6, 0.0)
			c.emission_energy_multiplier = 0.45
			c.metallic_specular = 0.15
			mt.material_override = c
		var brasa := n.find_child("Brasa", true, false) as MeshInstance3D
		if brasa:
			var m := brasa.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
			m.emission_enabled = true
			m.emission = Color(1.0, 0.22, 0.03)
			m.emission_energy_multiplier = 0.8
			brasa.material_override = m
			d["brasa"] = m
	return d


static func en_mesa(tipo: String, pieza: String) -> Transform3D:
	var l: Array = SORPRESAS[tipo][pieza]
	return Transform3D(Basis.from_euler(l[1]).scaled(Vector3.ONE * float(ESCALA[pieza])), l[0])
