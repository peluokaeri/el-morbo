class_name Famosos
## Lista de personajes de res://datos/famosos.txt y comparación tolerante (sin tildes, mayúsculas ni espacios).

const ARCHIVO := "res://datos/famosos.txt"


## [{"nombre": String, "formas": [String normalizadas]}]
static func cargar() -> Array:
	var lista: Array = []
	var f := FileAccess.open(ARCHIVO, FileAccess.READ)
	if f == null:
		return [{"nombre": "Messi", "formas": ["messi"]}, {"nombre": "Maradona", "formas": ["maradona"]}, {"nombre": "Duki", "formas": ["duki"]}]
	while not f.eof_reached():
		var linea := f.get_line().strip_edges()
		if linea == "" or linea.begins_with("#"):
			continue
		var partes := linea.split("|")
		var nombre := partes[0].strip_edges()
		var formas: Array = [normalizar(nombre)]
		if partes.size() > 1:
			for a in partes[1].split(","):
				var n := normalizar(a)
				if n != "" and not formas.has(n):
					formas.append(n)
		lista.append({"nombre": nombre, "formas": formas})
	return lista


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
