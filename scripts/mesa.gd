extends Node3D
## La mesa del bodegón: personajes en sus sillas, cámara en primera persona y
## sincronización de hacia dónde mira cada uno (y su boca).
## Sin UI en pantalla: solo los controles chiquitos arriba a la izquierda,
## la tabla de puntos mientras mantenés TAB y un menú de pausa con ESC.
## Los minijuegos se agregan como hijo con el nombre "Minijuego".

const PersonajeScript = preload("res://scripts/personaje.gd")
const LobbyScript = preload("res://scripts/lobby.gd")
const RuletaGestos = preload("res://scripts/ruleta_gestos.gd")
const BotonTurno = preload("res://scripts/boton_turno.gd")
const RADIO_SILLAS := 1.42
const PITCH_BASE := -0.22        ## la vista arranca mirando un poco hacia la mesa
const SENSIBILIDAD := 0.0025
const ENVIOS_POR_SEG := 15.0

var personajes: Dictionary = {}  ## peer_id -> Personaje
var minijuego: Minijuego = null
var _sangre: Node3D = null
var _aviso := ""
var _aviso_temp := ""
var _intro_t := 0.0
var _aviso_temp_t := 0.0
var espectador := false          ## muerto: mira con 4 cámaras (la 4 es el director)
var _toma := 0
var _director = null
var _cartel_camara: Control = null
var _lbl_camara: Label
const NOMBRES_TOMAS := ["Desde arriba", "Puerta", "Barra", "Director (sigue la acción)"]
var _manchas_cam: Control
var _cartel_final: PanelContainer
var _cartel_rol: UiRol            ## impostor: tu papel, en el medio de la pantalla (solo en tu PC)
var _rol_tw: Tween
var lobby: Node3D = null         ## mientras están en el lobby (antes de sentarse)
var boton: Node3D = null         ## botón rojo de turno (sobre la mesa)
var premios: Node = null         ## cerveza y maníes del ganador (scripts/premios.gd)
var chat: Node = null            ## chat de texto (scripts/chat.gd), Y para escribir
var eventos: Node = null         ## eventos random con jackpot (scripts/eventos.gd)
var _sacudon := 0.0              ## sacudón de cámara (te pegó un maní)
var _turno_panel: UiTurno        ## "Te toca 0:45", comanda arriba al medio

var _camara: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _yaw_base := 0.0
var _ojos := Vector3(0, 1.27, 1.5)
var _envio := 0.0

# UI mínima
var _ui: Lienzo
var _ruleta: Control
var _controles: Control   ## arriba a la derecha: micrófono y avisos
var _lbl_controles: Label
var _ico_mic: TextureRect
var _ayuda_inicio := 20.0   ## segundos que se ve "Esc para la pausa y las teclas" al sentarte
var _tabla: PanelContainer
var _filas_tabla: VBoxContainer
var _pausa: UiPausa
var _opciones: PanelContainer


func _ready() -> void:
	Juego.mesa = self
	add_child(Bodegon.new())
	var barman := preload("res://scripts/bartender.gd").new()
	barman.name = "Bartender"
	barman.position = Vector3(-1.4, 0, -Bodegon.LARGO / 2.0 + 1.25 - 0.62)
	add_child(barman)
	boton = BotonTurno.new()
	boton.name = "BotonTurno"
	add_child(boton)
	premios = preload("res://scripts/premios.gd").new()
	premios.name = "Premios"
	premios.mesa = self
	premios.sorpresas = Sorpresas.new()
	premios.sorpresas.name = "Sorpresas"
	premios.sorpresas.mesa = self
	premios.add_child(premios.sorpresas)
	add_child(premios)
	eventos = preload("res://scripts/eventos.gd").new()
	eventos.name = "Eventos"
	eventos.mesa = self
	add_child(eventos)
	chat = preload("res://scripts/chat.gd").new()
	chat.name = "Chat"
	add_child(chat)
	_camara = Camera3D.new()
	_camara.fov = FOV_NORMAL
	_camara.near = 0.03
	add_child(_camara)
	_camara.make_current()
	_armar_ui()
	Red.jugadores_cambiaron.connect(_actualizar_jugadores)
	Juego.puntajes_cambiaron.connect(_actualizar_tabla)
	Juego.minijuego_empezo.connect(func(_c): _actualizar_controles())
	Juego.minijuego_termino.connect(func(_p): _actualizar_controles())
	Juego.fase_cambio.connect(func():
		if Juego.en_lobby:
			terminar_foto())
	Micro.estado_cambio.connect(_actualizar_controles)
	Juego.fase_cambio.connect(_aplicar_fase)
	_actualizar_jugadores()
	_aplicar_fase()


func en_lobby() -> bool:
	return lobby != null and lobby.visible


## Lobby (parados en fila, eligiendo) o mesa (sentados, jugando).
func _aplicar_fase() -> void:
	var mesa_central := find_child("MesaCentral", true, false)
	var metegol := find_child("Metegol", true, false)
	if Juego.en_lobby:
		if lobby == null:
			lobby = LobbyScript.new()
			lobby.name = "Lobby"
			lobby.mesa = self
			add_child(lobby)
		lobby.activar()
		limpiar_sangre()
		premios.limpiar()
		eventos.limpiar()
		Micro.set_preso(false)
		for p in personajes.values():
			p.visible = false
		if mesa_central:
			mesa_central.visible = false
		if metegol:
			metegol.visible = false   # ahí se paran los del lobby
		_ui.visible = false
		_capturar_mouse(false)
		_pausa.visible = false
	else:
		if lobby:
			lobby.desactivar()
		for p in personajes.values():
			p.visible = true
		if mesa_central:
			mesa_central.visible = true
		if metegol:
			metegol.visible = true
		_ui.visible = true
		_camara.make_current()
		_yaw = 0.0
		_pitch = 0.0
		_aplicar_camara()
		_capturar_mouse(true)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Juego.mesa == self:
		Juego.mesa = null


