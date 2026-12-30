#!/bin/bash
# Compila el launcher para Windows, con su tabla de símbolos: sacarla (-s) lo achica pero lo vuelve
# más sospechoso para el antivirus. Uso: compilar.sh salida.exe [servidor] [version]
set -euo pipefail
cd "$(dirname "$0")/.."
salida=$(realpath -m "$1"); servidor=${2:-$(cat servidor.txt)}; version=${3:-$(cat VERSION)}
# Ícono, datos del programa y manifiesto (sin pedir administrador, nítido en pantallas con zoom)
go run github.com/tc-hib/go-winres@v0.3.3 simply --arch amd64 --out cmd/launcher/rsrc \
	--icon ui/arte/icono.png --manifest gui \
	--product-name "La cuenta, por favor" --file-description "La cuenta, por favor - launcher" \
	--copyright "pelu - https://github.com/peluokaeri/la-cuenta-por-favor" --original-filename Launcher.exe --file-version "1.0.$version.0" --product-version "1.0.$version.0"
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -buildvcs=false \
	-ldflags "-w -H windowsgui -X main.version=$version -X main.servidor=$servidor" -o "$salida" ./cmd/launcher
rm -f cmd/launcher/rsrc_*.syso
ls -l "$salida"
