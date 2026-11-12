# Design System

Editorial, print-like, low-chrome. Type does the work; borders are hairlines,
corners are either soft (14) or pill. No shadows, no gradients, no blur.
Implementation: `apps/mobile/lib/app/theme`, `lib/core/design_system`.

## Palettes

A mood is a palette. Palettes never auto-invert: there is no dark-mode switch
and no alternative theme. Home and Settings always use `neutral`.

| Token | neutral | fuck | thank_god | guess_what |
|---|---|---|---|---|
| background | `#F1ECE2` | `#191614` | `#F3EEDF` | `#171F33` |
| surface | `#FAF6EE` | `#231F1B` | `#FBF7ED` | `#202A42` |
| ink | `#171512` | `#F2ECE4` | `#2A2C25` | `#EFEDF7` |
| muted | `#5F5A51` | `#B7ABA0` | `#5B6153` | `#ADA8C4` |
| accent | `#7A4B51` | `#D08A91` | `#47603F` | `#BCAAF2` |
| hairline | `#D5CCBC` | `#3A332D` | `#DAD2BE` | `#333F5C` |

Roles:

| Token | Use |
|---|---|
| background | Scaffold behind everything. |
| surface | Cards, inputs, filled areas. |
| ink | Quote text, titles, primary icons, enabled labels. |
| muted | Descriptions, metadata, footer, hints. |
| accent | Filled primary button, mood label, badge border/text, attribution rule, focused input border. |
| hairline | 1 px cards borders, dividers, ghost button border, icon button ring. |

`moodPaletteFor(id)` maps `fuck`, `thank_god`, `guess_what`; anything else,
including `neutral`, falls back to neutral. Adding a mood requires adding a
palette branch.

## Typography

Two variable fonts, both bundled in `assets/fonts`:

| Family | Role | Weights used |
|---|---|---|
| PlayfairDisplay | Quotes, headlines, wordmark, card labels | 400, 500, 600 |
| Manrope | All UI text, labels, metadata, buttons | 400, 600, 700 |

Weight is set via `fontVariations: FontVariation('wght', w)`. Do not use
`fontWeight` for these families — synthetic bold on a variable font renders
inconsistently. No third family; no icon font beyond Material icons.

Observed scale (the values in code, not a token file):

| Role | Family | Size | Weight | Height | Tracking |
|---|---|---|---|---|---|
| Home question | serif | 34 | 600 | 1.15 | -0.6 |
| Unavailable title | serif | 30 | 600 | 1.15 | -0.5 |
| Wordmark / settings title | serif | 28 / 24 | 600 | 1.0 / 1.1 | -0.8 / -0.4 |
| Quote text | serif | 32 (28 under 380 px width) | 500 | 1.35 | -0.5 |
| Translation | serif, italic | 19 | 400 | 1.55 | -0.15 |
| Mood card label | serif | 24 | 600 | 1.1 | 0.2 |
| Loading copy | serif | 19 | 400 | 1.45 | -0.2 |
| Work (italic) | serif | 14 | 400 | 1.3 | 0 |
| Body / buttons | sans | 14 | 400 / 600 | 1.4 | 0–0.2 |
| Attribution | sans | 13 | 600 | — | 0.4 |
| Badge / eyebrow | sans | 10 | 700 | 1.1–1.4 | 1.2–1.8 |

Uppercase + wide tracking marks metadata (`FUCK`, `CATEGORY`, `API KEY`,
`OFFLINE · CACHED`). Never use it for body text.

## Spacing and shape

No spacing token class exists; use these steps consistently:

| Step | Used for |
|---|---|
| 5–6 | Label to description, work under author |
| 8–10 | Inline icon gaps, stacked buttons |
| 12 | Card gap, attribution rule gap |
| 14 | Button vertical padding, footer top |
| 18–20 | Card padding, section gaps |
| 22 | Button horizontal padding |
| 24 | Screen horizontal padding |
| 26–30 | Quote to attribution, loader to copy |
| 44 | Wordmark to headline |

Radii: `3` badge, `6` input field, `14` mood card, `999` button pill,
`CircleBorder` icon button. Screen padding: `24` horizontal; `20` bottom;
`12–20` top depending on screen. SafeArea always applied.

## Components

