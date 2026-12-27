# Sonidos del bar vivo (lluvia, colectivo, cocina, partido). Todo sintetizado: sin derechos de nadie.
# Uso: python3 generar_bar.py carpeta_de_salida   (después: ffmpeg -i x.wav -c:a libvorbis -q:a 3 x.ogg)
# La lluvia son gotas sueltas, no ruido continuo: el ruido parejo suena a ventilador.
import sys, wave
import numpy as np
SR = 22050
rng = np.random.default_rng(5)

def filtrar(x, lo, hi):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    m = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4)
    return np.fft.irfft(X * m, len(x))

def guardar(nombre, x, pico=0.8):
    x = x / np.max(np.abs(x)) * pico
    with wave.open(f"{sys.argv[1]}/{nombre}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())

def sumar(buf, s, t0, vuelta=False):
    i = int(t0 * SR)
    if vuelta:
        np.add.at(buf, (i + np.arange(len(s))) % len(buf), s)
    else:
        j = min(len(buf), i + len(s)); buf[i:j] += s[:j - i]

def golpe(freqs, caida, dur):
    t = np.arange(int(dur * SR)) / SR
    return sum(a * np.sin(2 * np.pi * f * t) for f, a in freqs) * np.exp(-t * caida)

# Lluvia: 24 s que cierran en loop. Gotitas en el vidrio, algunas gordas en el marco y una canaleta.
n = 24 * SR
x = np.zeros(n)
for _ in range(24 * 130):
    f = rng.uniform(1800, 6500); d = rng.uniform(0.004, 0.014)
    t = np.arange(int(d * 4 * SR)) / SR
    sumar(x, np.sin(2 * np.pi * f * t) * np.exp(-t / d) * rng.exponential(0.16), rng.uniform(0, 24), True)
for _ in range(24 * 5):
    f = rng.uniform(320, 900)
    t = np.arange(int(0.07 * SR)) / SR
    sumar(x, np.sin(2 * np.pi * f * (t + 1.6 * t * t)) * np.exp(-t * 55) * rng.uniform(0.2, 0.6), rng.uniform(0, 24), True)
guardar("lluvia", x)

# Colectivo: diésel que se acerca y se va, con el chapoteo de las ruedas.
d = 6.2; t = np.arange(int(d * SR)) / SR
cerca = np.exp(-((t - 3.1) / 1.15) ** 2)
tono = 46 * (1.07 - 0.14 / (1 + np.exp(-(t - 3.1) * 2.6)))
fase = 2 * np.pi * np.cumsum(tono) / SR
motor = sum(np.sin(fase * k + k) / k ** 0.75 for k in range(1, 15)) * (1 + 0.35 * np.sin(fase / 2))
agua = filtrar(rng.normal(0, 1, len(t)), 900, 4200) * np.exp(-((t - 3.3) / 0.75) ** 2)
borde = np.minimum(1, np.minimum(t, d - t) / 0.5)
guardar("colectivo", (filtrar(motor, 40, 1100) / 4 * (0.06 + cerca) + agua * 0.55) * borde)

# Cocina: 40 s de platos, cubiertos, una olla y el timbre. Loop con bastante silencio.
n = 40 * SR
x = np.zeros(n)
for _ in range(16):
    t0 = rng.uniform(0, 40)
    for k in range(rng.integers(1, 5)):
        f = rng.uniform(1700, 3600)
        sumar(x, golpe([(f, 1), (f * 2.76, 0.5), (f * 5.4, 0.2)], rng.uniform(22, 45), 0.25) * rng.uniform(0.1, 0.4), t0 + k * rng.uniform(0.07, 0.2), True)
for _ in range(4):
    f = rng.uniform(380, 620)
    sumar(x, golpe([(f, 1), (f * 1.51, 0.6), (f * 2.3, 0.4)], 9, 0.6) * 0.35, rng.uniform(0, 40), True)
for k in range(2):
    sumar(x, golpe([(2350, 1), (4710, 0.4), (6900, 0.2)], 5, 1.1) * 0.35, 27 + k * 0.28, True)
guardar("cocina", x)

# Partido: la tribuna crece y se apaga (la tele es chica y mala: banda angosta).
d = 4.5; t = np.arange(int(d * SR)) / SR
voces = np.zeros(len(t))
for _ in range(46):
    f0 = rng.uniform(150, 420); vib = 1 + 0.012 * np.sin(2 * np.pi * rng.uniform(4, 7) * t + rng.uniform(0, 6))
    sube = 1 + 0.16 * np.exp(-((t - rng.uniform(1.2, 1.9)) / 0.8) ** 2)
    fa = 2 * np.pi * np.cumsum(f0 * vib * sube) / SR
    e = np.exp(-((t - rng.uniform(1.4, 2.4)) / rng.uniform(0.6, 1.3)) ** 2)
    voces += sum(np.sin(fa * k + rng.uniform(0, 6)) / k for k in range(1, 9)) * e
partido = np.tanh(filtrar(voces, 500, 2600) / 14) * np.minimum(1, np.minimum(t, d - t) / 0.4)
guardar("partido", partido)
