#!/usr/bin/env python3
"""Pasa la grabación de la voz de la rata a las frases del juego.

Necesita ffmpeg (con rubberband), numpy, scipy, soundfile y, para transcribir, sherpa-onnx.

  procesar.py cortar grabacion.m4a TRABAJO [--modelo CARPETA_WHISPER]
      Limpia el ruido, corta en cada silencio y deja TRABAJO/toma_NN.wav + tomas.txt (con lo que dice cada una).
  procesar.py sueltos archivos.json TRABAJO
      Para audios ya separados, uno por frase: {"mesa_1": {"archivo": "x.wav", "texto": "..."}, ...}.
      Saca el silencio de las puntas y limpia; deja TRABAJO/toma_NN.wav y TRABAJO/elegidas.json para "armar".
  procesar.py armar TRABAJO elegidas.json SALIDA [--afinacion ardilla]
      elegidas.json: {"ofrece_1": {"toma": 3, "texto": "..."}, ...}. La parte antes del último _ es el momento
      (ver scripts/voz_rata.gd). Escribe SALIDA/*.ogg y SALIDA/frases.json.
"""
import argparse, glob, json, os, subprocess
import numpy as np, soundfile as sf
from scipy.signal import butter, sosfilt, resample_poly

SR = 44100
# (semitonos que sube la voz, cuánto se achica la "garganta", velocidad)
# "ardilla" sube el tono lo mismo que el evento "Alvin y las ardillas" (x1,75), pero achica menos la
# garganta: con las dos cosas al mismo nivel no se entendía lo que dice.
AFINACIONES = {"ardilla": (9.7, 1.5, 1.0), "ardilla_mas": (12.0, 1.5, 1.0), "ardilla_menos": (7.0, 1.5, 1.05)}
NIVEL_DB = -17.0   # volumen parejo (RMS de lo hablado)
MAS_BAJO = {"yendo": -2.0}   # las que rezonga caminando a la puerta


def ff(*a):
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *map(str, a)], check=True)


