#!/bin/bash
# Compila el filtro de ruido para Windows y Linux. Solo hace falta si se cambia filtro.c.
# Necesita gcc, gcc-mingw-w64-x86-64-win32 y Godot 4.8 (GODOT=ruta).
set -euo pipefail
aqui=$(cd "$(dirname "$0")" && pwd); bin=$aqui/../bin; t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
base=http://archive.ubuntu.com/ubuntu/pool/universe/r/rnnoise
curl -fsS -o "$t/r.tar.xz" "$base/rnnoise_0.2+ds.orig.tar.xz"
echo "db2718ee4a0b294bfbbe198fe94aabfdc8cd0d77cb9cd95d76c7a818ad805f0b  $t/r.tar.xz" | sha256sum -c -
tar xf "$t/r.tar.xz" -C "$t"; r=$t/rnnoise-0.2
(mkdir "$t/g"; cd "$t/g"; HOME=$t "${GODOT:?poné la ruta de Godot 4.8 en GODOT}" --headless --dump-gdextension-interface >/dev/null 2>&1) || true
[ -s "$t/g/gdextension_interface.h" ]
# Arreglo de upstream (372f7b4): estos dos include apuntan a archivos de otra biblioteca
sed -i 's/#include "opus_defines.h"/#include "common.h"/; s/defined(OPUS_X86_MAY_HAVE_SSE2)/defined(__SSE2__)/' "$r/src/x86/x86cpu.h"
# El modelo chico: suena casi igual que el grande y pesa menos. SSE4.2 es lo mismo que ya pide Godot
# (nada de AVX: el gcc de Windows lo alinea mal y se cuelga).
modelo=${MODELO:-rnnoise_data_little}
fuentes=("$aqui/filtro.c"); for f in denoise rnn pitch kiss_fft celt_lpc nnet nnet_default parse_lpcnet_weights rnnoise_tables "$modelo"; do fuentes+=("$r/src/$f.c"); done
op=(-O3 -msse4.2 -DNDEBUG -DRNNOISE_BUILD -w -shared -fvisibility=hidden -ffunction-sections -Wl,--gc-sections -s -I"$t/g" -I"$r/include" -I"$r/src")
mkdir -p "$bin"
x86_64-w64-mingw32-gcc "${op[@]}" "${fuentes[@]}" -o "$bin/filtro_ruido.windows.x86_64.dll" -static-libgcc -lm & a=$!
gcc "${op[@]}" -fPIC "${fuentes[@]}" -o "$bin/filtro_ruido.linux.x86_64.so" -lm & b=$!
wait $a; wait $b
ls -l "$bin"
