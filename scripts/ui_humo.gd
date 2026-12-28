class_name UiHumo
extends ColorRect
## Humo en la cara. poner(0) = limpio, poner(1) = casi no se ve nada.
## Va detrás del resto de la interfaz (agregarlo primero al Lienzo).

var _meta := 0.0
var _nivel := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/humo_pantalla.gdshader")
	material = m
	visible = false


func poner(p: float) -> void:
	_meta = clampf(p, 0.0, 1.0)
	if _meta > 0.0:
		visible = true


func _process(delta: float) -> void:
	if not visible:
		return
	_nivel = lerpf(_nivel, _meta, 1.0 - exp(-delta * 6.0))
	if _meta <= 0.0 and _nivel < 0.01:
		_nivel = 0.0
		visible = false
	material.set_shader_parameter("nivel", _nivel)
	material.set_shader_parameter("proporcion", size.x / maxf(size.y, 1.0))
