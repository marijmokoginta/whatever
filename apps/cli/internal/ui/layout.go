package ui

// Inset is the empty border around the quote block. It is all zero when the
// output is not a TTY, so pipes and `--plain` stay clean (CONTRACTS §9).
type Inset struct {
	Top, Bottom, Left, Right int
}

const maxLineWidth = 80

// DefaultInset is the full padding on a roomy terminal: 2 rows, 4 columns.
var DefaultInset = Inset{Top: 2, Bottom: 2, Left: 4, Right: 4}

// InsetFor shrinks the padding as the terminal gets smaller. A width or height
// of 0 means "unknown" and keeps the default.
func InsetFor(width, height int) Inset {
	in := DefaultInset
	switch {
	case width > 0 && width < 40:
		in.Left, in.Right = 1, 1
	case width > 0 && width < 60:
		in.Left, in.Right = 2, 2
	}
	if height > 0 && height < 12 {
		in.Top, in.Bottom = 1, 1
	}
	return in
}

// ContentWidth is the usable text width inside the inset: capped at 80 cells so
// long lines stay readable, and never wider than the terminal minus padding, so
// a narrow window cannot overflow horizontally.
func ContentWidth(width int, in Inset) int {
	if width <= 0 {
		width = 80
	}
	w := min(width-in.Left-in.Right, maxLineWidth)
	if w < 1 {
		w = 1
	}
	return w
}
