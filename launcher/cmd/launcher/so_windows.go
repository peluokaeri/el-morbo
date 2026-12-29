package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"time"
	"unsafe"

	"github.com/go-ole/go-ole"
	"github.com/go-ole/go-ole/oleutil"
	"github.com/ncruces/zenity"
	"golang.org/x/sys/windows"
)

var mutex windows.Handle

// unico deja abierto un solo launcher; si ya hay uno, lo trae al frente.
func unico(esperar bool) bool {
	n, _ := windows.UTF16PtrFromString(`Local\LaCuentaPorFavorLauncher`)
	for i := 0; ; i++ {
		h, err := windows.CreateMutex(nil, false, n)
		if err != windows.ERROR_ALREADY_EXISTS {
			mutex = h
			return true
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

func soltarUnico() {
	if mutex != 0 {
		windows.CloseHandle(mutex)
		mutex = 0
	}
}

func avisar(s string) { zenity.Error(s, zenity.Title(nombre)) }

func abrir(dir string) { exec.Command("explorer.exe", dir).Start() }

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

func rutaAtajo() string {
	d, err := windows.KnownFolderPath(windows.FOLDERID_Desktop, 0)
	if err != nil {
		return ""
	}
	return filepath.Join(d, nombre+".lnk")
}

func existeAtajo() bool {
	_, err := os.Stat(rutaAtajo())
	return err == nil
}

func crearAtajo(destino string) error {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	if err := ole.CoInitializeEx(0, ole.COINIT_APARTMENTTHREADED); err == nil {
		defer ole.CoUninitialize()
	}
	o, err := oleutil.CreateObject("WScript.Shell")
	if err != nil {
		return err
	}
	defer o.Release()
	sh, err := o.QueryInterface(ole.IID_IDispatch)
	if err != nil {
		return err
	}
	defer sh.Release()
	v, err := oleutil.CallMethod(sh, "CreateShortcut", rutaAtajo())
	if err != nil {
		return err
	}
	l := v.ToIDispatch()
	defer l.Release()
	for _, p := range [][2]string{{"TargetPath", destino}, {"WorkingDirectory", filepath.Dir(destino)}, {"Description", nombre}} {
		if _, err := oleutil.PutProperty(l, p[0], p[1]); err != nil {
			return err
		}
	}
	_, err = oleutil.CallMethod(l, "Save")
	return err
}
