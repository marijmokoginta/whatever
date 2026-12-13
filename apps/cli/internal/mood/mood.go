// Package mood holds the product-level mood presets (CONTRACTS §2) and the
// presentation theme attached to each one. The API only knows categories.
package mood

import (
	"strings"

	"github.com/m2code/whatever/apps/cli/internal/quote"
)

// Mood mirrors the mobile MoodPreset. The CLI picks one per run.
type Mood struct {
	ID          string
	Label       string
	Description string
	LoadingCopy string
	Categories  []string
}

var (
	Fuck = Mood{
		ID:          "fuck",
		Label:       "FUCK",
		Description: "Life's being difficult.",
		LoadingCopy: "Finding the words you might need...",
		Categories:  []string{"love", "relationships", "life", "fear", "truth", "wisdom", "philosophy"},
	}
	ThankGod = Mood{
		ID:          "thank_god",
		Label:       "THANK GOD",
		Description: "Something feels right.",
		LoadingCopy: "A little reminder of the good things...",
		Categories:  []string{"faith", "happiness", "inspirational", "success", "courage", "nature"},
	}
	GuessWhat = Mood{
		ID:          "guess_what",
		Label:       "GUESS WHAT",
		Description: "Surprise me.",
		LoadingCopy: "Let's see what life has for you...",
		Categories:  quote.All,
	}
)

// All is the selector order. Default is used when there is no usable TTY.
var (
	All     = []Mood{Fuck, ThankGod, GuessWhat}
	Default = GuessWhat
)

// ByID returns the mood with the given ID, ignoring case and padding.
func ByID(id string) (Mood, bool) {
	id = strings.ToLower(strings.TrimSpace(id))
	for _, m := range All {
		if m.ID == id {
			return m, true
		}
	}
	return Mood{}, false
}

// IDs returns the mood IDs in selector order for user-facing help text.
func IDs() []string {
	ids := make([]string, 0, len(All))
	for _, m := range All {
		ids = append(ids, m.ID)
	}
	return ids
}

// Theme is the accent used for the selector highlight, author line, hairline
// and cached marker. Explicit hex only: no adaptive colours, so nothing ever
// queries the terminal background.
type Theme struct {
	Accent string
}

// Accents are mid-tone on purpose: each keeps >= 3:1 contrast against both a
// pure white and a pure black terminal, so the same hex works without ever
// probing the user's background.
var themes = map[string]Theme{
	Fuck.ID:      {Accent: "#C26058"}, // burgundy / coral  4.1:1 white, 5.1:1 black
	ThankGod.ID:  {Accent: "#688C64"}, // sage              3.8:1 white, 5.5:1 black
	GuessWhat.ID: {Accent: "#6872D4"}, // lavender-blue     4.3:1 white, 4.9:1 black
}

// ThemeFor returns the accent for id, falling back to Default's accent.
func ThemeFor(id string) Theme {
	if t, ok := themes[id]; ok {
		return t
	}
	return themes[Default.ID]
}
