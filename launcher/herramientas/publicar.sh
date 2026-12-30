#!/bin/bash
# Publica una versión del juego para los amigos. SOLO cuando pelu dice que se publique.
#
#   launcher/herramientas/publicar.sh <rama, tag o commit>           exporta, arma y sube
#   launcher/herramientas/publicar.sh <rama, tag o commit> --probar  todo menos subir
#   launcher/herramientas/publicar.sh --solo-launcher [--probar]     mismo juego, launcher nuevo
#
# El número sale de Red.VERSION (0.10.41 = alfa 0.1.41). Exporta desde un commit limpio, así no se
# cuela nada a medio hacer. Los amigos la ven recién cuando pelu aprieta el botón en GitHub.
set -euo pipefail
aqui=$(cd "$(dirname "$0")/.." && pwd); repo=$(git -C "$aqui" rev-parse --show-toplevel)
ref=${1:?falta la rama o el commit}; subir=1; [ "${2:-}" = --probar ] && subir=
destino=$(sed -E 's#https://github.com/([^/]+/[^/]+)/releases/#\1#' "$aqui/servidor.txt")
credenciales=${CREDENCIALES:-/mnt/project-files/epic/eos_credenciales.cfg}
cache=${CACHE:-$HOME/.cache/publicar-juego}; mkdir -p "$cache"
godot_v=4.8-stable; eosg_v=3.1.0
eosg_zip=epic-online-services-godot-all-705827e9978e97994f90c3cf7cd3923047fa6a50.zip
paso() { echo; echo "== $*"; }
falla() { echo "ERROR: $*" >&2; exit 1; }
bajar() { [ -s "$2" ] || { curl -fL --retry 4 -sS -o "$2.tmp" "$1" && mv "$2.tmp" "$2"; }; }

if [ "$ref" != --solo-launcher ]; then
commit=$(git -C "$repo" rev-parse --verify "$ref^{commit}")
[ -s "$credenciales" ] || falla "no están las credenciales de Epic en $credenciales"
v=$(git -C "$repo" show "$commit:scripts/red.gd" | sed -nE 's/^const VERSION := "0\.10\.([0-9]+)".*/0.1.\1/p')
[ -n "$v" ] || falla "no pude leer Red.VERSION"
# Los bots y el panel F10 solo existen en el editor. Si alguien cambia eso, acá se frena.
git -C "$repo" show "$commit:scripts/red.gd" | grep -A1 'func bots_permitidos' | grep -q 'return OS.has_feature("editor")' || falla "bots_permitidos() ya no depende solo del editor"
if git -C "$repo" cat-file -e "$commit:scripts/panel_dev.gd" 2>/dev/null; then
	git -C "$repo" grep -hE 'panel_dev|PanelDev' "$commit" -- '*.gd' >/dev/null && git -C "$repo" grep -q 'bots_permitidos' "$commit" -- scripts/panel_dev.gd || falla "revisá que el panel F10 siga siendo solo del editor"
fi
fi
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
[ "$ref" = --solo-launcher ] || paso "Alfa $v ($(git -C "$repo" log -1 --format='%h %s' "$commit"))"

paso "Lo que ya está publicado"
previo=()
if codigo=$(curl -sSL --retry 3 -o "$tmp/previo.json" -w '%{http_code}' "$(cat "$aqui/servidor.txt")latest/download/ultima.json") && [ "$codigo" = 200 ]; then
	previo=(-previo "$tmp/previo.json"); echo "hay una versión anterior"
elif [ "$codigo" = 404 ]; then
	[ "$(gh api -X GET "repos/$destino/releases" -f per_page=1 -q length)" = 0 ] || falla "hay versiones pero no encuentro ultima.json"
	echo "nada: es la primera"
else falla "GitHub contestó $codigo"; fi

