// Programa servidor imita en esta máquina a las descargas de GitHub, para probar el launcher.
//
//	servidor <carpeta> [KB por segundo por conexión]
//
// La versión que figura como última es la que diga <carpeta>/ultima (por ejemplo v0.1.41).
package main

import (
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

type lento struct {
	http.ResponseWriter
	kb int
}

func (l lento) Write(b []byte) (int, error) {
	time.Sleep(time.Duration(len(b)) * time.Second / time.Duration(l.kb<<10))
	return l.ResponseWriter.Write(b)
}

func main() {
	dir, kb := os.Args[1], 0
	if len(os.Args) > 2 {
		kb, _ = strconv.Atoi(os.Args[2])
	}
	h := http.StripPrefix("/download/", http.FileServer(http.Dir(dir)))
	log.Fatal(http.ListenAndServe("127.0.0.1:8377", http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		log.Println(r.URL.Path, r.Header.Get("Range"))
		if f, ok := strings.CutPrefix(r.URL.Path, "/latest/download/"); ok {
			v, err := os.ReadFile(filepath.Join(dir, "ultima"))
			if err != nil {
				http.NotFound(w, r)
				return
			}
			http.Redirect(w, r, "/download/"+strings.TrimSpace(string(v))+"/"+f, http.StatusFound)
			return
		}
		if kb > 0 {
			w = lento{w, kb}
		}
		h.ServeHTTP(w, r)
	})))
}
