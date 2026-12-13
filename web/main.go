package main

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/subtle"
	"embed"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/gorilla/websocket"
)

//go:embed static/*
var ui embed.FS

const host = "127.0.0.1:8787"
const origin = "http://" + host

var key string
var mu sync.Mutex
var session string
var expires time.Time
var active string
var history []event
var terminals = map[*websocket.Conn]bool{}

type event struct{ Time, Action, Result string }

func secret() string {
	b := make([]byte, 32)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	return hex.EncodeToString(b)
}
func same(a, b string) bool { return a != "" && subtle.ConstantTimeCompare([]byte(a), []byte(b)) == 1 }
func authenticated(r *http.Request) bool {
	c, e := r.Cookie("ks_session")
	mu.Lock()
	defer mu.Unlock()
	return e == nil && same(session, c.Value) && time.Now().Before(expires)
}
func revoke() {
	session = ""
	for c := range terminals {
		c.Close()
	}
}
func reply(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(v)
}
func record(action, result string) {
	history = append([]event{{time.Now().Format("02/01 15:04:05"), action, result}}, history...)
	if len(history) > 80 {
		history = history[:80]
	}
	b, _ := json.Marshal(history)
	if err := os.WriteFile("state/ks-history.json", b, 0600); err != nil {
		log.Print(err)
	}
}
func run(limit time.Duration, mode string, in []byte) (string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), limit)
	defer cancel()
	cmd := exec.CommandContext(ctx, "python3", "web/ops.py", mode)
	cmd.SysProcAttr = &syscall.SysProcAttr{Setpgid: true}
	cmd.Cancel = func() error { return syscall.Kill(-cmd.Process.Pid, syscall.SIGKILL) }
	cmd.Stdin = bytes.NewReader(in)
	b, err := cmd.CombinedOutput()
	if ctx.Err() != nil {
		return "Tempo limite excedido", ctx.Err()
	}
	return strings.TrimSpace(string(b)), err
}

var queries = make(chan struct{}, 3)