# --- API para minijuegos ---------------------------------------------------

func agregar_minijuego(mj: Minijuego) -> void:
	sacar_minijuego()
	limpiar_sangre()
	premios.limpiar()
	eventos.limpiar()
	minijuego = mj
	mj.mesa = self
	add_child(mj)
	premios.sorpresas.repartir_guardadas()


func sacar_minijuego() -> void:
	_aviso = ""
	for id in _presos_lbl.keys():
		marcar_preso(id, false)
	if minijuego:
		remove_child(minijuego)
		minijuego.queue_free()
		minijuego = null
	for p in personajes.values():
		p.set_cartel("")
		p.set_resaltado(false)
	if boton:
		boton.ir_a(0, Transform3D())
	set_turno_grande("")


## Limpia la sangre y vuelve a armar a los que explotaron (al empezar otra ronda o en el lobby).
func limpiar_sangre() -> void:
	for p in personajes.values():
		p.revivir()
	set_espectador(false)
	Micro.revivir()
	if _sangre:
		for c in _sangre.get_children():
			c.queue_free()


# --- Foto grupal (final de la noche completa) -----------------------------------------

## La cámara va alta en una esquina del salón, lejos: así entran todos y casi no se tapan.
const FOTO_POS := Vector3(3.4, 3.0, 3.1)
const FOTO_MIRA := Vector3(0.0, 0.95, 0.0)
var _foto := false
var _foto_ui: Control = null


## Todos vuelven a la mesa (los que explotaron también), miran a la cámara y sonríe hasta el
## que perdió. Cuenta 3, 2, 1, flash: la foto se guarda en cada PC y queda en pantalla.
func foto_grupal(ranking: Array, segundos: float) -> void:
	limpiar_sangre()
	set_turno_grande("")
	_lampara_visible(false)   # la pantalla de la lámpara taparía el medio de la foto (la luz queda)
	_foto = true
	_capturar_mouse(true)
	_camara.global_transform = Transform3D(Basis(), FOTO_POS).looking_at(FOTO_MIRA, Vector3.UP)
	_camara.fov = 38.0
	var ganador: int = int(ranking[0][0]) if not ranking.is_empty() else 0
	for id in personajes:
		var p = personajes[id]
		p.modo_foto(true)
		p.set_expresion("smile", segundos)
		if id == ganador:
			p.celebrar()
	var corona: Node3D = null
	if personajes.has(ganador):
		corona = _hacer_corona()
		add_child(corona)
		corona.global_position = personajes[ganador].posicion_ojos() + Vector3(0, 0.36, 0)
	_actualizar_controles()
	var titulo := "¡Ganó %s!" % Red.nombre_de(ganador) if ganador != 0 else "Fin de la noche"
	var pie := "La cuenta, por favor  ·  %s  ·  Ganó %s con %d pts" % [Time.get_date_string_from_system(), Red.nombre_de(ganador), int(ranking[0][1]) if ganador != 0 else 0]
	# Capa de la foto: cuenta regresiva, flash y la foto como polaroid
	_foto_ui = Control.new()
	_foto_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_foto_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_foto_ui)
	var cuenta := Tema.titulo("", 72, Tema.DORADO)
	cuenta.add_theme_color_override("font_outline_color", Color("#2a0705"))
	cuenta.add_theme_constant_override("outline_size", 14)
	cuenta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cuenta.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	cuenta.offset_left = -600
	cuenta.offset_right = 600
	cuenta.offset_top = 40
	cuenta.offset_bottom = 260
	_foto_ui.add_child(cuenta)
	cuenta.text = titulo + "\nMiren a la cámara"
	await get_tree().create_timer(2.5).timeout
	for n in [3, 2, 1]:
		if not _foto:
			return
		cuenta.text = titulo + "\n%d" % n
		Sonidos.tocar("tic", -2.0)
		await get_tree().create_timer(0.9).timeout
	if not _foto:
		return
	cuenta.text = ""
	_controles.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_controles.visible = true
	var ruta := _guardar_foto(img)
	Sonidos.tocar("foto", 0.0)
	var flash := ColorRect.new()
	flash.color = Color.WHITE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foto_ui.add_child(flash)
	flash.create_tween().tween_property(flash, "modulate:a", 0.0, 0.6)
	# Polaroid
	var marco := PanelContainer.new()
	marco.add_theme_stylebox_override("panel", Tema.estilo_papelito(22, 20))
	var col := VBoxContainer.new()
	marco.add_child(col)
	var tr := TextureRect.new()
	tr.texture = ImageTexture.create_from_image(img)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var vp := _ui.size
	tr.custom_minimum_size = vp * 0.55
	col.add_child(tr)
	var donde := ""
	if ruta != "":
		donde = "\nGuardada en Imágenes/La cuenta, por favor" if ruta.begins_with(OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)) and OS.get_system_dir(OS.SYSTEM_DIR_PICTURES) != "" else "\nGuardada: " + ruta.get_file()
	var lbl := Tema.mano(pie + donde, 28)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(lbl)
	_foto_ui.add_child(marco)
	marco.reset_size()
	marco.position = (vp - marco.size) / 2.0
	marco.pivot_offset = marco.size / 2.0
	marco.rotation = -0.04
	marco.modulate.a = 0.0
	var tw := marco.create_tween()
	tw.tween_interval(0.5)
	tw.tween_property(marco, "modulate:a", 1.0, 0.4)
	await get_tree().create_timer(maxf(segundos - 7.0, 3.0)).timeout
	if is_instance_valid(corona):
		corona.queue_free()
	terminar_foto()


