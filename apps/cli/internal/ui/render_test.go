package ui

import (
	"bytes"
	"regexp"
	"strings"
	"testing"

	"github.com/charmbracelet/lipgloss"
	"github.com/muesli/termenv"

	"github.com/m2code/whatever/apps/cli/internal/domain"
	"github.com/m2code/whatever/apps/cli/internal/mood"
)

var ansi = regexp.MustCompile("\x1b\\[[0-9;]*m")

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
	markerLines := 0
	for _, line := range strings.Split(strings.TrimRight(cached, "\n"), "\n") {
		if strings.Contains(line, "cached") {
			markerLines++
		}
	}
	if markerLines != 1 {
		t.Errorf("cache marker spans %d lines: %q", markerLines, cached)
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
		Options{Width: 40, Inset: Inset{Left: 4, Right: 4},
			Translation: translation(strings.Repeat("kemurahan ", 20) + "akhir")})
	plain := ansi.ReplaceAllString(out, "")

	if !strings.Contains(plain, "end") || !strings.Contains(plain, "akhir") {
		t.Fatalf("content truncated: %q", plain)
	}
	for _, line := range strings.Split(strings.TrimRight(plain, "\n"), "\n") {
		if w := lipgloss.Width(strings.TrimPrefix(line, "    ")); w > 32 {
			t.Errorf("line exceeds content width (%d): %q", w, line)
		}
	}
	if !strings.Contains(plain, `"`) {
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

func TestRenderInsetPadsOnlyWhenSet(t *testing.T) {
	q := domain.Quote{Content: "Be kind.", Author: "Someone", Source: domain.SourceCache}
	plain := render(t, q, Options{ASCII: true, Width: 80})
	if strings.HasPrefix(plain, "\n") || strings.HasSuffix(plain, "\n\n") {
		t.Errorf("zero inset should not pad: %q", plain)
	}

	inset := render(t, q, Options{ASCII: true, Width: 80, Inset: DefaultInset})
	lines := strings.Split(inset, "\n")
	if len(lines) < 4 || lines[0] != "" || lines[1] != "" {
		t.Fatalf("missing top inset: %q", lines)
	}
	if !strings.HasPrefix(inset, "\n\n") || !strings.HasSuffix(inset, "\n\n\n") {
		t.Errorf("missing 2-row inset: %q", inset)
	}
	for _, line := range lines[2:] {
		if line == "" {
			continue
		}
		if !strings.HasPrefix(line, "    ") {
			t.Errorf("line missing left inset: %q", line)
		}
	}
}

// accentSeq is the SGR prefix lipgloss actually emits for a hex accent.
func accentSeq(hex string) string {
	styled := lipgloss.NewStyle().Foreground(lipgloss.Color(hex)).Render("x")
	return styled[:strings.Index(styled, "x")]
}

func TestRenderThemesShareStructureButChangeAccent(t *testing.T) {
	prev := lipgloss.ColorProfile()
	lipgloss.SetColorProfile(termenv.TrueColor)
	t.Cleanup(func() { lipgloss.SetColorProfile(prev) })

	q := domain.Quote{Content: "Be kind.", Author: "Someone", Source: domain.SourceCache}

	var structure string
	for _, m := range mood.All {
		theme := mood.ThemeFor(m.ID)
		out := render(t, q, Options{Color: true, ASCII: true, Width: 80, Theme: theme})

		if !strings.Contains(out, accentSeq(theme.Accent)) {
			t.Errorf("%s: accent %s not rendered: %q", m.ID, theme.Accent, out)
		}
		for _, label := range []string{"ORIGINAL", "TRANSLATED", "CATEGORY", "SOURCE"} {
			if strings.Contains(out, label) {
				t.Errorf("%s: output contains %q", m.ID, label)
			}
		}

		plain := ansi.ReplaceAllString(out, "")
		if !strings.Contains(plain, `"Be kind."`) || !strings.Contains(plain, "- Someone") ||
			!strings.Contains(plain, "offline - cached") {
			t.Errorf("%s: wrong structure: %q", m.ID, plain)
		}
		if structure == "" {
			structure = plain
			continue
		}
		if plain != structure {
			t.Errorf("%s renders differently from the others:\n%q\n%q", m.ID, plain, structure)
		}
	}
}

func TestRenderNeverExceedsNarrowTerminals(t *testing.T) {
	q := domain.Quote{
		ID:      "q",
		Content: "Some things fall apart so better things can fall together, and that is fine.",
		Author:  "Unknown",
		Source:  domain.SourceCache,
	}
	for _, width := range []int{20, 24, 30, 39, 40, 59, 60} {
		inset := InsetFor(width, 24)
		out := render(t, q, Options{ASCII: true, Width: width, Inset: inset})
		for _, line := range strings.Split(out, "\n") {
			if got := lipgloss.Width(line); got > width {
				t.Errorf("width %d: line is %d cells: %q", width, got, line)
			}
		}
	}
}
