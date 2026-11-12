package mood

import (
	"strings"
	"testing"

	tea "charm.land/bubbletea/v2"
)

func key(s string) tea.KeyPressMsg {
	switch s {
	case "enter":
		return tea.KeyPressMsg{Code: tea.KeyEnter}
	case "esc":
		return tea.KeyPressMsg{Code: tea.KeyEsc}
	case "ctrl+c":
		return tea.KeyPressMsg{Code: 'c', Mod: tea.ModCtrl}
	case "up":
		return tea.KeyPressMsg{Code: tea.KeyUp}
	case "down":
		return tea.KeyPressMsg{Code: tea.KeyDown}
	case "tab":
		return tea.KeyPressMsg{Code: tea.KeyTab}
	case " ":
		return tea.KeyPressMsg{Code: tea.KeySpace, Text: " "}
	default:
		return tea.KeyPressMsg{Code: rune(s[0]), Text: s}
	}
}

// press feeds one key and returns the updated selector.
func press(t *testing.T, s Selector, k string) Selector {
	t.Helper()
	next, _ := s.Update(key(k))
	sel, ok := next.(Selector)
	if !ok {
		t.Fatalf("Update returned %T", next)
	}
	return sel
}

func TestSelectorStartsOnFirstMood(t *testing.T) {
	s := NewSelector(false)
	if s.cursor != 0 || s.moods[0].ID != "fuck" {
		t.Fatalf("initial cursor = %d on %q", s.cursor, s.moods[s.cursor].ID)
	}
	if _, ok := s.Chosen(); ok {
		t.Fatal("no mood should be chosen before Enter")
	}
}

func TestSelectorNavigationWraps(t *testing.T) {
	s := NewSelector(false)
	if got := press(t, s, "down").cursor; got != 1 {
		t.Errorf("down from 0 → %d, want 1", got)
	}
	if got := press(t, press(t, s, "down"), "down").cursor; got != 2 {
		t.Errorf("down from 1 → %d, want 2", got)
	}
	// Down from the last mood wraps to the first.
	if got := press(t, press(t, press(t, s, "down"), "down"), "down").cursor; got != 0 {
		t.Errorf("down from last → %d, want 0", got)
	}
	// Up from the first wraps to the last.
	if got := press(t, s, "up").cursor; got != len(All)-1 {
		t.Errorf("up from first → %d, want %d", got, len(All)-1)
	}
	// vim keys behave the same.
	if got := press(t, s, "j").cursor; got != 1 {
		t.Errorf("j → %d, want 1", got)
	}
	if got := press(t, s, "k").cursor; got != len(All)-1 {
		t.Errorf("k → %d, want %d", got, len(All)-1)
	}
}

func TestSelectorEnterConfirmsHighlightedMood(t *testing.T) {
	s := press(t, NewSelector(false), "down")
	next, cmd := s.Update(key("enter"))
	sel := next.(Selector)

	chosen, ok := sel.Chosen()
	if !ok || chosen.ID != "thank_god" {
		t.Fatalf("chosen = %+v, ok = %v", chosen, ok)
	}
	if cmd == nil {
		t.Error("Enter should quit the program")
	}
	if sel.View().Content != "" {
		t.Errorf("view should be empty while quitting, got %q", sel.View().Content)
	}
}

func TestSelectorEscAndCtrlCQuitWithoutMood(t *testing.T) {
	for _, k := range []string{"esc", "ctrl+c"} {
		sel := NewSelector(true)
		next, cmd := sel.Update(key(k))
		got := next.(Selector)
		if _, ok := got.Chosen(); ok {
			t.Errorf("%s returned a mood", k)
		}
		if cmd == nil {
			t.Errorf("%s should quit the program", k)
		}
		if got.View().Content != "" {
			t.Errorf("%s left the menu on screen: %q", k, got.View().Content)
		}
	}
}

func TestSelectorIgnoresOtherKeys(t *testing.T) {
	s := NewSelector(false)
	for _, k := range []string{"x", " ", "tab"} {
		next, cmd := s.Update(key(k))
		got := next.(Selector)
		if cmd != nil {
			t.Errorf("%q produced a command", k)
		}
		if got.cursor != 0 {
			t.Errorf("%q moved the cursor to %d", k, got.cursor)
		}
		if _, ok := got.Chosen(); ok {
			t.Errorf("%q chose a mood", k)
		}
	}
}

func TestSelectorViewListsEveryMoodWithDescription(t *testing.T) {
	view := NewSelector(false).View().Content
	for _, m := range All {
		if !strings.Contains(view, m.Label) || !strings.Contains(view, m.Description) {
			t.Errorf("view missing %s: %q", m.ID, view)
		}
	}
	if !strings.Contains(view, "› FUCK") {
		t.Errorf("first mood not highlighted: %q", view)
	}
	if strings.Contains(view, "\x1b[") {
		t.Errorf("colour-off view contains ANSI: %q", view)
	}
	if strings.HasSuffix(view, "\n") {
		t.Errorf("view has a trailing newline: %q", view)
	}
}

func TestSelectorViewShowsNavigationHints(t *testing.T) {
	view := NewSelector(false).View().Content
	for _, hint := range []string{"move", "enter pick", "esc quit"} {
		if !strings.Contains(view, hint) {
			t.Errorf("view missing hint %q: %q", hint, view)
		}
	}
}

func TestSelectorViewAppliesInset(t *testing.T) {
	view := NewSelector(false).WithInset(2, 4).View().Content
	if !strings.HasPrefix(view, "\n\n") {
		t.Errorf("view is missing the top margin: %q", view)
	}
	for _, line := range strings.Split(strings.TrimPrefix(view, "\n\n"), "\n") {
		if line == "" {
			continue
		}
		if !strings.HasPrefix(line, "    ") {
			t.Errorf("line is not left-padded: %q", line)
		}
	}
}

func TestSelectorViewSpacesMoodsApart(t *testing.T) {
	lines := strings.Split(NewSelector(false).View().Content, "\n")
	blank := 0
	for _, line := range lines {
		if line == "" {
			blank++
		}
	}
	// One spacer between moods plus one before the hint line.
	if want := len(All); blank != want {
		t.Errorf("blank lines = %d, want %d:\n%s", blank, want, strings.Join(lines, "\n"))
	}
	for i := 1; i < len(lines); i++ {
		if strings.Contains(lines[i], "FUCK") || strings.Contains(lines[i], "THANK GOD") {
			if lines[i-1] != "" {
				t.Errorf("mood label on line %d has no spacer above it", i)
			}
		}
	}
}
