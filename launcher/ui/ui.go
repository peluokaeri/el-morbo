// Package ui dibuja la ventana del launcher: la portada del juego y una comanda con lo que pasa.
package ui

import (
	"bytes"
	"embed"
	"image"
	"image/color"
	_ "image/jpeg"
	_ "image/png"
	"math"
	"strings"

	"github.com/hajimehoshi/ebiten/v2"
	"github.com/hajimehoshi/ebiten/v2/inpututil"
	"github.com/hajimehoshi/ebiten/v2/text/v2"
	"github.com/hajimehoshi/ebiten/v2/vector"
)

const (
	Ancho = 1000
	Alto  = 660
)

//go:embed arte
var arte embed.FS

var (
	tinta  = color.NRGBA{0x26, 0x20, 0x19, 255}
	gris   = color.NRGBA{0x26, 0x20, 0x19, 150}
	birome = color.NRGBA{0x26, 0x25, 0x45, 255}
	bordo  = color.NRGBA{0x87, 0x1c, 0x18, 255}
	rojo   = color.NRGBA{0xa3, 0x21, 0x1a, 255}
	oro    = color.NRGBA{0xe0, 0xa8, 0x3c, 255}
	crema  = color.NRGBA{0xff, 0xe9, 0xb0, 255}
)

type Enlace struct {
	Texto string
	Hacer func()
}

type Casilla struct {
	Texto   string
	Marcada bool
	Cambiar func()
}

// Vista es todo lo que se ve en la comanda en un momento dado.
type Vista struct {
	Titulo, Texto string
	Alerta        bool   // el título va en rojo
	Carpeta       string // renglón en birome
	Boton         string
	Accion        func()
	Enlaces       []Enlace
	Casilla       *Casilla
	Barra         bool
	Progreso      float64 // 0 a 1; negativo = no se sabe cuánto falta
	Izq, Der      string  // debajo de la barra
	Numero        string  // "alfa 0.1.41", arriba a la derecha
	Detalle       string  // letra chica, para mandar por captura si algo falla
}

type zona struct {
	r     image.Rectangle
	hacer func()
}

type Ventana struct {
	// Mirar se llama en cada cuadro y devuelve qué mostrar.
	Mirar func() Vista
	// Salir termina el programa cuando devuelve true.
	Salir func() bool

	v        Vista
	e        float64 // píxeles por unidad de diseño
	zonas    []zona
	encima   int
	apretada int
	cuadro   int

	fondo                                   *ebiten.Image // portada y papel ya dibujados
	portada, papel, tilde, tildeNo, chapita *ebiten.Image
	impresa, negrita, mano, fileteada       *text.GoTextFaceSource
}

func imagen(n string) *ebiten.Image {
	d, err := arte.ReadFile("arte/" + n)
	if err != nil {
		panic(err)
	}
	i, _, err := image.Decode(bytes.NewReader(d))
	if err != nil {
		panic(err)
	}
	return ebiten.NewImageFromImage(i)
}

func fuente(n string) *text.GoTextFaceSource {
	d, err := arte.ReadFile("arte/" + n)
	if err != nil {
		panic(err)
	}
	f, err := text.NewGoTextFaceSource(bytes.NewReader(d))
	if err != nil {
		panic(err)
	}
	return f
}

func Icono() image.Image {
	d, _ := arte.ReadFile("arte/icono.png")
	i, _, err := image.Decode(bytes.NewReader(d))
	if err != nil {
		panic(err)
	}
	return i
}

func Nueva(mirar func() Vista, salir func() bool) *Ventana {
	return &Ventana{Mirar: mirar, Salir: salir, encima: -1, apretada: -1,
		portada: imagen("portada.jpg"), papel: imagen("papel.jpg"), chapita: imagen("chapita.png"),
		tilde: imagen("tilde.png"), tildeNo: imagen("tilde_no.png"),
		impresa: fuente("BarlowCondensed-Medium.ttf"), negrita: fuente("BarlowCondensed-SemiBold.ttf"),
		mano: fuente("Kalam-Bold.ttf"), fileteada: fuente("BerkshireSwash-Regular.ttf")}
}

func (w *Ventana) Layout(a, b int) (int, int) { panic("se usa LayoutF") }

func (w *Ventana) LayoutF(a, b float64) (float64, float64) {
	d := ebiten.Monitor().DeviceScaleFactor()
	w.e = a * d / Ancho
	return a * d, b * d
}

func (w *Ventana) Update() error {
	if w.Salir != nil && w.Salir() {
		return ebiten.Termination
	}
	w.cuadro++
	x, y := ebiten.CursorPosition()
	p := image.Pt(x, y)
	w.encima = -1
	for i, z := range w.zonas {
		if p.In(z.r) {
			w.encima = i
		}
	}
	if w.encima >= 0 {
		ebiten.SetCursorShape(ebiten.CursorShapePointer)
	} else {
		ebiten.SetCursorShape(ebiten.CursorShapeDefault)
	}
	if inpututil.IsMouseButtonJustPressed(ebiten.MouseButtonLeft) {
		w.apretada = w.encima
	}
	if inpututil.IsMouseButtonJustReleased(ebiten.MouseButtonLeft) {
		if w.apretada >= 0 && w.apretada == w.encima && w.apretada < len(w.zonas) {
			go w.zonas[w.apretada].hacer()
		}
		w.apretada = -1
	}
	if inpututil.IsKeyJustPressed(ebiten.KeyEnter) && w.v.Boton != "" && w.v.Accion != nil {
		go w.v.Accion()
	}
	return nil
}

