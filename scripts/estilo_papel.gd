class_name EstiloPapel
extends StyleBox
## Papel del bodegón para cualquier panel: comanda amarilla con el borde picado o papelito blanco.

enum Borde { RECTO, PICADO, COLGADO }   ## COLGADO = pegado arriba, picado solo abajo

const DIENTE := 24.0
const HONDO := 10.0

var textura: Texture2D
var borde := Borde.PICADO
var sombra := true


static func crear(tex: Texture2D, b: Borde, margen_x: float, margen_y: float) -> EstiloPapel:
	var e := EstiloPapel.new()
	e.textura = tex
	e.borde = b
	e.content_margin_left = margen_x
	e.content_margin_right = margen_x
	e.content_margin_top = margen_y
	e.content_margin_bottom = margen_y
	return e


func _draw(ci: RID, r: Rect2) -> void:
	var pts := _contorno(r)
	if sombra:
		for i in 3:
			_poligono(ci, pts, Vector2(0, 4.0 + 4.0 * i), Color(0, 0, 0, 0.16), RID())
	_poligono(ci, pts, Vector2.ZERO, Color.WHITE, textura.get_rid(), r)
	# Filo claro: disimula el serrucho del borde del polígono
	var linea := pts.duplicate()
	linea.append(pts[0])
	RenderingServer.canvas_item_add_polyline(ci, linea, PackedColorArray([Color(1, 0.96, 0.8, 0.5)]), 1.5, true)


func _poligono(ci: RID, pts: PackedVector2Array, corrido: Vector2, color: Color, tex: RID, r := Rect2()) -> void:
	var p := PackedVector2Array()
	var uv := PackedVector2Array()
	var escala := maxf(1000.0, maxf(r.size.x, r.size.y) + 20.0)
	for v in pts:
		p.append(v + corrido)
		uv.append((v - r.position + Vector2(10, 10)) / escala)
	RenderingServer.canvas_item_add_polygon(ci, p, PackedColorArray([color]), uv, tex)


func _contorno(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if borde == Borde.RECTO:
		return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var n := maxi(2, int(r.size.x / DIENTE) * 2)
	for i in n + 1:
		var x := r.position.x + r.size.x * i / n
		pts.append(Vector2(x, r.position.y + (HONDO if i % 2 == 0 and borde == Borde.PICADO else 0.0)))
	for i in range(n, -1, -1):
		var x := r.position.x + r.size.x * i / n
		pts.append(Vector2(x, r.end.y - (HONDO if i % 2 == 0 else 0.0)))
	return pts
