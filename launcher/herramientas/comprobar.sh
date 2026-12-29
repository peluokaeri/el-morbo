#!/bin/bash
# Después de publicar: baja e instala la versión como lo haría un amigo. Uso: comprobar.sh 0.1.41
set -euo pipefail
cd "$(dirname "$0")/.."
go run ./cmd/comprobar "$(cat servidor.txt)" "$1"
curl -fsSL -o /dev/null -w "link de los amigos: %{http_code}, %{size_download} bytes\n" "$(cat servidor.txt)latest/download/LaCuentaPorFavor-Launcher.exe"
