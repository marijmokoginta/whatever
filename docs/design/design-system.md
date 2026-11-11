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
| Quote text | serif | 32 (28 under 380 px width) | 500 | 1.28 | -0.5 |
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
| `HairlineDivider` | `hairline_divider.dart` | 1 px full-width rule in hairline color, optional indent. Separates footer metadata. |
| `MoodLoop` | `mood_loop.dart` | CustomPainter: three counter-rotating arcs plus a pulsing center dot, 2400 ms loop, mood accent at 26–85 % alpha. Loading indicator; static frame under reduced motion. |
| `StaggerReveal` | `stagger_reveal.dart` | Motion primitive, not visual. Fades and slides children on a shared 700 ms timeline. See [motion.md](../design/motion.md). |

Screen surfaces: Home (neutral, three mood cards, footer `QUOTES VIA API
NINJAS` / `v1.0`), Quote (mood palette, top bar with back + label + inline
`MoodLoop` while refreshing), Settings (neutral, one API-key field, save/clear,
register-link row). The unavailable state uses an eyebrow `NOTHING TO SHOW`,
serif title, sans message, primary `Try again`, and a ghost `Open Settings` for
key problems.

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
