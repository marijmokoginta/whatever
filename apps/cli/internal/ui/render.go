// Package ui renders the quote block and the optional loading spinner.
package ui

import (
	"io"
	"strings"

	"github.com/charmbracelet/lipgloss"

	"github.com/m2code/whatever/apps/cli/internal/domain"
)

// Options controls presentation. Color off means no ANSI at all.
type Options struct {
	Color       bool
	ASCII       bool // TERM=dumb: use ASCII hyphen instead of an em dash
	Width       int  // terminal width; 0 means 80
	Translation *domain.Translation
}

var (
	authorStyle      = lipgloss.NewStyle().Foreground(lipgloss.Color("250"))
	separatorStyle   = lipgloss.NewStyle().Foreground(lipgloss.Color("240"))
	translationStyle = lipgloss.NewStyle().Foreground(lipgloss.Color("245")).Italic(true)
	cachedStyle      = lipgloss.NewStyle().Foreground(lipgloss.Color("240"))
)

// Render prints the content-first quote block: wrapped original, right-aligned
// author, then the translation below a hairline. Labels are never printed.
// Nothing is truncated.
func Render(w io.Writer, q domain.Quote, opt Options) error {
	width := opt.Width
	if width <= 0 {
		width = 80
	}
	wrapWidth := min(80, width-4)
	if wrapWidth < 20 {
		wrapWidth = 20
	}

	dash := "—"
	if opt.ASCII {
		dash = "-"
	}

	textWidth := wrapWidth - 2 // room for the surrounding quotes
	if textWidth < 10 {
		textWidth = 10
	}
	lines := wrap(q.Content, textWidth)
	lines[0] = `"` + lines[0]
	lines[len(lines)-1] += `"`

	var b strings.Builder
	for _, line := range lines {
		b.WriteString(line)
		b.WriteString("\n")
	}

	if author := strings.TrimSpace(q.Author); author != "" {
		sig := dash + " " + author
		pad := wrapWidth - lipgloss.Width(sig)
		if pad < 0 {
			pad = 0
		}
		b.WriteString(strings.Repeat(" ", pad))
		b.WriteString(colorize(sig, authorStyle, opt.Color))
		b.WriteString("\n")
	}

	if tr := opt.Translation; tr != nil && strings.TrimSpace(tr.Content) != "" {
		b.WriteString("\n")
		rule := strings.Repeat("─", wrapWidth)
		if opt.ASCII {
			rule = strings.Repeat("-", wrapWidth)
		}
		b.WriteString(colorize(rule, separatorStyle, opt.Color))
		b.WriteString("\n")
		for _, line := range wrap(tr.Content, wrapWidth) {
			b.WriteString(colorize(line, translationStyle, opt.Color))
			b.WriteString("\n")
		}
	}

	if q.Source == domain.SourceCache {
		marker := "offline · cached"
		if opt.ASCII {
			marker = "offline - cached"
		}
		b.WriteString(colorize(marker, cachedStyle, opt.Color))
		b.WriteString("\n")
	}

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
