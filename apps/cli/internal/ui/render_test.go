package ui

import (
	"bytes"
	"regexp"
	"strings"
	"testing"

	"github.com/charmbracelet/lipgloss"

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

func translation(content string) *domain.Translation {
	return &domain.Translation{Content: content, TargetLanguage: "id", Provider: "azure"}
}

func TestRenderPlainHasNoANSIOrLabels(t *testing.T) {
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
	for _, label := range []string{"CATEGORY:", "SOURCE:", "ORIGINAL", "TRANSLATED"} {
		if strings.Contains(out, label) {
			t.Errorf("output contains %q: %q", label, out)
		}
	}
	if strings.Contains(out, "·") {
		t.Errorf("ASCII mode uses a middle dot: %q", out)
	}
}

func TestRenderContentFirstWithTranslation(t *testing.T) {
	out := render(t, domain.Quote{
		Content: "Be kind.",
		Author:  "Someone",
	}, Options{ASCII: true, Width: 80, Translation: translation("Jadilah baik.")})

	plain := ansi.ReplaceAllString(out, "")
	orig := strings.Index(plain, `"Be kind."`)
	author := strings.Index(plain, "- Someone")
	tr := strings.Index(plain, "Jadilah baik.")
	if orig < 0 || author < 0 || tr < 0 {
		t.Fatalf("missing block: %q", plain)
	}
	if !(orig < author && author < tr) {
		t.Errorf("wrong order: %q", plain)
	}
	if strings.Contains(plain, "Jadilah") && !strings.Contains(plain, "-") {
		t.Errorf("missing hairline separator: %q", plain)
	}
}

func TestRenderCachedMarkerOnlyForCache(t *testing.T) {
	cached := render(t, domain.Quote{Content: "x", Source: domain.SourceCache}, Options{ASCII: true, Width: 80})
	if !strings.Contains(cached, "offline - cached") {
		t.Errorf("missing cache marker: %q", cached)
	}

	fresh := render(t, domain.Quote{Content: "x", Source: domain.SourceAPINinjas}, Options{ASCII: true, Width: 80})
	if strings.Contains(fresh, "cached") {
		t.Errorf("fresh quote has a cache marker: %q", fresh)
	}
}

func TestRenderOmitsEmptyAuthor(t *testing.T) {
	out := render(t, domain.Quote{Content: "No author here"}, Options{ASCII: true, Width: 80})
	lines := strings.Split(strings.TrimRight(out, "\n"), "\n")
	if len(lines) != 1 {
		t.Fatalf("empty author should produce one line, got %q", out)
	}
}

func TestRenderWrapsBothBlocksWithoutTruncation(t *testing.T) {
	content := strings.Repeat("kindness ", 20) + "end"
	out := render(t, domain.Quote{Content: strings.TrimSpace(content)},
		Options{Width: 40, Translation: translation(strings.Repeat("kemurahan ", 20) + "akhir")})
	plain := ansi.ReplaceAllString(out, "")

	if !strings.Contains(plain, "end") || !strings.Contains(plain, "akhir") {
		t.Fatalf("content truncated: %q", plain)
	}
	for _, line := range strings.Split(strings.TrimRight(plain, "\n"), "\n") {
		if w := lipgloss.Width(line); w > 36 {
			t.Errorf("line exceeds wrap width (%d): %q", w, line)
		}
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

func TestRenderTranslationOnlyBelowHairline(t *testing.T) {
	out := render(t, domain.Quote{Content: "q", Author: "a"},
		Options{ASCII: true, Width: 30, Translation: translation("terjemahan")})
	lines := strings.Split(strings.TrimRight(out, "\n"), "\n")
	// original, author, blank, hairline, translation
	if len(lines) != 5 {
		t.Fatalf("unexpected layout: %q", lines)
	}
	if strings.Trim(lines[3], "-") != "" || lines[3] == "" {
		t.Errorf("expected an ASCII hairline, got %q", lines[3])
	}
	if lines[4] != "terjemahan" {
		t.Errorf("translation line = %q", lines[4])
	}
}

func TestRenderNeverPrintsSecrets(t *testing.T) {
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
