package translation

import (
	"slices"
	"testing"
)

func TestRegistryExactMembership(t *testing.T) {
	want := []string{
		"id", "en", "ms", "zh-Hans", "ja", "ko", "hi", "ar", "th", "vi",
		"es", "pt", "fr", "de", "it", "nl", "pl", "ru", "tr", "uk",
	}
	if !slices.Equal(Codes(), want) {
		t.Fatalf("registry = %v, want %v", Codes(), want)
	}
	if Default != "id" {
		t.Errorf("default = %q, want id", Default)
	}
}

func TestValid(t *testing.T) {
	tests := []struct {
		code string
		want bool
	}{
		{"id", true},
		{"zh-Hans", true},
		{"uk", true},
		{"", false},
		{"xx", false},
		{"zh-hans", false},
		{"ID", false},
		{"pt-BR", false},
	}
	for _, tt := range tests {
		if got := Valid(tt.code); got != tt.want {
			t.Errorf("Valid(%q) = %v, want %v", tt.code, got, tt.want)
		}
	}
}
