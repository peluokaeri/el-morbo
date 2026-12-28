class_name UiMedidorVoz
extends Control
## Allanamiento: cuánto llevás hablado. Se llena de verde a rojo hacia unas esposas; si llega,
## las esposas se cierran y vas en cana. Sin números: poner(0..1) y set_preso(bool).

const PALITOS := 20
const ANCHO := 460.0
const ALTO := 104.0

var _meta := 0.0
var _nivel := 0.0
var _preso := false
var _cierre := 0.0       ## esposas: 0 abiertas, 1 cerradas
var _golpe := 0.0        ## sacudida: cuando sube y cuando se cierran
var _t := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(ANCHO, ALTO)
	size = custom_minimum_size


func reiniciar() -> void:
	_meta = 0.0
	_nivel = 0.0
	_preso = false
	_cierre = 0.0
	_golpe = 0.0
	queue_redraw()


func poner(p: float) -> void:
	p = clampf(p, 0.0, 1.0)
	if p > _meta + 0.001:
		_golpe = maxf(_golpe, p * 0.6)
	_meta = p


func set_preso(si: bool) -> void:
	if si and not _preso:
		_golpe = 1.6
	_preso = si
	if si:
		_meta = 1.0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	_nivel = lerpf(_nivel, _meta, 1.0 - exp(-delta * 5.0))
	_cierre = move_toward(_cierre, 1.0 if _preso else 0.0, delta * 6.0)
	_golpe = move_toward(_golpe, 0.0, delta * 1.6)
	queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2(sin(_t * 47.0), cos(_t * 39.0)) * 3.0 * _golpe, 0.0, Vector2.ONE)
	for i in 3:
		draw_rect(Rect2(2, 3.0 + 3.0 * i, ANCHO - 4, ALTO), Color(0, 0, 0, 0.13))
	draw_texture_rect(Tema.PAPEL, Rect2(0, 0, ANCHO, ALTO), false)
	draw_texture_rect(preload("res://datos/ui/mic.png"), Rect2(22, 30, 44, 44), false, Tema.TINTA)
	var x0 := 82.0
	var paso := 12.0
	var llenos := _nivel * PALITOS
	for i in PALITOS:
		var k := float(i) / (PALITOS - 1)
		var alto := lerpf(20.0, 62.0, k)   # como el control de volumen: cada vez más alto
		var r := Rect2(x0 + i * paso, ALTO / 2.0 + 31.0 - alto, 8.0, alto)
		draw_rect(r, Color(Tema.TINTA, 0.18))
		var lleno := clampf(llenos - i, 0.0, 1.0)
		if lleno > 0.0:
			var color := Tema.VERDE.lerp(Color("#c98a1c"), minf(k * 2.0, 1.0)).lerp(Tema.ROJO, clampf(k * 2.0 - 1.0, 0.0, 1.0))
			draw_rect(Rect2(r.position.x, r.end.y - alto * lleno, 8.0, alto * lleno), color)
	_esposa(Vector2(357, 54), 1.0)
	_esposa(Vector2(417, 54), -1.0)
	for i in 3:
		draw_arc(Vector2(379.0 + i * 8.0, 54), 4.5, 0, TAU, 14, Tema.TINTA, 2.5, true)


## Un aro con la parte de arriba que gira sobre la bisagra hasta cerrarse.
func _esposa(c: Vector2, lado: float) -> void:
	var color := Tema.ROJO if _preso else Tema.TINTA
	var r := 19.0
	draw_arc(c, r, 0.0, PI, 28, color, 6.0, true)
	var bisagra := c + Vector2(r * lado, 0)
	var giro := (1.0 - _cierre) * 0.5 * lado
	var puntos := PackedVector2Array()
	for i in 25:
		puntos.append(bisagra + (c + Vector2.from_angle(PI + PI * i / 24.0) * r - bisagra).rotated(giro))
	draw_polyline(puntos, color, 6.0, true)
	draw_circle(bisagra, 5.0, color, true, -1.0, true)
