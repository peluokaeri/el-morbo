// Programa launcher: instala, actualiza y abre "La cuenta, por favor".
package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"image"
	"log"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/hajimehoshi/ebiten/v2"

	"lacuenta/launcher/formato"
	"lacuenta/launcher/instalar"
	"lacuenta/launcher/ui"
)

const (
	nombre = "La cuenta, por favor"
	titulo = nombre + " - Launcher" // distinto del título de la ventana del juego
	// Copia del launcher que queda al lado del juego: a esa apunta el acceso directo, así la
	// descarga original se puede borrar.
	copia       = "Launcher.exe"
	actualizado = "--actualizado"
)

// Los completa herramientas/compilar.sh
var (
	version  = "0"
	servidor = "http://127.0.0.1:8377/"
)

type config struct {
	Carpeta string `json:"carpeta"`
	Borrar  string `json:"borrar,omitempty"` // carpeta vieja que tenía este mismo launcher abierto
}

type app struct {
	in      *instalar.Instalador
	dirConf string

	mu      sync.Mutex
	vista   ui.Vista
	cfg     config
	ultima  *formato.Manifiesto // nil si no se pudo consultar
	porque  error
	atajo   bool
	ocupada bool
	salir   atomic.Bool
}

func main() {
	dir, err := os.UserConfigDir()
	if err != nil {
		dir = os.TempDir()
	}
	a := &app{dirConf: filepath.Join(dir, titulo), atajo: true}
	os.MkdirAll(a.dirConf, 0o755)
	if f, err := os.Create(filepath.Join(a.dirConf, "launcher.log")); err == nil {
		log.SetOutput(f)
	}
	log.Println("launcher", version, os.Args)
	recien := len(os.Args) > 1 && os.Args[1] == actualizado
	if !unico(recien) {
		return
	}
	if d, err := os.ReadFile(a.archivoConf()); err == nil {
		json.Unmarshal(d, &a.cfg)
	}
	a.in = &instalar.Instalador{Base: servidor + "download/"}
	a.vista = ui.Vista{Titulo: "Un segundito", Texto: "Me fijo si hay una versión nueva.", Barra: true, Progreso: -1}
	go a.arrancar(recien)

	ebiten.SetWindowTitle(titulo)
	ebiten.SetWindowIcon([]image.Image{ui.Icono()})
	ebiten.SetWindowSize(ui.Ancho, ui.Alto)
	ebiten.SetTPS(30)
	v := ui.Nueva(func() ui.Vista { a.mu.Lock(); defer a.mu.Unlock(); return a.vista }, a.salir.Load)
	if err := ebiten.RunGame(v); err != nil {
		log.Println("ventana:", err)
		avisar("No se pudo abrir la ventana del launcher. Probá actualizando los drivers de la placa de video.\n\n" + err.Error())
	}
}

func (a *app) archivoConf() string { return filepath.Join(a.dirConf, "config.json") }

func (a *app) guardar() {
	d, _ := json.Marshal(a.cfg)
	if err := instalar.EscribirSeguro(a.archivoConf(), d); err != nil {
		log.Println("config:", err)
	}
}

func (a *app) mostrar(v ui.Vista) {
	log.Printf("pantalla: %s | %s | %s", v.Titulo, v.Texto, v.Detalle)
	a.mu.Lock()
	a.vista = v
	a.mu.Unlock()
}

// tarea evita que dos toques seguidos arranquen dos cosas a la vez.
func (a *app) tarea(f func()) func() {
	return func() {
		a.mu.Lock()
		if a.ocupada {
			a.mu.Unlock()
			return
		}
		a.ocupada = true
		a.mu.Unlock()
		defer func() {
			a.mu.Lock()
			a.ocupada = false
			a.mu.Unlock()
		}()
		f()
	}
}

func (a *app) arrancar(recien bool) {
	a.limpiar()
	a.consultar()
	if a.ultima != nil && !recien && a.actualizarme() {
		return
	}
	a.inicio()
}