## Coronita dorada para el que ganó la noche.
func _hacer_corona() -> Node3D:
	var c := Node3D.new()
	var oro := Geo.mat(Color(1.0, 0.74, 0.2), 0.35, 0.1)
	var rubi := Geo.mat(Color(0.7, 0.05, 0.08), 0.2, 0.2)
	Geo.cilindro(c, 0.105, 0.095, 0.05, Vector3.ZERO, oro, Vector3.ZERO, 24)
	for i in 7:
		var d := Vector3(cos(TAU * i / 7.0), 0, sin(TAU * i / 7.0)) * 0.095
		Geo.cilindro(c, 0.002, 0.026, 0.08, d + Vector3(0, 0.06, 0), oro, Vector3.ZERO, 4)
		Geo.esfera(c, 0.011, d + Vector3(0, 0.104, 0), rubi)
	return c


func terminar_foto() -> void:
	if not _foto:
		return
	_foto = false
	if is_instance_valid(_foto_ui):
		_foto_ui.queue_free()
	_foto_ui = null
	for p in personajes.values():
		p.modo_foto(false)
	_lampara_visible(true)
	_camara.fov = FOV_NORMAL
	_aplicar_camara()
	_actualizar_controles()


func _lampara_visible(si: bool) -> void:
	var piv := get_tree().current_scene.find_child("LamparaPivote", true, false) if get_tree().current_scene else null
	if piv:
		for m in piv.find_children("*", "MeshInstance3D", true, false):
			m.visible = si


func _mirar_a_la_camara() -> void:
	for p in personajes.values():
		var d: Vector3 = p.global_transform.basis.inverse() * (FOTO_POS - p.posicion_ojos())
		var yaw := atan2(-d.x, -d.z)
		var pitch := asin(clampf(d.y / maxf(d.length(), 0.001), -1.0, 1.0))
		p.set_mirada(yaw, pitch)


## Guarda la foto en Imágenes/La cuenta, por favor (o en la carpeta del juego si no se puede).
func _guardar_foto(img: Image) -> String:
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if dir == "":
		dir = OS.get_user_data_dir()
	dir = dir.path_join("La cuenta, por favor")
	DirAccess.make_dir_recursive_absolute(dir)
	var nombre := "noche_%s.png" % Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var ruta := dir.path_join(nombre)
	return ruta if img.save_png(ruta) == OK else ""


## Los gestos que se pueden hacer. (La opción de apagar el ñaca ñaca se sacó: pelu, 2026-12-29.)
func gestos_permitidos() -> Array:
	return PersonajeScript.ORDEN_GESTOS.duplicate()


func _configurar_ruleta() -> void:
	if _ruleta == null or _ruleta.visible:
		return
	var claves := gestos_permitidos()
	var nombres: Array = []
	for g in claves:
		nombres.append(PersonajeScript.GESTOS[g]["nombre"])
	_ruleta.configurar(claves, nombres)


## El lienzo de la interfaz de la mesa (para los platos y los párpados de los eventos).
func ui_lienzo() -> Control:
	return _ui


## Susurro: a quién le hablás bajito. Es el vecino de asiento (izquierda o derecha)
## que te queda más para el lado que estás mirando.
func vecino_mirado() -> int:
	var yo = personaje_de(Red.mi_id())
	if yo == null or _camara == null:
		return 0
	var centro := Vector3.ZERO
	var a_yo := atan2(yo.global_position.z - centro.z, yo.global_position.x - centro.x)
	var izq := 0
	var der := 0
	var d_izq := INF
	var d_der := INF
	for id in personajes:
		if id == Red.mi_id() or personajes[id].explotado:
			continue
		var q: Vector3 = personajes[id].global_position
		var d := wrapf(atan2(q.z - centro.z, q.x - centro.x) - a_yo, -PI, PI)
		if d > 0.0 and d < d_der:
			d_der = d
			der = id
		elif d <= 0.0 and -d < d_izq:
			d_izq = -d
			izq = id
	if izq == 0 or der == 0:
		return izq if izq != 0 else der
	var mira := -_camara.global_transform.basis.z
	mira.y = 0.0
	var hacia_izq: Vector3 = personajes[izq].global_position - yo.global_position
	var hacia_der: Vector3 = personajes[der].global_position - yo.global_position
	hacia_izq.y = 0.0
	hacia_der.y = 0.0
	return izq if mira.normalized().dot(hacia_izq.normalized()) >= mira.normalized().dot(hacia_der.normalized()) else der


## "psst…" arriba de la cabeza del que está susurrando (lo ven todos, menos él mismo).
var _susurro_lbl: Dictionary = {}
func actualizar_susurros() -> void:
	for id in _susurro_lbl.keys():
		if not Micro.susurrando.has(id):
			if is_instance_valid(_susurro_lbl[id]):
				_susurro_lbl[id].queue_free()
			_susurro_lbl.erase(id)
	for id in Micro.susurrando:
		if id == Red.mi_id() or _susurro_lbl.has(id) or not personajes.has(id):
			continue
		var l := Label3D.new()
		l.text = "psst…"
		l.font = Tema.MANUSCRITA
		l.font_size = 72
		l.outline_size = 18
		l.pixel_size = 0.0022
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		add_child(l)
		_susurro_lbl[id] = l
	_actualizar_controles()


## Cartelito "PRESO" que titila azul y rojo arriba de la cabeza hasta que pierde el turno.
var _presos_lbl: Dictionary = {}
func marcar_preso(id: int, si: bool) -> void:
	var pj = personajes.get(id)
	if pj:
		pj.poner_esposas(si)
	if id == Red.mi_id():
		Micro.set_preso(si)
	if not si:
		if _presos_lbl.has(id):
			if is_instance_valid(_presos_lbl[id]):
				_presos_lbl[id].queue_free()
			_presos_lbl.erase(id)
		return
	if _presos_lbl.has(id) or not personajes.has(id):
		return
	var l := Label3D.new()
	l.text = "EN CANA"
	l.font_size = 64
	l.pixel_size = 0.0022
	l.outline_size = 14
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	add_child(l)
	_presos_lbl[id] = l


