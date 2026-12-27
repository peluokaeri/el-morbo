extends Node
## Eventos random durante la partida, con jackpot en pantalla.
##
## El host sortea cuándo y cuál (cada ENTRE_MIN..ENTRE_MAX segundos, como mucho MAX_POR_PARTIDA
## por partida, nunca durante una explosión ni una votación) y avisa a todos a la vez.
## En cada PC: cae la palanca, giran los rodillos, salen tres iguales, cartel con el nombre
## y arranca el efecto por DURACION segundos.
## Para cambiar tiempos o duraciones: tocá las constantes de acá abajo.

const ENTRE_MIN := 180.0            ## 3 minutos
const ENTRE_MAX := 300.0            ## 5 minutos
const MAX_POR_PARTIDA := 3
const JACKPOT_SEG := 3.0            ## palanca + rodillos
const CARTEL_SEG := 2.2             ## cartel con el nombre antes de que arranque

const EVENTOS := {
	"ardillas": {"nombre": "Alvin y las ardillas", "icono": "🐿", "sub": "Todos con voz de ardilla", "dur": 30.0, "color": Color(0.95, 0.6, 0.2)},
	"atados": {"nombre": "Tres atados por día", "icono": "🚬", "sub": "Todos con voz de fumador", "dur": 30.0, "color": Color(0.6, 0.6, 0.65)},
	"luz": {"nombre": "La luz se hizo pichí", "icono": "💡", "sub": "Se cortó la luz… a ver quién lee los papeles", "dur": 25.0, "color": Color(1.0, 0.9, 0.3)},
	"telefono": {"nombre": "Teléfono descompuesto", "icono": "📞", "sub": "Cada voz sale de otra boca", "dur": 30.0, "color": Color(0.4, 0.75, 1.0)},
	"tinto": {"nombre": "Se le fue la mano con el tinto", "icono": "🍷", "sub": "%s está en pedo", "dur": 40.0, "color": Color(0.85, 0.15, 0.3)},
	# Sorpresas: no pasan por el jackpot, caen de golpe.
	"policia": {"nombre": "¡Cayó la policía!", "icono": "🚔", "sub": "Silencio: el que hable más de %d segundos va en cana", "dur": 30.0, "color": Color(0.35, 0.55, 1.0), "sorpresa": true},
	"temblor": {"nombre": "¡Temblor!", "icono": "🌋", "sub": "", "dur": 5.0, "color": Color(0.85, 0.6, 0.3), "sorpresa": true},
}
const POLICIA_LIMITE := 12.0        ## segundos hablando (en total) durante el allanamiento para ir preso
const POLICIA_LLEGA := 6.0          ## sirena acercándose + frenada antes del cartel
const UMBRAL_HABLA := 0.15          ## nivel de boca que cuenta como hablar
const TONO_ARDILLA := 1.75
const TONO_FUMADOR := 0.62
const LUZ_PICHI := 0.06            ## cuánta luz queda (0 a 1)

var mesa: Node3D

# Host
var _prox := -1.0
var _cuantos := 0
var _ultimo := ""

# Todos
var activo := ""                    ## evento que está corriendo ahora ("" = ninguno)
var _resta := 0.0
var _gen := 0
var _exposicion_orig := -1.0
var _tono_orig := 1.0
var _env: Environment = null
var _hablado: Dictionary = {}       ## policía: id -> segundos hablados (el host cuenta, todos lo ven)
var _midiendo := false
var _envio_t := 0.0
var _temblo := false                ## el temblor pasa una sola vez por noche (lo caído queda caído)

# UI
var _capa: CanvasLayer
var _maquina: PanelContainer
var _rodillos: Array[Label] = []
var _palanca: Control
var _cartel: Label
var _sub: Label
var _indicador: Label


static var _fuente_emoji: Font = null


## Fuente común con los emojis de Noto como respaldo (así se ven en cualquier PC).
static func fuente_con_emoji() -> Font:
	if _fuente_emoji == null:
		var fv := FontVariation.new()
		fv.base_font = ThemeDB.fallback_font
		var emoji = load("res://datos/fuentes/NotoEmoji.ttf")
		if emoji:
			fv.fallbacks = [emoji]
		_fuente_emoji = fv
	return _fuente_emoji


