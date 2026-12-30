package instalar_test

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"math/rand"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"lacuenta/launcher/empaquetar"
	"lacuenta/launcher/formato"
	"lacuenta/launcher/instalar"
)

func azar(semilla int64, n int) []byte {
	b := make([]byte, n)
	rand.New(rand.NewSource(semilla)).Read(b)
	return b
}

type mundo struct {
	t        *testing.T
	servidor string
	v1, v2   *formato.Manifiesto
	j1, j2   string
	url      string
	pedidos  atomic.Int64
	bytes    atomic.Int64
	romper   func(w http.ResponseWriter, r *http.Request) bool
}

func guardar(t *testing.T, dir string, fs map[string][]byte) {
	t.Helper()
	for n, d := range fs {
		p := filepath.Join(dir, filepath.FromSlash(n))
		os.MkdirAll(filepath.Dir(p), 0o755)
		if err := os.WriteFile(p, d, 0o755); err != nil {
			t.Fatal(err)
		}
	}
}

type contador struct {
	http.ResponseWriter
	n *atomic.Int64
}

func (c contador) Write(b []byte) (int, error) {
	c.n.Add(int64(len(b)))
	return c.ResponseWriter.Write(b)
}

func nuevo(t *testing.T) *mundo {
	m := &mundo{t: t, servidor: t.TempDir(), j1: t.TempDir(), j2: t.TempDir()}
	grande := azar(1, 12<<20)
	guardar(t, m.j1, map[string][]byte{"Juego.exe": grande, "a.dll": azar(2, 900<<10), "vieja.dll": azar(3, 1000), "sub/x.txt": []byte("hola"), "vacio.txt": {}})
	otro := append(append(append([]byte{}, grande[:5<<20]...), azar(4, 300<<10)...), grande[5<<20:]...)
	guardar(t, m.j2, map[string][]byte{"Juego.exe": otro, "a.dll": azar(2, 900<<10), "nueva.dll": azar(5, 2000), "sub/x.txt": bytes.Repeat([]byte("chau "), 9000), "vacio.txt": {}})
	r1, err := empaquetar.Armar(empaquetar.Pedido{Juego: m.j1, Version: "0.1.1", Exe: "Juego.exe", Salida: m.servidor})
	if err != nil {
		t.Fatal(err)
	}
	r2, err := empaquetar.Armar(empaquetar.Pedido{Juego: m.j2, Version: "0.1.2", Exe: "Juego.exe", Previo: r1.Manifiesto, Salida: m.servidor})
	if err != nil {
		t.Fatal(err)
	}
	m.v1, m.v2 = r1.Manifiesto, r2.Manifiesto
	h := http.FileServer(http.Dir(m.servidor))
	s := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		m.pedidos.Add(1)
		if m.romper != nil && m.romper(w, r) {
			return
		}
		h.ServeHTTP(contador{w, &m.bytes}, r)
	}))
	t.Cleanup(s.Close)
	m.url = s.URL + "/"
	return m
}

func (m *mundo) in() *instalar.Instalador {
	return &instalar.Instalador{Base: m.url, Espera: time.Millisecond, Colgada: 300 * time.Millisecond, Intentos: 4}
}

func (m *mundo) instalar(v *formato.Manifiesto, dir string, revisar bool, fuentes ...string) {
	m.t.Helper()
	if err := m.in().Instalar(context.Background(), v, dir, fuentes, revisar); err != nil {
		m.t.Fatal(err)
	}
}

func (m *mundo) igual(dir, juego string, v *formato.Manifiesto) {
	m.t.Helper()
	for _, a := range v.Archivos {
		x, err := os.ReadFile(filepath.Join(dir, filepath.FromSlash(a.Nombre)))
		y, _ := os.ReadFile(filepath.Join(juego, filepath.FromSlash(a.Nombre)))
		if err != nil || !bytes.Equal(x, y) {
			m.t.Fatalf("%s distinto (%v)", a.Nombre, err)
		}
	}
	if i := instalar.Instalada(dir); i == nil || !i.Igual(v) || !instalar.Completa(dir, i) {
		m.t.Fatal("no quedó anotada la versión")
	}
}