func _mover_presos() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for id in _presos_lbl:
		var l: Label3D = _presos_lbl[id]
		var p = personajes.get(id)
		if p == null or not is_instance_valid(l):
			continue
		l.visible = id != Red.mi_id() or espectador
		l.global_position = p.posicion_ojos() + Vector3(0, 0.74, 0)
		l.modulate = Color(0.35, 0.55, 1.0) if fmod(t, 0.5) < 0.25 else Color(1.0, 0.25, 0.25)


func set_cartel(id: int, texto: String, color: Color = Color(0.12, 0.1, 0.35)) -> void:
	if personajes.has(id):
		personajes[id].set_cartel(texto, color)


func resaltar_turno(id: int) -> void:
	for pid in personajes:
		personajes[pid].set_resaltado(pid == id)
	var usa: bool = minijuego != null and minijuego.usa_boton
	if boton:
		if id != 0 and usa and personajes.has(id):
			boton.ir_a(id, personajes[id].transform_boton())
		else:
			boton.ir_a(0, Transform3D())


## ¿Estoy mirando el botón rojo (y no mi anotador)? Para que la E no se confunda.
func mirando_boton() -> bool:
	if boton == null or not boton.visible or boton.dueno != Red.mi_id() or mouse_libre():
		return false
	var cam := _camara
	var fr := -cam.global_basis.z
	var a_boton := fr.angle_to((boton.global_position + Vector3(0, 0.03, 0) - cam.global_position).normalized())
	var yo = personaje_de(Red.mi_id())
	if yo:
		var a_anot := fr.angle_to((yo.posicion_anotador() - cam.global_position).normalized())
		if a_anot < a_boton:
			return false
	return a_boton < 0.2


## Mientras haya otro papel encima, la comanda del turno no se ve (sigue contando).
var _tapan_turno: Dictionary = {}
func tapar_turno(quien: Object, si: bool) -> void:
	if si:
		_tapan_turno[quien] = true
	else:
		_tapan_turno.erase(quien)
	if _turno_panel:
		_turno_panel.modulate.a = 1.0 if _tapan_turno.is_empty() else 0.0


## Cartel de turno arriba al medio. titulo vacío = se esconde.
func set_turno_grande(titulo: String, sub: String = "", urgente: bool = false) -> void:
	if _turno_panel == null:
		return
	_turno_panel.poner(titulo, sub, urgente)


func celebrar(id: int) -> void:
	if personajes.has(id):
		personajes[id].celebrar()


## Sangre en la pantalla: aparece de golpe y se va rápido.
func salpicar_camara(fuerza: float) -> void:
	if _manchas_cam == null or espectador or Gore.nivel() == 2:
		return
	if Gore.nivel() == 1:
		fuerza *= 0.4
	var tam := _ui.size
	for i in int(3 + fuerza * 5):
		var r := TextureRect.new()
		r.texture = Gore.textura_mancha()
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_SCALE
		var lado := randf_range(0.25, 0.6) * tam.y * (0.7 + fuerza * 0.5)
		r.size = Vector2(lado, lado)
		r.pivot_offset = r.size / 2.0
		r.rotation = randf() * TAU
		r.position = Vector2(randf() * tam.x, randf() * tam.y) - r.size / 2.0
		r.modulate = Color(1, 1, 1, 0.92)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_manchas_cam.add_child(r)
		var tw := r.create_tween()
		tw.tween_interval(randf_range(0.35, 0.7))
		tw.tween_property(r, "modulate:a", 0.0, randf_range(0.6, 1.0))
		tw.parallel().tween_property(r, "position:y", r.position.y + lado * 0.25, 1.0)
		tw.tween_callback(r.queue_free)


## Modo espectador (el jugador local murió): 3 tomas fijas de toda la mesa y una cuarta, el director,
## que va cortando a quien habla, al del turno o a la explosión. Arranca en el director.
func set_espectador(activo: bool) -> void:
	if espectador == activo:
		return
	espectador = activo
	_toma = 3
	if activo:
		_capturar_mouse(true)
		if _director == null:
			_director = preload("res://scripts/director.gd").new(self)
		_director.reiniciar()
		_aplicar_toma(true)
	else:
		_camara.fov = FOV_NORMAL
		_aplicar_camara()
	_actualizar_controles()


const TOMAS := [
	[Vector3(0.0, 2.75, 2.7), Vector3(0, 0.6, -0.15)],    # desde arriba, de frente (sin la lámpara en el medio)
	[Vector3(3.3, 2.85, 2.9), Vector3(0, 0.8, 0)],        # esquina de la puerta
	[Vector3(-3.6, 2.8, -2.4), Vector3(0, 0.8, 0)],       # esquina de la barra
]


