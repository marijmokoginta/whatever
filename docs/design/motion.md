# Motion

Motion is small, fast, and never decorative enough to delay reading. One token
file is authoritative: `apps/mobile/lib/app/theme/motion.dart`. Widgets must not
invent durations. The CLI has no motion contract beyond the loading line and the
selector's key-driven repaint.

## Tokens

| Token | Value | Use |
|---|---|---|
| `MotionTokens.press` | 200 ms | Press feedback on cards and buttons; copy icon swap |
| `MotionTokens.fade` | 250 ms | Small fades, settings route, reverse transitions |
| `MotionTokens.enter` | 350 ms | Quote route enter, content crossfade on "Another" |
| `MotionTokens.quote` | 450 ms | Quote text entrance |
| `MotionTokens.slow` | 500 ms | Reserved for longer editorial reveals; no current call site |

| Curve | Value | Use |
|---|---|---|
| `MotionCurves.standard` | `Curves.easeInOut` | Press scale, general state changes |
| `MotionCurves.enter` | `Curves.easeOutCubic` | Entrances, stagger slots |
| `MotionCurves.exit` | `Curves.easeInCubic` | Reverse route transitions |

`StaggerReveal` runs a single controller of `quote + fade` = **700 ms** and
slices it into intervals; it does not use `slow`.

## Per-interaction

| Interaction | Primitive | Duration | Motion |
|---|---|---|---|
| Home → Quote | `PageRouteBuilder` | 350 ms in, 250 ms out | Fade + slide up from `Offset(0, 0.035)` |
| Home → Settings | `PageRouteBuilder` | 250 ms both ways | Fade + slide up from `Offset(0, 0.03)` |
| Unknown route → Home | `PageRouteBuilder` | 250 ms | Fade, no slide |
| Mood card press | `AnimatedScale` | 200 ms, standard | Scale `1 → 0.97`, released on tap up/cancel; `selectionClick` haptic |
| Copy icon confirmation | `AnimatedSwitcher` + `ScaleTransition` | 200 ms | Copy icon scales out, check icon scales in; tooltip changes to "Copied" |
| "Another" / "Try again" content swap | `AnimatedSwitcher` | 350 ms, enter/out curves | Crossfade with expand-stack layout; old view stays until new fades in |
| Quote entrance | `StaggerReveal` | 700 ms controller | Fade + slide from `Offset(0, 0.12)` per slot |
| Translation reveal | `AnimatedSize` + `AnimatedSwitcher` | 250 ms (`MotionTokens.fade`) | Fade in under a hairline; container height grows from `topCenter` so the original does not move |
| Inline refresh indicator | `MoodLoop` | 2400 ms repeat | Three arcs + pulsing dot, 16 px in the top bar |
| First load | `MoodLoop` | 2400 ms repeat | 76 px loader above the mood's loading copy |
| Copy confirmation reset | `Timer` | 1600 ms | UI state timer, not a motion token |

## Entrance sequence

`StaggerReveal` splits its 700 ms controller into overlapping intervals. Slot
index is `startIndex + childIndex`:

| Slot | Content | Interval | Normalized |
|---|---|---|---|
| 0 | Quote text | 0.00 – 0.64 | 0–448 ms |
| 1 | Attribution (author, work) | 0.36 – 0.79 | 252–553 ms |
| 2 | Actions footer | 0.64 – 0.95 | 448–665 ms |

The footer is a second `StaggerReveal` with `startIndex: 2`, so it starts after
the quote has largely landed. Each slot fades 0→1 and slides 12 % of its height
into place on `easeOutCubic`. Nothing is delayed by more than ~450 ms, and the
fetch starts in `initState` — entrance runs over already-arrived data, or over
the loader when it has not.

The translation block and the cached badge are outside the stagger: they appear
when their data exists, not on the entrance timeline.

## Translation reveal

The translation arrives after the original is already on screen, so its entrance
must not disturb what is being read.