func _ready() -> void:
	_armar_ui()


func _process(delta: float) -> void:
	if activo != "" and _resta > 0.0:
		_resta -= delta
		_indicador.text = "%s %s  ·  %d s" % [EVENTOS[activo].icono, EVENTOS[activo].nombre, ceili(maxf(_resta, 0.0))]
		if activo == "policia" and _midiendo:
			var yo := Red.mi_id()
			if float(_hablado.get(yo, 0.0)) >= POLICIA_LIMITE:
				_indicador.text += "\nVas en cana"
			elif mesa and mesa.personaje_de(yo) and not mesa.personaje_de(yo).explotado:
				_indicador.text += "\nHablaste %d de %d s" % [int(_hablado.get(yo, 0.0)), int(POLICIA_LIMITE)]
	if _temblo and mesa and mesa.en_lobby():
		_temblo = false
		var b := _bodegon()
		if b:
			b.reacomodar()
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	if _midiendo:
		_medir_charla(delta)
	if mesa == null or mesa.en_lobby() or mesa.minijuego == null:
		return
	if _cuantos >= MAX_POR_PARTIDA:
		return
	if _prox < 0.0:
		_prox = randf_range(ENTRE_MIN, ENTRE_MAX)
	_prox -= delta
	if _prox > 0.0:
		return
	if _bloqueado():
		_prox = 4.0   # probar de nuevo en un ratito
		return
	_lanzar()


func _bloqueado() -> bool:
	if activo != "" or mesa.minijuego.bloquea_eventos():
		return true
	var vivos := 0
	for p in mesa.personajes.values():
		if p.inflando():
			return true
		if not p.explotado:
			vivos += 1
	return vivos < 2


func _lanzar(clave: String = "") -> void:
	var claves := EVENTOS.keys()
	if clave == "":
		claves.erase(_ultimo)
		if not mesa.minijuego.admite_policia():
			claves.erase("policia")
		if _temblo:
			claves.erase("temblor")
		clave = claves[randi() % claves.size()]
	elif clave == "policia" and not mesa.minijuego.admite_policia():
		return
	_ultimo = clave
	_cuantos += 1
	_prox = -1.0
	var objetivo := 0
	var mapa := {}
	var vivos: Array = []
	for id in mesa.personajes:
		if not mesa.personajes[id].explotado:
			vivos.append(id)
	if clave == "tinto":
		objetivo = vivos[randi() % vivos.size()]
	elif clave == "telefono":
		# Permutación sin que nadie se quede con su propia voz.
		var ids: Array = mesa.personajes.keys()
		var otros := ids.duplicate()
		for _intento in 20:
			otros.shuffle()
			var ok := true
			for i in ids.size():
				if ids[i] == otros[i]:
					ok = false
			if ok:
				break
		for i in ids.size():
			mapa[ids[i]] = otros[i]
	var semilla := randi()
	_evento.rpc(clave, objetivo, mapa, semilla)


## Para probar: el host puede forzar uno (F9 en el host, ver mesa).
func forzar(clave: String = "") -> void:
	if multiplayer.is_server() and activo == "":
		_lanzar(clave)


@rpc("authority", "call_local", "reliable")
func _evento(clave: String, objetivo: int, mapa: Dictionary, semilla: int) -> void:
	if not EVENTOS.has(clave):
		return
	_gen += 1
	var gen := _gen
	activo = clave
	_resta = 0.0
	var ev: Dictionary = EVENTOS[clave]
	var sub: String = ev.sub
	if clave == "tinto":
		var nom := "Alguien"
		if Red.jugadores.has(objetivo):
			nom = str(Red.jugadores[objetivo].get("nombre", nom))
		sub = ("¡Vos estás en pedo!" if objetivo == Red.mi_id() else sub % nom)
	if ev.get("sorpresa", false):
		await _sorpresa(clave, semilla, gen)
		return
	await _jackpot(clave, semilla, sub)
	if gen != _gen:
		return
	_aplicar(clave, objetivo, mapa, true)
	_resta = float(ev.dur)
	_indicador.visible = true
	await get_tree().create_timer(float(ev.dur)).timeout
	if gen != _gen:
		return
	_aplicar(clave, objetivo, mapa, false)
	activo = ""
	_indicador.visible = false


