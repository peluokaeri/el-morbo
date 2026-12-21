extends Node3D
## Crazy Music, el bartender: atrás del mostrador lava vasos, sirve tragos, camina y mira a la mesa.
## Cuando a alguien le explota la cabeza se caga de risa mirándolo y después se pone a hacer otra cosa.
## Es decorado: cada PC lo anima por su cuenta (no se sincroniza).

const ESCENA := "res://personajes/crazy_music.glb"
const ESCALA := 1.65
const VEL_CAMINAR := 0.55
const PROPS := {
	"limpiar_vaso": ["prop_vaso", "prop_trapo"],
	"servir_trago": ["prop_coctelera"],
}

var x_min := -2.5
var x_max := -0.2

var _modelo: Node3D
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _mod: MiradaModifier
var _malla: MeshInstance3D
var _props: Dictionary = {}

var _estado := "idle"
var _t := 0.0
var _dur := 3.0
var _x_obj := 0.0
var _mirar_a := Vector3.INF
var _mirada := Vector2.ZERO
var _t_mirar := 0.0
var _parpadeo := 0.0
var _prox_parpadeo := 2.0


func _ready() -> void:
	add_to_group("bartender")
	var escena: PackedScene = load(ESCENA)
	if escena == null:
		return
	_modelo = escena.instantiate()
	_modelo.scale = Vector3.ONE * ESCALA
	add_child(_modelo)
	_anim = _modelo.find_child("AnimationPlayer", true, false)
	_skel = _modelo.find_child("Skeleton3D", true, false)
	for c in _modelo.find_children("*", "MeshInstance3D", true, false):
		if c.get_parent() == _skel:
			_malla = c
	for nombre in ["prop_vaso", "prop_trapo", "prop_coctelera"]:
		var n := _modelo.find_child(nombre, true, false)
		if n:
			_props[nombre] = n
			n.visible = false
	if _anim:
		for a in _anim.get_animation_list():
			_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	if _skel:
		_mod = MiradaModifier.new()
		_mod.usar_ik = false
		_skel.add_child(_mod)
	_cambiar("idle")


func _cambiar(estado: String) -> void:
	_estado = estado
	_t = 0.0
	var anim := "parado_idle"
	match estado:
		"idle":
			_dur = randf_range(3.0, 6.0)
			_elegir_a_quien_mirar()
		"limpiar":
			anim = "limpiar_vaso"
			_dur = randf_range(5.0, 9.0)
			_mirar_a = Vector3.INF if randf() < 0.5 else _mirar_a
		"servir":
			anim = "servir_trago"
			_dur = 3.0 * randi_range(1, 2)
			_mirar_a = Vector3.INF
		"caminar":
			anim = "caminar"
			_x_obj = randf_range(x_min, x_max)
			if absf(_x_obj - position.x) < 0.6:
				_x_obj = x_min if position.x > (x_min + x_max) / 2.0 else x_max
			_dur = 99.0
			_mirar_a = Vector3.INF
		"reir":
			anim = "hablar_cabeceo"
			_dur = 3.2
		"charlar":
			anim = "hablar_cabeceo"
			_dur = randf_range(2.0, 3.5)
			_elegir_a_quien_mirar()
	for p in _props.values():
		p.visible = false
	for nombre in PROPS.get(anim, []):
		if _props.has(nombre):
			_props[nombre].visible = true
	if _anim and _anim.has_animation(anim):
		_anim.play(anim, 0.3)
		_anim.speed_scale = 1.8 if estado == "reir" else 1.0


func _process(delta: float) -> void:
	if _anim == null:
		return
	_t += delta
	match _estado:
		"caminar":
			var dx := _x_obj - position.x
			var paso := signf(dx) * VEL_CAMINAR * delta
			# De costado: gira hacia donde camina y después vuelve a mirar al salón.
			_modelo.rotation.y = lerp_angle(_modelo.rotation.y, signf(dx) * PI / 2.0, 1.0 - exp(-delta * 8.0))
			if absf(dx) <= absf(paso):
				position.x = _x_obj
				_cambiar(_siguiente())
			else:
				position.x += paso
		_:
			_modelo.rotation.y = lerp_angle(_modelo.rotation.y, 0.0, 1.0 - exp(-delta * 6.0))
			if _t >= _dur:
				_cambiar(_siguiente())
	_mirar(delta)
	_cara(delta)


func _siguiente() -> String:
	var r := randf()
	if r < 0.32:
		return "limpiar"
	if r < 0.5:
		return "servir"
	if r < 0.72:
		return "caminar"
	if r < 0.85:
		return "charlar"
	return "idle"


func _elegir_a_quien_mirar() -> void:
	_mirar_a = Vector3.INF
	var mesa = Juego.mesa
	if mesa == null or not ("personajes" in mesa):
		return
	var lista: Array = mesa.personajes.values()
	if lista.is_empty() or randf() < 0.2:
		return
	var p: Node3D = lista[randi() % lista.size()]
	_mirar_a = p.global_position + Vector3(0, 1.2, 0)
	_t_mirar = randf_range(1.5, 3.5)


func _mirar(delta: float) -> void:
	if _mod == null:
		return
	var obj := Vector2.ZERO
	if _mirar_a != Vector3.INF and _estado != "caminar":
		var cab := _skel.global_transform * _skel.get_bone_global_pose(_skel.find_bone("head")).origin
		var d := _modelo.global_transform.basis.inverse() * (_mirar_a - cab)
		obj = Vector2(clampf(atan2(d.x, d.z), -1.1, 1.1), clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.6, 0.5))
		_t_mirar -= delta
		if _t_mirar <= 0.0 and _estado in ["idle", "limpiar"]:
			_elegir_a_quien_mirar()
	_mirada = _mirada.lerp(obj, 1.0 - exp(-delta * 4.0))
	_mod.yaw = _mirada.x
	_mod.pitch = _mirada.y


func _cara(delta: float) -> void:
	if _malla == null:
		return
	_prox_parpadeo -= delta
	if _prox_parpadeo <= 0.0:
		_parpadeo = 0.16
		_prox_parpadeo = randf_range(2.0, 5.0)
	_parpadeo = maxf(_parpadeo - delta, 0.0)
	var ojos := 1.0 - absf(_parpadeo - 0.08) / 0.08 if _parpadeo > 0.0 else 0.0
	var riendo := 1.0 if _estado == "reir" else 0.0
	_forma("blink_L", maxf(ojos, riendo * 0.75))
	_forma("blink_R", maxf(ojos, riendo * 0.75))
	_forma("squint", riendo)


func _forma(nombre: String, valor: float) -> void:
	var i := _malla.find_blend_shape_by_name(nombre)
	if i >= 0:
		_malla.set_blend_shape_value(i, valor)


## Alguien explotó: lo mira, se ríe y después sigue con lo suyo.
func reaccionar_explosion(donde: Vector3) -> void:
	_mirar_a = donde + Vector3(0, 0.9, 0)
	_t_mirar = 99.0
	_cambiar("reir")
	get_tree().create_timer(0.5).timeout.connect(func(): Sonidos.tocar("risa", -4.0))
