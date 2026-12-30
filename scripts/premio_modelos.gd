class_name PremioModelos
extends RefCounted
## La cerveza y el platito de maníes del ganador. Los arman el bartender (los trae en las manos) y el
## personaje (los tiene en la mesa): son los mismos, así cuando los apoya no cambia nada a la vista.

const ALTO_VASO := 0.13
const RADIO_VASO := 0.037
const RADIO_PLATO := 0.07


## Devuelve {nodo, liquido, espuma}.
static func vaso(padre: Node3D) -> Dictionary:
	var n := Node3D.new()
	padre.add_child(n)
	var vidrio := Geo.vidrio(Color(0.92, 0.95, 1.0, 0.22))
	Geo.cilindro(n, 0.04, 0.033, ALTO_VASO, Vector3(0, ALTO_VASO / 2.0, 0), vidrio)
	Geo.cilindro(n, 0.033, 0.033, 0.008, Vector3(0, 0.004, 0), Geo.vidrio(Color(0.9, 0.95, 1.0, 0.5)))
	var rubia := Geo.mat(Color(0.92, 0.5, 0.03), 0.2)
	rubia.emission_enabled = true
	rubia.emission = Color(0.5, 0.25, 0.0)
	rubia.emission_energy_multiplier = 0.25
	var liquido := Geo.cilindro(n, 0.037, 0.031, 1.0, Vector3.ZERO, rubia)
	var espuma := Geo.cilindro(n, 0.039, 0.037, 0.022, Vector3.ZERO, Geo.mat(Color(1.0, 0.97, 0.88), 0.9))
	var d := {"nodo": n, "liquido": liquido, "espuma": espuma}
	nivel(d, 3.0)
	return d


static func nivel(v: Dictionary, sorbos: float) -> void:
	var k := clampf(sorbos / 3.0, 0.0, 1.0)
	var alto := (ALTO_VASO - 0.03) * k
	var liquido: Node3D = v.liquido
	var espuma: Node3D = v.espuma
	liquido.visible = alto > 0.002
	liquido.scale = Vector3(1, maxf(alto, 0.001), 1)
	liquido.position = Vector3(0, 0.008 + alto / 2.0, 0)
	espuma.visible = k > 0.0
	espuma.position = Vector3(0, 0.008 + alto + 0.011, 0)


## Devuelve {nodo, manies}.
static func plato(padre: Node3D) -> Dictionary:
	var n := Node3D.new()
	padre.add_child(n)
	Geo.cilindro(n, 0.075, 0.05, 0.035, Vector3(0, 0.0175, 0), Geo.mat(Color(0.55, 0.25, 0.12), 0.7))
	var mani := Geo.mat(Color(0.8, 0.57, 0.32), 0.85)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var manies := []
	for i in 16:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 0.055
		var m := Geo.esfera(n, 0.012, Vector3(cos(a) * r, 0.036 + rng.randf() * 0.012, sin(a) * r), mani, Vector3(1.0, 0.85, 1.5))
		m.rotation = Vector3(rng.randf() * 3.0, rng.randf() * 3.0, 0)
		manies.append(m)
	return {"nodo": n, "manies": manies}
