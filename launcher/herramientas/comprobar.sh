#!/bin/bash
# Después de publicar: baja e instala la versión como lo haría un amigo. Uso: comprobar.sh 0.1.41
set -euo pipefail
cd "$(dirname "$0")/.."
go run ./cmd/comprobar "$(cat servidor.txt)" "$1"
curl -fsSIL "$(cat servidor.txt)latest/download/LaCuentaPorFavor-Launcher.exe" | grep -i '^content-length' | tail -1
