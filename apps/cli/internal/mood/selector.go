package mood

import (
	"io"
	"strings"

	tea "charm.land/bubbletea/v2"
	"github.com/charmbracelet/lipgloss"
)

// Selector is the inline mood picker (CONTRACTS §2). It is a pure tea.Model:
// no I/O, no terminal probing, no alternate screen.
type Selector struct {
	moods    []Mood
	cursor   int
	color    bool
	top      int
	left     int
	chosen   *Mood
	quitting bool
}

// NewSelector starts on the first mood (fuck). Navigation wraps.
func NewSelector(color bool) Selector {
	return Selector{moods: All, color: color}
}

// WithInset pads the prompt like the quote block so the picker never sits on
// the terminal edge. Zero means no padding.
func (s Selector) WithInset(top, left int) Selector {
	s.top, s.left = top, left
	return s
}

// Init implements tea.Model.
func (s Selector) Init() tea.Cmd { return nil }

// Update implements tea.Model: ↑/k and ↓/j wrap, Enter confirms, Esc and
// Ctrl+C quit without a selection. Any other key is ignored.
func (s Selector) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	key, ok := msg.(tea.KeyPressMsg)
	if !ok {
		return s, nil
	}
	switch key.String() {
	case "up", "k":
		s.cursor = (s.cursor + len(s.moods) - 1) % len(s.moods)
	case "down", "j":
		s.cursor = (s.cursor + 1) % len(s.moods)
	case "enter":
		chosen := s.moods[s.cursor]
		s.chosen = &chosen
		s.quitting = true
		return s, tea.Quit
	case "esc", "ctrl+c":
		s.quitting = true
		return s, tea.Quit
	}
	return s, nil
}

// View lists the moods with the highlighted one in its accent. It is empty
// while quitting so the inline renderer erases the menu instead of leaving it
// above the quote.
func (s Selector) View() tea.View {
	if s.quitting {
		return tea.NewView("")
	}

	pad := strings.Repeat(" ", s.left)
	lines := make([]string, 0, len(s.moods)*3)
	for i, m := range s.moods {
		label := s.paint("  "+m.Label, "", false)
		if i == s.cursor {
			label = s.paint("› "+m.Label, ThemeFor(m.ID).Accent, true)
		}
		lines = append(lines,
			pad+label,
			pad+s.paint("   "+m.Description, "245", false),
		)
		if i < len(s.moods)-1 {
			lines = append(lines, "") // spacer between moods
		}
	}
	lines = append(lines, "", pad+s.paint("↑↓ move · enter pick · esc quit", "245", false))
	return tea.NewView(strings.Repeat("\n", s.top) + strings.Join(lines, "\n"))
}

// Chosen reports the confirmed mood; false means the user quit.
func (s Selector) Chosen() (Mood, bool) {
	if s.chosen == nil {
		return Mood{}, false
	}
	return *s.chosen, true
}

func (s Selector) paint(text, accent string, bold bool) string {
	if !s.color {
		return text
	}
	style := lipgloss.NewStyle()
	if accent != "" {
		style = style.Foreground(lipgloss.Color(accent))
	}
	if bold {
		style = style.Bold(true)
	}
	return style.Render(text)
}

// RunSelector shows the picker on out (a TTY) reading keys from in. It returns
// the confirmed mood, or ok=false when the user pressed Esc/Ctrl+C — a quit is
// not an error.
//
// Bubble Tea v1 runs lipgloss.HasDarkBackground() in its package init
// (tea_init.go), which sends OSC 11 and waits up to termenv.OSCTimeout (5 s).
// Measured: first paint is ~5 s on a TTY that never answers (plain `script`, a
// serial console, TERM=linux) and ~20 ms when the terminal answers; a non-TTY
// stdout never probes at all (termStatusReport bails out). It cannot be
// prevented from outside the dependency without forking it, and v2 drops the
// workaround, so the rule here is simply: never call it ourselves. Everything
// we render uses explicit hex accents and the terminal's own foreground, so no
// other background/foreground query is ever made.
func RunSelector(in io.Reader, out io.Writer, color bool, top, left int) (Mood, bool, error) {
	final, err := tea.NewProgram(NewSelector(color).WithInset(top, left),
		tea.WithInput(in),
		tea.WithOutput(out),
	).Run()
	if err != nil {
		return Mood{}, false, err
	}
	sel, ok := final.(Selector)
	if !ok {
		return Mood{}, false, nil
	}
	m, ok := sel.Chosen()
	return m, ok, nil
}