func (a *app) consultar() {
	ctx := context.Background()
	d, err := a.in.Bajar(ctx, servidor+"latest/download/ultima.json")
	if errors.Is(err, instalar.ErrRed) {
		time.Sleep(time.Second)
		d, err = a.in.Bajar(ctx, servidor+"latest/download/ultima.json")
	}
	a.ultima = nil
	if err == nil {
		a.ultima, err = formato.Leer(d)
		if err != nil {
			a.ultima = nil
		}
	}
	a.porque = err
	log.Println("consulta:", err)
}

// inicio decide qué pantalla corresponde según lo instalado y lo publicado.
func (a *app) inicio() {
	dir := a.cfg.Carpeta
	if dir == "" {
		a.elegir(a.carpetaInicial())
		return
	}
	v := instalar.Instalada(dir)
	sana := v != nil && instalar.Completa(dir, v)
	carpetas := []ui.Enlace{{Texto: "Cambiar de carpeta", Hacer: a.tarea(a.mudar)}, {Texto: "Abrir la carpeta", Hacer: func() { abrir(dir) }}}
	switch {
	case a.ultima == nil && !sana:
		a.fallo(a.porque, a.tarea(a.reintentar))
	case a.ultima == nil:
		t := "No pude ver si hay una versión nueva porque no hay conexión. Podés jugar con la que tenés."
		if errors.Is(a.porque, formato.ErrFormato) {
			t = "Este launcher quedó viejo y no entiende las versiones nuevas. Pedile a pelu el link para bajarlo de nuevo."
		} else if !errors.Is(a.porque, instalar.ErrRed) {
			t = "El servidor no me supo decir si hay una versión nueva. Podés jugar con la que tenés."
		}
		a.mostrar(ui.Vista{Titulo: "Sin novedades del servidor", Texto: t, Boton: "Jugar", Accion: a.tarea(a.jugar), Numero: "alfa " + v.Version,
			Enlaces: append([]ui.Enlace{{Texto: "Probar de nuevo", Hacer: a.tarea(a.reintentar)}}, carpetas...)})
	case v == nil && !instalar.EsNuestra(dir):
		a.mostrar(ui.Vista{Titulo: "No encuentro el juego", Alerta: true, Texto: "Estaba en la carpeta de acá abajo. Si es un disco externo, conectalo y volvé a abrir el launcher.", Carpeta: dir,
			Boton: "Instalar de nuevo", Accion: a.tarea(func() { a.elegir(a.carpetaInicial()) })})
	case !sana:
		a.mostrar(ui.Vista{Titulo: "Quedó a medio instalar", Texto: "Sigo desde donde había quedado, no hace falta bajar todo otra vez.", Boton: "Seguir", Numero: "alfa " + a.ultima.Version,
			Accion: a.tarea(func() { a.bajar(v != nil) }), Enlaces: []ui.Enlace{{Texto: "Elegir otra carpeta", Hacer: a.tarea(a.otraCarpeta)}}})
	case !v.Igual(a.ultima):
		t := fmt.Sprintf("Tenés la alfa %s y ya está la %s. Son %s. Para sentarse a la misma mesa, todos tienen que tener la misma.", v.Version, a.ultima.Version, megas(instalar.Pesa(a.ultima, dir)))
		if v.Version == a.ultima.Version {
			t = fmt.Sprintf("Hay un arreglo de la alfa %s. Son %s.", v.Version, megas(instalar.Pesa(a.ultima, dir)))
		}
		a.mostrar(ui.Vista{Titulo: "Hay una versión nueva", Texto: t, Boton: "Actualizar", Numero: "alfa " + a.ultima.Version, Accion: a.tarea(func() { a.bajar(false) }),
			Enlaces: append([]ui.Enlace{{Texto: "Jugar con la que tengo", Hacer: a.tarea(a.jugar)}}, carpetas...)})
	default:
		a.listo("La mesa está servida", "Tenés la última versión.")
	}
}