| Component | File | Anatomy / behavior |
|---|---|---|
| `MoodCard` | `core/design_system/mood_card.dart` | Full-width surface card, 14 radius, `surface` fill, 1 px hairline border, 20/18 padding. Serif label + sans description + `north_east_rounded` accent icon. Whole card is the target. Press: `AnimatedScale` to `0.97`, `selectionClick` haptic, then navigate. Semantics: `"LABEL. description"`, button. |
| `AppButton` | `app_button.dart` | Pill (`999`). `primary`: accent fill, background-colored label (inverse). `ghost`: transparent, hairline border, ink label. Optional leading icon 17 px. Disabled: 50 % background, 45 % foreground. Padding 22/14, label sans 14/600. |
| `IconActionButton` | `icon_action_button.dart` | 48×48 circle, transparent Material, hairline ring, 18 px icon, tooltip required. Used for copy and share. |
| `CachedBadge` | `cached_badge.dart` | 3 radius outlined chip, accent at 55 % border, text `OFFLINE · CACHED` sans 10/700, tracking 1.4. Semantics label: "Offline, from cache". |
| `HairlineDivider` | `hairline_divider.dart` | 1 px full-width rule in hairline color, optional indent. Separates footer metadata and the translation block from the original. |
| `MoodLoop` | `mood_loop.dart` | CustomPainter: three counter-rotating arcs plus a pulsing center dot, 2400 ms loop, mood accent at 26–85 % alpha. Loading indicator; static frame under reduced motion. |
| `StaggerReveal` | `stagger_reveal.dart` | Motion primitive, not visual. Fades and slides children on a shared 700 ms timeline. See [motion.md](../design/motion.md). |

Screen surfaces: Home (neutral, three mood cards, footer `QUOTES VIA API
NINJAS` / `v1.0`), Quote (mood palette, top bar with back + label + inline
`MoodLoop` while refreshing), Settings (neutral, three labelled sections — see
below). The unavailable state uses an eyebrow `NOTHING TO SHOW`, serif title,
sans message, primary `Try again`, and a ghost `Open Settings` for key problems.

## Quote result

Content first. The view is one reading column, no cards, no labels.

| Order | Element | Typography / treatment |
|---|---|---|
| 1 | Original quote | Serif 32/500 (28 under 380 px), ink, no surrounding marks (the CLI wraps it in straight quotes) |
| 2 | Author | Sans 13/600, right-aligned, `— Name`; `Unknown` when the API had none |
| 3 | Work | Serif 14 italic, muted, right-aligned, only when present |
| 4 | Hairline | 1 px, `muted` at 28 % alpha, full width |
| 5 | Translation | Serif 19/400 italic, muted, left-aligned |
| 6 | Cached badge | Only when the quote came from cache (`offline · cached`) |
| 7 | Actions | Copy, share, `Another` |

Rules:

- The original is the dominant block. The translation is smaller, muted, and
  visually subordinate; it never competes for the first read.
- The author appears exactly once, attached to the original — never repeated
  under the translation.
- No labels of any kind: no `ORIGINAL`, no `TRANSLATED`, no language name or
  code, no provider name, no category footer.
- Absent translation means the block is absent, not empty: no placeholder, no
  skeleton, no reserved space.
- Cached state keeps exactly one marker. The badge is not repeated for the
  translation.
- Copy and share produce the same string:
  `"content"`, blank line, `— author` (omitted when the author is empty), blank
  line, translation (omitted when none). No language tags, no attribution of the
  translation.

## CLI result layout

One reading column, same hierarchy as mobile, wrapped by a terminal inset.
Implementation: `internal/ui/layout.go`, `internal/ui/render.go`,
`internal/mood/mood.go`.

| Property | Value |
|---|---|
| Top / bottom inset | 2 rows each; 1 row when the terminal is under 12 rows |
| Left / right inset | 4 columns each; 2 under 60 columns; 1 under 40 columns |
| Content width | `min(terminal width − left − right, 80)`, never below 1 |
| Unknown size (`term.GetSize` fails) | 80 columns, default inset |
| Not a TTY, `--plain`, `TERM=dumb` | inset `0`, no ANSI, `-` author dash and `-` rule |

The 80-cell cap keeps long lines readable on wide terminals; the terminal minus
padding cap is what stops a 20-column window from overflowing.

### Mood accents

Explicit hex, mid-tone, so the same value works without knowing the terminal
background. Contrast is measured against pure white and pure black; every value
is ≥ 3:1 on both, which is the large-text AA floor.