func existe(p string) bool { _, err := os.Stat(p); return err == nil }

func TestInstalarYActualizar(t *testing.T) {
	m := nuevo(t)
	dir := filepath.Join(t.TempDir(), "La cuenta, por favor ñandú")
	m.instalar(m.v1, dir, false)
	m.igual(dir, m.j1, m.v1)
	guardar(t, dir, map[string][]byte{"mis fotos/yo.png": []byte("mío"), "nueva.dll": []byte("mía de antes")})
	pesa := instalar.Pesa(m.v2, dir)
	m.bytes.Store(0)
	m.instalar(m.v2, dir, false)
	m.igual(dir, m.j2, m.v2)
	if n := m.bytes.Load(); n != pesa || n > 1500<<10 {
		t.Fatalf("bajó %d, avisó %d", n, pesa)
	}
	if existe(filepath.Join(dir, "vieja.dll")) {
		t.Fatal("quedó un archivo de la versión vieja")
	}
	if !existe(filepath.Join(dir, "mis fotos", "yo.png")) {
		t.Fatal("borró algo ajeno")
	}
	if d, _ := os.ReadFile(filepath.Join(dir, "nueva.dll.anterior1")); string(d) != "mía de antes" {
		t.Fatal("pisó un archivo ajeno")
	}
	// Volver para atrás también anda
	m.instalar(m.v1, dir, false)
	m.igual(dir, m.j1, m.v1)
}

func TestReparar(t *testing.T) {
	m := nuevo(t)
	dir := t.TempDir()
	m.instalar(m.v1, dir, false)
	p := filepath.Join(dir, "Juego.exe")
	d, _ := os.ReadFile(p)
	d[7<<20] ^= 1
	os.WriteFile(p, d, 0o755)
	os.Remove(filepath.Join(dir, "a.dll"))
	m.bytes.Store(0)
	m.instalar(m.v1, dir, true)
	m.igual(dir, m.j1, m.v1)
	if m.bytes.Load() > 1500<<10 {
		t.Fatal("bajó de más:", m.bytes.Load())
	}
}

func TestMudar(t *testing.T) {
	m := nuevo(t)
	a, b := filepath.Join(t.TempDir(), "a"), filepath.Join(t.TempDir(), "b")
	m.instalar(m.v1, a, false)
	guardar(t, a, map[string][]byte{"mio.txt": []byte("x")})
	m.pedidos.Store(0)
	m.instalar(m.v1, b, false, a)
	if m.pedidos.Load() != 0 {
		t.Fatal("mudar no tiene que bajar nada")
	}
	if err := instalar.Quitar(a); err != nil {
		t.Fatal(err)
	}
	m.igual(b, m.j1, m.v1)
	if e, _ := os.ReadDir(a); len(e) != 1 || e[0].Name() != "mio.txt" {
		t.Fatal("quedó mal la carpeta vieja:", e)
	}
	instalar.Quitar(b)
	if existe(b) {
		t.Fatal("la carpeta vacía tendría que haberse ido")
	}
}

func TestSinInternetNoRompeYRetoma(t *testing.T) {
	m := nuevo(t)
	dir := t.TempDir()
	m.instalar(m.v1, dir, false)
	var n atomic.Int64
	m.romper = func(w http.ResponseWriter, r *http.Request) bool { n.Add(1); panic(http.ErrAbortHandler) }
	err := m.in().Instalar(context.Background(), m.v2, dir, nil, false)
	if !errors.Is(err, instalar.ErrRed) {
		t.Fatal(err)
	}
	m.igual(dir, m.j1, m.v1)

	// Instalación nueva con cortes cada 1 MB: termina igual, sin volver a bajar lo bueno
	dir2 := t.TempDir()
	m.romper = func(w http.ResponseWriter, r *http.Request) bool {
		d, _ := os.ReadFile(filepath.Join(m.servidor, filepath.FromSlash(r.URL.Path)))
		var a, b int
		fmt.Sscanf(r.Header.Get("Range"), "bytes=%d-%d", &a, &b)
		w.Header().Set("Content-Range", fmt.Sprintf("bytes %d-%d/%d", a, b, len(d)))
		w.Header().Set("Content-Length", strconv.Itoa(b-a+1))
		w.WriteHeader(206)
		contador{w, &m.bytes}.Write(d[a:min(b+1, a+1<<20)])
		return true
	}
	m.bytes.Store(0)
	m.instalar(m.v1, dir2, false)
	m.igual(dir2, m.j1, m.v1)
	if m.bytes.Load() > 20<<20 {
		t.Fatal("bajó", m.bytes.Load())
	}
}

