package ui

import (
	"bytes"
	"regexp"
	"strings"
	"testing"

	"github.com/m2code/whatever/apps/cli/internal/domain"
)

var ansi = regexp.MustCompile(`\x1b\[`)

func render(t *testing.T, q domain.Quote, opt Options) string {
	t.Helper()
	var buf bytes.Buffer
	if err := Render(&buf, q, opt); err != nil {
		t.Fatalf("Render: %v", err)
	}
	return buf.String()
}

func TestRenderPlainHasNoANSI(t *testing.T) {
	out := render(t, domain.Quote{
		Content:    "Be kind, for everyone you meet is fighting a hard battle.",
		Author:     "Ian Maclaren",
		Categories: []string{"life"},
		Source:     domain.SourceAPINinjas,
	}, Options{Color: false, ASCII: true, Width: 80})

	if ansi.MatchString(out) {
		t.Fatalf("plain output contains ANSI: %q", out)
	}
	if !strings.Contains(out, "Be kind") || !strings.Contains(out, "- Ian Maclaren") {
		t.Errorf("missing content/author: %q", out)
	}
	if !strings.Contains(out, "CATEGORY: LIFE - SOURCE: API NINJAS") {
		t.Errorf("missing footer: %q", out)
	}
	if strings.Contains(out, "·") {
		t.Errorf("ASCII mode uses a middle dot: %q", out)
	}
}

func TestRenderCachedMarker(t *testing.T) {
	out := render(t, domain.Quote{Content: "x", Categories: []string{"wisdom"}, Source: domain.SourceCache},
		Options{ASCII: true, Width: 80})
	if !strings.Contains(out, "SOURCE: CACHE") {
		t.Errorf("missing cache marker: %q", out)
	}
}

func TestRenderOmitsEmptyAuthor(t *testing.T) {
	out := render(t, domain.Quote{Content: "No author here", Categories: []string{"life"}, Source: domain.SourceAPINinjas},
		Options{ASCII: true, Width: 80})
	lines := strings.Split(strings.TrimRight(out, "\n"), "\n")
	if len(lines) != 2 {
		t.Fatalf("empty author should produce two lines, got %q", out)
	}
	if !strings.Contains(lines[1], "SOURCE: API NINJAS") {
		t.Errorf("unexpected second line: %q", lines[1])
	}
}

func TestRenderWrapsWithoutTruncation(t *testing.T) {
	content := strings.Repeat("kindness ", 20) + "end"
	out := render(t, domain.Quote{Content: strings.TrimSpace(content)}, Options{Width: 40})
	plain := ansi.ReplaceAllString(out, "")

	if !strings.Contains(plain, "end") {
		t.Fatalf("content truncated: %q", plain)
	}
	lines := strings.Split(strings.TrimRight(plain, "\n"), "\n")
	for _, line := range lines {
		if w := len([]rune(line)); w > 40 {
			t.Errorf("line exceeds width (%d): %q", w, line)
		}
	}
	if strings.Contains(plain, "  ") {
		t.Errorf("word split or double space: %q", plain)
	}
	if !strings.HasPrefix(plain, `"`) {
		t.Errorf("missing opening quote: %q", plain)
	}
}

func TestRenderLongWordOverflowsNotSplits(t *testing.T) {
	word := strings.Repeat("a", 60)
	out := render(t, domain.Quote{Content: "see " + word}, Options{Width: 40})
	plain := ansi.ReplaceAllString(out, "")
	if !strings.Contains(plain, word) {
		t.Fatalf("long word was split or truncated: %q", plain)
	}
}

func TestRenderNeverPrintsSecrets(t *testing.T) {
	// Render only sees the quote; a key-looking token in author must still render
	// as-is, and no implicit config/secret is ever added.
	out := render(t, domain.Quote{Content: "q", Author: "author"}, Options{Width: 80})
	if strings.Contains(out, "api_key") || strings.Contains(out, "X-Api-Key") {
		t.Fatalf("render leaked config material: %q", out)
	}
}

func TestWidthFloor(t *testing.T) {
	out := render(t, domain.Quote{Content: "short"}, Options{Width: 5})
	if strings.TrimSpace(out) == "" {
		t.Fatal("degenerate width produced nothing")
	}
}
