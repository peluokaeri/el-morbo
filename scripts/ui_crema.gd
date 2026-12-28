class_name UiCrema
extends ColorRect
## Tortazo en la cara: la crema pega de golpe, tapa todo un rato y después chorrea hasta irse.
## tirar(segundos) hace todo y se borra sola. Va detrás del resto de la interfaz.

const GOLPE_SEG := 0.12
const TAPADO := 0.35       ## qué parte del tiempo queda todo tapado antes de empezar a chorrear


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/crema.gdshader")
	m.set_shader_parameter("entra", 0.0)
	m.set_shader_parameter("semilla", randf() * 40.0)
	material = m


func tirar(segundos: float) -> void:
	material.set_shader_parameter("proporcion", size.x / maxf(size.y, 1.0))
	var tw := create_tween()
	tw.tween_method(_parametro.bind("entra"), 0.0, 1.0, GOLPE_SEG)
	tw.tween_interval(segundos * TAPADO)
	tw.tween_method(_parametro.bind("cae"), 0.0, 1.0, segundos * (1.0 - TAPADO) - GOLPE_SEG)
	tw.tween_callback(queue_free)


func _parametro(v: float, cual: String) -> void:
	material.set_shader_parameter(cual, v)