func _aplicar_toma(de_golpe: bool) -> void:
	if _toma >= TOMAS.size():
		_director.reiniciar()
		return
	_camara.fov = FOV_NORMAL
	var t: Array = TOMAS[_toma]
	var destino := Transform3D(Basis(), t[0]).looking_at(t[1], Vector3.UP)
	if de_golpe:
		_camara.global_transform = destino
	else:
		var tw := create_tween()
		tw.tween_property(_camara, "global_transform", destino, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _cambiar_toma(i: int) -> void:
	_toma = posmod(i, TOMAS.size() + 1)
	_aplicar_toma(false)
	Sonidos.tocar("click", -6.0)
	_actualizar_controles()


## Cartel grande al final de la partida (quién ganó).
func cartel_final(titulo: String, subtitulo: String, segundos: float) -> void:
	if _cartel_final == null:
		return
	var t: Label = _cartel_final.find_child("Titulo", true, false)
	var st: Label = _cartel_final.find_child("Sub", true, false)
	t.text = titulo
	st.text = subtitulo
	st.visible = subtitulo != ""
	_cartel_final.visible = true
	_cartel_final.modulate.a = 0.0
	var tw := _cartel_final.create_tween()
	tw.tween_property(_cartel_final, "modulate:a", 1.0, 0.4)
	tw.tween_interval(segundos)
	tw.tween_property(_cartel_final, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func(): _cartel_final.visible = false)


## Donde van la sangre y los pedazos de los que explotan. Queda hasta la ronda siguiente.
func contenedor_sangre() -> Node3D:
	if _sangre == null:
		_sangre = Node3D.new()
		_sangre.name = "Sangre"
		add_child(_sangre)
		Gore.colisiones(self)
	return _sangre


func personaje_de(id: int) -> Node3D:
	if en_lobby():
		return lobby.figura_de(id)
	return personajes.get(id)


func camara() -> Camera3D:
	return _camara


func mouse_libre() -> bool:
	return Input.mouse_mode != Input.MOUSE_MODE_CAPTURED


# --- Jugadores -------------------------------------------------------------

func _actualizar_jugadores() -> void:
	var ids := Red.ids_por_asiento()
	for id in personajes.keys():
		if not ids.has(id):
			personajes[id].queue_free()
			personajes.erase(id)
	var n := ids.size()
	for i in n:
		var id: int = ids[i]
		var p = personajes.get(id)
		if p == null:
			p = PersonajeScript.new()
			add_child(p)
			personajes[id] = p
			p.visible = not Juego.en_lobby
		# Sentido horario visto desde arriba = ángulo decreciente.
		var ang := -float(i) * TAU / float(maxi(n, 2))
		p.position = Vector3(sin(ang), 0, cos(ang)) * RADIO_SILLAS
		p.look_at(Vector3(0, 0, 0), Vector3.UP)
		p.configurar(id, Red.nombre_de(id), Red.personaje_de(id), id == Red.mi_id())
		p.set_desconectado(Red.caido(id))
	var yo = personajes.get(Red.mi_id())
	if yo != null:
		_ojos = yo.ojos_sentado()
		_yaw_base = yo.global_rotation.y
	_aplicar_camara()
	_actualizar_tabla()
	_actualizar_controles()


func _aplicar_camara() -> void:
	if espectador or _foto:
		return
	# Lavar los platos: el que lava mira la pila desde arriba.
	var cam_ev = eventos.juntos.camara_evento() if eventos and eventos.juntos else null
	if cam_ev != null:
		_camara.global_transform = _camara.global_transform.interpolate_with(cam_ev, 0.2)
		return
	# Yaw y pitch absolutos, sin roll: el horizonte siempre queda derecho (salvo en pedo).
	var extra := Vector3.ZERO
	var yo = personaje_de(Red.mi_id())
	var t := Time.get_ticks_msec() / 1000.0
	var w: float = yo.nivel_pedo() if yo != null and yo.has_method("nivel_pedo") else 0.0
	if w > 0.0:
		extra += Vector3(0.05 * sin(t * 0.8 + 1.0), 0.07 * sin(t * 1.1), 0.09 * sin(t * 0.7)) * w
	if _sacudon > 0.0:
		var k := _sacudon * _sacudon
		extra += Vector3(sin(t * 61.0) * 0.03, sin(t * 47.0) * 0.04, sin(t * 53.0) * 0.03) * k
	var ojos := _ojos
	var desvio := Transform3D()
	if yo != null and "sueno" in yo:
		# Modorra: la cabeza se va para abajo.
		extra += Vector3(-0.7 * yo.sueno, 0.0, 0.0)
		# Silla coja: la cámara se ladea con el cuerpo (mismo lado, mismo giro).
		if yo.ladeo != 0.0:
			desvio = yo.desvio()
	var vista := Basis.from_euler(Vector3(PITCH_BASE + _pitch, _yaw_base + _yaw, 0.0) + extra)
	# Un tiro, la cabeza que explota o caerse al piso: la cámara va con la cabeza.
	if yo != null and "sueno" in yo and yo.cuerpo_mueve_camara():
		_camara.global_transform = yo.camara_del_cuerpo(vista, Vector2(_yaw, _pitch), ojos)
		return
	_camara.global_transform = desvio * Transform3D(vista, ojos)


## Sacudón corto de cámara (0 a 1).
func sacudir_camara(fuerza: float) -> void:
	_sacudon = maxf(_sacudon, clampf(fuerza, 0.0, 1.0))


const FOV_NORMAL := 72.0
const FOV_ZOOM := 30.0


func _process(delta: float) -> void:
	if not _presos_lbl.is_empty():
		_mover_presos()
	for id in _susurro_lbl:
		var p = personajes.get(id)
		if p and is_instance_valid(_susurro_lbl[id]):
			_susurro_lbl[id].global_position = p.posicion_ojos() + Vector3(0, 0.56, 0)
	if _intro_t > 0.0:
		_intro_t -= delta
		if _intro_t <= 0.0:
			ocultar_rol()
		else:
			set_reloj_rol("Arranca en %d" % ceili(_intro_t))
	if _aviso_temp_t > 0.0:
		_aviso_temp_t -= delta
		if _aviso_temp_t <= 0.0:
			_aviso_temp = ""
			_actualizar_controles()
	if _ayuda_inicio > 0.0:
		_ayuda_inicio -= delta
		if _ayuda_inicio <= 0.0:
			_actualizar_controles()
	# Zoom: mantener clic derecho
	var zoom := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) \
			and not _ruleta.visible
	if espectador:
		if _toma == 3 and _director != null:
			_director.actualizar(delta, _camara)
	elif not _foto:
		_camara.fov = lerpf(_camara.fov, FOV_ZOOM if zoom else FOV_NORMAL, 1.0 - exp(-delta * 12.0))
	if boton and boton.visible:
		var mi_turno: bool = boton.dueno == Red.mi_id() and minijuego != null and minijuego.boton_habilitado()
		boton.mostrar_prompt(mi_turno and mirando_boton())
	var yo = personaje_de(Red.mi_id())
	_sacudon = maxf(_sacudon - delta * 2.2, 0.0)
	# Cada cuadro: la cámara sigue al cuerpo en la silla coja, la modorra, los platos, en pedo...
	# (antes solo con el mouse, y en la silla coja la vista no acompañaba si no lo movías).
	_aplicar_camara()
	if _foto:
		_mirar_a_la_camara()
	elif yo != null:
		yo.set_mirada(_yaw, PITCH_BASE + _pitch)
	if yo != null:
		yo.set_boca(Micro.nivel_boca())
	_envio -= delta
	if _envio <= 0.0 and Red.en_partida():
		_envio = 1.0 / ENVIOS_POR_SEG
		Red.enviar_estado(_yaw, PITCH_BASE + _pitch, Micro.nivel_boca())


