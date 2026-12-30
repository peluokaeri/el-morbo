// Package instalar baja, verifica y reemplaza versiones del juego sin romper la instalada.
//
// Todo lo nuevo se arma en <carpeta>/.launcher/nuevo. Recién cuando está completo y verificado
// se anota el cambio en cambio.json y se reemplazan los archivos. Si se corta antes de eso, el
// juego viejo sigue intacto y la descarga se retoma; si se corta en el medio del reemplazo, se
// termina la próxima vez que se abre el launcher.
package instalar

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"lacuenta/launcher/formato"
)

var (
	ErrRed     = errors.New("sin conexión con el servidor")
	ErrFalta   = errors.New("el servidor no tiene lo que se le pidió")
	ErrDisco   = errors.New("no hay lugar en el disco")
	ErrPermiso = errors.New("no se puede escribir en la carpeta")
	ErrAbierto = errors.New("el juego está abierto")
)

// FaltaLugar dice cuánto lugar hay que liberar.
type FaltaLugar struct{ Faltan int64 }

func (e FaltaLugar) Error() string { return fmt.Sprintf("faltan %d bytes en el disco", e.Faltan) }
func (e FaltaLugar) Unwrap() error { return ErrDisco }

type Fase int

const (
	Revisando Fase = iota
	Bajando
	Esperando // terminó de bajar, pero el juego está abierto
	Reemplazando
)

type Avance struct {
	Fase          Fase
	Hechos, Total int64 // bytes que hay que bajar
}

type Instalador struct {
	Base   string // carpeta de paquetes en el servidor, terminada en /
	HTTP   *http.Client
	Avisar func(Avance)

	// Para las pruebas
	Espera   time.Duration // primer reintento
	Colgada  time.Duration // sin recibir nada durante este tiempo = conexión cortada
	Intentos int
}

func (in *Instalador) avisar(a Avance) {
	if in.Avisar != nil {
		in.Avisar(a)
	}
}

func trabajo(dir string, p ...string) string {
	return filepath.Join(append([]string{dir, formato.Reservada}, p...)...)
}
func (in *Instalador) cliente() *http.Client {
	if in.HTTP != nil {
		return in.HTTP
	}
	return http.DefaultClient
}

// Traducir clasifica los errores del sistema en algo que se le pueda explicar al jugador.
func Traducir(err error) error {
	switch {
	case err == nil:
		return nil
	case errors.Is(err, ErrDisco), errors.Is(err, ErrPermiso), errors.Is(err, ErrAbierto), errors.Is(err, ErrRed),
		errors.Is(err, ErrFalta), errors.Is(err, formato.ErrDañado), errors.Is(err, context.Canceled):
		return err
	case discoLleno(err):
		return fmt.Errorf("%w: %v", ErrDisco, err)
	case enUso(err):
		return fmt.Errorf("%w: %v", ErrAbierto, err)
	case errors.Is(err, fs.ErrPermission), soloLectura(err):
		return fmt.Errorf("%w: %v", ErrPermiso, err)
	}
	return err
}

func escribirJSON(ruta string, v any) error {
	d, err := json.Marshal(v)
	if err != nil {
		return err
	}
	return EscribirSeguro(ruta, d)
}

// EscribirSeguro deja el archivo viejo o el nuevo, nunca uno a medias.
func EscribirSeguro(ruta string, d []byte) error {
	f, err := os.Create(ruta + ".tmp")
	if err != nil {
		return err
	}
	_, err = f.Write(d)
	if e := f.Sync(); err == nil {
		err = e
	}
	if e := f.Close(); err == nil {
		err = e
	}
	if err != nil {
		return err
	}
	return renombrar(ruta+".tmp", ruta)
}

// renombrar insiste un poco: en Windows el antivirus suele agarrar un segundo lo recién escrito.
func renombrar(de, a string) (err error) {
	for i := 0; i < 8; i++ {
		if err = os.Rename(de, a); err == nil || errors.Is(err, fs.ErrNotExist) {
			return err
		}
		time.Sleep(time.Duration(50*(i+1)) * time.Millisecond)
	}
	return err
}

