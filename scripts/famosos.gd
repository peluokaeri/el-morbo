class_name Famosos
## Lista de personajes de res://datos/famosos.txt y comparación tolerante (sin tildes, mayúsculas ni espacios).

const ARCHIVO := "res://datos/famosos.txt"


## [{"nombre": String, "formas": [String normalizadas], "categoria": String}]
## sin: categorías que no se usan (las apagó el host). Si quedan vacías, se usan todas.
static func cargar(sin: Array = []) -> Array:
	var lista: Array = []
	var f := FileAccess.open(ARCHIVO, FileAccess.READ)
	if f == null:
		return [{"nombre": "Messi", "formas": ["messi"], "categoria": ""}, {"nombre": "Maradona", "formas": ["maradona"], "categoria": ""}, {"nombre": "Duki", "formas": ["duki"], "categoria": ""}]
	var categoria := ""
	while not f.eof_reached():
		var linea := f.get_line().strip_edges()
		if linea.begins_with("# ---"):
			categoria = linea.trim_prefix("# ---").strip_edges()
			continue
		if linea == "" or linea.begins_with("#") or sin.has(categoria):
			continue
		var partes := linea.split("|")
		var nombre := partes[0].strip_edges()
		var formas: Array = [normalizar(nombre)]
		if partes.size() > 1:
			for a in partes[1].split(","):
				var n := normalizar(a)
				if n != "" and not formas.has(n):
					formas.append(n)
		lista.append({"nombre": nombre, "formas": formas, "categoria": categoria})
	if lista.is_empty() and not sin.is_empty():
		return cargar()
	return lista


## Las categorías de la lista (los títulos "# --- ..." de famosos.txt), en orden.
static func categorias() -> Array:
	var r: Array = []
	var f := FileAccess.open(ARCHIVO, FileAccess.READ)
	if f == null:
		return r
	while not f.eof_reached():
		var linea := f.get_line().strip_edges()
		if linea.begins_with("# ---"):
			r.append(linea.trim_prefix("# ---").strip_edges())
	return r


## Las que el host apagó para el Impostor (se guardan en su config).
static func apagadas() -> Array:
	var cfg := ConfigFile.new()
	cfg.load("user://config.cfg")
	return cfg.get_value("partida", "categorias_apagadas", [])


static func normalizar(texto: String) -> String:
	var t := texto.to_lower()
	const DE := "áàäâãéèëêíìïîóòöôõúùüûñç"
	const A := "aaaaaeeeeiiiiooooouuuunc"
	var r := ""
	for c in t:
		var i := DE.find(c)
		if i >= 0:
			c = A[i]
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			r += c
	return r


## ¿Lo que escribió alcanza? Igual a alguna forma, o casi igual (un error de tipeo).
static func coincide(intento: String, entrada: Dictionary) -> bool:
	var n := normalizar(intento)
	if n.length() < 2:
		return false
	for forma in entrada["formas"]:
		if n == forma:
			return true
		if forma.length() >= 5 and n.similarity(forma) >= 0.8:
			return true
	return false


static func buscar(nombre: String, lista: Array) -> Dictionary:
	for e in lista:
		if e["nombre"] == nombre:
			return e
	return {"nombre": nombre, "formas": [normalizar(nombre)]}