func (w *Ventana) letra(f *text.GoTextFaceSource, tam float64) *text.GoTextFace {
	return &text.GoTextFace{Source: f, Size: tam * w.e}
}

func (w *Ventana) mide(s string, f *text.GoTextFaceSource, tam float64) float64 {
	return text.Advance(s, w.letra(f, tam)) / w.e
}

func (w *Ventana) escribir(d *ebiten.Image, s string, f *text.GoTextFaceSource, tam, x, y float64, c color.Color, al text.Align) {
	o := &text.DrawOptions{}
	o.GeoM.Translate(math.Round(x*w.e), math.Round(y*w.e))
	o.ColorScale.ScaleWithColor(c)
	o.PrimaryAlign = al
	text.Draw(d, s, w.letra(f, tam), o)
}

func (w *Ventana) renglones(s string, f *text.GoTextFaceSource, tam, ancho float64) (out []string) {
	for _, parr := range strings.Split(s, "\n") {
		r := ""
		for _, p := range strings.Fields(parr) {
			if r != "" && w.mide(r+" "+p, f, tam) > ancho {
				out = append(out, r)
				r = p
			} else {
				r = strings.TrimSpace(r + " " + p)
			}
		}
		out = append(out, r)
	}
	return
}

// recortar saca el medio de una ruta larga: importan el disco y la carpeta final.
func (w *Ventana) recortar(s string, f *text.GoTextFaceSource, tam, ancho float64) string {
	r := []rune(s)
	if w.mide(s, f, tam) <= ancho {
		return s
	}
	for n := len(r) - 1; n > 8; n-- {
		c := string(r[:n/3]) + "…" + string(r[len(r)-(n-n/3):])
		if w.mide(c, f, tam) <= ancho {
			return c
		}
	}
	return s
}

func (w *Ventana) caja(d *ebiten.Image, x, y, a, b float64, c color.Color) {
	vector.FillRect(d, float32(x*w.e), float32(y*w.e), float32(a*w.e), float32(b*w.e), c, true)
}

func (w *Ventana) marco(d *ebiten.Image, x, y, a, b, g float64, c color.Color) {
	vector.StrokeRect(d, float32(x*w.e), float32(y*w.e), float32(a*w.e), float32(b*w.e), float32(g*w.e), c, true)
}

func (w *Ventana) poner(d, i *ebiten.Image, x, y, a, b float64) {
	o := &ebiten.DrawImageOptions{Filter: ebiten.FilterLinear}
	s := i.Bounds().Size()
	o.GeoM.Scale(a*w.e/float64(s.X), b*w.e/float64(s.Y))
	o.GeoM.Translate(x*w.e, y*w.e)
	d.DrawImage(i, o)
}

func (w *Ventana) tocable(x, y, a, b float64, f func()) (encima, apretada bool) {
	w.zonas = append(w.zonas, zona{image.Rect(int(x*w.e), int(y*w.e), int((x+a)*w.e), int((y+b)*w.e)), f})
	i := len(w.zonas) - 1
	return i == w.encima, i == w.encima && i == w.apretada
}

const (
	papelY = 428.0
	izq    = 66.0
	der    = 934.0
)

func (w *Ventana) comanda(d *ebiten.Image) {
	const x0, x1, n = -4.0, 1004.0, 84
	for i := 3; i >= 0; i-- {
		var p vector.Path
		dy := float64(i) * -3
		p.MoveTo(float32(x0*w.e), float32((Alto+10)*w.e))
		for k := 0; k <= n; k++ {
			y := papelY + dy
			if k%2 == 0 {
				y += 9
			}
			p.LineTo(float32((x0+(x1-x0)*float64(k)/n)*w.e), float32(y*w.e))
		}
		p.LineTo(float32(x1*w.e), float32((Alto+10)*w.e))
		p.Close()
		if i > 0 { // sombra
			o := &vector.DrawPathOptions{AntiAlias: true}
			o.ColorScale.ScaleWithColor(color.NRGBA{0, 0, 0, 38})
			vector.FillPath(d, &p, nil, o)
			continue
		}
		mascara := ebiten.NewImage(d.Bounds().Dx(), d.Bounds().Dy())
		defer mascara.Deallocate()
		vector.FillPath(mascara, &p, nil, &vector.DrawPathOptions{AntiAlias: true})
		o := &ebiten.DrawImageOptions{Filter: ebiten.FilterLinear, Blend: ebiten.BlendSourceIn}
		o.GeoM.Scale(1.04*w.e, w.e)
		o.GeoM.Translate(-20*w.e, (papelY-10)*w.e)
		mascara.DrawImage(w.papel, o)
		d.DrawImage(mascara, nil)
	}
}

