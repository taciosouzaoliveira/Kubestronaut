package main

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestAccess(t *testing.T) {
	session = secret()
	expires = time.Now().Add(time.Minute)
	for _, tc := range []struct {
		host, origin, path string
		auth               bool
		status             int
	}{
		{host, origin, "/history", false, 401},
		{host, "http://localhost:8888", "/history", true, 403},
		{"invalid", origin, "/history", true, 403},
		{host, origin, "/history", true, 200},
		{host, origin, "/terminal?vm=other", true, 400},
	} {
		r := httptest.NewRequest("POST", tc.path, strings.NewReader("{}"))
		r.Host = tc.host
		r.Header.Set("Origin", tc.origin)
		r.Header.Set("Content-Type", "application/json")
		if tc.auth {
			r.AddCookie(&http.Cookie{Name: "ks_session", Value: session})
		}
		w := httptest.NewRecorder()
		handler(w, r)
		if w.Code != tc.status {
			t.Errorf("%s: %d", tc.path, w.Code)
		}
	}
}
