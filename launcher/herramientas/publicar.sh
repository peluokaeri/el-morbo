#!/bin/bash
# Publica una versión del juego para los amigos. SOLO cuando pelu dice que se publique.
#
#   launcher/herramientas/publicar.sh <rama, tag o commit>           exporta, arma, sube y comprueba
#   launcher/herramientas/publicar.sh <rama, tag o commit> --probar  todo menos subir
#
# El número sale de Red.VERSION (0.10.41 = alfa 0.1.41). Exporta desde un commit limpio, así no se
# cuela nada a medio hacer. La versión queda visible recién cuando subió entera.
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

commit=$(git -C "$repo" rev-parse --verify "$ref^{commit}")
[ -s "$credenciales" ] || falla "no están las credenciales de Epic en $credenciales"
v=$(git -C "$repo" show "$commit:scripts/red.gd" | sed -nE 's/^const VERSION := "0\.10\.([0-9]+)".*/0.1.\1/p')
[ -n "$v" ] || falla "no pude leer Red.VERSION"
# Los bots y el panel F10 solo existen en el editor. Si alguien cambia eso, acá se frena.
git -C "$repo" show "$commit:scripts/red.gd" | grep -A1 'func bots_permitidos' | grep -q 'return OS.has_feature("editor")' || falla "bots_permitidos() ya no depende solo del editor"
if git -C "$repo" cat-file -e "$commit:scripts/panel_dev.gd" 2>/dev/null; then
	git -C "$repo" grep -hE 'panel_dev|PanelDev' "$commit" -- '*.gd' >/dev/null && git -C "$repo" grep -q 'bots_permitidos' "$commit" -- scripts/panel_dev.gd || falla "revisá que el panel F10 siga siendo solo del editor"
fi
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
paso "Alfa $v ($(git -C "$repo" log -1 --format='%h %s' "$commit"))"

paso "Lo que ya está publicado"
previo=()
if codigo=$(curl -sSL --retry 3 -o "$tmp/previo.json" -w '%{http_code}' "$(cat "$aqui/servidor.txt")latest/download/ultima.json") && [ "$codigo" = 200 ]; then
	previo=(-previo "$tmp/previo.json"); echo "hay una versión anterior"
elif [ "$codigo" = 404 ]; then
	[ "$(gh api "repos/$destino/releases?per_page=1" -q length)" = 0 ] || falla "hay versiones pero no encuentro ultima.json"
	echo "nada: es la primera"
else falla "GitHub contestó $codigo"; fi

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
ls -l "$tmp/juego"

paso "Launcher y paquetes"
"$aqui/herramientas/compilar.sh" "$tmp/launcher.exe"
(cd "$aqui" && go run ./cmd/publicar -juego "$tmp/juego" -version "$v" -launcher "$tmp/launcher.exe" -version-launcher "$(cat VERSION)" "${previo[@]}" -salida "$tmp/salida")
sale=$tmp/salida/v$v
cp "$tmp/launcher.exe" "$sale/LaCuentaPorFavor-Launcher.exe"
if [ -z "$subir" ]; then
	[ -z "${GUARDAR:-}" ] || { mkdir -p "$GUARDAR"; cp -r "$tmp/juego" "$sale" "$GUARDAR/"; }
	paso "Prueba terminada: no se subió nada"; exit 0
fi

paso "Subir a $destino"
# Borrador primero: nadie lo ve hasta que está todo
id=$(gh api -X POST "repos/$destino/releases" -f tag_name="v$v" -f name="Alfa $v" -F draft=true \
	-f body='Bajá **LaCuentaPorFavor-Launcher.exe** y abrilo: instala el juego y lo mantiene al día. Los otros archivos los usa el launcher.' -q .id)
limpiar() { gh api -X DELETE "repos/$destino/releases/$id" >/dev/null 2>&1 || true; rm -rf "$tmp"; }
trap limpiar EXIT
token=$(gh auth token 2>/dev/null || true)
for f in datos.bin LaCuentaPorFavor-Launcher.exe ultima.json; do
	for i in 1 2 3; do
		tam=$(gh api "repos/$destino/releases/$id/assets" -q ".[]|select(.name==\"$f\" and .state==\"uploaded\")|.size")
		[ "$tam" = "$(stat -c %s "$sale/$f")" ] && break
		viejo=$(gh api "repos/$destino/releases/$id/assets" -q ".[]|select(.name==\"$f\")|.id")
		[ -z "$viejo" ] || gh api -X DELETE "repos/$destino/releases/assets/$viejo"
		echo "subiendo $f"
		curl -fsS -X POST -H "Authorization: Bearer $token" -H 'Content-Type: application/octet-stream' -T "$sale/$f" \
			"https://uploads.github.com/repos/$destino/releases/$id/assets?name=$f" -o /dev/null || echo "se cortó, pruebo de nuevo"
	done
	tam=$(gh api "repos/$destino/releases/$id/assets" -q ".[]|select(.name==\"$f\" and .state==\"uploaded\")|.size")
	[ "$tam" = "$(stat -c %s "$sale/$f")" ] || falla "no se pudo subir $f"
done
gh api -X PATCH "repos/$destino/releases/$id" -F draft=false -f make_latest=true -q .html_url
trap 'rm -rf "$tmp"' EXIT

paso "Comprobar como si fuera un amigo"
(cd "$aqui" && go run ./cmd/comprobar "$(cat servidor.txt)" "$v" "$tmp/juego")
echo; echo "Publicada la alfa $v: $(cat "$aqui/servidor.txt")latest/download/LaCuentaPorFavor-Launcher.exe"