func TestRetomaDespuesDeCancelar(t *testing.T) {
	m := nuevo(t)
	dir := t.TempDir()
	ctx, cancelar := context.WithCancel(context.Background())
	in := m.in()
	in.Avisar = func(a instalar.Avance) {
		if a.Hechos > 6<<20 {
			cancelar()
		}
	}
	if err := in.Instalar(ctx, m.v1, dir, nil, false); !errors.Is(err, context.Canceled) {
		t.Fatal(err)
	}
	if instalar.Instalada(dir) != nil {
		t.Fatal("no tendría que figurar instalada")
	}
	m.bytes.Store(0)
	m.instalar(m.v1, dir, false)
	m.igual(dir, m.j1, m.v1)
	if n := m.bytes.Load(); n > 8<<20 {
		t.Fatal("no retomó, bajó", n)
	}
}

func TestDatosDañados(t *testing.T) {
	m := nuevo(t)
	dir := t.TempDir()
	m.instalar(m.v1, dir, false)
	m.romper = func(w http.ResponseWriter, r *http.Request) bool {
		var a, b int
		fmt.Sscanf(r.Header.Get("Range"), "bytes=%d-%d", &a, &b)
		w.Header().Set("Content-Range", fmt.Sprintf("bytes %d-%d/*", a, b))
		w.WriteHeader(206)
		w.Write(azar(9, b-a+1))
		return true
	}
	if err := m.in().Instalar(context.Background(), m.v2, dir, nil, false); !errors.Is(err, formato.ErrDañado) {
		t.Fatal(err)
	}
	m.igual(dir, m.j1, m.v1)
}

func TestConexionColgadaYFalta(t *testing.T) {
	m := nuevo(t)
	m.romper = func(w http.ResponseWriter, r *http.Request) bool {
		w.WriteHeader(206)
		w.(http.Flusher).Flush()
		<-r.Context().Done()
		return true
	}
	if err := m.in().Instalar(context.Background(), m.v1, t.TempDir(), nil, false); !errors.Is(err, instalar.ErrRed) {
		t.Fatal(err)
	}
	m.romper = func(w http.ResponseWriter, r *http.Request) bool { http.NotFound(w, r); return true }
	if err := m.in().Instalar(context.Background(), m.v1, t.TempDir(), nil, false); !errors.Is(err, instalar.ErrFalta) {
		t.Fatal(err)
	}
	// Un intermediario que ignora el pedido por partes y manda todo
	m.romper = func(w http.ResponseWriter, r *http.Request) bool { r.Header.Del("Range"); return false }
	dir := t.TempDir()
	m.instalar(m.v1, dir, false)
	m.igual(dir, m.j1, m.v1)
}

