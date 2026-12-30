package main

import (
	"errors"
	"log"
	"os"
	"path/filepath"
	"runtime"
	"syscall"
	"time"
	"unsafe"

	"github.com/go-ole/go-ole"
	"github.com/ncruces/zenity"
	"golang.org/x/sys/windows"
)

// unico deja abierto un solo launcher; si ya hay uno, lo trae al frente.
func unico(esperar bool) bool {
	n, _ := windows.UTF16PtrFromString(`Local\LaCuentaPorFavorLauncher`)
	for i := 0; ; i++ {
		h, err := windows.CreateMutex(nil, false, n)
		if err != windows.ERROR_ALREADY_EXISTS {
			return true // queda tomado hasta que se cierre el programa
		}
		windows.CloseHandle(h)
		if !esperar || i > 50 {
			break
		}
		time.Sleep(200 * time.Millisecond)
	}
	u := windows.NewLazySystemDLL("user32.dll")
	t, _ := windows.UTF16PtrFromString(titulo)
	w, _, _ := u.NewProc("FindWindowW").Call(0, uintptr(unsafe.Pointer(t)))
	if w != 0 {
		u.NewProc("ShowWindow").Call(w, 9) // SW_RESTORE
		u.NewProc("SetForegroundWindow").Call(w)
	}
	return false
}

func avisar(s string) { zenity.Error(s, zenity.Title(nombre)) }

// abrir muestra una carpeta o una página como si se le hiciera doble clic.
func abrir(que string) {
	p, _ := windows.UTF16PtrFromString(que)
	if err := windows.ShellExecute(0, nil, p, nil, nil, windows.SW_SHOWNORMAL); err != nil {
		log.Println("abrir:", err)
	}
}

func pedirCarpeta(desde string) string {
	for { // si no existe, el cuadro arranca en cualquier lado: se sube hasta una que exista
		if s, err := os.Stat(desde); err == nil && s.IsDir() || filepath.Dir(desde) == desde {
			break
		}
		desde = filepath.Dir(desde)
	}
	// Dueña: esta misma ventana, así el cuadro no queda escondido atrás
	mia, _, _ := windows.NewLazySystemDLL("user32.dll").NewProc("GetForegroundWindow").Call()
	d, err := zenity.SelectFile(zenity.Attach(mia), zenity.Modal(), zenity.Directory(), zenity.Title("¿Dónde guardo el juego?"), zenity.Filename(desde+`\`))
	if err != nil {
		return ""
	}
	return d
}

func rutaAtajo() (string, error) {
	d, err := windows.KnownFolderPath(windows.FOLDERID_Desktop, 0)
	return filepath.Join(d, nombre+".lnk"), err
}

func existeAtajo() bool {
	p, err := rutaAtajo()
	if err == nil {
		_, err = os.Stat(p)
	}
	return err == nil
}

func borrarAtajo() error {
	p, err := rutaAtajo()
	if err == nil {
		err = os.Remove(p)
	}
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	return err
}

// crearAtajo deja en el escritorio un acceso directo común de Windows (interfaz IShellLinkW). Sin
// ícono, Windows usa el del programa.
func crearAtajo(destino, icono string) error {
	donde, err := rutaAtajo()
	if err != nil {
		return err
	}
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	if err := ole.CoInitializeEx(0, ole.COINIT_APARTMENTTHREADED); err == nil {
		defer ole.CoUninitialize()
	}
	l, err := ole.CreateInstance(ole.NewGUID("{00021401-0000-0000-C000-000000000046}"), ole.NewGUID("{000214F9-0000-0000-C000-000000000046}"))
	if err != nil {
		return err
	}
	defer l.Release()
	for _, x := range []struct {
		metodo int
		texto  string
	}{{20, destino}, {9, filepath.Dir(destino)}, {7, nombre}, {17, icono}} { // SetPath, SetWorkingDirectory, SetDescription, SetIconLocation
		if err := llamar(l, x.metodo, x.texto, 0); err != nil {
			return err
		}
	}
	var f *ole.IUnknown
	if err := l.PutQueryInterface(ole.NewGUID("{0000010B-0000-0000-C000-000000000046}"), &f); err != nil { // IPersistFile
		return err
	}
	defer f.Release()
	return llamar(f, 6, donde, 1) // Save
}

// llamar usa el método número n de un objeto de Windows; el que no lleva segundo dato lo ignora.
func llamar(o *ole.IUnknown, n int, texto string, dato uintptr) error {
	t, err := windows.UTF16PtrFromString(texto)
	if err != nil {
		return err
	}
	tabla := (*[32]uintptr)(unsafe.Pointer(o.RawVTable))
	if hr, _, _ := syscall.SyscallN(tabla[n], uintptr(unsafe.Pointer(o)), uintptr(unsafe.Pointer(t)), dato); int32(hr) < 0 {
		return ole.NewError(hr)
	}
	return nil
}
