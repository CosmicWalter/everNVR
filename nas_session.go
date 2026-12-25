package main

import (
	"crypto/hmac"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"net/http"
	"strconv"
	"strings"
	"time"
)

const (
	sessionCookie = "evernvr_session"
	sessionLife   = 30 * 24 * time.Hour
)

func (b *bridge) paired(r *http.Request) bool {
	return subtle.ConstantTimeCompare([]byte(r.Header.Get("Authorization")), []byte("Bearer "+b.token)) == 1
}

func (b *bridge) sessionValue(expires string, r *http.Request) string {
	mac := hmac.New(sha256.New, []byte(b.token))
	mac.Write([]byte("evernvr-session-v1\n" + r.Host + "\n" + expires))
	return expires + "." + base64.RawURLEncoding.EncodeToString(mac.Sum(nil))
}

func (b *bridge) authorized(r *http.Request) bool {
	if b.paired(r) {
		return true
	}
	if !b.nas || r.Header.Get("Authorization") != "" {
		return false
	}
	cookie, err := r.Cookie(sessionCookie)
	if err != nil {
		return false
	}
	expires, _, _ := strings.Cut(cookie.Value, ".")
	deadline, err := strconv.ParseInt(expires, 10, 64)
	return err == nil && deadline > time.Now().Unix() &&
		subtle.ConstantTimeCompare([]byte(cookie.Value), []byte(b.sessionValue(expires, r))) == 1
}

func (b *bridge) serveSession(w http.ResponseWriter, r *http.Request, origin, localOrigin string) {
	if origin != localOrigin {
		http.Error(w, "请在录像主机页面配对", http.StatusForbidden)
		return
	}
	cookie := &http.Cookie{
		Name: sessionCookie, Path: "/api/", HttpOnly: true,
		SameSite: http.SameSiteStrictMode, Secure: r.TLS != nil,
	}
	switch r.Method {
	case http.MethodPost:
		if !b.paired(r) {
			http.Error(w, "配对码无效", http.StatusUnauthorized)
			return
		}
		expires := time.Now().Add(sessionLife)
		cookie.Value = b.sessionValue(strconv.FormatInt(expires.Unix(), 10), r)
		cookie.MaxAge = int(sessionLife.Seconds())
	case http.MethodDelete:
		cookie.MaxAge = -1
	default:
		w.Header().Set("Allow", "POST, DELETE")
		w.WriteHeader(http.StatusMethodNotAllowed)
		return
	}
	http.SetCookie(w, cookie)
	w.WriteHeader(http.StatusNoContent)
}
