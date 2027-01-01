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