// Mata el proceso en momentos al azar durante la actualización, y comprueba que siempre queda
// una versión entera (vieja o nueva) y que la siguiente apertura termina.
func TestApagonEnCualquierMomento(t *testing.T) {
	if d := os.Getenv("APAGON_DIR"); d != "" {
		hijo(d)
		return
	}
	m := nuevo(t)
	base := t.TempDir()
	m.instalar(m.v1, base, false)
	enMedio := 0
	for i := range 25 {
		dir := filepath.Join(t.TempDir(), "j")
		if err := os.CopyFS(dir, os.DirFS(base)); err != nil {
			t.Fatal(err)
		}
		c := exec.Command(os.Args[0], "-test.run", "TestApagonEnCualquierMomento")
		c.Env = append(os.Environ(), "APAGON_DIR="+dir, "APAGON_URL="+m.url, "APAGON_V2="+filepath.Join(m.servidor, "v0.1.2", "ultima.json"))
		if err := c.Start(); err != nil {
			t.Fatal(err)
		}
		for !existe(filepath.Join(dir, "arranco")) {
			time.Sleep(time.Millisecond)
		}
		if i < 12 {
			time.Sleep(time.Duration(i*i) * 1500 * time.Microsecond)
		} else { // justo en el reemplazo
			for lim := time.Now().Add(5 * time.Second); !existe(filepath.Join(dir, formato.Reservada, "cambio.json")) && time.Now().Before(lim) && !esV2(dir); {
			}
			time.Sleep(time.Duration(i-12) * 200 * time.Microsecond)
		}
		c.Process.Kill()
		c.Wait()
		cambio := existe(filepath.Join(dir, formato.Reservada, "cambio.json"))
		v := instalar.Instalada(dir)
		if v == nil {
			t.Fatal("se perdió la versión instalada")
		}
		if !cambio {
			juego := m.j1
			if v.Version == "0.1.2" {
				juego = m.j2
			}
			m.igual(dir, juego, v)
		} else {
			enMedio++
		}
		m.instalar(m.v2, dir, false)
		m.igual(dir, m.j2, m.v2)
		os.RemoveAll(dir)
	}
	t.Log("cortes en medio del reemplazo:", enMedio)
}

func esV2(dir string) bool { v := instalar.Instalada(dir); return v != nil && v.Version == "0.1.2" }

func hijo(dir string) {
	d, _ := os.ReadFile(os.Getenv("APAGON_V2"))
	v2, err := formato.Leer(d)
	if err != nil {
		panic(err)
	}
	os.WriteFile(filepath.Join(dir, "arranco"), nil, 0o644)
	in := &instalar.Instalador{Base: os.Getenv("APAGON_URL")}
	in.Instalar(context.Background(), v2, dir, nil, false)
}

// Corte justo en cada paso del reemplazo, simulado a mano.
func TestTerminarReemplazo(t *testing.T) {
	m := nuevo(t)
	dir := t.TempDir()
	m.instalar(m.v1, dir, false)
	ctx, cancelar := context.WithCancel(context.Background())
	in := m.in()
	in.Avisar = func(a instalar.Avance) {
		if a.Fase == instalar.Reemplazando { // se "cuelga" con cambio.json escrito
			cancelar()
			panic("apagón")
		}
	}
	func() {
		defer func() { recover() }()
		in.Instalar(ctx, m.v2, dir, nil, false)
	}()
	if instalar.Completa(dir, m.v1) {
		t.Fatal("tendría que avisar que falta terminar")
	}
	// Un archivo llegó a moverse
	os.MkdirAll(filepath.Join(dir, formato.Reservada, "viejo"), 0o755)
	os.Rename(filepath.Join(dir, "Juego.exe"), filepath.Join(dir, formato.Reservada, "viejo", "Juego.exe"))
	os.Rename(filepath.Join(dir, formato.Reservada, "nuevo", "Juego.exe"), filepath.Join(dir, "Juego.exe"))
	m.pedidos.Store(0)
	if err := m.in().Terminar(context.Background(), dir); err != nil {
		t.Fatal(err)
	}
	m.igual(dir, m.j2, m.v2)
	if m.pedidos.Load() != 0 {
		t.Fatal("no hacía falta internet")
	}
}

func TestNombres(t *testing.T) {
	m := nuevo(t)
	for _, n := range []string{"../a", "/a", "C:/a", "a\\b", ".launcher/x", ".LAUNCHER/x", "a/../b", "", "a:b"} {
		v := *m.v1
		v.Archivos = append([]formato.Archivo{{Nombre: n, Hash: formato.Hash(nil)}}, v.Archivos...)
		if v.Validar() == nil {
			t.Fatalf("aceptó %q", n)
		}
	}
	if _, err := empaquetar.Armar(empaquetar.Pedido{Juego: m.j2, Version: "0.1.2", Exe: "Juego.exe", Previo: m.v2, Salida: t.TempDir()}); err == nil {
		t.Fatal("dejó publicar dos veces la misma versión")
	}
}

