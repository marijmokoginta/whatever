package ui

import (
	"fmt"
	"io"
	"sync"
	"time"
)

// frames is a hand-rolled braille spinner. Bubbles' spinner pulls in bubbletea,
// whose package init probes the terminal (OSC 11 + DSR) and stalls startup for
// seconds on TTYs that never answer.
var frames = []string{"⣾", "⣽", "⣻", "⢿", "⡿", "⣟", "⣯", "⣷"}

const frameInterval = 100 * time.Millisecond

// StartSpinner animates a spinner on w (a TTY) and returns a synchronous stop
// function. Only call this when ANSI output is safe; the request is never
// blocked by the animation.
func StartSpinner(w io.Writer, label string) (stop func()) {
	done := make(chan struct{})
	finished := make(chan struct{})

	go func() {
		defer close(finished)
		ticker := time.NewTicker(frameInterval)
		defer ticker.Stop()

		for i := 0; ; i++ {
			fmt.Fprintf(w, "\r\x1b[2K%s %s", frames[i%len(frames)], label)
			select {
			case <-done:
				fmt.Fprint(w, "\r\x1b[2K")
				return
			case <-ticker.C:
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
