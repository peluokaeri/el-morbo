class_name UiPlatos
extends Control
## "A lavar los platos": platos sucios en capas que tapan la vista. Uso: mostrar(capas),
## sacar() se lleva la capa de adelante (true si ya no queda ninguna) y ocultar() corta todo.

signal limpio

## Centro (de 0 a 1 en la pantalla), tamaño y giro de cada plato, por capa.
const CAPAS := [
	[[0.10, 0.18, 1000, 20], [0.90, 0.80, 1040, -70], [0.12, 0.86, 940, 130], [0.88, 0.16, 960, 210], [0.50, 0.50, 1120, 0]],
	[[0.50, 0.06, 900, 80], [0.52, 0.98, 940, -30], [0.02, 0.52, 940, 160], [0.98, 0.48, 920, 250], [0.33, 0.45, 900, 40], [0.68, 0.56, 920, 300]],
	[[0.22, 0.10, 920, 110], [0.80, 0.92, 960, 15], [0.20, 0.88, 960, 240], [0.80, 0.10, 900, 330], [0.52, 0.48, 1080, 190]],
]

var _capas: Array[Control] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


func quedan() -> int:
	return _capas.size()


func mostrar(capas := 3) -> void:
	_borrar()
	visible = true
	modulate.a = 1.0
	for i in clampi(capas, 1, CAPAS.size()):
		var capa := Control.new()
		capa.mouse_filter = Control.MOUSE_FILTER_IGNORE
		capa.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(capa)
		_capas.append(capa)
		for j in CAPAS[i].size():
			var d: Array = CAPAS[i][j]
			var p := TextureRect.new()
			p.texture = load("res://datos/ui/plato_%d.png" % ((i + j) % 3))
			p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p.size = Vector2.ONE * float(d[2])
			p.pivot_offset = p.size / 2.0
			p.anchor_left = d[0]
			p.anchor_right = d[0]
			p.anchor_top = d[1]
			p.anchor_bottom = d[1]
			p.offset_left = -p.size.x / 2.0
			p.offset_right = p.size.x / 2.0
			p.offset_top = -p.size.y / 2.0
			p.offset_bottom = p.size.y / 2.0
			p.rotation_degrees = d[3]
			capa.add_child(p)
			# Caen uno atrás del otro
			p.scale = Vector2.ONE * 1.5
			p.modulate.a = 0.0
			var tw := p.create_tween()
			tw.tween_interval(0.16 * i + 0.05 * j)
			tw.tween_property(p, "modulate:a", 1.0, 0.06)
			tw.parallel().tween_property(p, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_IN)


func sacar() -> bool:
	if _capas.is_empty():
		return true
	var capa: Control = _capas.pop_back()
	for p in capa.get_children():
		var fuera := signf(p.anchor_left - 0.5) if absf(p.anchor_left - 0.5) > 0.05 else 0.3
		var tw: Tween = p.create_tween().set_parallel()
		tw.tween_property(p, "position", p.position + Vector2(700.0 * fuera, size.y + 500.0), 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(p, "rotation", p.rotation + 1.2 * fuera, 0.5)
	get_tree().create_timer(0.55).timeout.connect(func():
		if is_instance_valid(capa):
			capa.queue_free())
	if _capas.is_empty():
		limpio.emit()
		return true
	return false


func ocultar() -> void:
	if not visible:
		return
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.25)
	tw.tween_callback(func():
		_borrar()
		visible = false)


func _borrar() -> void:
	_capas.clear()
	for c in get_children():
		c.queue_free()