// Instalada devuelve la versión que hay en la carpeta, o nil.
func Instalada(dir string) *formato.Manifiesto {
	d, err := os.ReadFile(trabajo(dir, "instalado.json"))
	if err != nil {
		return nil
	}
	var m formato.Manifiesto
	if json.Unmarshal(d, &m) != nil || m.Validar() != nil {
		return nil
	}
	return &m
}

// Completa revisa por arriba (existe y mide lo que tiene que medir), para el arranque.
func Completa(dir string, m *formato.Manifiesto) bool {
	if _, err := os.Stat(trabajo(dir, "cambio.json")); err == nil {
		return false
	}
	for _, a := range m.Archivos {
		if s, err := os.Stat(ruta(dir, a.Nombre)); err != nil || s.Size() != a.Tam {
			return false
		}
	}
	return true
}

// EsNuestra dice si el launcher ya usó esa carpeta.
func EsNuestra(dir string) bool {
	s, err := os.Stat(trabajo(dir))
	return err == nil && s.IsDir()
}

func ruta(dir, nombre string) string { return filepath.Join(dir, filepath.FromSlash(nombre)) }

func hashArchivo(ctx context.Context, p string) (string, error) {
	f, err := os.Open(p)
	if err != nil {
		return "", err
	}
	defer f.Close()
	h := sha256.New()
	b := make([]byte, 1<<20)
	for {
		if ctx.Err() != nil {
			return "", ctx.Err()
		}
		n, err := f.Read(b)
		h.Write(b[:n])
		if err == io.EOF {
			return hex.EncodeToString(h.Sum(nil)), nil
		}
		if err != nil {
			return "", err
		}
	}
}

// Preparar crea la carpeta y prueba que se pueda escribir.
func Preparar(dir string) error {
	if err := os.MkdirAll(trabajo(dir), 0o755); err != nil {
		return Traducir(err)
	}
	p := trabajo(dir, "prueba.tmp")
	if err := os.WriteFile(p, []byte("x"), 0o644); err != nil {
		return Traducir(err)
	}
	os.Remove(p)
	ocultar(trabajo(dir))
	return nil
}

type destino struct {
	f     *os.File
	desde int64
}
type pedido struct {
	t        formato.Trozo
	destinos []destino
}

// Instalar deja en dir exactamente la versión m. De las fuentes (otras carpetas instaladas) copia
// lo que sirva antes de bajar nada. Con revisar, lee de nuevo cada archivo ya instalado.
func (in *Instalador) Instalar(ctx context.Context, m *formato.Manifiesto, dir string, fuentes []string, revisar bool) (err error) {
	defer func() { err = Traducir(err) }()
	if err := m.Validar(); err != nil {
		return err
	}
	in.avisar(Avance{Fase: Revisando})
	if err := Preparar(dir); err != nil {
		return err
	}
	if err := in.Terminar(ctx, dir); err != nil {
		return err
	}
	vieja := Instalada(dir)
	hashes := map[string]string{}
	if vieja != nil {
		for _, a := range vieja.Archivos {
			hashes[a.Nombre] = a.Hash
		}
	}
	var pendientes []formato.Archivo
	for _, a := range m.Archivos {
		s, e := os.Stat(ruta(dir, a.Nombre))
		if e == nil && s.Size() == a.Tam {
			if hashes[a.Nombre] == a.Hash && !revisar {
				continue
			}
			h, e := hashArchivo(ctx, ruta(dir, a.Nombre))
			if ctx.Err() != nil {
				return ctx.Err()
			}
			if e == nil && h == a.Hash {
				continue
			}
		}
		pendientes = append(pendientes, a)
	}
	if err := in.armar(ctx, m, pendientes, func(a formato.Archivo) string { return trabajo(dir, "nuevo", a.Nombre) },
		trabajo(dir), append([]string{dir}, fuentes...)); err != nil {
		return err
	}

	c := cambio{Nuevo: m}
	for _, a := range pendientes {
		c.Cambian = append(c.Cambian, a.Nombre)
	}
	sigue := map[string]bool{}
	for _, a := range m.Archivos {
		sigue[strings.ToLower(a.Nombre)] = true
	}
	if vieja != nil {
		for _, a := range vieja.Archivos {
			c.Nuestros = append(c.Nuestros, a.Nombre)
			if !sigue[strings.ToLower(a.Nombre)] {
				c.Sobran = append(c.Sobran, a.Nombre)
			}
		}
	}
	if len(c.Cambian)+len(c.Sobran) > 0 {
		if err := in.esperarCierre(ctx, dir, c.Nuestros); err != nil {
			return err
		}
	}
	if err := escribirJSON(trabajo(dir, "cambio.json"), c); err != nil {
		return err
	}
	return in.Terminar(ctx, dir)
}