func (a *app) listo(titulo, texto string) {
	dir := a.cfg.Carpeta
	n := ""
	if v := instalar.Instalada(dir); v != nil {
		n = "alfa " + v.Version
	}
	a.mostrar(ui.Vista{Titulo: titulo, Texto: texto, Boton: "Jugar", Accion: a.tarea(a.jugar), Numero: n, Enlaces: []ui.Enlace{
		{Texto: "Cambiar de carpeta", Hacer: a.tarea(a.mudar)},
		{Texto: "Abrir la carpeta", Hacer: func() { abrir(dir) }},
		{Texto: "Reparar", Hacer: a.tarea(func() { a.bajar(true) })},
		{Texto: "Acceso directo en el escritorio", Hacer: a.tarea(func() {
			if err := a.dejarCopia(true); err != nil {
				log.Println("acceso directo:", err)
				a.listo(titulo, "No pude crear el acceso directo.")
				return
			}
			a.listo(titulo, "Listo, ya está en el escritorio.")
		})},
	}})
}

func (a *app) reintentar() {
	a.mostrar(ui.Vista{Titulo: "Un segundito", Texto: "Me fijo si hay una versión nueva.", Barra: true, Progreso: -1})
	a.consultar()
	a.inicio()
}

// --- Carpeta -------------------------------------------------------------------------