func _aplicar(clave: String, objetivo: int, mapa: Dictionary, si: bool) -> void:
	match clave:
		"ardillas", "atados":
			var tono := (TONO_ARDILLA if clave == "ardillas" else TONO_FUMADOR) if si else 1.0
			for p in mesa.personajes.values():
				p.tono_extra = tono
		"luz":
			_luz(si)
		"telefono":
			Micro.redireccion = mapa.duplicate() if si else {}
		"tinto":
			var p = mesa.personaje_de(objetivo)
			if p and si:
				p.emborrachar(float(EVENTOS.tinto.dur))


func _luz(apagar: bool) -> void:
	var escena := get_tree().current_scene
	if _env == null:
		for n in escena.find_children("*", "WorldEnvironment", true, false):
			_env = n.environment
			break
	var luces: Array = []
	for l in escena.find_children("*", "Light3D", true, false):
		if l.is_in_group("luz_bar"):
			continue   # las del bodegón las apaga él mismo con Bodegon.atenuar
		if not l.has_meta("e0"):
			l.set_meta("e0", l.light_energy)
		luces.append(l)
	if _env and _exposicion_orig < 0.0:
		_exposicion_orig = 1.0
		_tono_orig = _env.tonemap_exposure
	var aplicar := func(f: float):
		Bodegon.atenuar = f
		for l in luces:
			if is_instance_valid(l):
				l.light_energy = float(l.get_meta("e0")) * f
		if _env:
			_env.tonemap_exposure = _tono_orig * lerpf(0.3, 1.0, f)
	var tw := create_tween()
	if apagar:
		# Parpadeo de tubo que se quema y queda casi a oscuras.
		tw.tween_method(aplicar, 1.0, LUZ_PICHI, 0.08)
		tw.tween_method(aplicar, LUZ_PICHI, 0.7, 0.08)
		tw.tween_method(aplicar, 0.7, LUZ_PICHI, 0.1)
		tw.tween_method(aplicar, LUZ_PICHI, 0.4, 0.06)
		tw.tween_method(aplicar, 0.4, LUZ_PICHI, 0.5)
	else:
		tw.tween_method(aplicar, LUZ_PICHI, 0.5, 0.1)
		tw.tween_method(aplicar, 0.5, LUZ_PICHI, 0.1)
		tw.tween_method(aplicar, LUZ_PICHI, 1.0, 0.4)


## Se corta todo (fin de partida, lobby).
func limpiar() -> void:
	if activo != "":
		for p in mesa.personajes.values():
			p.tono_extra = 1.0
		Micro.redireccion = {}
		if activo == "luz":
			_luz(false)
		if activo == "policia":
			var b := _bodegon()
			if b:
				b.policia(false)
	_midiendo = false
	_hablado.clear()
	_gen += 1
	activo = ""
	_cuantos = 0
	_prox = -1.0
	_resta = 0.0
	if _maquina:
		_maquina.visible = false
		_cartel.visible = false
		_sub.visible = false
		_indicador.visible = false


# --- Sorpresas: policía y temblor ------------------------------------------------

func _bodegon() -> Bodegon:
	if get_tree().current_scene == null:
		return null
	for n in get_tree().current_scene.find_children("*", "Node3D", true, false):
		if n is Bodegon:
			return n
	return null


