package ui

import (
	"bytes"
	"strings"
	"testing"
	"time"

	"charm.land/bubbles/v2/spinner"
	"github.com/charmbracelet/lipgloss"
	"github.com/m2code/whatever/apps/cli/internal/mood"
	"github.com/muesli/termenv"
)

func TestLoadingFrameAdvances(t *testing.T) {
	l := newLoading("Loading...", "")
	first := l.frame()
	second := l.next().frame()
	if first == second {
		t.Errorf("spinner did not advance: %q", first)
	}
	if !strings.Contains(first, "Loading...") {
		t.Errorf("frame lost the label: %q", first)
	}
}

func TestLoadingUsesMoodCopy(t *testing.T) {
	for _, m := range mood.All {
		l := newLoading(m.LoadingCopy, mood.ThemeFor(m.ID).Accent)
		if !strings.Contains(l.frame(), m.LoadingCopy) {
			t.Errorf("%s: frame %q missing %q", m.ID, l.frame(), m.LoadingCopy)
		}
	}
}

func TestLoadingStartsStopsAndClears(t *testing.T) {
	var buf bytes.Buffer
	stop := StartLoading(&buf, "Finding the words you might need...", "")

	time.Sleep(150 * time.Millisecond)
	stop()

	out := buf.String()
	if !strings.Contains(out, "\x1b[2K") {
		t.Errorf("loading line wrote no ANSI frames: %q", out)
	}
	if !strings.Contains(out, "Finding the words you might need...") {
		t.Errorf("loading line lost its copy: %q", out)
	}
	if !strings.HasSuffix(out, "\r\x1b[2K") {
		t.Errorf("loading line was not cleared: %q", out)
	}

	// Stopping twice must not panic or hang.
	stop()
}

func TestLoadingFrameUsesMoodAccent(t *testing.T) {
	prev := lipgloss.ColorProfile()
	lipgloss.SetColorProfile(termenv.TrueColor)
	t.Cleanup(func() { lipgloss.SetColorProfile(prev) })

	l := newLoading("A little reminder...", mood.ThemeFor(mood.ThankGod.ID).Accent)
	if !strings.Contains(l.frame(), "38;2;104;140;100") {
		t.Errorf("frame lost the accent: %q", l.frame())
	}
}

func TestLoadingSpinnerIsBubbles(t *testing.T) {
	if got := newLoading("x", "").spinner.Spinner; len(got.Frames) != len(spinner.Dot.Frames) {
		t.Errorf("unexpected spinner: %v", got)
	}
}