| Property | Value |
|---|---|
| Duration | `MotionTokens.fade` — 250 ms (resolved through `context.motionDuration`) |
| Curve | `MotionCurves.enter` (`easeOutCubic`) growing in, `MotionCurves.exit` (`easeInCubic`) when a language switch removes the old block |
| Layout | `AnimatedSize` with `alignment: Alignment.topCenter` — the block grows downward under the original |
| Content | `AnimatedSwitcher` keyed by `translation-<quoteId>-<language>`, so a language change crossfades rather than mutating text in place |
| Reserved space | none. Nothing is measured or padded in advance; the scroll view simply gets taller |
| Phase 1 | unaffected. The quote text and author stagger over already-resolved data; translation resolution starts only after phase 1 renders |

No token was added for this: 250 ms is the existing `fade`, chosen because the
translation is a small content addition, not a new screen. `AnimatedSize` and
`AnimatedSwitcher` are Flutter primitives (D7). Nothing about the fetch timing
changed — the translation request is issued after the original renders, never
before, and never gated by an animation.

The CLI has no reveal: the whole block is printed once, translation included if
it was resolved or cached within the command's timeout.

## Reduced motion

Detection: `context.disablesAnimations` (`MediaQuery.disableAnimations`) and
`context.accessibleNavigation`; `prefersReducedMotion` is either. Duration
collapse applies to both flags where noted.

| Element | Reduced-motion behavior |
|---|---|
| Route transitions | Transition duration forced to `Duration.zero`; `transitionsBuilder` returns the child directly |
| Mood card press | `motionDuration` returns zero → instant scale, no visible press animation |
| Content swap / icon swap | `AnimatedSwitcher` duration zero |
| Translation reveal | `motionDuration` returns zero → the block appears instantly in its final size; it is still shown, never suppressed |
| `StaggerReveal` | Controller jumps to `1` (also on first build when `animate == false`); children render in place |
| `MoodLoop` | Animation controller is disposed and never created; a static frame is painted; `pumpAndSettle` no longer hangs |
| Copy confirmation | Text/tooltip state still changes; the 1600 ms reset is unchanged (it is feedback, not decoration) |

Because the loader stops entirely, a widget test can assert the absence of an
`AnimatedBuilder` inside `MoodLoop` and settle the tree.

## Performance constraints

- No blur, no `BackdropFilter`, no large shadow layers. The only custom paint is
  three stroked arcs and one circle in `MoodLoop`.
- Animate transform and opacity only (`ScaleTransition`, `SlideTransition`,
  `FadeTransition`, `AnimatedScale`).
- No animation package; all primitives ship with Flutter.
- No image or video assets; text and vectors only.
- Animations never gate I/O: the API call is issued immediately, the spinner is
  cosmetic, and a stale-response guard (`_requestId`) drops late results.
- Timers and controllers are cancelled/disposed (`_copyTimer`, `MoodLoop`
  controller, `StaggerReveal` controller) to avoid post-dispose setState.

## CLI

Two moving things, both optional: the loading line and the selector's key-driven
repaint. Nothing else animates.

- Loading uses `bubbles/v2` `spinner.Dot`: 8 braille frames
  (`⣾ ⣽ ⣻ ⢿ ⡿ ⣟ ⣯ ⣷`), one per 100 ms (10 FPS), each written to stderr as
  `\r\x1b[2K<frame> <copy>` (`internal/ui/loading.go`).
- It is driven by a local `time.Ticker` and a plain goroutine, not a second
  `tea.Program`. The interval is taken from the spinner model (`Spinner.FPS`)
  with a 100 ms fallback.
- `StartLoading` returns an idempotent `stop` (`sync.Once`): it closes the
  ticker, waits for the writer goroutine to clear the line, and only then
  returns. The quote is printed after `stop` returns, so the two never overlap
  and content never waits on the animation.
- It starts only when a network request will actually happen: no key, or
  `--offline`, means no spinner.
- No spinner when stderr is not a TTY, or `--plain`, `--no-spinner`, `NO_COLOR`,
  `TERM=dumb`. A redirected stdout (`whatever > file`) still gets a spinner if
  stderr is a TTY.
- Selector: no transition, no alternate screen, no delay. Each keypress repaints
  the block in place; `Enter`, `Esc` and `Ctrl+C` quit on the next frame. The
  fetch starts only after the picker exits.

Related: [design-system.md](design-system.md).