func handler(w http.ResponseWriter, r *http.Request) {
	h := w.Header()
	h.Set("Cache-Control", "no-store")
	h.Set("X-Content-Type-Options", "nosniff")
	h.Set("Content-Security-Policy", "default-src 'self'; connect-src 'self' ws://"+host+"; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'")
	if r.Host != host || (r.Header.Get("Origin") != "" && r.Header.Get("Origin") != origin) {
		http.Error(w, "Origem inválida", 403)
		return
	}
	p := r.URL.Path
	if p == "/" || strings.HasPrefix(p, "/static/") {
		if p == "/" {
			p = "/static/index.html"
		}
		b, e := ui.ReadFile(strings.TrimPrefix(p, "/"))
		if e != nil {
			http.NotFound(w, r)
			return
		}
		http.ServeContent(w, r, p, time.Time{}, bytes.NewReader(b))
		return
	}
	if p == "/terminal" && r.Header.Get("Origin") == origin && authenticated(r) {
		terminal(w, r)
		return
	}
	if r.Method != "POST" || r.Header.Get("Origin") != origin || r.Header.Get("Content-Type") != "application/json" {
		http.Error(w, "Requisição inválida", 403)
		return
	}
	b, e := io.ReadAll(http.MaxBytesReader(w, r.Body, 4096))
	var data map[string]string
	if e != nil || json.Unmarshal(b, &data) != nil {
		http.Error(w, "JSON inválido", 400)
		return
	}
	if p == "/login" && same(key, data["key"]) {
		mu.Lock()
		revoke()
		session = secret()
		expires = time.Now().Add(8 * time.Hour)
		http.SetCookie(w, &http.Cookie{Name: "ks_session", Value: session, Path: "/", HttpOnly: true, SameSite: http.SameSiteStrictMode})
		mu.Unlock()
		reply(w, true)
		return
	}
	if !authenticated(r) {
		http.Error(w, "Entre com a chave local", 401)
		return
	}
	switch p {
	case "/logout":
		mu.Lock()
		revoke()
		mu.Unlock()
		reply(w, true)
	case "/history":
		mu.Lock()
		defer mu.Unlock()
		reply(w, map[string]any{"active": active, "events": history})
	case "/action":
		label, err := run(4*time.Second, "check", b)
		if err != nil || data["confirm"] != "CONFIRMAR" {
			http.Error(w, "Operação ou confirmação inválida", 400)
			return
		}
		mu.Lock()
		if active != "" {
			mu.Unlock()
			http.Error(w, "Há uma operação em andamento", 409)
			return
		}
		active = label
		record(label, "Em execução")
		mu.Unlock()
		go func() {
			out, err := run(45*time.Minute, "action", b)
			mu.Lock()
			defer mu.Unlock()
			if err != nil {
				record(label, "Falha · "+out)
			} else {
				record(label, "Concluída")
			}
			active = ""
		}()
		reply(w, true)
	case "/status", "/resources", "/logs":
		select {
		case queries <- struct{}{}:
			defer func() { <-queries }()
		default:
			http.Error(w, "Aguarde a consulta anterior", 429)
			return
		}
		out, err := run(25*time.Second, p[1:], b)
		if err != nil || !json.Valid([]byte(out)) {
			http.Error(w, "Consulta indisponível. Verifique o estado das VMs e da API.", 503)
			return
		}
		h.Set("Content-Type", "application/json")
		io.WriteString(w, out)
	default:
		http.NotFound(w, r)
	}
}
func terminal(w http.ResponseWriter, r *http.Request) {
	vm := r.URL.Query().Get("vm")
	ips := map[string]string{"ks-cp": "10", "ks-w1": "11", "ks-w2": "12"}
	if ips[vm] == "" {
		http.Error(w, "VM inválida", 400)
		return
	}
	up := websocket.Upgrader{}
	ws, e := up.Upgrade(w, r, nil)
	if e != nil {
		return
	}
	defer ws.Close()
	mu.Lock()
	cookie, _ := r.Cookie("ks_session")
	if len(terminals) >= 3 || cookie == nil || !same(session, cookie.Value) {
		mu.Unlock()
		return
	}
	terminals[ws] = true
	record("SSH "+vm, "Conectando")
	deadline := expires
	mu.Unlock()
	defer func() { mu.Lock(); delete(terminals, ws); mu.Unlock() }()
	ctx, cancel := context.WithDeadline(r.Context(), deadline)
	defer cancel()
	cmd := exec.CommandContext(ctx, "ssh", "-tt", "-oBatchMode=yes", "-oConnectTimeout=8", "-oStrictHostKeyChecking=yes", "-oUserKnownHostsFile=state/ks-known", "-i", "state/ks.key", "student@192.168.160."+ips[vm], "export TERM=xterm-256color; stty rows 24 cols 80; exec bash -il")
	in, _ := cmd.StdinPipe()
	out, _ := cmd.StdoutPipe()
	cmd.Stderr = cmd.Stdout
	if cmd.Start() != nil {
		return
	}
	ws.SetReadLimit(65536)
	go func() {
		defer cancel()
		for {
			ws.SetReadDeadline(time.Now().Add(20 * time.Minute))
			_, msg, err := ws.ReadMessage()
			if err != nil {
				return
			}
			if _, err = in.Write(msg); err != nil {
				return
			}
		}
	}()
	buf := make([]byte, 8192)
	for {
		n, err := out.Read(buf)
		if n > 0 {
			ws.SetWriteDeadline(time.Now().Add(10 * time.Second))
			if ws.WriteMessage(websocket.BinaryMessage, buf[:n]) != nil {
				break
			}
		}
		if err != nil {
			break
		}
	}
	cancel()
	cmd.Wait()
}
func main() {
	dir, err := os.UserConfigDir()
	if err != nil {
		log.Fatal(err)
	}
	dir = filepath.Join(dir, "ks-lab")
	if err = os.MkdirAll(dir, 0700); err != nil {
		log.Fatal(err)
	}
	f := filepath.Join(dir, "token")
	if _, err = os.Stat(f); os.IsNotExist(err) {
		if err = os.WriteFile(f, []byte(secret()+"\n"), 0600); err != nil {
			log.Fatal(err)
		}
	}
	b, err := os.ReadFile(f)
	key = strings.TrimSpace(string(b))
	if err != nil || len(key) != 64 {
		log.Fatal("Chave inválida")
	}
	b, _ = os.ReadFile("state/ks-history.json")
	json.Unmarshal(b, &history)
	fmt.Println("Kubestronaut Lab", origin)
	server := http.Server{Addr: host, Handler: http.HandlerFunc(handler), ReadHeaderTimeout: 5 * time.Second, ReadTimeout: 10 * time.Second, IdleTimeout: 45 * time.Second}
	log.Fatal(server.ListenAndServe())
}