if [ "$ref" = --solo-launcher ]; then
	[ ${#previo[@]} -gt 0 ] || falla "todavía no hay ningún juego publicado"
	v=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$tmp/previo.json")
	# En GitHub cada publicación lleva un número propio: la alfa 0.1.47 con el launcher 2 es v0.1.4702
	etiqueta=$v$(printf %02d "$(cat "$aqui/VERSION")")
	juego=(-solo-launcher "v$etiqueta")
	paso "Launcher $(cat "$aqui/VERSION") con la misma alfa $v"
else
etiqueta=$v; juego=(-juego "$tmp/juego" -version "$v")
paso "Godot $godot_v"
base=https://github.com/godotengine/godot/releases/download/$godot_v
bajar "$base/Godot_v${godot_v}_linux.x86_64.zip" "$cache/godot.zip" & a=$!
bajar "$base/Godot_v${godot_v}_export_templates.tpz" "$cache/plantillas.tpz" & b=$!
bajar "https://github.com/3ddelano/epic-online-services-godot/releases/download/$eosg_v/$eosg_zip" "$cache/eosg.zip" & c=$!
wait $a; wait $b; wait $c
[ -x "$cache/godot/godot" ] || { mkdir -p "$cache/godot"; unzip -qo "$cache/godot.zip" -d "$cache/godot"; mv "$cache"/godot/Godot_v* "$cache/godot/godot"; }
plantillas=${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/4.8.stable
[ -s "$plantillas/windows_release_x86_64.exe" ] || { mkdir -p "$plantillas"; unzip -qoj "$cache/plantillas.tpz" 'templates/windows_*x86_64*' templates/version.txt -d "$plantillas"; }

paso "Exportar"
mkdir "$tmp/p" "$tmp/juego" "$tmp/eosg"
git -C "$repo" archive "$commit" | tar -x -C "$tmp/p"
cp "$credenciales" "$tmp/p/eos_credenciales.cfg"
# El editor de Linux necesita las bibliotecas de Linux del complemento de Epic (no van en el .exe)
unzip -qo "$cache/eosg.zip" '*/bin/linux/*' -d "$tmp/eosg"
cp -r "$(find "$tmp/eosg" -type d -path '*epic-online-services-godot/bin/linux' | head -1)" "$tmp/p/addons/epic-online-services-godot/bin/"
g() { timeout 1500 "$cache/godot/godot" --headless --path "$tmp/p" "$@" >"$tmp/godot.log" 2>&1 || { tail -30 "$tmp/godot.log"; falla "Godot falló"; }; }
g --import
g --export-release Windows "$tmp/juego/LaCuentaPorFavor.exe"
rm -f "$tmp/juego/"*.console.exe
for f in LaCuentaPorFavor.exe EOSSDK-Win64-Shipping.dll libeosg.windows.template_release.x86_64.dll; do [ -s "$tmp/juego/$f" ] || { tail -30 "$tmp/godot.log"; falla "no salió $f"; }; done
[ -z "$(find "$tmp/juego" -name '*debug*')" ] || falla "salió una exportación de prueba"
[ "$(stat -c %s "$tmp/juego/LaCuentaPorFavor.exe")" -gt 200000000 ] || falla "el .exe salió demasiado chico: falta el juego adentro"
# El ícono del acceso directo y de la ventana del launcher viaja con el juego (ver cmd/launcher/icono.go)
git -C "$repo" show "$commit:icon.ico" >"$tmp/icon.ico"
cp "$tmp/icon.ico" "$tmp/juego/icono-$(sha256sum "$tmp/icon.ico" | cut -c1-8).ico"
ls -l "$tmp/juego"
fi

paso "Launcher y paquetes"
"$aqui/herramientas/compilar.sh" "$tmp/launcher.exe"
(cd "$aqui" && go run ./cmd/publicar "${juego[@]}" -launcher "$tmp/launcher.exe" -version-launcher "$(cat VERSION)" "${previo[@]}" -salida "$tmp/salida")
sale=$tmp/salida/v$etiqueta
cp "$tmp/launcher.exe" "$sale/LaCuentaPorFavor-Launcher.exe"
if [ -z "$subir" ]; then
	[ -z "${GUARDAR:-}" ] || { mkdir -p "$GUARDAR"; [ ! -d "$tmp/juego" ] || cp -r "$tmp/juego" "$GUARDAR/"; cp -r "$sale" "$GUARDAR/"; }
	paso "Prueba terminada: no se subió nada"; exit 0
fi

paso "Subir a $destino, rama subida"
# Un hilo no puede crear versiones en GitHub: deja todo listo en la rama "subida" y pelu aprieta el
# botón "Publicar versión" de Actions, que la arma y borra la rama. En pedazos: GitHub rechaza
# archivos de más de 100 MB.
s=$tmp/subida; mkdir "$s"
echo "$etiqueta" >"$s/VERSION"
split -b 45M -d -a 3 "$sale/datos.bin" "$s/datos.bin."
cp "$sale/ultima.json" "$sale/LaCuentaPorFavor-Launcher.exe" "$s/"
(cd "$sale" && sha256sum datos.bin ultima.json LaCuentaPorFavor-Launcher.exe) >"$s/SUMAS"
git init -q -b subida "$s"
git -C "$s" config user.name Claude; git -C "$s" config user.email noreply@anthropic.com
git -C "$s" remote add origin "https://github.com/$destino"
primero=--force # pisa una subida anterior que no se haya publicado
for f in "$s"/datos.bin.* resto; do
	if [ "$f" = resto ]; then git -C "$s" add -A; else git -C "$s" add "$(basename "$f")"; fi
	git -C "$s" commit -qm "Alfa $etiqueta: $(basename "$f")"
	for i in 1 2 3 4; do git -C "$s" push -q $primero origin subida && break; [ $i = 4 ] && falla "no se pudo subir $f"; sleep $((2 ** i)); done
	primero=; echo "subido $(basename "$f")"
done
echo
echo "Falta que pelu apriete Run workflow en https://github.com/$destino/actions/workflows/publicar.yml"
echo "Después: launcher/herramientas/comprobar.sh $v"