func (a *app) carpetaInicial() string {
	h, err := os.UserHomeDir()
	if err != nil {
		h = `C:\`
	}
	return instalar.ElegirCarpeta(filepath.Join(h, "Juegos"), nombre)
}

func (a *app) elegir(dir string) {
	if a.ultima == nil {
		a.fallo(a.porque, a.tarea(a.reintentar))
		return
	}
	var ocupa int64
	for _, f := range a.ultima.Archivos {
		ocupa += f.Tam
	}
	var pintar func()
	pintar = func() {
		a.mostrar(ui.Vista{Titulo: "¿Dónde guardo el juego?", Texto: fmt.Sprintf("Baja %s y ocupa %s en el disco.", megas(instalar.Pesa(a.ultima, dir)), megas(ocupa)),
			Carpeta: dir, Boton: "Instalar", Numero: "alfa " + a.ultima.Version,
			Casilla: &ui.Casilla{Texto: "Dejar un acceso directo en el escritorio", Marcada: a.atajo, Cambiar: func() { a.atajo = !a.atajo; pintar() }},
			Accion: a.tarea(func() {
				a.cfg.Carpeta = dir
				a.guardar()
				a.bajar(true)
			}),
			Enlaces: []ui.Enlace{{Texto: "Elegir otra carpeta", Hacer: a.tarea(func() {
				if d := pedirCarpeta(filepath.Dir(dir)); d != "" {
					a.elegir(instalar.ElegirCarpeta(d, nombre))
				}
			})}}})
	}
	pintar()
}

// otraCarpeta abandona una instalación que no llegó a terminar y empieza en otro lado.
func (a *app) otraCarpeta() {
	vieja := a.cfg.Carpeta
	d := pedirCarpeta(filepath.Dir(vieja))
	if d == "" {
		return
	}
	nueva := instalar.ElegirCarpeta(d, nombre)
	if v := instalar.Instalada(vieja); v != nil {
		a.mudarA(v, vieja, nueva)
		return
	}
	if !misma(vieja, nueva) {
		instalar.Abandonar(vieja)
	}
	a.elegir(nueva)
}

func misma(a, b string) bool { return strings.EqualFold(filepath.Clean(a), filepath.Clean(b)) }

func (a *app) mudar() {
	vieja := a.cfg.Carpeta
	d := pedirCarpeta(filepath.Dir(vieja))
	if d == "" {
		return
	}
	nueva := instalar.ElegirCarpeta(d, nombre)
	v := instalar.Instalada(vieja)
	if v == nil || misma(vieja, nueva) {
		return
	}
	a.mudarA(v, vieja, nueva)
}

// mudarA copia el juego verificando cada parte, y recién cuando está entero saca el viejo.
func (a *app) mudarA(v *formato.Manifiesto, vieja, nueva string) {
	if instalar.JuegoAbierto(vieja, nombres(v)) {
		a.mostrar(ui.Vista{Titulo: "El juego está abierto", Alerta: true, Texto: "Cerralo y volvé a probar.", Boton: "Dale", Accion: a.tarea(a.inicio)})
		return
	}
	a.mostrar(ui.Vista{Titulo: "Mudando el juego", Texto: "Lo copio a la carpeta nueva y después saco el viejo.", Carpeta: nueva, Barra: true, Progreso: -1})
	a.in.Avisar = nil
	if err := a.in.Instalar(context.Background(), v, nueva, []string{vieja}, false); err != nil {
		instalar.Abandonar(nueva)
		a.fallo(err, a.tarea(a.inicio))
		return
	}
	a.cfg.Carpeta = nueva
	if err := a.dejarCopia(existeAtajo()); err != nil {
		log.Println("copia:", err)
	}
	if err := instalar.Quitar(vieja, copia); err != nil {
		log.Println("quitar:", err)
	}
	if _, err := os.Stat(vieja); err == nil {
		a.cfg.Borrar = vieja // quedó este mismo programa abierto ahí: se saca la próxima vez
	}
	a.guardar()
	a.inicio()
}

func nombres(m *formato.Manifiesto) (l []string) {
	for _, f := range m.Archivos {
		l = append(l, f.Nombre)
	}
	return
}

// --- Bajar y jugar -----------------------------------------------------------------------

func (a *app) bajar(revisar bool) {
	dir := a.cfg.Carpeta
	if a.ultima == nil {
		a.fallo(a.porque, a.tarea(a.reintentar))
		return
	}
	primera := instalar.Instalada(dir) == nil
	titulo := "Actualizando el juego"
	if primera {
		titulo = "Bajando el juego"
	}
	ctx, cancelar := context.WithCancel(context.Background())
	defer cancelar()
	pausa := []ui.Enlace{{Texto: "Pausar", Hacer: cancelar}}
	num := "alfa " + a.ultima.Version
	a.mostrar(ui.Vista{Titulo: "Revisando los archivos", Barra: true, Progreso: -1, Numero: num, Enlaces: pausa})
	r := ritmo{}
	fase := instalar.Revisando
	var mu sync.Mutex
	a.in.Avisar = func(x instalar.Avance) { // la llaman las cuatro descargas a la vez
		mu.Lock()
		defer mu.Unlock()
		switch x.Fase {
		case instalar.Bajando:
			if x.Hechos < r.hechos {
				return
			}
			v := ui.Vista{Titulo: titulo, Barra: true, Progreso: float64(x.Hechos) / float64(max(x.Total, 1)), Numero: num, Enlaces: pausa,
				Izq: fmt.Sprintf("%s de %s", megas(x.Hechos), megas(x.Total)), Der: r.sumar(x.Hechos, x.Total)}
			if x.Hechos >= x.Total {
				v = ui.Vista{Titulo: "Revisando que haya llegado bien", Barra: true, Progreso: -1, Numero: num}
			}
			a.mu.Lock()
			a.vista = v
			a.mu.Unlock()
		case instalar.Esperando:
			if fase != x.Fase {
				a.mostrar(ui.Vista{Titulo: "Cerrá el juego para terminar", Texto: "Ya bajó todo. Apenas lo cierres pongo la versión nueva.", Barra: true, Progreso: -1, Numero: num, Enlaces: []ui.Enlace{{Texto: "Dejarlo para después", Hacer: cancelar}}})
			}
		case instalar.Reemplazando:
			a.mostrar(ui.Vista{Titulo: "Poniendo la mesa", Barra: true, Progreso: -1, Numero: num})
		}
		fase = x.Fase
	}
	err := a.in.Instalar(ctx, a.ultima, dir, nil, revisar)
	if errors.Is(err, context.Canceled) {
		a.inicio()
		return
	}
	if err != nil {
		a.fallo(err, a.tarea(func() { a.bajar(revisar) }))
		return
	}
	texto := "Ya tenés la última versión."
	if err := a.dejarCopia(primera && a.atajo); err != nil {
		log.Println("copia:", err)
		if primera && a.atajo {
			texto += " No pude crear el acceso directo: abrí siempre este mismo programa."
		}
	}
	a.listo("La mesa está servida", texto)
}

func (a *app) jugar() {
	dir := a.cfg.Carpeta
	v := instalar.Instalada(dir)
	if v == nil || !instalar.Completa(dir, v) {
		a.inicio()
		return
	}
	if instalar.JuegoAbierto(dir, []string{v.Exe}) {
		a.listo("El juego ya está abierto", "Buscalo en la barra de tareas.")
		return
	}
	c := exec.Command(filepath.Join(dir, filepath.FromSlash(v.Exe)))
	c.Dir = dir
	if err := c.Start(); err != nil {
		log.Println("jugar:", err)
		a.mostrar(ui.Vista{Titulo: "No pude abrir el juego", Alerta: true, Texto: "A veces es el antivirus, que lo frena o lo borra. Tocá Reparar, y si sigue igual agregá la carpeta del juego a las excepciones del antivirus.",
			Boton: "Reparar", Accion: a.tarea(func() { a.bajar(true) }), Detalle: err.Error()})
		return
	}
	a.mostrar(ui.Vista{Titulo: "Abriendo el juego", Barra: true, Progreso: -1, Numero: "alfa " + v.Version})
	fin := make(chan error, 1)
	go func() { fin <- c.Wait() }()
	select {
	case err := <-fin:
		if err != nil {
			a.mostrar(ui.Vista{Titulo: "El juego se cerró solo", Alerta: true, Texto: "Tocá Reparar para revisar los archivos. Si vuelve a pasar, mandale a pelu una captura de esto.",
				Boton: "Reparar", Accion: a.tarea(func() { a.bajar(true) }), Detalle: err.Error(), Enlaces: []ui.Enlace{{Texto: "Volver", Hacer: a.tarea(a.inicio)}}})
			return
		}
		a.inicio()
	case <-time.After(4 * time.Second):
		a.salir.Store(true)
	}
}

// fallo explica un error en criollo y ofrece seguir.
func (a *app) fallo(err error, otra func()) {
	v := ui.Vista{Alerta: true, Boton: "Probar de nuevo", Accion: otra, Detalle: strings.ReplaceAll(fmt.Sprint(err), "\n", " ")}
	cambiar := ui.Enlace{Texto: "Elegir otra carpeta", Hacer: a.tarea(a.otraCarpeta)}
	var lugar instalar.FaltaLugar
	switch {
	case errors.As(err, &lugar):
		v.Titulo = "No hay lugar en el disco"
		v.Texto = fmt.Sprintf("Liberá %s y probá de nuevo, o elegí una carpeta en otro disco.", megas(lugar.Faltan))
		v.Detalle = ""
		v.Enlaces = []ui.Enlace{cambiar}
	case errors.Is(err, instalar.ErrDisco):
		v.Titulo, v.Texto = "Se llenó el disco", "Liberá lugar y probá de nuevo. Lo que ya se bajó queda guardado."
		v.Enlaces = []ui.Enlace{cambiar}
	case errors.Is(err, instalar.ErrPermiso):
		v.Titulo, v.Texto = "No me deja escribir en esa carpeta", "Elegí otra, por ejemplo una dentro de Documentos. Si ya andaba antes, puede ser el antivirus."
		v.Carpeta = a.cfg.Carpeta
		v.Enlaces = []ui.Enlace{cambiar}
	case errors.Is(err, instalar.ErrAbierto):
		v.Titulo, v.Texto = "Hay un archivo del juego en uso", "Cerrá el juego y probá de nuevo. Si ya está cerrado, esperá unos segundos."
	case errors.Is(err, instalar.ErrRed):
		v.Titulo, v.Texto = "Se cortó la conexión", "Fijate si tenés internet y probá de nuevo. Sigue desde donde quedó."
	case errors.Is(err, instalar.ErrFalta):
		v.Titulo, v.Texto = "El servidor no tiene el juego", "Puede que se esté subiendo una versión justo ahora. Probá en unos minutos, y si sigue igual avisale a pelu."
		v.Accion = a.tarea(a.reintentar)
	case errors.Is(err, formato.ErrFormato):
		v.Titulo, v.Texto = "Este launcher quedó viejo", "Pedile a pelu el link para bajarlo de nuevo."
	case errors.Is(err, formato.ErrDañado):
		v.Titulo, v.Texto = "La descarga llegó mal", "Lo dañado se descartó. Probá de nuevo."
	default:
		v.Titulo, v.Texto = "Algo salió mal", "Probá de nuevo. Si sigue igual, mandale a pelu una captura de esto."
	}
	a.mostrar(v)
}

// --- El propio launcher ---------------------------------------------------------------------

func yo() string {
	p, err := os.Executable()
	if err != nil {
		return ""
	}
	return p
}

// limpiar saca lo que dejó una actualización o una mudanza anterior.
func (a *app) limpiar() {
	os.Remove(yo() + ".nuevo")
	go func() {
		for range 60 { // el launcher anterior puede tardar en cerrarse
			if err := os.Remove(yo() + ".viejo"); err == nil || errors.Is(err, os.ErrNotExist) {
				return
			}
			time.Sleep(500 * time.Millisecond)
		}
	}()
	if b := a.cfg.Borrar; b != "" && !misma(b, a.cfg.Carpeta) && !misma(filepath.Dir(yo()), b) {
		instalar.Quitar(b)
		if instalar.Instalada(b) == nil {
			os.Remove(filepath.Join(b, copia))
			os.Remove(b)
			a.cfg.Borrar = ""
			a.guardar()
		}
	}
}

// actualizarme reemplaza este programa por uno más nuevo y lo abre. Si algo falla, sigue con este.
func (a *app) actualizarme() bool {
	mia, _ := strconv.Atoi(version)
	l := a.ultima.Launcher
	if l == nil || l.Version <= mia || yo() == "" {
		return false
	}
	a.mostrar(ui.Vista{Titulo: "Actualizando el launcher", Barra: true, Progreso: -1})
	a.in.Avisar = nil
	nuevo, viejo := yo()+".nuevo", yo()+".viejo"
	err := a.in.Suelto(context.Background(), a.ultima, l.Archivo, nuevo)
	if err == nil {
		err = os.Rename(yo(), viejo)
	}
	if err != nil {
		log.Println("actualizarme:", err)
		os.Remove(nuevo)
		return false
	}
	propio := yo()
	if err = os.Rename(nuevo, propio); err == nil {
		soltarUnico()
		if err = exec.Command(propio, actualizado).Start(); err == nil {
			a.salir.Store(true)
			return true
		}
		os.Remove(propio)
	}
	log.Println("actualizarme:", err)
	os.Rename(viejo, propio)
	return false
}

// dejarCopia pone este launcher al lado del juego y, si se pidió, el acceso directo.
func (a *app) dejarCopia(atajo bool) error {
	p := filepath.Join(a.cfg.Carpeta, copia)
	if !misma(p, yo()) {
		d, err := os.ReadFile(yo())
		if err != nil {
			return err
		}
		if err := instalar.EscribirSeguro(p, d); err != nil {
			return err
		}
	}
	if atajo {
		return crearAtajo(p)
	}
	return nil
}

// --- Textos -----------------------------------------------------------------------------------

func megas(n int64) string {
	if n < 1<<20 {
		return "menos de 1 MB"
	}
	return fmt.Sprintf("%d MB", (n+1<<19)>>20)
}

// ritmo estima la velocidad con lo de los últimos segundos.
type ritmo struct {
	hechos  int64
	marcas  []marca
	texto   string
	pintado time.Time
}
type marca struct {
	t time.Time
	n int64
}

func (r *ritmo) sumar(n, total int64) string {
	ya := time.Now()
	r.hechos = n
	r.marcas = append(r.marcas, marca{ya, n})
	for len(r.marcas) > 2 && ya.Sub(r.marcas[0].t) > 6*time.Second {
		r.marcas = r.marcas[1:]
	}
	d := ya.Sub(r.marcas[0].t).Seconds()
	if d < 1 || ya.Sub(r.pintado) < time.Second {
		return r.texto
	}
	r.pintado = ya
	v := float64(n-r.marcas[0].n) / d
	if v < 1 {
		return r.texto
	}
	falta := time.Duration(float64(total-n)/v) * time.Second
	t := "faltan unos segundos"
	switch {
	case falta > 90*time.Second:
		t = fmt.Sprintf("faltan %d minutos", int(falta.Minutes()+0.5))
	case falta > 45*time.Second:
		t = "falta un minuto"
	case falta > 15*time.Second:
		t = "falta medio minuto"
	}
	r.texto = strings.Replace(fmt.Sprintf("%.1f MB por segundo, %s", v/(1<<20), t), ".", ",", 1)
	return r.texto
}