| Mood | Accent | vs `#FFFFFF` | vs `#000000` | Colours |
|---|---|---|---|---|
| `fuck` | `#C26058` | 4.1:1 | 5.1:1 | selector highlight, `— author`, hairline rule, `offline · cached`, loading line |
| `thank_god` | `#688C64` | 3.8:1 | 5.5:1 | same |
| `guess_what` | `#6872D4` | 4.3:1 | 4.9:1 | same |

Rules:

- Body text keeps the terminal's own foreground. No background is painted and no
  background is probed (see [architecture.md](../architecture/architecture.md#decisions), D18).
- The accent is the only colour change between moods. Quote wrapping, the author
  line, the hairline position and the cached marker are identical in all three.
- Translation body stays at colour `245` italic in every mood; it is not
  tinted by the accent.
- These hexes are CLI-only. They are not the mobile palette accents
  (`#D08A91`, `#47603F`, `#BCAAF2`), which sit on known backgrounds.

### Selector anatomy

```
› FUCK
   Life's being difficult.

  THANK GOD
   Something feels right.

  GUESS WHAT
   Surprise me.

↑↓ move · enter pick · esc quit
```

| Element | Treatment |
|---|---|
| Highlighted marker | `›` in the mood accent, label bold and accent-coloured |
| Unselected label | Two leading spaces, plain terminal foreground, no bold |
| Description | Three leading spaces, colour `245` (dim), one line each |
| Hint line | Colour `245`, exactly `↑↓ move · enter pick · esc quit` |
| Spacing | Inset left applied to every row; inset top applied above the first label; one blank line between moods and one before the hint line |

Order is always `fuck`, `thank_god`, `guess_what`; the cursor starts on `fuck`.
Navigation wraps, so `↑` from the first row lands on the last. On quit the view
is erased (empty view + `tea.Quit`), so no menu is left above the quote. Without
colour (`NO_COLOR`, `--plain`) the text and marker are unchanged, only the ANSI
styling is dropped.

Known limit: below roughly 35 columns the hint line clips or wraps. Labels and
descriptions are the part that must stay readable.

## Settings

Three sections, fixed order, each with an uppercase sans 10/700/1.5 section
label. Settings is part of the neutral canvas, never a mood.

| Section | Rows |
|---|---|
| APPLICATION | `Application language` — read-only value `English`, min height 48. Helper: "The app is not translated. Only quote content can be translated." |
| QUOTE PREFERENCES | `Quote Translation Language` — tappable value row showing the language label, `expand_more_rounded` affordance, opens a bottom sheet at 70 % height listing all 20 labels with a check on the active one. Helper states it does not change the application language. |
| API CONFIGURATION | API Ninjas key, Azure Translator key (both obscured, with show/hide), Azure region (plain text, "Optional. Leave empty for a global resource."), each with `Save` + `Clear`; then a hairline and two copy-link rows (API Ninjas register, Azure Translator docs). |

Secret fields never render a stored value: the field is empty and the hint reads
`Saved — type a new value to replace it.` A save clears the field and marks the
value as saved. `Clear` only appears when something is stored.

## Accessibility rules

- **Contrast**: body copy and accent labels target WCAG AA (≥ 4.5:1 for normal
  text, ≥ 3:1 for large text). Token pairs were chosen for this; re-check any
  palette edit with a contrast tool before shipping. Muted text on surface is
  the tightest pair.
- **Touch targets**: icon actions are 48×48; cards and buttons exceed 44 px in
  height. Never shrink an icon button below 48.
- **Labels**: every icon-only control has a tooltip and/or `Semantics` label.
  Mood cards announce label + description. The cached badge is announced as
  "Offline, from cache", not read as the raw glyph string.
- **Reduced motion**: honor `MediaQuery.disableAnimations` and
  `accessibleNavigation`. Durations collapse to zero, the loader stops, reveals
  jump to their end state. Full table in [motion.md](../design/motion.md).
- **Font scaling**: user text scale is left enabled. Layout uses scroll views
  and `Expanded`, so scaled text scrolls rather than clips; the quote already
  steps down from 32 to 28 px on narrow screens.
- **Color is not the only signal**: cached state is text (`OFFLINE · CACHED`),
  not just a tint; copy confirmation swaps the icon and changes the tooltip.
- **Translation is never the only copy**: the original is always present, so a
  low-contrast muted translation never carries sole meaning. Muted-on-background
  at 19 px is the tightest pair in the app — re-check it if the palette changes.
- **Language picker**: 20 `ListTile` rows, full-width 48+ px targets, current
  language marked by both a check icon and heavier weight.
