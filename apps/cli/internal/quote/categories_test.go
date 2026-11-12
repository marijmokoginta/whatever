package quote

import (
	"slices"
	"strings"
	"testing"
)

func TestRegistry(t *testing.T) {
	if len(All) != 20 {
		t.Fatalf("registry has %d categories, want 20", len(All))
	}
	seen := map[string]bool{}
	for _, c := range All {
		if c == "" || c != strings.ToLower(c) {
			t.Fatalf("bad category %q", c)
		}
		if seen[c] {
			t.Fatalf("duplicate category %q", c)
		}
		seen[c] = true
	}
}

func TestRandomCategoryInRegistry(t *testing.T) {
	for range 100 {
		if c := RandomCategory(); !slices.Contains(All, c) {
			t.Fatalf("random category %q not in registry", c)
		}
	}
}

func TestRandomFromStaysInPool(t *testing.T) {
	pool := []string{"love", "fear", "truth"}
	seen := map[string]bool{}
	for range 100 {
		c := RandomFrom(pool)
		if !slices.Contains(pool, c) {
			t.Fatalf("RandomFrom returned %q, outside %v", c, pool)
		}
		seen[c] = true
	}
	if len(seen) < 2 {
		t.Errorf("RandomFrom always returned %v", seen)
	}
}

func TestNormalizeCategories(t *testing.T) {
	got := NormalizeCategories([]string{" Life ", "LIFE", "", "freedom", "life"})
	want := []string{"freedom", "life"}
	if !slices.Equal(got, want) {
		t.Errorf("got %v, want %v", got, want)
	}
	if got := NormalizeCategories(nil); len(got) != 0 {
		t.Errorf("nil input = %v, want empty", got)
	}
}