func TestElegirCarpeta(t *testing.T) {
	d := t.TempDir()
	const n = "La cuenta, por favor"
	if g := instalar.ElegirCarpeta(d, n); g != filepath.Join(d, n) {
		t.Fatal(g)
	}
	guardar(t, d, map[string][]byte{n + "/foto.png": nil})
	g := instalar.ElegirCarpeta(d, n)
	if !strings.HasSuffix(g, "(2)") || instalar.ElegirCarpeta(filepath.Join(d, n), n) != g {
		t.Fatal(g)
	}
	instalar.Preparar(g)
	if instalar.ElegirCarpeta(g, n) != g || instalar.ElegirCarpeta(d, n) != g {
		t.Fatal("no reconoció la suya")
	}
}

// Desinstalar no puede llevarse nada del jugador, esté como esté la instalación.
func TestDesinstalar(t *testing.T) {
	m := nuevo(t)
	mios := map[string][]byte{"tarea.docx": []byte("mía"), "sub/foto.jpg": []byte("foto"), "otra/cosa.exe": []byte("ajeno")}
	soloMios := func(dir string) {
		t.Helper()
		var hay []string
		filepath.WalkDir(dir, func(p string, d os.DirEntry, err error) error {
			if err == nil && !d.IsDir() {
				r, _ := filepath.Rel(dir, p)
				hay = append(hay, filepath.ToSlash(r))
				if x, _ := os.ReadFile(p); !bytes.Equal(x, mios[filepath.ToSlash(r)]) {
					t.Error("sobra o cambió", r)
				}
			}
			return nil
		})
		if len(hay) != len(mios) {
			t.Fatal("quedó:", hay)
		}
	}
	// Entera, con cosas ajenas
	dir := filepath.Join(t.TempDir(), "j")
	guardar(t, dir, mios)
	m.instalar(m.v1, dir, false)
	if quedo, err := instalar.Desinstalar(dir); err != nil || !quedo {
		t.Fatal(quedo, err)
	}
	soloMios(dir)
	// Repetir, o apuntar a una carpeta que nunca fue del juego, no hace nada
	if _, err := instalar.Desinstalar(dir); err != nil {
		t.Fatal(err)
	}
	soloMios(dir)
	// Sin nada ajeno se va la carpeta
	dir = filepath.Join(t.TempDir(), "j")
	m.instalar(m.v1, dir, false)
	if quedo, err := instalar.Desinstalar(dir); err != nil || quedo || existe(dir) {
		t.Fatal(quedo, err)
	}
	// Cortada en medio de una actualización; el jugador puso un archivo con el nombre de uno que llegaba
	for _, movido := range []bool{false, true} {
		dir = filepath.Join(t.TempDir(), "j")
		guardar(t, dir, mios)
		m.instalar(m.v1, dir, false)
		in := m.in()
		in.Avisar = func(a instalar.Avance) {
			if a.Fase == instalar.Reemplazando {
				panic("apagón")
			}
		}
		func() {
			defer func() { recover() }()
			in.Instalar(context.Background(), m.v2, dir, nil, false)
		}()
		if !existe(filepath.Join(dir, formato.Reservada, "cambio.json")) {
			t.Fatal("no quedó por la mitad")
		}
		if movido {
			os.Rename(filepath.Join(dir, formato.Reservada, "nuevo", "nueva.dll"), filepath.Join(dir, "nueva.dll"))
		} else {
			mios["nueva.dll"] = []byte("del jugador")
			guardar(t, dir, mios)
		}
		if _, err := instalar.Desinstalar(dir); err != nil {
			t.Fatal(err)
		}
		soloMios(dir)
		delete(mios, "nueva.dll")
	}
}