func _sorpresa(clave: String, semilla: int, gen: int) -> void:
	var b := _bodegon()
	var ev: Dictionary = EVENTOS[clave]
	if clave == "temblor":
		_temblo = true
		Sonidos.tocar("temblor", 0.0)
		if b:
			b.temblor(semilla, float(ev.dur))
		_mostrar_cartel(ev.nombre, "¡Agárrense!", ev.color, 2.0)
		var t := 0.0
		while t < float(ev.dur):
			await get_tree().process_frame
			if gen != _gen:
				return
			t += get_process_delta_time()
			var fuerza := smoothstep(0.0, 0.8, t) * (1.0 - smoothstep(float(ev.dur) - 1.2, float(ev.dur), t))
			if mesa:
				mesa.sacudir_camara(0.12 + 0.3 * fuerza * (0.6 + 0.4 * sin(t * 13.0)))
		activo = ""
		return
	# Policía: primero se escucha venir, después frena en la puerta y entran las luces.
	var ventana: Vector3 = b.ventana.global_position + Vector3(0, 1.8, 0) if b and b.ventana else Vector3(4.5, 1.8, -0.6)
	Sonidos.tocar_en("sirena", ventana + Vector3(0, 0, -2.0), 4.0)
	await get_tree().create_timer(POLICIA_LLEGA - 2.4).timeout
	if gen != _gen:
		return
	if b:
		b.policia(true)
	await get_tree().create_timer(1.0).timeout
	if gen != _gen:
		return
	Sonidos.tocar_en("frenada", ventana, 4.0)
	await get_tree().create_timer(1.4).timeout
	if gen != _gen:
		return
	_hablado.clear()
	_midiendo = true
	_mostrar_cartel(ev.nombre, ev.sub % int(POLICIA_LIMITE), ev.color, 3.0)
	_resta = float(ev.dur)
	_indicador.visible = true
	await get_tree().create_timer(float(ev.dur)).timeout
	if gen != _gen:
		return
	_midiendo = false
	Sonidos.tocar_en("sirena_corta", ventana, 2.0)
	if b:
		b.policia(false)
	activo = ""
	_indicador.visible = false
	var presos: Array = []
	if mesa and mesa.minijuego:
		for id in mesa.minijuego.presos:
			presos.append(Red.nombre_de(id))
	if presos.is_empty():
		_mostrar_cartel("Se fue la policía", "Nadie fue en cana", ev.color, 2.5)
	else:
		_mostrar_cartel("Se fue la policía", "En cana: " + ", ".join(presos) + " (pierden el próximo turno)", ev.color, 3.0)


## Host: cuenta los segundos que habla cada uno durante el allanamiento.
func _medir_charla(delta: float) -> void:
	if mesa == null or mesa.minijuego == null:
		return
	for id in mesa.personajes:
		var p = mesa.personajes[id]
		if p.explotado or float(_hablado.get(id, 0.0)) >= POLICIA_LIMITE or Micro.susurrando.has(id):
			continue   # susurrar no cuenta: la policía no lo escucha   # un solo preso por persona en cada allanamiento
		if p._boca_voz > UMBRAL_HABLA:
			_hablado[id] = float(_hablado.get(id, 0.0)) + delta
			if _hablado[id] >= POLICIA_LIMITE:
				mesa.minijuego.meter_preso(id)
				_cae_preso.rpc(id)
	_envio_t -= delta
	if _envio_t <= 0.0:
		_envio_t = 0.5
		_charla.rpc(_hablado)


@rpc("authority", "call_remote", "unreliable")
func _charla(hablado: Dictionary) -> void:
	_hablado = hablado


@rpc("authority", "call_local", "reliable")
func _cae_preso(id: int) -> void:
	Sonidos.tocar("sirena_corta", -4.0)
	if mesa:
		if id == Red.mi_id():
			mesa.aviso_temporal("🚔 Hablaste de más: vas en cana (perdés tu próximo turno)")
		else:
			mesa.aviso_temporal("🚔 %s habló de más: va en cana" % Red.nombre_de(id))


