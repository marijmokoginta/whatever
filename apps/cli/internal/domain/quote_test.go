package domain

import (
	"strings"
	"testing"
)

func TestNormalizedContent(t *testing.T) {
	cases := []struct{ in, want string }{
		{"  Hello   world  ", "hello world"},
		{"tabs\tand\nnewlines", "tabs and newlines"},
		{"“Be kind.”", "be kind."},
		{`"Already quoted"`, "already quoted"},
		{`""double""`, `"double"`},
		{"ПРИВЕТ МИР", "привет мир"},
		{"Ünïcode  CASE", "ünïcode case"},
		{"", ""},
		{"   ", ""},
		{"“unbalanced", "unbalanced"},
		// Parity fixtures shared with apps/mobile/test/domain/quote_identity_test.dart.
		{"”Hello”", "”hello"},
		{"“Hello“", "hello“"},
		{"Hello\u0085World", "hello world"},
		{"\ufeffHello", "\ufeffhello"},
	}
	for _, c := range cases {
		if got := NormalizedContent(c.in); got != c.want {
			t.Errorf("NormalizedContent(%q) = %q, want %q", c.in, got, c.want)
		}
	}
}

func TestContentHash(t *testing.T) {
	a := ContentHash("  Be  KIND. ")
	b := ContentHash(`“be kind.”`)

	if len(a) != 64 {
		t.Fatalf("hash length = %d, want 64", len(a))
	}
	if a != b {
		t.Errorf("equivalent content hashed differently: %q vs %q", a, b)
	}
	if ContentHash("be kind") == ContentHash("be cruel") {
		t.Error("different content produced the same hash")
	}
}

func TestNewID(t *testing.T) {
	id := NewID()
	if len(id) != 36 || strings.Count(id, "-") != 4 {
		t.Fatalf("not a UUID: %q", id)
	}
	if id[14] != '4' {
		t.Errorf("not UUID v4: %q", id)
	}
	if NewID() == id {
		t.Error("IDs are not unique")
	}
}
