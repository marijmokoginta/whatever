// Package ui renders the quote block, the inset layout and the mood loading line.
package ui

import (
	"io"
	"strings"

	"github.com/charmbracelet/lipgloss"

	"github.com/m2code/whatever/apps/cli/internal/domain"
	"github.com/m2code/whatever/apps/cli/internal/mood"
)

// Options controls presentation. Color off means no ANSI at all; a zero Inset
// means no padding (pipes, --plain, TERM=dumb).
type Options struct {
	Color       bool
	ASCII       bool // TERM=dumb: use ASCII punctuation instead of em dash/ellipsis
	Width       int  // terminal width; 0 means 80
	Inset       Inset
	Theme       mood.Theme
	Translation *domain.Translation
}

var translationStyle = lipgloss.NewStyle().Foreground(lipgloss.Color("245")).Italic(true)

// Render prints the content-first quote block: wrapped original, right-aligned
// author, then the translation below a hairline. Labels are never printed.
// Nothing is truncated. The mood changes only the accent.
func Render(w io.Writer, q domain.Quote, opt Options) error {
	width := opt.Width
	if width <= 0 {
		width = 80
	}
	contentWidth := ContentWidth(width, opt.Inset)

	accent := opt.Theme.Accent
	if accent == "" {
		accent = mood.ThemeFor(mood.Default.ID).Accent
	}
	accentStyle := lipgloss.NewStyle().Foreground(lipgloss.Color(accent))

	dash := "—"
	if opt.ASCII {
		dash = "-"
	}

	// Room for the surrounding quotes.
	textWidth := contentWidth - 2
	if textWidth < 1 {
		textWidth = 1
	}
	lines := wrap(q.Content, textWidth)
	lines[0] = `"` + lines[0]
	lines[len(lines)-1] += `"`

	indent := strings.Repeat(" ", opt.Inset.Left)
	var b strings.Builder
	b.WriteString(strings.Repeat("\n", opt.Inset.Top))
	for _, line := range lines {
		b.WriteString(indent + line + "\n")
	}

	if author := strings.TrimSpace(q.Author); author != "" {
		sig := dash + " " + author
		pad := contentWidth - lipgloss.Width(sig)
		if pad < 0 {
			pad = 0
		}
		b.WriteString(indent + strings.Repeat(" ", pad))
		b.WriteString(colorize(sig, accentStyle, opt.Color))
		b.WriteString("\n")
	}

	if tr := opt.Translation; tr != nil && strings.TrimSpace(tr.Content) != "" {
		b.WriteString("\n")
		rule := strings.Repeat("─", contentWidth)
		if opt.ASCII {
			rule = strings.Repeat("-", contentWidth)
		}
		b.WriteString(indent + colorize(rule, accentStyle, opt.Color) + "\n")
		for _, line := range wrap(tr.Content, contentWidth) {
			b.WriteString(indent + colorize(line, translationStyle, opt.Color) + "\n")
		}
	}

	if q.Source == domain.SourceCache {
		marker := "offline · cached"
		if opt.ASCII {
			marker = "offline - cached"
		}
		b.WriteString(indent + colorize(marker, accentStyle, opt.Color) + "\n")
	}

	b.WriteString(strings.Repeat("\n", opt.Inset.Bottom))

	_, err := io.WriteString(w, b.String())
	return err
}

func colorize(s string, style lipgloss.Style, on bool) string {
	if !on {
		return s
	}
	return style.Render(s)
}

// wrap breaks text into lines of at most limit display cells, never splitting
// a word. Words longer than the limit overflow rather than truncate.
func wrap(text string, limit int) []string {
	var out []string
	for _, para := range strings.Split(text, "\n") {
		words := strings.Fields(para)
		if len(words) == 0 {
			continue
		}
		line := words[0]
		for _, word := range words[1:] {
			if lipgloss.Width(line)+1+lipgloss.Width(word) <= limit {
				line += " " + word
				continue
			}
			out = append(out, line)
			line = word
		}
		out = append(out, line)
	}
	if len(out) == 0 {
		out = append(out, "")
	}
	return out
}