## Cartel grande sin la máquina (para las sorpresas).
func _mostrar_cartel(titulo: String, sub: String, color: Color, seg: float) -> void:
	_maquina.visible = false
	_cartel.text = titulo.to_upper()
	_cartel.add_theme_color_override("font_color", color)
	_sub.text = sub
	_cartel.visible = true
	_sub.visible = sub != ""
	_cartel.pivot_offset = _cartel.size / 2.0
	_cartel.scale = Vector2(0.3, 0.3)
	create_tween().tween_property(_cartel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var gen := _gen
	await get_tree().create_timer(seg).timeout
	if gen == _gen and _maquina.visible == false:
		_cartel.visible = false
		_sub.visible = false


# --- Jackpot -----------------------------------------------------------------------

func _jackpot(clave: String, semilla: int, sub: String) -> void:
	var gen := _gen
	var rng := RandomNumberGenerator.new()
	rng.seed = semilla
	var iconos: Array = []
	for k in EVENTOS:
		if not EVENTOS[k].get("sorpresa", false):
			iconos.append(EVENTOS[k].icono)
	var final: String = EVENTOS[clave].icono
	_maquina.visible = true
	_maquina.modulate = Color(1, 1, 1, 0)
	_maquina.scale = Vector2(0.7, 0.7)
	_cartel.visible = false
	_sub.visible = false
	var tw := create_tween().set_parallel()
	tw.tween_property(_maquina, "modulate:a", 1.0, 0.2)
	tw.tween_property(_maquina, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Palanca para abajo
	Sonidos.tocar("palanca", -2.0)
	var tp := create_tween()
	tp.tween_property(_palanca, "rotation", 1.1, 0.25).set_ease(Tween.EASE_IN)
	tp.tween_property(_palanca, "rotation", 0.0, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	# Rodillos: giran rápido y van frenando; paran uno por uno en el mismo icono.
	var paradas := [JACKPOT_SEG * 0.55, JACKPOT_SEG * 0.75, JACKPOT_SEG * 0.95]
	var t := 0.0
	var proximo := [0.0, 0.0, 0.0]
	var parado := [false, false, false]
	var idx := [rng.randi() % iconos.size(), rng.randi() % iconos.size(), rng.randi() % iconos.size()]
	while t < JACKPOT_SEG:
		await get_tree().process_frame
		if gen != _gen:
			return
		var dt := get_process_delta_time()
		t += dt
		for r in 3:
			if parado[r]:
				continue
			if t >= paradas[r]:
				parado[r] = true
				_rodillos[r].text = final
				_rodillos[r].position.y = 0.0
				var tb := create_tween()
				_rodillos[r].pivot_offset = _rodillos[r].size / 2.0
				tb.tween_property(_rodillos[r], "scale", Vector2(1.3, 1.3), 0.08)
				tb.tween_property(_rodillos[r], "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)
				Sonidos.tocar("click", 0.0)
				continue
			proximo[r] -= dt
			if proximo[r] <= 0.0:
				var lento := clampf(t / paradas[r], 0.0, 1.0)
				proximo[r] = lerpf(0.045, 0.16, lento * lento)
				idx[r] = (idx[r] + 1) % iconos.size()
				_rodillos[r].text = iconos[idx[r]]
				_rodillos[r].position.y = -30.0
				create_tween().tween_property(_rodillos[r], "position:y", 0.0, proximo[r] * 0.9)
				if r == 0:
					Sonidos.tocar("tic", -12.0)
	Sonidos.tocar("jackpot", -1.0)
	_cartel.text = EVENTOS[clave].nombre.to_upper()
	_cartel.add_theme_color_override("font_color", EVENTOS[clave].color)
	_sub.text = sub
	_cartel.visible = true
	_sub.visible = true
	_cartel.pivot_offset = _cartel.size / 2.0
	_cartel.scale = Vector2(0.3, 0.3)
	create_tween().tween_property(_cartel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Titila el marco
	var tf := create_tween().set_loops(4)
	tf.tween_property(_maquina, "self_modulate", Color(1.6, 1.4, 0.8), 0.12)
	tf.tween_property(_maquina, "self_modulate", Color.WHITE, 0.12)
	await get_tree().create_timer(CARTEL_SEG).timeout
	if gen != _gen:
		return
	var tout := create_tween()
	tout.tween_property(_maquina, "modulate:a", 0.0, 0.3)
	await tout.finished
	_maquina.visible = false
	_cartel.visible = false
	_sub.visible = false


func _armar_ui() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 8
	add_child(_capa)
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capa.add_child(centro)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centro.add_child(col)

	_maquina = PanelContainer.new()
	var caja := StyleBoxFlat.new()
	caja.bg_color = Color(0.35, 0.05, 0.06, 0.96)
	caja.border_color = Color(1.0, 0.78, 0.25)
	caja.set_border_width_all(6)
	caja.set_corner_radius_all(22)
	caja.set_content_margin_all(18)
	caja.shadow_color = Color(0, 0, 0, 0.6)
	caja.shadow_size = 14
	_maquina.add_theme_stylebox_override("panel", caja)
	_maquina.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_maquina)
	_maquina.resized.connect(func(): _maquina.pivot_offset = _maquina.size / 2.0)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_maquina.add_child(v)
	var titulo := Label.new()
	titulo.text = "★  EVENTO  ★"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 30)
	titulo.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	titulo.add_theme_color_override("font_outline_color", Color(0.2, 0.02, 0.02))
	titulo.add_theme_constant_override("outline_size", 8)
	v.add_child(titulo)

	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)
	v.add_child(fila)
	for i in 3:
		var ventana := PanelContainer.new()
		var vs := StyleBoxFlat.new()
		vs.bg_color = Color(0.98, 0.95, 0.85)
		vs.border_color = Color(0.15, 0.05, 0.02)
		vs.set_border_width_all(4)
		vs.set_corner_radius_all(10)
		ventana.add_theme_stylebox_override("panel", vs)
		ventana.custom_minimum_size = Vector2(118, 118)
		ventana.clip_contents = true
		fila.add_child(ventana)
		var cont := Control.new()
		cont.custom_minimum_size = Vector2(110, 110)
		ventana.add_child(cont)
		var l := Label.new()
		l.text = "🍺"
		l.size = Vector2(110, 110)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 72)
		l.add_theme_font_override("font", fuente_con_emoji())
		l.add_theme_color_override("font_color", Color(0.25, 0.08, 0.05))
		cont.add_child(l)
		_rodillos.append(l)
	# Palanca a la derecha
	var lado := Control.new()
	lado.custom_minimum_size = Vector2(50, 118)
	fila.add_child(lado)
	var base := ColorRect.new()
	base.color = Color(0.6, 0.6, 0.62)
	base.position = Vector2(8, 70)
	base.size = Vector2(26, 36)
	lado.add_child(base)
	_palanca = Control.new()
	_palanca.position = Vector2(21, 82)
	lado.add_child(_palanca)
	var palo := ColorRect.new()
	palo.color = Color(0.82, 0.82, 0.85)
	palo.position = Vector2(-4, -76)
	palo.size = Vector2(8, 76)
	_palanca.add_child(palo)
	var bocha := Label.new()
	bocha.text = "●"
	bocha.add_theme_font_size_override("font_size", 40)
	bocha.add_theme_color_override("font_color", Color(0.95, 0.1, 0.1))
	bocha.position = Vector2(-14, -108)
	_palanca.add_child(bocha)

	_cartel = Label.new()
	_cartel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cartel.add_theme_font_size_override("font_size", 46)
	_cartel.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.02))
	_cartel.add_theme_constant_override("outline_size", 14)
	_cartel.visible = false
	col.add_child(_cartel)
	_sub = Label.new()
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.add_theme_font_size_override("font_size", 24)
	_sub.add_theme_color_override("font_color", Color(1, 0.95, 0.85))
	_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_sub.add_theme_constant_override("outline_size", 8)
	_sub.visible = false
	col.add_child(_sub)
	_maquina.visible = false

	_indicador = Label.new()
	_indicador.add_theme_font_size_override("font_size", 20)
	_indicador.add_theme_font_override("font", fuente_con_emoji())
	_indicador.add_theme_color_override("font_color", Color(1, 0.88, 0.45))
	_indicador.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_indicador.add_theme_constant_override("outline_size", 6)
	_indicador.anchor_left = 1.0
	_indicador.anchor_right = 1.0
	_indicador.offset_left = -560
	_indicador.offset_right = -18
	_indicador.offset_top = 14
	_indicador.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_indicador.visible = false
	_capa.add_child(_indicador)
