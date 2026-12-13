package mood

import (
	"slices"
	"testing"

	"github.com/m2code/whatever/apps/cli/internal/quote"
)

func TestMoodsMatchContract(t *testing.T) {
	cases := []struct {
		mood        Mood
		label       string
		description string
		loading     string
		categories  []string
	}{
		{Fuck, "FUCK", "Life's being difficult.", "Finding the words you might need...",
			[]string{"love", "relationships", "life", "fear", "truth", "wisdom", "philosophy"}},
		{ThankGod, "THANK GOD", "Something feels right.", "A little reminder of the good things...",
			[]string{"faith", "happiness", "inspirational", "success", "courage", "nature"}},
		{GuessWhat, "GUESS WHAT", "Surprise me.", "Let's see what life has for you...", quote.All},
	}

	if len(All) != len(cases) {
		t.Fatalf("All has %d moods, want %d", len(All), len(cases))
	}
	for _, c := range cases {
		if c.mood.Label != c.label {
			t.Errorf("%s label = %q, want %q", c.mood.ID, c.mood.Label, c.label)
		}
		if c.mood.Description != c.description {
			t.Errorf("%s description = %q, want %q", c.mood.ID, c.mood.Description, c.description)
		}
		if c.mood.LoadingCopy != c.loading {
			t.Errorf("%s loading copy = %q, want %q", c.mood.ID, c.mood.LoadingCopy, c.loading)
		}
		if !slices.Equal(c.mood.Categories, c.categories) {
			t.Errorf("%s categories = %v, want %v", c.mood.ID, c.mood.Categories, c.categories)
		}
	}

	ids := make([]string, 0, len(All))
	for _, m := range All {
		ids = append(ids, m.ID)
	}
	if !slices.Equal(ids, []string{"fuck", "thank_god", "guess_what"}) {
		t.Errorf("All order = %v", ids)
	}
	if Default.ID != "guess_what" {
		t.Errorf("Default = %q, want guess_what", Default.ID)
	}
}

func TestByIDAndIDs(t *testing.T) {
	for _, want := range All {
		got, ok := ByID(want.ID)
		if !ok || got.ID != want.ID {
			t.Errorf("ByID(%q) = %+v, %v; want %q mood", want.ID, got, ok, want.ID)
		}
	}
	for id, want := range map[string]string{
		"  Thank_God ": "thank_god",
		"GUESS_WHAT":   "guess_what",
		"Fuck":         "fuck",
	} {
		got, ok := ByID(id)
		if !ok || got.ID != want {
			t.Errorf("ByID(%q) = %+v, %v; want %q mood", id, got, ok, want)
		}
	}
	for _, id := range []string{"", "  ", "bogus"} {
		if got, ok := ByID(id); ok {
			t.Errorf("ByID(%q) = %+v, want not found", id, got)
		}
	}
	if got, want := IDs(), []string{"fuck", "thank_god", "guess_what"}; !slices.Equal(got, want) {
		t.Errorf("IDs() = %v, want %v", got, want)
	}
}

func TestThemeForFallsBackToGuessWhat(t *testing.T) {
	want := ThemeFor("guess_what").Accent
	for _, id := range []string{"", "nope", "THANK_GOD"} {
		if got := ThemeFor(id).Accent; got != want {
			t.Errorf("ThemeFor(%q) = %q, want %q", id, got, want)
		}
	}
}

func TestThemesAreDistinctExplicitHex(t *testing.T) {
	seen := map[string]string{}
	for _, m := range All {
		theme := ThemeFor(m.ID)
		if len(theme.Accent) != 7 || theme.Accent[0] != '#' {
			t.Fatalf("%s accent = %q, want #RRGGBB", m.ID, theme.Accent)
		}
		if other, ok := seen[theme.Accent]; ok {
			t.Fatalf("%s and %s share accent %q", m.ID, other, theme.Accent)
		}
		seen[theme.Accent] = m.ID
	}
	if got := ThemeFor("unknown"); got != ThemeFor(Default.ID) {
		t.Errorf("unknown theme = %+v, want default", got)
	}
}