func (w *Ventana) boton(d *ebiten.Image, s string, x, y, a, b float64, f func()) {
	enc, apr := w.tocable(x, y, a, b, f)
	c := bordo
	if apr {
		c = color.NRGBA{0x65, 0x15, 0x12, 255}
		y += 2
	} else if enc {
		c = color.NRGBA{0x9d, 0x2a, 0x24, 255}
	}
	w.caja(d, x+3, y+5, a, b, color.NRGBA{0, 0, 0, 60})
	w.caja(d, x, y, a, b, c)
	w.marco(d, x+1.5, y+1.5, a-3, b-3, 3, oro)
	w.marco(d, x+7, y+7, a-14, b-14, 1.2, oro)
	tam := 38.0
	for tam > 20 && w.mide(s, w.fileteada, tam) > a-44 {
		tam--
	}
	_, h := text.Measure(s, w.letra(w.fileteada, tam), 0)
	ty := y + (b-h/w.e)/2 - 1
	w.escribir(d, s, w.fileteada, tam, x+a/2+1.5, ty+2, color.NRGBA{0x2a, 7, 5, 255}, text.AlignCenter)
	w.escribir(d, s, w.fileteada, tam, x+a/2, ty, crema, text.AlignCenter)
}

func (w *Ventana) Draw(d *ebiten.Image) {
	w.v = w.Mirar()
	v := &w.v
	w.zonas = w.zonas[:0]
	if t := d.Bounds().Size(); w.fondo == nil || w.fondo.Bounds().Size() != t {
		w.fondo = ebiten.NewImage(t.X, t.Y)
		w.poner(w.fondo, w.portada, 0, 0, Ancho, Ancho*9/16)
		w.comanda(w.fondo)
	}
	d.DrawImage(w.fondo, nil)

	y := papelY + 26
	c := tinta
	if v.Alerta {
		c = rojo
	}
	columna := der - izq
	if v.Boton != "" {
		columna = 560
	}
	w.escribir(d, v.Titulo, w.negrita, 33, izq, y, c, text.AlignStart)
	if v.Numero != "" {
		if v.Boton == "" {
			w.escribir(d, v.Numero, w.negrita, 22, der, y+9, rojo, text.AlignEnd)
		} else {
			w.escribir(d, v.Numero, w.negrita, 19, der-135, y+92, gris, text.AlignCenter)
		}
	}
	if v.Boton != "" {
		w.boton(d, v.Boton, der-270, y+8, 270, 76, v.Accion)
	}
	y += 45
	if v.Texto != "" {
		for _, r := range w.renglones(v.Texto, w.impresa, 21, columna) {
			w.escribir(d, r, w.impresa, 21, izq, y, tinta, text.AlignStart)
			y += 26
		}
	}
	if v.Carpeta != "" {
		y += 2
		w.escribir(d, w.recortar(v.Carpeta, w.mano, 22, columna), w.mano, 22, izq, y, birome, text.AlignStart)
		y += 33
		for x := izq; x < izq+columna; x += 6 {
			w.caja(d, x, y, 2.4, 2, tinta)
		}
		y += 8
	}
	if v.Casilla != nil {
		k := v.Casilla
		i := w.tildeNo
		if k.Marcada {
			i = w.tilde
		}
		w.poner(d, i, izq, y+3, 24, 24)
		w.escribir(d, k.Texto, w.impresa, 20, izq+32, y+2, tinta, text.AlignStart)
		w.tocable(izq, y, 32+w.mide(k.Texto, w.impresa, 20), 30, k.Cambiar)
	}
	if v.Barra {
		w.barra(d, y+16)
	}
	if v.Detalle != "" {
		w.escribir(d, w.recortar(v.Detalle, w.impresa, 15, columna), w.impresa, 15, izq, 594, gris, text.AlignStart)
	}
	x := izq
	for _, l := range v.Enlaces {
		a := w.mide(l.Texto, w.impresa, 19)
		enc, _ := w.tocable(x-5, 614, a+10, 32, l.Hacer)
		c := tinta
		if enc {
			c = rojo
		}
		w.escribir(d, l.Texto, w.impresa, 19, x, 617, c, text.AlignStart)
		w.caja(d, x, 641, a, 1.4, c)
		x += a + 30
	}
}

func (w *Ventana) barra(d *ebiten.Image, y float64) {
	v := &w.v
	const r = 17.0
	a := der - izq
	w.caja(d, izq, y-1.5, a, 3, color.NRGBA{0x26, 0x25, 0x45, 100})
	p := min(max(v.Progreso, 0), 1)
	x := izq + r + (a-2*r)*p
	if v.Progreso < 0 { // va y viene
		x = izq + r + (a-2*r)*(0.5-0.5*math.Cos(float64(w.cuadro)/20))
	} else {
		w.caja(d, izq, y-3.5, x-izq, 7, birome)
	}
	w.poner(d, w.chapita, x-r, y-r, 2*r, 2*r)
	w.escribir(d, v.Izq, w.impresa, 20, izq, y+22, tinta, text.AlignStart)
	w.escribir(d, v.Der, w.impresa, 20, der, y+22, tinta, text.AlignEnd)
}
