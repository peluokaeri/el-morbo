extends Node3D
## El botón rojo de turno: queda sobre la mesa, a la izquierda del que tiene el turno,
## y cuando cambia el turno se desliza por la mesa hasta el siguiente.
## El que tiene el turno lo mira y aprieta E: su personaje lo aprieta y pasa el turno.
## Arriba muestra los segundos que le quedan.

const RADIO_BASE := 0.05
const RADIO_BOTON := 0.036

var dueno := 0                 ## peer id del que tiene el turno (0 = escondido)
var _boton: MeshInstance3D
var _mat_boton: StandardMaterial3D
var _lbl: Label3D
var _prompt: Label3D
var _t := 0.0
var _hundido := 0.0            ## 0..1, cuánto está apretado
var _t_apretado := -1.0
var _tw: Tween


func _ready() -> void:
	var metal := Geo.mat(Color(0.18, 0.18, 0.2), 0.35, 0.8)
	Geo.cilindro(self, RADIO_BASE, RADIO_BASE * 1.08, 0.022, Vector3(0, 0.011, 0), metal)
	Geo.cilindro(self, RADIO_BASE * 0.82, RADIO_BASE * 0.82, 0.006, Vector3(0, 0.025, 0), Geo.mat(Color(0.85, 0.75, 0.2), 0.3, 0.9))
	_mat_boton = Geo.mat(Color(0.85, 0.05, 0.04), 0.25)
	_mat_boton.emission_enabled = true
	_mat_boton.emission = Color(1.0, 0.1, 0.05)
	_mat_boton.emission_energy_multiplier = 0.4
	_boton = Geo.cilindro(self, RADIO_BOTON * 0.9, RADIO_BOTON, 0.022, Vector3(0, 0.039, 0), _mat_boton)
	# Una rayita blanca para que se note que gira
	Geo.caja(_boton, Vector3(0.05, 0.002, 0.008), Vector3(0, 0.0115, 0), Geo.mat(Color(1, 0.95, 0.9), 0.4))
	_lbl = Label3D.new()
	_lbl.font_size = 64
	_lbl.pixel_size = 0.0011
	_lbl.outline_size = 14
	_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_lbl.modulate = Color(1, 0.92, 0.75)
	_lbl.position = Vector3(0, 0.12, 0)
	add_child(_lbl)
	_prompt = Label3D.new()
	_prompt.text = "[E]  Pasar turno"
	_prompt.font_size = 30
	_prompt.pixel_size = 0.0011
	_prompt.outline_size = 10
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.modulate = Color(1, 0.92, 0.7)
	_prompt.position = Vector3(0, 0.075, 0)
	_prompt.visible = false
	add_child(_prompt)
	visible = false


## Lleva el botón al lugar de ese jugador (deslizándose por la mesa). 0 = lo esconde.
func ir_a(id: int, destino: Transform3D) -> void:
	if id == dueno and visible:
		return
	var antes := dueno
	dueno = id
	if _tw:
		_tw.kill()
	if id == 0:
		visible = false
		return
	if not visible or antes == 0:
		global_transform = destino
		visible = true
		scale = Vector3.ONE * 0.01
		_tw = create_tween()
		_tw.tween_property(self, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		return
	# Por la mesa, dando la vuelta alrededor del centro
	var desde := global_position
	var a0 := atan2(desde.x, desde.z)
	var a1 := atan2(destino.origin.x, destino.origin.z)
	var da := wrapf(a1 - a0, -PI, PI)
	var r0 := Vector2(desde.x, desde.z).length()
	var r1 := Vector2(destino.origin.x, destino.origin.z).length()
	var y := destino.origin.y
	_tw = create_tween()
	_tw.tween_method(func(t: float):
		var a := a0 + da * t
		var r := lerpf(r0, r1, t)
		global_position = Vector3(sin(a) * r, y, cos(a) * r), 0.0, 1.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func set_texto(texto: String) -> void:
	_lbl.text = texto


func mostrar_prompt(si: bool) -> void:
	_prompt.visible = si and visible


## Se hunde y se ilumina (cuando la mano lo aprieta).
func apretar() -> void:
	_t_apretado = 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_boton.rotation.y += delta * 1.6
	if _t_apretado >= 0.0:
		_t_apretado += delta
		_hundido = clampf(1.0 - absf(_t_apretado - 0.25) / 0.2, 0.0, 1.0)
		if _t_apretado > 0.6:
			_t_apretado = -1.0
	else:
		_hundido = 0.0
	_boton.position.y = 0.039 - 0.012 * _hundido
	_mat_boton.emission_energy_multiplier = 0.35 + 0.25 * (0.5 + 0.5 * sin(_t * 5.0)) + 2.5 * _hundido