func (in *Instalador) armar(ctx context.Context, m *formato.Manifiesto, as []formato.Archivo, donde func(formato.Archivo) string, disco string, fuentes []string) error {
	// Lugar: los que quedaron a medias ya ocupan lo suyo
	var falta int64
	for _, a := range as {
		falta += a.Tam
		if s, err := os.Stat(donde(a)); err == nil {
			falta -= min(s.Size(), a.Tam)
		}
	}
	if falta > 0 {
		if libre, err := libres(disco); err == nil && libre < falta+20<<20 {
			return FaltaLugar{falta + 20<<20 - libre}
		}
	}

	// Lo que ya hay en el disco, por contenido
	type lugar struct {
		ruta  string
		desde int64
	}
	hay := map[string]lugar{}
	for _, dir := range fuentes {
		if v := Instalada(dir); v != nil {
			for _, a := range v.Archivos {
				var o int64
				for _, t := range a.Trozos {
					if _, ya := hay[t.Hash]; !ya {
						hay[t.Hash] = lugar{ruta(dir, a.Nombre), o}
					}
					o += int64(t.Tam)
				}
			}
		}
	}
	abiertos := map[string]*os.File{}
	defer func() {
		for _, f := range abiertos {
			f.Close()
		}
	}()
	leer := func(l lugar, t formato.Trozo) []byte {
		f, ok := abiertos[l.ruta]
		if !ok {
			f, _ = os.Open(l.ruta)
			abiertos[l.ruta] = f // nil si no se pudo: no insiste
		}
		if f == nil {
			return nil
		}
		b := make([]byte, t.Tam)
		if _, err := f.ReadAt(b, l.desde); err != nil || formato.Hash(b) != t.Hash {
			return nil
		}
		return b
	}

	var partes []*os.File
	defer func() {
		for _, f := range partes {
			f.Close()
		}
	}()
	faltan := map[string]*pedido{}
	for _, a := range as {
		p := donde(a)
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			return err
		}
		s, err := os.Stat(p)
		retoma := err == nil && s.Size() > 0
		f, err := os.OpenFile(p, os.O_RDWR|os.O_CREATE, 0o755)
		if err != nil {
			return err
		}
		partes = append(partes, f)
		if err := f.Truncate(a.Tam); err != nil {
			return err
		}
		var o int64
		b := make([]byte, formato.TrozoMax)
		for _, t := range a.Trozos {
			if ctx.Err() != nil {
				return ctx.Err()
			}
			desde := o
			o += int64(t.Tam)
			if retoma {
				if n, _ := f.ReadAt(b[:t.Tam], desde); n == t.Tam && formato.Hash(b[:t.Tam]) == t.Hash {
					continue
				}
			}
			if l, ok := hay[t.Hash]; ok {
				if d := leer(l, t); d != nil {
					if _, err := f.WriteAt(d, desde); err != nil {
						return err
					}
					continue
				}
			}
			x := faltan[t.Hash]
			if x == nil {
				x = &pedido{t: t}
				faltan[t.Hash] = x
			}
			x.destinos = append(x.destinos, destino{f, desde})
		}
	}
	if err := in.bajar(ctx, m, faltan); err != nil {
		return err
	}
	for i, a := range as {
		if err := partes[i].Sync(); err != nil {
			return err
		}
		h, err := hashArchivo(ctx, donde(a))
		if err != nil {
			return err
		}
		if h != a.Hash {
			partes[i].Close()
			os.Remove(donde(a))
			return fmt.Errorf("%w: %s", formato.ErrDañado, a.Nombre)
		}
	}
	return nil
}

