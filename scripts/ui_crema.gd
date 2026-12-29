class_name UiCrema
extends Control
## Tortazo en la cara, visto por el que lo recibe: la crema pega de golpe con cachos de torta,
## tapa todo un rato y después chorrea; los cachos resbalan de a uno. tirar(segundos) hace todo
## y se borra sola. Va detrás del resto de la interfaz.
## Los dibujos (datos/ui/crema_*.png y torta_cacho_*.png) salen de un render 3D.

const GOLPE_SEG := 0.12
const TAPADO := 0.3        ## qué parte del tiempo queda todo tapado antes de empezar a chorrear

## Centro (de 0 a 1 en la pantalla), tamaño, y en qué momento del chorreo se despega (0 a 1).
const CACHOS := [
	[Vector2(0.47, 0.50), 700.0, 0.42],
	[Vector2(0.20, 0.30), 560.0, 0.16],
	[Vector2(0.79, 0.36), 600.0, 0.24],
	[Vector2(0.27, 0.80), 540.0, 0.05],
	[Vector2(0.71, 0.82), 580.0, 0.10],
]

var _capa: ColorRect
var _cachos: Array = []      ## [Control, centro, cuándo se despega, giro]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_capa = ColorRect.new()
	_capa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capa.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/crema.gdshader")
	m.set_shader_parameter("dibujo", preload("res://datos/ui/crema_capa.png"))
	m.set_shader_parameter("alto", preload("res://datos/ui/crema_alto.png"))
	m.set_shader_parameter("entra", 0.0)
	m.set_shader_parameter("semilla", randf() * 40.0)
	_capa.material = m
	add_child(_capa)
	var orden := range(CACHOS.size())
	orden.shuffle()
	for i in CACHOS.size():
		var d: Array = CACHOS[i]
		var t := TextureRect.new()
		t.texture = load("res://datos/ui/torta_cacho_%d.png" % orden[i])
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.size = Vector2.ONE * float(d[1])
		t.pivot_offset = t.size / 2.0
		t.scale = Vector2.ZERO
		# La luz viene siempre de arriba a la izquierda: se giran poco
		t.rotation = randf_range(-0.3, 0.3)
		var sombra := TextureRect.new()
		sombra.texture = t.texture
		sombra.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sombra.size = t.size
		sombra.position = Vector2(12, 16)
		sombra.modulate = Color(0.16, 0.08, 0.03, 0.4)
		sombra.show_behind_parent = true
		sombra.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.add_child(sombra)
		add_child(t)
		_cachos.append([t, d[0], d[2], randf_range(-0.9, 0.9)])


func tirar(segundos: float) -> void:
	_capa.material.set_shader_parameter("proporcion", size.x / maxf(size.y, 1.0))
	var tw := create_tween()
	tw.tween_method(_entrar, 0.0, 1.0, GOLPE_SEG)
	tw.tween_interval(segundos * TAPADO)
	tw.tween_method(_chorrear, 0.0, 1.0, segundos * (1.0 - TAPADO) - GOLPE_SEG)
	tw.tween_callback(queue_free)


func _entrar(v: float) -> void:
	_capa.material.set_shader_parameter("entra", v)
	for c in _cachos:
		c[0].scale = Vector2.ONE * lerpf(1.6, 1.0, v)
		c[0].modulate.a = v
		c[0].position = size * c[1] - c[0].size / 2.0


func _chorrear(v: float) -> void:
	_capa.material.set_shader_parameter("cae", v)
	for c in _cachos:
		# Primero resbala de a poco y después se suelta
		var suelto := maxf(v - float(c[2]), 0.0) / 0.5
		var y: float = v * 40.0 + suelto * suelto * (size.y + 700.0)
		c[0].position = size * c[1] - c[0].size / 2.0 + Vector2(0, y)
		c[0].rotation += c[3] * suelto * 0.012
