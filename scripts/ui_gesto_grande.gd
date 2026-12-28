class_name UiGestoGrande
extends Control
## "El último paga": el gesto que hay que hacer, bien grande. Aparece en el medio y se corre a la
## izquierda para no tapar la rueda de gestos. Uso: mostrar(clave, nombre, segundos), hecho(), ocultar().
## La clave es la de Personaje.ORDEN_GESTOS (dibujos en datos/ui/mano_<clave>.png).

const ANCHO := 460.0
const ALTO := 600.0
const EN_EL_MEDIO_SEG := 0.7
const GRANDE := 1.3

var _papel: PanelContainer
var _mano: TextureRect
var _nombre: Label
var _ayuda: Control
var _listo: Label
var _tilde: Control
var _filete: Control
var _total := 1.0
var _resta := 0.0
var _hecho := false
var _al_costado := 0.0      ## 0 en el medio, 1 a la izquierda
var _tw: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_papel = Tema.comanda()
	_papel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_papel.custom_minimum_size = Vector2(ANCHO, ALTO)
	_papel.size = _papel.custom_minimum_size
	_papel.pivot_offset = _papel.size / 2.0
	add_child(_papel)
	var col := Tema.columna(4)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	_papel.add_child(col)
	var arriba := Tema.negrita("Hacé este gesto", 34)
	_mano = TextureRect.new()
	_mano.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mano.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mano.custom_minimum_size = Vector2(0, 330)
	_mano.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nombre = Tema.titulo("", 56)
	for l in [arriba, _nombre]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_filete = Control.new()
	_filete.custom_minimum_size = Vector2(0, 26)
	_filete.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_filete.draw.connect(_dibujar_filete)
	var pie := Control.new()       # la ayuda y el "zafaste" ocupan el mismo lugar
	pie.custom_minimum_size = Vector2(0, 44)
	pie.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ayuda = Tema.ayuda_tecla("T", "mantené y elegilo", 28)
	_ayuda.alignment = BoxContainer.ALIGNMENT_CENTER
	_listo = Tema.mano("Zafaste", 38, Tema.VERDE)
	_listo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for c in [_ayuda, _listo]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pie.add_child(c)
	for c in [arriba, _mano, _nombre, _filete, pie]:
		col.add_child(c)
	_tilde = Control.new()
	_tilde.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tilde.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_tilde.offset_left = -120
	_tilde.offset_right = 120
	_tilde.offset_top = -100
	_tilde.offset_bottom = 100
	_tilde.draw.connect(func():
		var trazo := PackedVector2Array([Vector2(28, 108), Vector2(92, 172), Vector2(214, 26)])
		_tilde.draw_polyline(trazo, Tema.TINTA, 44.0, true)
		_tilde.draw_polyline(trazo, Tema.VERDE, 30.0, true))
	_mano.add_child(_tilde)


func mostrar(clave: String, nombre: String, segundos: float) -> void:
	_mano.texture = load("res://datos/ui/mano_%s.png" % clave)
	_mano.self_modulate.a = 1.0
	_nombre.text = nombre
	_total = maxf(segundos, 0.1)
	_resta = _total
	_hecho = false
	_ayuda.visible = true
	_listo.visible = false
	_tilde.visible = false
	_filete.visible = true
	_al_costado = 0.0
	modulate.a = 0.0
	visible = true
	_papel.scale = Vector2.ONE * GRANDE * 0.6
	_acomodar()
	_nuevo_tween()
	_tw.tween_property(self, "modulate:a", 1.0, 0.12)
	_tw.parallel().tween_property(_papel, "scale", Vector2.ONE * GRANDE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.tween_interval(EN_EL_MEDIO_SEG)
	_tw.tween_property(self, "_al_costado", 1.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tw.parallel().tween_property(_papel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


## Ya hiciste el gesto: tilde grande. Se sigue viendo hasta ocultar().
func hecho() -> void:
	if not visible or _hecho:
		return
	_hecho = true
	_ayuda.visible = false
	_listo.visible = true
	_filete.visible = false
	_mano.self_modulate.a = 0.35
	_tilde.visible = true
	_tilde.pivot_offset = _tilde.size / 2.0
	_tilde.scale = Vector2.ONE * 1.8
	create_tween().tween_property(_tilde, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func ocultar() -> void:
	if not visible:
		return
	_nuevo_tween()
	_tw.tween_property(self, "modulate:a", 0.0, 0.25)
	_tw.tween_callback(hide)


func _nuevo_tween() -> void:
	if _tw:
		_tw.kill()
	_tw = create_tween()


func _process(delta: float) -> void:
	if not visible:
		return
	_resta = maxf(_resta - delta, 0.0)
	_acomodar()
	_filete.queue_redraw()


func _acomodar() -> void:
	var medio := (size - _papel.size) / 2.0
	_papel.position = medio.lerp(Vector2(70, medio.y), _al_costado)
	_papel.rotation_degrees = -1.0 + sin(_resta * 6.0) * 0.6


func _dibujar_filete() -> void:
	var y := _filete.size.y / 2.0
	var w := _filete.size.x
	var k := _resta / _total
	_filete.draw_line(Vector2(0, y), Vector2(w, y), Color(Tema.TINTA, 0.18), 10.0)
	_filete.draw_line(Vector2(0, y), Vector2(w * k, y), Tema.VERDE.lerp(Tema.ROJO, 1.0 - k), 10.0)