// Pesa dice cuánto habría que bajar para pasar de lo instalado en dir a m.
func Pesa(m *formato.Manifiesto, dir string) (total int64) {
	hay := map[string]bool{}
	if v := Instalada(dir); v != nil {
		for _, a := range v.Archivos {
			for _, t := range a.Trozos {
				hay[t.Hash] = true
			}
		}
	}
	for _, a := range m.Archivos {
		for _, t := range a.Trozos {
			if !hay[t.Hash] {
				hay[t.Hash] = true
				total += int64(t.Largo)
			}
		}
	}
	return total
}

// --- Descarga ----------------------------------------------------------------------------

const tramoMax = 8 << 20

func (in *Instalador) bajar(ctx context.Context, m *formato.Manifiesto, faltan map[string]*pedido) error {
	if len(faltan) == 0 {
		return nil
	}
	todos := make([]*pedido, 0, len(faltan))
	var total int64
	for _, p := range faltan {
		todos = append(todos, p)
		total += int64(p.t.Largo)
	}
	sort.Slice(todos, func(i, j int) bool {
		a, b := todos[i].t, todos[j].t
		return a.Paquete < b.Paquete || a.Paquete == b.Paquete && a.Desde < b.Desde
	})
	// Tramos seguidos del mismo paquete: un pedido al servidor cada uno
	var tramos [][]*pedido
	var largo int64
	for i, p := range todos {
		if i > 0 {
			q := todos[i-1].t
			if q.Paquete == p.t.Paquete && q.Desde+int64(q.Largo) == p.t.Desde && largo < tramoMax {
				tramos[len(tramos)-1] = append(tramos[len(tramos)-1], p)
				largo += int64(p.t.Largo)
				continue
			}
		}
		tramos = append(tramos, []*pedido{p})
		largo = int64(p.t.Largo)
	}

	var hechos atomic.Int64
	in.avisar(Avance{Bajando, 0, total})
	ctx, cancelar := context.WithCancelCause(ctx)
	defer cancelar(nil)
	cola := make(chan []*pedido)
	var wg sync.WaitGroup
	for range 4 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for tr := range cola {
				if err := in.tramo(ctx, m, tr, func(n int) { in.avisar(Avance{Bajando, hechos.Add(int64(n)), total}) }); err != nil {
					cancelar(err)
					return
				}
			}
		}()
	}
repartir:
	for _, tr := range tramos {
		select {
		case cola <- tr:
		case <-ctx.Done():
			break repartir
		}
	}
	close(cola)
	wg.Wait()
	return context.Cause(ctx)
}

// tramo baja un tramo, y si se corta sigue desde el último trozo bueno.
func (in *Instalador) tramo(ctx context.Context, m *formato.Manifiesto, tr []*pedido, listo func(int)) error {
	espera, intentos := in.Espera, in.Intentos
	if espera == 0 {
		espera = time.Second
	}
	if intentos == 0 {
		intentos = 6
	}
	for i := 0; ; {
		n, err := in.pedir(ctx, m, tr, listo)
		tr = tr[n:]
		if len(tr) == 0 {
			return nil
		}
		if ctx.Err() != nil {
			return context.Cause(ctx)
		}
		if n > 0 {
			i = 0
		}
		i++
		if errors.Is(err, ErrFalta) || errors.Is(err, errEscribir) || i >= intentos {
			return err
		}
		select {
		case <-time.After(min(espera<<(i-1), 15*time.Second)):
		case <-ctx.Done():
			return context.Cause(ctx)
		}
	}
}

var errEscribir = errors.New("no se pudo escribir")

