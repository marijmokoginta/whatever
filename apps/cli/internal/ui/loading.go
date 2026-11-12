package ui

import (
	"fmt"
	"io"
	"strings"
	"sync"
	"time"

	"charm.land/bubbles/v2/spinner"
	"github.com/charmbracelet/lipgloss"
)

// loading owns the single spinner line. It drives the Bubbles spinner model
// synchronously instead of running a second tea program: the caller must be
// able to stop it the instant the request returns, and content must never wait
// on the animation.
type loading struct {
	spinner spinner.Model
	label   string
	accent  string
}

func newLoading(label, accent string) loading {
	// The spinner's own style comes from lipgloss v2 (bubbles v2); the line is
	// wrapped in lipgloss v1 here so the rest of the CLI keeps one styling lib.
	return loading{
		spinner: spinner.New(spinner.WithSpinner(spinner.Dot)),
		label:   label,
		accent:  accent,
	}
}

// frame advances one spinner tick and returns the rendered line.
func (l loading) frame() string {
	line := strings.TrimSpace(l.spinner.View()) + " " + l.label
	if l.accent == "" {
		return line
	}
	return lipgloss.NewStyle().Foreground(lipgloss.Color(l.accent)).Render(line)
}

// next advances the frame counter and returns the updated model.
func (l loading) next() loading {
	l.spinner, _ = l.spinner.Update(spinner.TickMsg{ID: l.spinner.ID()})
	return l
}

// StartLoading paints label with a spinner on w (a TTY) and returns an
// idempotent stop that clears the line and waits for the writer to finish.
func StartLoading(w io.Writer, label, accent string) (stop func()) {
	l := newLoading(label, accent)
	interval := l.spinner.Spinner.FPS
	if interval <= 0 {
		interval = 100 * time.Millisecond
	}

	done := make(chan struct{})
	finished := make(chan struct{})

	go func() {
		defer close(finished)
		ticker := time.NewTicker(interval)
		defer ticker.Stop()

		fmt.Fprintf(w, "\r\x1b[2K%s", l.frame())
		for {
			select {
			case <-done:
				fmt.Fprint(w, "\r\x1b[2K")
				return
			case <-ticker.C:
				l = l.next()
				fmt.Fprintf(w, "\r\x1b[2K%s", l.frame())
			}
		}
	}()

	var once sync.Once
	return func() {
		once.Do(func() {
			close(done)
			<-finished
		})
	}
}
