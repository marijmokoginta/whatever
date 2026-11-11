package ui

import (
	"bytes"
	"strings"
	"testing"
	"time"
)

func TestSpinnerWritesAndStops(t *testing.T) {
	var buf bytes.Buffer
	stop := StartSpinner(&buf, "Loading...")

	time.Sleep(150 * time.Millisecond)
	stop()

	out := buf.String()
	if !ansi.MatchString(out) {
		t.Errorf("spinner wrote no ANSI frames: %q", out)
	}
	if strings.Contains(out, "Loading...") == false {
		t.Errorf("spinner lost its label: %q", out)
	}
	if !strings.HasSuffix(out, "\r\x1b[2K") {
		t.Errorf("spinner did not clear its line: %q", out)
	}

	// Stopping twice must not panic or hang.
	stop()
}