func (in *Instalador) pedir(ctx context.Context, m *formato.Manifiesto, tr []*pedido, listo func(int)) (int, error) {
	ctx, cortar := context.WithCancel(ctx)
	defer cortar()
	colgada := in.Colgada
	if colgada == 0 {
		colgada = 25 * time.Second
	}
	reloj := time.AfterFunc(colgada, cortar)
	defer reloj.Stop()

	desde := tr[0].t.Desde
	ult := tr[len(tr)-1].t
	req, err := http.NewRequestWithContext(ctx, "GET", in.Base+m.Paquetes[tr[0].t.Paquete], nil)
	if err != nil {
		return 0, err
	}
	req.Header.Set("Range", fmt.Sprintf("bytes=%d-%d", desde, ult.Desde+int64(ult.Largo)-1))
	r, err := in.cliente().Do(req)
	if err != nil {
		return 0, fmt.Errorf("%w: %v", ErrRed, err)
	}
	defer r.Body.Close()
	cuerpo := &conReloj{r.Body, reloj, colgada}
	switch {
	case r.StatusCode == http.StatusPartialContent:
		if !strings.HasPrefix(r.Header.Get("Content-Range"), fmt.Sprintf("bytes %d-", desde)) {
			return 0, fmt.Errorf("%w: mandó otra parte", ErrRed)
		}
	case r.StatusCode == http.StatusOK: // un proxy que no entiende de partes manda todo
		if _, err := io.CopyN(io.Discard, cuerpo, desde); err != nil {
			return 0, fmt.Errorf("%w: %v", ErrRed, err)
		}
	case r.StatusCode == http.StatusNotFound || r.StatusCode == http.StatusGone || r.StatusCode == http.StatusRequestedRangeNotSatisfiable:
		return 0, fmt.Errorf("%w: %s", ErrFalta, r.Status)
	default:
		return 0, fmt.Errorf("%w: %s", ErrRed, r.Status)
	}
	b := make([]byte, formato.TrozoMax+1024)
	for i, p := range tr {
		if _, err := io.ReadFull(cuerpo, b[:p.t.Largo]); err != nil {
			return i, fmt.Errorf("%w: %v", ErrRed, err)
		}
		d, err := formato.Desempacar(b[:p.t.Largo], p.t)
		if err != nil {
			return i, err
		}
		for _, x := range p.destinos {
			if _, err := x.f.WriteAt(d, x.desde); err != nil {
				return i, fmt.Errorf("%w: %w", errEscribir, err)
			}
		}
		listo(p.t.Largo)
	}
	return len(tr), nil
}

type conReloj struct {
	r     io.Reader
	reloj *time.Timer
	d     time.Duration
}

func (c *conReloj) Read(b []byte) (int, error) {
	n, err := c.r.Read(b)
	if n > 0 {
		c.reloj.Reset(c.d)
	}
	return n, err
}

// Bajar trae un archivo chico entero (ultima.json).
func (in *Instalador) Bajar(ctx context.Context, url string) ([]byte, error) {
	ctx, cortar := context.WithTimeout(ctx, 20*time.Second)
	defer cortar()
	req, err := http.NewRequestWithContext(ctx, "GET", url, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Cache-Control", "no-cache")
	r, err := in.cliente().Do(req)
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrRed, err)
	}
	defer r.Body.Close()
	if r.StatusCode == http.StatusNotFound {
		return nil, fmt.Errorf("%w: %s", ErrFalta, r.Status)
	}
	if r.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("%w: %s", ErrRed, r.Status)
	}
	d, err := io.ReadAll(io.LimitReader(r.Body, 32<<20))
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrRed, err)
	}
	return d, nil
}

// --- Reemplazo -----------------------------------------------------------------------------

type cambio struct {
	Nuevo    *formato.Manifiesto
	Cambian  []string // están listos en nuevo/
	Sobran   []string // de la versión vieja, ya no van
	Nuestros []string // los que había puesto el launcher; cualquier otro es del jugador
}

