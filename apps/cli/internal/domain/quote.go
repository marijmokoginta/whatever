// Package domain holds the shared quote model and its cache identity rules.
package domain

import (
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"strings"
	"time"
)

// Source records where a quote came from. Cache is a presentation-time value.
type Source string

const (
	SourceAPINinjas Source = "api_ninjas"
	SourceCache     Source = "cache"
)

// Quote mirrors CONTRACTS §1.
type Quote struct {
	ID         string
	Content    string
	Author     string
	Work       *string
	Categories []string
	Source     Source
	FetchedAt  time.Time
	LastSeenAt time.Time
}

// NormalizedContent applies CONTRACTS §5: collapse whitespace, lowercase,
// then strip one leading and one trailing ASCII or curly quote.
func NormalizedContent(s string) string {
	s = strings.Join(strings.Fields(s), " ")
	s = strings.ToLower(s)

	switch {
	case strings.HasPrefix(s, `"`):
		s = s[1:]
	case strings.HasPrefix(s, "“"):
		s = strings.TrimPrefix(s, "“")
	}
	switch {
	case strings.HasSuffix(s, `"`):
		s = s[:len(s)-1]
	case strings.HasSuffix(s, "”"):
		s = strings.TrimSuffix(s, "”")
	}
	return s
}

// ContentHash is the cache identity key.
func ContentHash(content string) string {
	sum := sha256.Sum256([]byte(NormalizedContent(content)))
	return hex.EncodeToString(sum[:])
}

// NewID returns a UUID v4 generated locally on fetch.
func NewID() string {
	var b [16]byte
	rand.Read(b[:]) // crypto/rand never returns an error (Go 1.24+)
	b[6] = b[6]&0x0f | 0x40
	b[8] = b[8]&0x3f | 0x80
	return fmt.Sprintf("%x-%x-%x-%x-%x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16])
}
