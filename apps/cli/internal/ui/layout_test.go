package ui

import "testing"

func TestInsetDefaultsAndShrinks(t *testing.T) {
	cases := []struct {
		width, height int
		want          Inset
	}{
		{100, 40, Inset{Top: 2, Bottom: 2, Left: 4, Right: 4}},
		{80, 0, Inset{Top: 2, Bottom: 2, Left: 4, Right: 4}},
		{0, 0, Inset{Top: 2, Bottom: 2, Left: 4, Right: 4}},
		{60, 24, Inset{Top: 2, Bottom: 2, Left: 4, Right: 4}},
		{59, 24, Inset{Top: 2, Bottom: 2, Left: 2, Right: 2}},
		{50, 24, Inset{Top: 2, Bottom: 2, Left: 2, Right: 2}},
		{39, 24, Inset{Top: 2, Bottom: 2, Left: 1, Right: 1}},
		{30, 24, Inset{Top: 2, Bottom: 2, Left: 1, Right: 1}},
		{80, 12, Inset{Top: 2, Bottom: 2, Left: 4, Right: 4}},
		{80, 11, Inset{Top: 1, Bottom: 1, Left: 4, Right: 4}},
		{80, 10, Inset{Top: 1, Bottom: 1, Left: 4, Right: 4}},
		{30, 10, Inset{Top: 1, Bottom: 1, Left: 1, Right: 1}},
	}
	for _, c := range cases {
		if got := InsetFor(c.width, c.height); got != c.want {
			t.Errorf("InsetFor(%d, %d) = %+v, want %+v", c.width, c.height, got, c.want)
		}
	}
}

func TestContentWidthCapsAndFits(t *testing.T) {
	cases := []struct {
		width int
		inset Inset
		want  int
	}{
		{80, Inset{}, 80},
		{80, DefaultInset, 72},
		{200, DefaultInset, maxLineWidth},
		{50, InsetFor(50, 24), 46},
		{5, InsetFor(5, 10), 3},
		{0, Inset{}, 80},
	}
	for _, c := range cases {
		if got := ContentWidth(c.width, c.inset); got != c.want {
			t.Errorf("ContentWidth(%d, %+v) = %d, want %d", c.width, c.inset, got, c.want)
		}
	}
}