func (in *Instalador) esperarCierre(ctx context.Context, dir string, nombres []string) error {
	for JuegoAbierto(dir, nombres) {
		in.avisar(Avance{Fase: Esperando})
		select {
		case <-time.After(700 * time.Millisecond):
		case <-ctx.Done():
			return ctx.Err()
		}
	}
	return nil
}

// JuegoAbierto prueba si Windows tiene agarrado alguno de esos archivos.
func JuegoAbierto(dir string, nombres []string) bool {
	for _, n := range nombres {
		if e := strings.ToLower(filepath.Ext(n)); (e == ".exe" || e == ".dll") && agarrado(ruta(dir, n)) {
			return true
		}
	}
	return false
}

// Terminar completa un reemplazo que quedó por la mitad. Si no hay ninguno, no hace nada.
func (in *Instalador) Terminar(ctx context.Context, dir string) error {
	d, err := os.ReadFile(trabajo(dir, "cambio.json"))
	if errors.Is(err, fs.ErrNotExist) {
		return nil
	}
	if err != nil {
		return Traducir(err)
	}
	var c cambio
	if json.Unmarshal(d, &c) != nil || c.Nuevo == nil || c.Nuevo.Validar() != nil {
		return Traducir(os.Remove(trabajo(dir, "cambio.json")))
	}
	if len(c.Cambian)+len(c.Sobran) > 0 {
		if err := in.esperarCierre(ctx, dir, c.Nuestros); err != nil {
			return err
		}
	}
	in.avisar(Avance{Fase: Reemplazando})
	nuestro := map[string]bool{}
	for _, n := range c.Nuestros {
		nuestro[strings.ToLower(n)] = true
	}
	apartar := func(n string) error {
		p := ruta(dir, n)
		if _, err := os.Lstat(p); errors.Is(err, fs.ErrNotExist) {
			return nil
		}
		if !nuestro[strings.ToLower(n)] { // estaba de antes: se guarda con otro nombre
			for i := 1; ; i++ {
				q := fmt.Sprintf("%s.anterior%d", p, i)
				if _, err := os.Lstat(q); errors.Is(err, fs.ErrNotExist) {
					return renombrar(p, q)
				}
			}
		}
		q := trabajo(dir, "viejo", n)
		if err := os.MkdirAll(filepath.Dir(q), 0o755); err != nil {
			return err
		}
		os.Remove(q)
		return renombrar(p, q)
	}
	for _, n := range c.Cambian {
		de := trabajo(dir, "nuevo", n)
		if _, err := os.Stat(de); errors.Is(err, fs.ErrNotExist) {
			// Ya se había movido antes del corte. Si no, alguien borró lo descargado: se empieza de cero
			for _, a := range c.Nuevo.Archivos {
				if a.Nombre != n {
					continue
				}
				if h, err := hashArchivo(ctx, ruta(dir, n)); ctx.Err() != nil {
					return ctx.Err()
				} else if err != nil || h != a.Hash {
					os.Remove(trabajo(dir, "instalado.json"))
					return Traducir(os.Remove(trabajo(dir, "cambio.json")))
				}
			}
			continue
		}
		if err := apartar(n); err != nil {
			return Traducir(err)
		}
		if err := os.MkdirAll(filepath.Dir(ruta(dir, n)), 0o755); err != nil {
			return Traducir(err)
		}
		if err := renombrar(de, ruta(dir, n)); err != nil {
			return Traducir(err)
		}
	}
	for _, n := range c.Sobran {
		if err := apartar(n); err != nil {
			return Traducir(err)
		}
		os.Remove(filepath.Dir(ruta(dir, n))) // solo sale si quedó vacía
	}
	if err := escribirJSON(trabajo(dir, "instalado.json"), c.Nuevo); err != nil {
		return Traducir(err)
	}
	if err := os.Remove(trabajo(dir, "cambio.json")); err != nil {
		return Traducir(err)
	}
	os.RemoveAll(trabajo(dir, "nuevo"))
	os.RemoveAll(trabajo(dir, "viejo"))
	return nil
}