## Llega por Red: hacia dónde mira otro jugador y cuánto abre la boca.
func recibir_estado(id: int, yaw: float, pitch: float, boca: float) -> void:
	var p = personaje_de(id)
	if p != null and not _foto:
		p.set_mirada(yaw, pitch)
	# Teléfono descompuesto: la boca que se mueve es la del que tiene tu voz.
	var pb = personaje_de(Micro.redireccion.get(id, id))
	if pb != null:
		pb.set_boca(boca)


## Mirar con el mouse va acá y no en _unhandled_input: con el mouse capturado, cualquier cartel que
## quedara en el medio de la pantalla (el jackpot de los eventos, por ejemplo) se comía el movimiento
## y la cámara se trababa (partida 2026-12-28).
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion) or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if en_lobby() or espectador or _ruleta.visible:
		return
	var sens := SENSIBILIDAD * _camara.fov / FOV_NORMAL   # con zoom el mouse va más lento
	if eventos and eventos.uno:
		eventos.uno.al_mover(event.relative)   # "Modorra": mover el mouse te despierta
	if eventos and eventos.juntos and eventos.juntos.al_mouse_platos(event.relative):
		get_viewport().set_input_as_handled()   # "Lavar los platos": el mouse mueve la esponja
		return
	_yaw = clampf(_yaw - event.relative.x * sens, deg_to_rad(-120), deg_to_rad(120))
	_pitch = clampf(_pitch - event.relative.y * sens, deg_to_rad(-55), deg_to_rad(75))
	_aplicar_camara()
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if en_lobby():
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
			Micro.alternar_mute()
		return
	if espectador:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				_capturar_mouse(true)
			else:
				_cambiar_toma(_toma + 1)
			return
		if event is InputEventKey and event.pressed and not event.echo:
			match event.keycode:
				KEY_1, KEY_KP_1:
					_cambiar_toma(0)
					return
				KEY_2, KEY_KP_2:
					_cambiar_toma(1)
					return
				KEY_3, KEY_KP_3:
					_cambiar_toma(2)
					return
				KEY_4, KEY_KP_4:
					_cambiar_toma(3)
					return
				KEY_SPACE:
					_cambiar_toma(_toma + 1)
					return
		if event is InputEventMouseMotion:
			return
	# Eventos entre todos: G pasa la cuenta, Espacio saca platos (no mientras escribís).
	if event is InputEventKey and event.pressed and not event.echo and eventos and eventos.juntos and eventos.uno \
			and not (minijuego and "_escribiendo" in minijuego and minijuego._escribiendo):
		if event.keycode == KEY_ESCAPE and eventos.juntos.cancelar_pasar():
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_G and eventos.juntos.intentar_pasar():
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_SPACE and (eventos.uno.intentar_soplar()):
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.keycode == KEY_G and not event.pressed and eventos and eventos.juntos \
			and eventos.juntos.soltar_pasar():
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and eventos and eventos.juntos and eventos.juntos.cancelar_pasar():
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.keycode == KEY_T and not event.echo:
		if event.pressed and _puede_gesticular():
			_ruleta.abrir()
		elif not event.pressed and _ruleta.visible:
			var g: String = _ruleta.cerrar()
			if g != "":
				_gesto.rpc(g)
		return
	if event is InputEventMouseMotion and _ruleta.visible:
		_ruleta.mover(event.relative)
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		pass   # la cámara se mueve en _input (abajo)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_capturar_mouse(true)
	elif event.is_action_pressed("ui_cancel"):
		_capturar_mouse(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
	elif event is InputEventKey and not event.echo:
		match event.keycode:
			KEY_TAB:
				_tabla.visible = event.pressed
			KEY_M:
				if event.pressed:
					Micro.alternar_mute()
			KEY_R:
				if event.pressed and Red.soy_host() and minijuego == null:
					_empezar_ronda()
			KEY_F10:
				# Solo desarrollo (como los bots): panel para largar cualquier evento y elegir a quién.
				if event.pressed and Red.soy_host() and Red.bots_permitidos() and minijuego != null:
					_abrir_panel_dev()
			KEY_F9:
				# Para probar: el host larga un evento random ya (Shift+F9 policía, Ctrl+F9 temblor).
				if event.pressed and Red.soy_host() and Red.bots_permitidos() and minijuego != null:
					eventos.forzar("policia" if event.shift_pressed else ("temblor" if event.ctrl_pressed else ""))
			KEY_F8:
				# Para probar: el host se gana la cerveza y los maníes.
				if event.pressed and Red.soy_host() and Red.bots_permitidos() and minijuego != null:
					premios.gano(Red.mi_id())


var _panel_dev: Node = null


func _abrir_panel_dev() -> void:
	if _panel_dev == null:
		_panel_dev = preload("res://scripts/panel_dev.gd").new()
		_panel_dev.mesa = self
		_ui.add_child(_panel_dev)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_panel_dev.abrir()


func _puede_gesticular() -> bool:
	var yo = personaje_de(Red.mi_id())
	if yo == null or yo.explotado or espectador or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	return not (minijuego != null and minijuego.get("_escribiendo") == true)


## Gesto con las manos: lo ven todos.
@rpc("any_peer", "call_local", "reliable")
func _gesto(clave: String) -> void:
	var id := Red.remitente()
	if id == 0:
		id = Red.mi_id()
	if not gestos_permitidos().has(clave):
		return
	var p = personaje_de(id)
	if p != null and not p.explotado:
		p.hacer_gesto(clave)
		if multiplayer.is_server() and eventos and eventos.juntos:
			eventos.juntos.al_gesto(id, clave)   # "El último paga"


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_inside_tree() and not en_lobby():
		_capturar_mouse(false)


func _capturar_mouse(capturar: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capturar else Input.MOUSE_MODE_VISIBLE
	if _pausa:
		if capturar:
			_pausa.visible = false
		elif not _pausa.visible:
			_pausa.abrir()
	if _opciones and capturar:
		_opciones.visible = false


func _empezar_ronda() -> void:
	if Juego.noche_activa:
		return   # en la noche completa el próximo juego arranca solo
	var cfg := ConfigFile.new()
	cfg.load("user://config.cfg")
	Juego.iniciar_minijuego(Juego.ultimo_minijuego, {"minimo": 1, "maximo": int(cfg.get_value("partida", "maximo", 100))})


# --- UI mínima ---------------------------------------------------------------

func _armar_ui() -> void:
	var capa := CanvasLayer.new()
	add_child(capa)
	_ui = Lienzo.new()
	capa.add_child(_ui)

	_ruleta = RuletaGestos.new()
	_ui.add_child(_ruleta)
	_configurar_ruleta()

	_manchas_cam = Control.new()
	_manchas_cam.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_manchas_cam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_manchas_cam)

	# Avisos grandes (quién ganó, cuántas balas hay): una comanda en el medio
	_cartel_final = Tema.comanda()
	_cartel_final.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_cartel_final.offset_top = -120
	_cartel_final.offset_bottom = -120
	_cartel_final.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_cartel_final.grow_vertical = Control.GROW_DIRECTION_BOTH
	_cartel_final.visible = false
	_cartel_final.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Tema.torcer(_cartel_final, -1.0)
	Tema.a_medida(_cartel_final)
	_ui.add_child(_cartel_final)
	var cf := Tema.columna(2)
	cf.custom_minimum_size.x = 700
	_cartel_final.add_child(cf)
	var tit := Tema.titulo("", 58)
	tit.name = "Titulo"
	var sub := Tema.mano("", 34)
	sub.name = "Sub"
	for l in [tit, sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 700
		cf.add_child(l)

	_turno_panel = UiTurno.new()
	_turno_panel.visible = false
	_ui.add_child(_turno_panel)

	# Reglas de cada juego y "tu famoso es..." / "sos el impostor", en el medio de la pantalla
	_cartel_rol = UiRol.new()
	_cartel_rol.visible = false
	_ui.add_child(_cartel_rol)

	# Espectador: qué cámara estás viendo y cómo se cambia (abajo a la izquierda)
	_cartel_camara = Tema.columna(8)
	_cartel_camara.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_cartel_camara.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_cartel_camara.position += Vector2(48, -46)
	_cartel_camara.visible = false
	_ui.add_child(_cartel_camara)
	_lbl_camara = Tema.suelto("", 30)
	_cartel_camara.add_child(_lbl_camara)
	var teclas_cam := Tema.fila(8)
	for k in ["1", "2", "3"]:
		teclas_cam.add_child(Tema.tecla(k))
	teclas_cam.add_child(Tema.ayuda_tecla("4", "Cambiar de cámara", 26))
	_cartel_camara.add_child(teclas_cam)

	# Arriba a la derecha: el micrófono y, si hace falta, algún aviso
	var arriba := Tema.fila(14)
	arriba.alignment = BoxContainer.ALIGNMENT_END
	arriba.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arriba.anchor_left = 1.0
	arriba.anchor_right = 1.0
	arriba.offset_left = -640
	arriba.offset_right = -44
	arriba.offset_top = 32
	arriba.grow_horizontal = Control.GROW_DIRECTION_BEGIN   # un aviso largo no empuja el micrófono afuera
	_ui.add_child(arriba)
	_lbl_controles = Tema.suelto("", 26)
	_lbl_controles.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_controles.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	arriba.add_child(_lbl_controles)
	_ico_mic = Tema.icono("mic", 34)
	_ico_mic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	arriba.add_child(_ico_mic)
	_controles = arriba

	# Puntos (solo mientras mantenés TAB)
	_tabla = Tema.comanda()
	_tabla.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_tabla.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tabla.grow_vertical = Control.GROW_DIRECTION_BOTH
	_tabla.visible = false
	Tema.torcer(_tabla, 0.8)
	Tema.a_medida(_tabla)
	_ui.add_child(_tabla)
	var ct := Tema.columna(6)
	ct.custom_minimum_size.x = 560
	_tabla.add_child(ct)
	ct.add_child(Tema.titulo("Puntos de la noche", 48))
	ct.add_child(HSeparator.new())
	_filas_tabla = Tema.columna(2)
	ct.add_child(_filas_tabla)

	# Pausa (ESC), con los volúmenes de cada uno a la vista
	_pausa = UiPausa.new()
	_pausa.visible = false
	_pausa.seguir.connect(_capturar_mouse.bind(true))
	_pausa.opciones.connect(_abrir_opciones)
	_ui.add_child(_pausa)
	_pausa.visibility_changed.connect(func(): _controles.visible = not _pausa.visible)
	for p in [_pausa, _cartel_rol]:
		p.visibility_changed.connect(func(): tapar_turno(p, p.visible))


func _abrir_opciones() -> void:
	if _opciones == null:
		_opciones = preload("res://scripts/panel_opciones.gd").new()
		_opciones.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_opciones.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_opciones.grow_vertical = Control.GROW_DIRECTION_BOTH
		_opciones.cerrar.connect(func():
			_opciones.visible = false
			if mouse_libre():
				_pausa.abrir())
		_ui.add_child(_opciones)
		_opciones.visibility_changed.connect(func(): tapar_turno(_opciones, _opciones.visible))
		tapar_turno(_opciones, true)
	_opciones.visible = true
	_pausa.visible = false


## Explicación corta antes de cada minijuego (el host espera estos segundos para arrancar).
var _gore_listo := false


func mostrar_intro(ronda: int, nombre: String, reglas: Array, segundos: float, arriba: String = "") -> void:
	_cartel_rol.reglas(arriba if arriba != "" else "Ronda %d" % ronda, nombre, reglas)
	_mostrar_papel()
	if not _gore_listo:
		_gore_listo = true
		Gore.precalentar(self, _camara)
		if eventos:
			eventos.precalentar()
	_intro_t = segundos
	set_reloj_rol("Arranca en %d" % ceili(segundos))


## Tu papel del impostor, en una hoja. Solo lo ve este jugador.
## reloj = texto chico de abajo (cuenta regresiva o cómo volver a verlo).
func mostrar_rol(arriba: String, nombre: String, abajo: String, color: Color, reloj: String = "") -> void:
	if _cartel_rol == null:
		return
	_intro_t = 0.0
	_cartel_rol.papel(arriba, nombre, abajo, color.r > color.g * 2.0)
	set_reloj_rol(reloj)
	_mostrar_papel()


func _mostrar_papel() -> void:
	# Siempre cancela lo que estuviera pasando: si la explicación del minijuego se estaba yendo
	# (se termina justo cuando llega tu papel), antes el fundido de salida seguía y te borraba
	# "SOS EL IMPOSTOR" en 0,3 s.
	if _rol_tw:
		_rol_tw.kill()
	if not _cartel_rol.visible:
		_cartel_rol.visible = true
		_cartel_rol.modulate.a = 0.0
	_rol_tw = _cartel_rol.create_tween()
	_rol_tw.tween_property(_cartel_rol, "modulate:a", 1.0, 0.25)


func set_reloj_rol(texto: String) -> void:
	if _cartel_rol:
		_cartel_rol.reloj(texto)


func ocultar_rol() -> void:
	if _cartel_rol == null or not _cartel_rol.visible:
		return
	if _rol_tw:
		_rol_tw.kill()
	_rol_tw = _cartel_rol.create_tween()
	_rol_tw.tween_property(_cartel_rol, "modulate:a", 0.0, 0.3)
	_rol_tw.tween_callback(func(): _cartel_rol.visible = false)


func rol_visible() -> bool:
	return _cartel_rol != null and _cartel_rol.visible


## Aviso corto (alguien se desconectó o volvió): se ve 6 segundos arriba a la derecha.
func aviso_temporal(texto: String) -> void:
	if Juego.en_lobby:
		return
	_aviso_temp = texto
	_aviso_temp_t = 6.0
	_actualizar_controles()


## Una línea extra arriba a la izquierda (por ejemplo, el reloj de la última chance).
func set_aviso(texto: String) -> void:
	_aviso = texto
	_actualizar_controles()


## Arriba a la derecha solo lo que importa en el momento (nada de IP ni lista de teclas:
## las teclas están en la pausa y cada una aparece cuando sirve, como "E: tomar").
func _actualizar_controles() -> void:
	if _controles == null:
		return
	if _cartel_camara:
		_cartel_camara.visible = espectador
		if espectador:
			var nombre: String = NOMBRES_TOMAS[_toma]
			if _toma == 3 and _director != null:
				nombre = "el director, %s" % _director.descripcion()
			_lbl_camara.text = "Cámara %d: %s" % [_toma + 1, nombre]
	var lineas: Array = []
	if espectador:
		lineas.append("Te escuchan solo los muertos")
	if Red.soy_host() and minijuego == null and not Juego.en_lobby and not Juego.noche_activa and not _foto:
		lineas.append("R para otra ronda")
	var mudo := not Micro.activo or not Micro.abierto
	if not Micro.activo:
		lineas.append("Micrófono apagado")
	elif not Micro.abierto:
		lineas.append("Estás muteado (M)")
	elif Micro.push_to_talk and not Micro.hablando:
		lineas.append("Mantené %s para hablar" % OS.get_keycode_string(Micro.tecla_ptt))
	_ico_mic.texture = preload("res://datos/ui/mic_no.png") if mudo else preload("res://datos/ui/mic.png")
	_ico_mic.modulate = Color(1, 0.55, 0.45) if mudo else (Color(0.7, 1.0, 0.6) if Micro.hablando else Color(1, 1, 1, 0.75))
	var yo_id := Red.mi_id()
	if Micro.susurro_a != 0:
		lineas.append("Le susurrás a %s" % Red.nombre_de(Micro.susurro_a))
	for quien in Micro.susurrando:
		if Micro.susurrando[quien] == yo_id:
			lineas.append("%s te está susurrando" % Red.nombre_de(quien))
	if _aviso != "":
		lineas.append(_aviso)
	if _aviso_temp != "":
		lineas.append(_aviso_temp)
	if _ayuda_inicio > 0.0:
		lineas.append("Esc para la pausa y las teclas")
	_lbl_controles.text = "\n".join(PackedStringArray(lineas))
	if eventos:   # el cartelito del evento va abajo de estas líneas, sin pisarlas
		eventos.correr_indicador(_lbl_controles.position.y + _lbl_controles.get_minimum_size().y)
	if _pausa:
		_pausa.actualizar()


func _actualizar_tabla() -> void:
	if _filas_tabla == null:
		return
	var ids := Red.ids_por_asiento()
	ids.sort_custom(func(a, b): return Juego.puntajes.get(a, 0) > Juego.puntajes.get(b, 0))
	for f in _filas_tabla.get_children():
		_filas_tabla.remove_child(f)
		f.queue_free()
	for id in ids:
		var fila := Tema.fila(14)
		fila.add_child(Tema.cara(Red.personaje_de(id), 52))
		var nom := Tema.mano(Red.nombre_de(id), 32, Tema.ROJO if id == Red.mi_id() else Tema.BIROME)
		nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(nom)
		fila.add_child(Tema.negrita(str(Juego.puntajes.get(id, 0)), 36))
		_filas_tabla.add_child(fila)
	_filas_tabla.add_child(Tema.label("Ronda %d" % Juego.ronda, 24))