def niveles(x, paso):
    n = max(len(x) // paso, 1)
    x = np.pad(x, (0, max(0, n * paso - len(x))))[: n * paso].reshape(n, paso)
    return 20 * np.log10(np.sqrt((x ** 2).mean(1)) + 1e-7)


def cortar(o):
    os.makedirs(o.trabajo, exist_ok=True)
    limpio = os.path.join(o.trabajo, "limpio.wav")
    ff("-i", o.grabacion, "-ac", 1, "-ar", SR, "-af", "highpass=f=90,afftdn=nr=14:nt=w:tn=1", "-c:a", "pcm_s16le", limpio)
    x, _ = sf.read(limpio)
    paso = SR // 100
    db = niveles(x, paso)
    piso, techo = np.percentile(db, 10), np.percentile(db, 97)
    umbral = max(piso + 0.3 * (techo - piso), techo - 38)
    tramos, ini, ult = [], None, 0
    for i, v in enumerate(db):
        if v > umbral:
            ini = i if ini is None else ini
            ult = i
        elif ini is not None and i - ult > o.silencio * 100:
            tramos.append((ini, ult)); ini = None
    if ini is not None:
        tramos.append((ini, ult))
    tramos = [(a, b) for a, b in tramos if b - a >= 25]
    rec = None
    if o.modelo:
        import sherpa_onnx
        g = lambda p: glob.glob(os.path.join(o.modelo, p))[0]
        rec = sherpa_onnx.OfflineRecognizer.from_whisper(encoder=g("*encoder.int8.onnx"), decoder=g("*decoder.int8.onnx"),
                                                         tokens=g("*tokens.txt"), language="es", task="transcribe", num_threads=4)
    with open(os.path.join(o.trabajo, "tomas.txt"), "w") as f:
        for n, (a, b) in enumerate(tramos, 1):
            s = x[max(a - 6, 0) * paso: (b + 14) * paso]
            sf.write(os.path.join(o.trabajo, f"toma_{n:02d}.wav"), s, SR)
            texto = transcribir(rec, s) if rec else ""
            pico = np.abs(s).max()
            linea = f"{n:02d}  {a/100:7.2f}s  {(b-a)/100:5.2f}s  RMS {np.percentile(niveles(s, paso), 75):6.1f}  pico {pico:.2f}{' SATURA' if pico > 0.985 else ''}  {texto}"
            print(linea); f.write(linea + "\n")


def sueltos(o):
    os.makedirs(o.trabajo, exist_ok=True)
    lista = {}
    for n, (clave, d) in enumerate(json.load(open(o.lista)).items(), 1):
        tmp = os.path.join(o.trabajo, "_limpio.wav")
        ff("-i", d["archivo"], "-ac", 1, "-ar", SR, "-af", "highpass=f=80,afftdn=nr=10:nf=-50", "-c:a", "pcm_f32le", tmp)
        x, _ = sf.read(tmp)
        paso = SR // 100
        db = niveles(x, paso)
        voz = np.where(db > db.max() - 38)[0]
        a, b = max(voz[0] - 4, 0) * paso, min((voz[-1] + 12) * paso, len(x))
        # Si el archivo termina justo después de la última palabra, se le agrega aire para que no corte seco.
        s = np.concatenate([x[a:b], np.zeros(int(0.08 * SR))])
        sf.write(os.path.join(o.trabajo, f"toma_{n:02d}.wav"), s, SR)
        lista[clave] = {"toma": n, "texto": d["texto"]}
        print(f"{clave:12s} de {len(x)/SR:6.2f}s a {len(s)/SR:5.2f}s  (silencio al principio: {a/SR:.2f}s)")
    json.dump(lista, open(os.path.join(o.trabajo, "elegidas.json"), "w"), ensure_ascii=False, indent=1)


def transcribir(rec, s):
    st = rec.create_stream()
    st.accept_waveform(16000, resample_poly(s, 160, 441).astype(np.float32))
    rec.decode_stream(st)
    return st.result.text.strip()


def afinar(entrada, salida, semis, garganta, vel):
    """Achicar la garganta = pasar la cinta más rápido (suben tono y timbre); rubberband devuelve la duración
    y sube lo que falta del tono sin tocar el timbre."""
    tono = 2 ** (semis / 12) / garganta
    ff("-i", entrada, "-af", f"asetrate={int(SR * garganta)},aresample={SR},"
       f"rubberband=tempo={vel / garganta:.5f}:pitch={tono:.5f}:formant=preserved:pitchq=quality:transients=mixed,"
       "highpass=f=160,equalizer=f=3000:t=q:w=1:g=2.5,deesser=i=0.3", "-ar", SR, "-ac", 1, "-c:a", "pcm_f32le", salida)


def emparejar(s, extra=0.0):
    paso = SR // 100
    db = niveles(s, paso)
    voz = db > db.max() - 25
    s = s * 10 ** ((NIVEL_DB + extra - 10 * np.log10((10 ** (db[voz] / 10)).mean())) / 20)
    s = np.where(np.abs(s) > 0.6, np.sign(s) * (0.6 + 0.35 * np.tanh((np.abs(s) - 0.6) / 0.35)), s)   # techo suave
    db = niveles(s, paso)
    ok = np.where(db > db.max() - 32)[0]
    s = s[max(ok[0] - 2, 0) * paso: (ok[-1] + 8) * paso].copy()
    k = min(paso * 5, len(s))
    s[:paso] *= np.linspace(0, 1, paso); s[-k:] *= np.linspace(1, 0, k)
    return s


def boca(s):
    """Cuánto se abre la boca, 30 veces por segundo: sigue el volumen de las vocales."""
    v = sosfilt(butter(2, [250, 3500], "band", fs=SR, output="sos"), s)
    db = niveles(v, SR // 30)
    return [round(float(x), 2) for x in np.clip((db - (db.max() - 22)) / 20, 0, 1) ** 1.3 * 0.85]


def armar(o):
    os.makedirs(o.salida, exist_ok=True)
    elegidas = json.load(open(o.elegidas))
    lista = {}
    for clave, d in elegidas.items():
        tmp = os.path.join(o.trabajo, "_afinada.wav")
        afinar(os.path.join(o.trabajo, f"toma_{d['toma']:02d}.wav"), tmp, *AFINACIONES[o.afinacion])
        s = emparejar(sf.read(tmp)[0], MAS_BAJO.get(clave.rsplit("_", 1)[0], 0.0))
        sf.write(tmp, s, SR)
        ff("-i", tmp, "-c:a", "libvorbis", "-q:a", 5, "-map_metadata", -1, os.path.join(o.salida, clave + ".ogg"))
        lista[clave] = {"momento": clave.rsplit("_", 1)[0], "texto": d.get("texto", ""), "dur": round(len(s) / SR, 2), "boca": boca(s)}
    with open(os.path.join(o.salida, "frases.json"), "w") as f:
        f.write("{\n" + ",\n".join(f"{json.dumps(k)}: {json.dumps(v, ensure_ascii=False)}" for k, v in lista.items()) + "\n}\n")
    print(len(lista), "frases,", round(sum(v["dur"] for v in lista.values()), 1), "s")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    q = p.add_subparsers(required=True)
    c = q.add_parser("cortar"); c.set_defaults(f=cortar)
    c.add_argument("grabacion"); c.add_argument("trabajo"); c.add_argument("--modelo"); c.add_argument("--silencio", type=float, default=0.7)
    u = q.add_parser("sueltos"); u.set_defaults(f=sueltos)
    u.add_argument("lista"); u.add_argument("trabajo")
    a = q.add_parser("armar"); a.set_defaults(f=armar)
    a.add_argument("trabajo"); a.add_argument("elegidas"); a.add_argument("salida"); a.add_argument("--afinacion", choices=AFINACIONES, default="ardilla")
    o = p.parse_args(); o.f(o)