// Quitar borra de dir solo lo que puso el launcher. Lo demás, y la carpeta si queda algo, se deja.
func Quitar(dir string) error {
	m := Instalada(dir)
	if m == nil {
		return nil
	}
	var primero error
	for _, a := range m.Archivos {
		if err := os.Remove(ruta(dir, a.Nombre)); err != nil && !errors.Is(err, fs.ErrNotExist) && primero == nil {
			primero = err
		}
		if d := filepath.Dir(ruta(dir, a.Nombre)); d != filepath.Clean(dir) {
			os.Remove(d)
		}
	}
	if primero != nil {
		return Traducir(primero)
	}
	for _, n := range []string{"nuevo", "viejo"} {
		os.RemoveAll(trabajo(dir, n))
	}
	os.Remove(trabajo(dir, "instalado.json"))
	os.Remove(trabajo(dir))
	os.Remove(dir)
	return nil
}

// deTodo junta lo que el launcher puso en dir, también si una actualización quedó por la mitad.
func deTodo(dir string) (l []string) {
	if m := Instalada(dir); m != nil {
		for _, a := range m.Archivos {
			l = append(l, a.Nombre)
		}
	}
	var c cambio
	d, err := os.ReadFile(trabajo(dir, "cambio.json"))
	if err != nil || json.Unmarshal(d, &c) != nil || c.Nuevo == nil || c.Nuevo.Validar() != nil {
		return l
	}
	nuestro := map[string]bool{}
	for _, n := range l {
		nuestro[strings.ToLower(n)] = true
	}
	for _, a := range c.Nuevo.Archivos { // solo si es el que se bajó: puede haber uno del jugador con ese nombre
		if !nuestro[strings.ToLower(a.Nombre)] {
			if h, err := hashArchivo(context.Background(), ruta(dir, a.Nombre)); err == nil && h == a.Hash {
				l = append(l, a.Nombre)
			}
		}
	}
	return l
}

// Desinstalar borra de dir solo lo que puso el launcher, aunque la instalación haya quedado por la
// mitad. Con el juego abierto no toca nada y devuelve ErrAbierto. Dice si la carpeta quedó con otras cosas.
func Desinstalar(dir string) (quedo bool, err error) {
	if !EsNuestra(dir) {
		return false, nil
	}
	todo := deTodo(dir)
	if JuegoAbierto(dir, todo) {
		return true, ErrAbierto
	}
	for _, n := range todo {
		if e := os.Remove(ruta(dir, n)); e != nil && !errors.Is(e, fs.ErrNotExist) && err == nil {
			err = e
		}
		for d := filepath.Dir(ruta(dir, n)); len(d) > len(filepath.Clean(dir)); d = filepath.Dir(d) {
			os.Remove(d) // solo sale si quedó vacía
		}
	}
	if err != nil { // se deja anotado lo que había, para poder probar de nuevo
		return true, Traducir(err)
	}
	if err := os.RemoveAll(trabajo(dir)); err != nil {
		return true, Traducir(err)
	}
	return os.Remove(dir) != nil, nil
}

// Abandonar limpia una instalación que nunca llegó a completarse.
func Abandonar(dir string) {
	if Instalada(dir) != nil || !EsNuestra(dir) {
		return
	}
	os.RemoveAll(trabajo(dir))
	os.Remove(dir)
}

// ElegirCarpeta decide dónde va el juego según lo que marcó el jugador: siempre una carpeta
// propia, salvo que haya marcado una que ya es del launcher.
func ElegirCarpeta(marcada, nombre string) string {
	if EsNuestra(marcada) {
		return marcada
	}
	base := filepath.Join(marcada, nombre)
	if strings.EqualFold(filepath.Base(marcada), nombre) {
		base = marcada
	}
	for i := 1; ; i++ {
		d := base
		if i > 1 {
			d = fmt.Sprintf("%s (%d)", base, i)
		}
		e, err := os.ReadDir(d)
		if errors.Is(err, fs.ErrNotExist) || err == nil && len(e) == 0 || EsNuestra(d) {
			return d
		}
		if i > 50 {
			return d
		}
	}
}
