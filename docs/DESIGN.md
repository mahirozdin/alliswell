# DESIGN — "AllisWell Glass" design system

> **This file is the single source of truth for how AllisWell looks and feels.**
> It is BINDING for every future UI change — web, mobile, desktop, all six
> Flutter targets. Visual consistency with this document is part of the
> Definition of Done (AGENTS.md hard rule 11). If a change needs to deviate,
> amend THIS file (and note why) in the same PR — never ship a one-off style.
>
> Established 2026-07-15 (design round 1, ADR-0005). **v2 "Liquid" refresh
> 2026-07-18 (design round 8, ADR-0012)** — researched against Apple's Liquid
> Glass guidance (HIG Materials, Adopting Liquid Glass; sources in the ADR).
> Code home: `apps/app/lib/src/theme/` (tokens + theme) and
> `apps/app/lib/src/widgets/` (glass surfaces, shared states).
>
> **Rev. 2026-07-27 (feedback round 9, Epic 16):** §11 A3 rewritten (the alarm
> ring screen must MAKE SOUND) + A5/A6 added (mute state, alarm log); new
> §15 pull-to-refresh, §16 Home scroll layering, §17 date & time display,
> §18 reminder system settings.
>
> **Rev. 2026-07-28 (feedback round 10, Epic 17):** §4 "Backgrounds" **changed**
> (a route is opaque to the route beneath it — the old single-wash rule shipped
> the transition ghosting bug) and §8 W6 tightened + W9 added (widget date header
> + today's open count); §17 D5 added (one date *input* path — editing must not
> rewrite the time), §18 N6 extended (a preview must be stoppable, and every
> choosable sound is previewable); new **§19 destructive actions & swipe to
> delete**, **§20 completed work**, **§21 screen transitions**, **§22
> reachability**.

## 1. Design language in one paragraph

Apple-2026 **Liquid Glass**, UX-first. Navigation floats in its own glass
layer above the content — a **capsule bottom bar** on phones, a **rounded
glass panel rail** on wide layouts — built from blur + a saturation boost
(color bleeds through vividly, never gray fog), a gradient **lensing edge**,
a specular top catchlight and a soft ambient shadow. Beneath it: a colorful
but calm **aurora wash** (azure/violet/mint blobs) and **solid,
high-contrast surfaces for everything users read or touch**. Geometry is
round and concentric (12–28 px, capsule controls), checkboxes are circular,
and the palette is vivid Apple-flavored: azure primary, indigo secondary,
saturated semantic hues — every pair contrast-verified. No decoration may
ever cost legibility: if glass and readability conflict, readability wins.

## 2. Non-negotiable principles

| # | Rule | Why |
| --- | --- | --- |
| G1 | **Glass is chrome-only.** Backdrop blur may be used for navigation bar/rail, and (sparingly) toolbars. Body text, forms, lists and sheets sit on SOLID surfaces. | Text over live blur can never guarantee contrast. |
| G2 | **Contrast floors:** body & control text ≥ 4.5:1; icons, borders of interactive controls, focus indicators ≥ 3:1 — in BOTH themes. | WCAG AA; the palette in `tokens.dart` is pre-verified. |
| G3 | **Inputs look like inputs.** Filled field + visible 1 px outline (`ColorScheme.outline`) + 2 px primary focus ring. Never borderless/ghost inputs for real forms. | Users must see where to click/type (Mahir, design round 1). |
| G4 | **Tap targets ≥ 44 px** (48 dp Android). Icon-only actions use `IconButton` (never a bare `InkWell` around a small icon). | Touch usability. |
| G5 | **Never color-only meaning.** Priority color + flag icon; status icon + label; error color + icon/text. | Colorblind users. |
| G6 | **Tokens only.** No raw hex/`Colors.*` in widgets — use `Theme.of(context).colorScheme` or `context.awTokens`. Exceptions: user-picked project/tag colors (data, not UI), and the brand mark gradient in `brand_mark.dart`. | Consistency + theme integrity. |
| G7 | **Both themes, always.** Every UI change is checked in light AND dark before it ships. Dark is not inverted light; it uses its own verified palette. | Half the users live in dark mode. |
| G8 | **Motion is quick and physical:** 150–320 ms, `easeOutCubic` in / `easeInCubic` out. No decorative/slow animation; static aurora (no animated blobs). | Perceived speed, reduced-motion friendliness. |

The marketing homepage (`alliswell.space/` and `/tr`) uses the shared light and dark Glass
stylesheet in `apps/landing/src/style.css`. It keeps server rendering from ADR-0061 and
shows product screenshots in its first screen.

## 3. Tokens (source: `apps/app/lib/src/theme/tokens.dart`)

### 3.1 Color — light / dark

Roles come from the hand-tuned `ColorScheme` in `theme.dart` (NOT
`fromSeed`); extra semantic slots live in `AwTokens`:

| Token | Light | Dark | Used for |
| --- | --- | --- | --- |
| primary | `#0A5CFF` | `#3E9BFF` | buttons, selection, FAB (vivid azure) |
| secondary | `#5A50E0` | `#B9AFFF` | selected chips, secondary accents (indigo) |
| onSurface | `#0F1B2E` | `#EAF0FD` | body text |
| onSurfaceVariant | `#44536F` | `#AAB6D6` | secondary text, icons |
| surface (cards) | `#FFFFFF` | `#151F3C` | list rows, cards, sheets |
| surfaceContainerHigh | `#E7EEFA` | `#1F2C51` | input fill |
| outline (input border) | `#63789E` | `#7186B5` | enabled input borders (≥3:1 vs fill) |
| error | `#D70015` | `#FF5147` | errors, overdue, destructive (Apple red) |
| tertiary | `#0C7D6C` | `#35D6C2` | calendar dots, positive accents (teal) |
| AwTokens.success | `#0D7A33` | `#30D158` | done states, switches-on (Apple green) |
| AwTokens.warning | `#C77700` | `#FFC400` | favorite/pin stars, medium priority |
| AwTokens.link | `#0B54D0` | `#3E9BFF` | text buttons, links |
| AwTokens.prioLow/Med/High/Urgent | `#0F9D46 #C77700 #E8500A #E3261A` | `#30D158 #FFC400 #FF8A1E #FF453A` | priority flags (vivid, ≥3:1) |
| AwTokens.hairline | `#0F1B2E` @ 8% | `#EAF0FD` @ 12% | decorative card borders, dividers |
| AwTokens.glassTint/Stroke/Highlight/Shadow | see file | see file | glass material (tint, lens edge, catchlight, float shadow) |
| AwTokens.aurora* / blobA·B·C / veil | see file | see file | background wash (azure/violet/mint blobs under a translucent veil) |

**Priority hues are fixed** (low=green, medium=amber, high=orange,
urgent=red) — only lightness adapts per theme, so meaning never shifts
(BLUEPRINT §12.4). Same idea applies to any future semantic color: one hue,
two verified lightnesses.

### 3.2 Shape, spacing, motion

- Radius scale `AwRadius` (v2 — rounder, concentric: a nested shape's radius
  ≈ parent radius − padding): **12** chips/badges · **16** inputs & list
  rows · **20** cards · **28** sheets/dialogs · **32 (pill)** floating
  chrome. Buttons are **capsules** (`StadiumBorder`); the FAB is a circle.
- Spacing `AwSpace`: 4-pt grid (4/8/12/16/20/24/32/48). No off-grid values.
- Motion `AwMotion`: fast 150 ms · base 220 ms · slow 320 ms.
- Glass material: `kAwGlassSigma = 22` blur + `kAwGlassSaturation = 1.55`
  saturation boost on the backdrop (only inside `GlassSurface`) — the boost
  is what keeps blurred color vivid instead of gray.

### 3.3 Typography

Platform system fonts on purpose (SF Pro on Apple, Roboto/Segoe elsewhere,
Roboto on web) — zero network fetch, native feel; the family does not change
(ADR-0005 #6, owner 2026-11-07). On the web "Roboto" is the app's own:
`pubspec.yaml` registers `assets/fonts/Roboto-*` (400/500/700 + italics) under
that exact family name, and `web/flutter_bootstrap.js` loads CanvasKit from the
bundle, so the browser calls no Google host (OPH-395, ADR-0063 #7,
`web_fonts_offline_test.dart`).

**Glass Type v1** ([ADR-0063](adr/0063-platform-tracking-glass-type-v1-one-formatter.md),
`theme/typography.dart`, OPH-399): Material's sizes, our line heights, weights
and tracking.

- **Tracking comes from the font, never a widget** — `awTracking(size)`: on
  iOS/macOS the HIG SF Pro table (11 +0.06 · 12 0 · 13 −0.08 · 14 −0.15 ·
  15 −0.23 · 16 −0.31 · 17 −0.43 · 20 −0.45 · 22 −0.26 · 24 +0.07 · 28 +0.38 ·
  34 +0.40), everywhere else 0. Flutter draws SF without Apple's dynamic
  tracking, so Material's Roboto values (+0.5 body) made row titles ~10 %
  wider than native. No `letterSpacing:` at a call site; a fixed-size label
  takes `context.awText.tracking(size)`.
- **Roles** (size/line · weight): titleLarge 22/28 · 700 (app bar) ·
  headlineSmall 24/30 · 700 · titleMedium 16/22 · 600 · titleSmall 14/20 · 600 ·
  **bodyLarge 16/22 · 400 (row title, input; the list tile title is w400)** ·
  bodyMedium 14/20 · 400 · bodySmall 12/16 · 400 · labelLarge 14/20 · 600 ·
  labelMedium 12/16 · 600 · labelSmall 11/14 · 500 · displaySmall 36/44 · 700
  tabular. Long-form notes keep their own line height.
- **Semantic roles**, `context.awText`: `sectionLabel` 15/20 w600 tabular
  (list section headers — Home, Completed, task detail cards), `meta` 13/18
  w400 tabular, `metaStrong` (w500), `rowTitle` 16/22 w400, `numeric(style)`.
  Use these instead of copying a `copyWith` chain.
- **Weights:** 400/500/600/700 only; w800 is the alarm label's alone. State is
  colour, not weight.
- **Tabular figures** (`awTabular`) for dates, times, counters, badges, the
  alarm time, import counts and calendar day numbers.
- **Gate:** `npm run check:typography` counts raw `fontSize:`, bare
  `TextStyle(` and off-grid `EdgeInsets`/gap `SizedBox` literals per file in
  `apps/app/lib` (theme and print exporters excluded) against
  `scripts/design/typography-baseline.json`; the counts may only go down.
- Goldens draw Roboto, so SF widths are a device check (DEVICE-CHECKS).

## 4. Component rules (all themed centrally in `theme.dart`)

- **Lists** are inset grouped cards: each row is a `Card` (radius 20,
  hairline border, solid surface) with 6 px vertical rhythm inside
  `awListPadding(context)` (clears glass bars + the shell's FAB; a screen whose OWN Scaffold
  carries a FAB passes `fab: true` to `awListPadding`/`awPagePadding`/`awScrollEndPadding` —
  OPH-363, held by `page_fab_clearance_test.dart`). No full-width
  divider lists. The rhythm is ONE constant, `kAwListRowPadding` (3 px above
  and below each row, `widgets/status_views.dart`): a row wraps itself in it
  (or passes it as the card's `margin`), never a number of its own — the
  theme's card margin is zero on purpose, so a bare stacked `Card` touches its
  neighbour. `test/support/list_rhythm.dart` measures the 6 px.
- **The status bar follows the theme, never the screen** (OPH-391, U-43): dark clock and icons
  on the light theme, light on the dark one — `awSystemOverlayStyle`, set by `appBarTheme` and,
  for pages with no app bar, by `AwSystemOverlay` in the app's builder. A transparent app bar
  left to guess read as dark and drew white on the light aurora (~1.2:1 on iOS).
- **Checkboxes are circular** (Apple Reminders style); checked fill =
  `AwTokens.success`. **Switches read as iOS**: `AwTokens.success` track
  when on, near-white knob.
- **Buttons are capsules** (`StadiumBorder`, min height 48): `FilledButton`
  = the one primary action per screen; `FilledButton` with error colors for
  destructive confirms; `OutlinedButton` secondary; `TextButton`
  tertiary/links. The FAB is a solid-primary **circle** (solid fills on
  glass, per Apple guidance — glass is never stacked on glass).
- **Sheets:** modal bottom sheets with drag handle (theme default), top
  radius 28, `maxWidth 560` on wide screens, solid `surfaceContainerLow`.
  Tappable rows inside sheets get a filled `surfaceContainerHigh` backdrop +
  chevron affordance (see `_SheetTile` in `task_create_sheet.dart`).
- **Dialogs:** radius 28, solid, destructive action = error-colored
  `FilledButton`, cancel always present (escape route).
- **Empty/error states:** use `AwEmptyState` / `AwErrorState`
  (`widgets/status_views.dart`) — icon badge, title, guidance, and for
  errors ALWAYS a Retry action. Inline form errors use `AwInlineError`
  (icon + errorContainer band above the submit button).
- **Navigation floats** (Liquid Glass functional layer, v2): on phones
  (<800 px) the `AwTabCapsule` (§43) is a **floating glass capsule**
  (`GlassSurface(floating: true, radius: AwRadius.pill)`, 12 px side/bottom
  margins, `extendBody: true` so content scrolls and peeks beneath it); on
  wide layouts (≥800 px) the `NavigationRail` lives in a **floating glass
  panel** (radius 28, 12 px margins). Floating glass = blur + saturation
  boost + gradient lensing edge + specular catchlight + soft `glassShadow`.
  Selected item = primaryContainer pill; labels always visible. Glass is
  chrome-only (G1) — never under body text, never glass-on-glass.
- **App bars:** transparent over the wash, title left, `titleLarge` w700,
  no elevation/tint.
- **Backgrounds** _(rev. 2026-07-28, feedback round 10 #10 — OPH-194; this rule
  changed, see §21):_ every route paints its **own opaque backing** (aurora +
  `veil`, composited by the shared `AwPageBackground`). The wash still appears
  exactly once per screen — never stack a second one inside a screen — but it is
  **no longer painted below the Navigator**. The old rule (one `AuroraBackground`
  in `MaterialApp.builder` + translucent `veil` scaffolds) shipped a visible bug:
  the veil is ~50 % opaque, so during any push/pop the outgoing route showed
  through the incoming one and read as a stuck, ghosting screen. **A route must
  never be see-through to the route beneath it.**
- **Overdue** dates render in `error` color w600 with the word "Overdue".
  _Task row (OPH-400, §46 R3): only the word is red (`metaStrong` w500,
  `error`); the date beside it stays neutral._
- **Stars (favorite/pin)** use `AwTokens.warning`, never `Colors.amber`.
- **Error text on the page** (not on a card) — the "Overdue" section header —
  uses `AwTokens.errorOnPage` (`#C40013` / `#FF655C`): `scheme.error` is tuned
  for cards and falls to 4.32:1 over the aurora's brightest blob (OPH-399).
- **Project badge (task rows — added 2026-07-17, feedback round 4, OPH-104):**
  a FILLED pill in the project's color, rightmost element of the row's
  trailing cluster. Radius `AwRadius.s`, padding 8×2, `labelSmall` w600,
  min height 22, tap-transparent (the row handles taps). _Since OPH-400 it is
  the row's one right-hand item (§46 R6), on the title's first line._ Label = the WHOLE
  project name, never cut (polish 3 J-03): the row shows the badge only when that pill,
  measured at the reader's text size, is ≤ `kAwProjectBadgeMaxWidth` (96 pt); otherwise
  the name moves to the meta line (§46 R6). `Tooltip` (hover + long-press) and
  `semanticLabel` (`Project: <name>`) carry the name too. The foreground
  is computed, never fixed: relative luminance of the fill > 0.45 → ink
  `#101828`, otherwise white `#FFFFFF` — one shared helper (with a unit test
  sweeping `kProjectPalette` and the full color-grid) so the pair stays
  ≥ 4.5:1. Project colors are user data (G6 exception). The badge is HIDDEN
  inside a project's own Tasks tab, where it would be redundant.
- **Content width:** long-form/detail content is capped (`maxWidth` 720–760,
  centered) on wide screens; full-bleed lists cap via their own layout.

## 5. Accessibility checklist (per UI PR)

- [ ] Light + dark screenshots reviewed (no assumption from one theme).
      Generator: `cd apps/app && flutter test --update-goldens
      --dart-define=screenshots=true test/design_screenshots_test.dart`
      → PNGs in `apps/app/test/goldens/` (real fonts, real shadows,
      phone + desktop, both themes; skipped in CI without the define).
- [ ] New color pairs verified ≥ 4.5:1 text / ≥ 3:1 icons-borders
      (script: `scripts/design/contrast.py`).
- [ ] Tap targets ≥ 44 px; icon buttons have `tooltip`; meaningful controls
      have semantic labels (`semanticLabel`, `Semantics`).
- [ ] Keyboard: focus visible (2 px ring on inputs, focus highlight on
      controls); tab order follows visual order.
- [ ] A menu's or sheet's barrier only closes it, and its screen-reader node
      ("Dismiss menu" / "Scrim") lies on the free area, never over an item:
      popup menus use `AwPopupMenuButton` (not Material's `PopupMenuButton`,
      whose barrier node is the whole screen, centred on the menu); dropdowns
      use `AwDropdownField` / `AwDropdownButton` (`widgets/dropdown_field.dart`,
      the same route; never `DropdownButtonFormField` / `DropdownButton` /
      `showMenu`, guarded by `test/widgets/dropdown_barrier_test.dart`);
      sheets get this from `ModalBottomSheetRoute` (OPH-398).
- [ ] No color-only signaling; text truncation prefers wrap/ellipsis+tooltip.
- [ ] `flutter analyze` + `flutter test` green; existing widget-test keys
      (`Key('...')`) preserved.

## 6. How to extend the system

1. Need a new color? Add a slot to `AwTokens` (both palettes), verify both
   pairs with the contrast script, document it in §3.1.
2. Need a new component style? Theme it centrally in `theme.dart` if
   Material has a slot; otherwise add a reusable widget under
   `lib/src/widgets/` — never style one-off in a screen.
3. Deviating from a rule here requires updating this file + a line in the
   PR/commit explaining why (and an ADR if it changes the language itself).

## 7. Contrast verification

`scripts/design/contrast.py` re-checks every documented pair. Run:

```bash
python3 scripts/design/contrast.py
```

It must print `FAILURES: 0` before a palette change ships.

**Text on the page is measured too (OPH-399, ADR-0063 #4).** Section headers sit
on the aurora + `veil`, not a card. The script derives those grounds from
`tokens.dart` (the veil over each blob's peak on the gradient's two ends, plus
the plain wash) and checks each page ink against the worst one.

**Round 17 (OPH-247) added one token group and no other colours:** six
syntax-highlighting inks (`codeKeyword`, `codeString`, `codeComment`,
`codeNumber`, `codeName`, `codeMeta`), each ≥ 4.5:1 against the code panel
(`surfaceContainerHighest` — `#DEE8F8` light, `#26345E` dark). Six roles, not
the ~30 class names highlight.js emits: a palette nobody can tell apart is
worse than one colour. `codeComment` shares a hue with `codeName` on purpose
and separates by chroma (S 31% vs 95% light), which is the convention every
editor uses — comments recede, identifiers do not.

**The five GFM alert types grew no palette at all**, and that is a measured
decision rather than thrift. They reuse `primary` / `success` / `secondary` /
`warning` / `error`, tinted at **10%** over `surface`, and the accent colours
the **icon and the left edge only** — the body text stays `onSurface`. Colouring
alert text with its accent fails outright: `warning` `#C77700` on its own card
measures **2.96:1**. `AwTokens.warning`'s own doc comment has always said it is
an icon colour; this is the first surface that tried to use it as text and got
caught. 10% rather than 14% for the same reason — at 14% even the light warning
ICON lands on 2.96.

### 7.1 A component on a container surface takes that container's ink

**Binding rule.** When a component paints itself onto a `*Container` role
(`tertiaryContainer`, `primaryContainer`, …), every foreground inside it —
text, icons **and button labels** — comes from that role's own `on*` colour.
`AwTokens.link` and the other global inks are tuned against `surface`; they
carry no guarantee anywhere else. Set `foregroundColor` on the button rather
than wrapping it in a `TextButtonTheme`: a widget-level style merges over the
ambient theme, while a nested theme replaces it wholesale and silently drops
the global 44 px minimum tap target.

This is written down because it shipped wrong. The note conflict banner
(§35) sits on `tertiaryContainer`; its four action buttons inherited the global
link and measured **2.79:1** in dark — below 4.5, below even the 3:1 icon
floor — while the role's own ink measures 6.68 dark / 7.71 light.

**And the reason nobody saw it is the more important half:** a surface is not
verified because its name appears in `contrast.py`. It is verified when the
pairs the UI **actually paints on it** are listed. `tertiaryContainer` was in
no pair at all, so the banner was never green — it was unmeasured, which reads
identically in a `FAILURES: 0` line. `surfaceContainerHigh` was worse camouflage:
it was present, but only as "input fill", so the band, `MdToolbar`,
`MdSlashMenu`, find/replace and the export sheet all drew on a surface the guard
believed it was covering. The hand-check that preceded this measured the
banner's *text* and passed it; the buttons were never in anyone's head.

The inverse is equally a lie: **do not add a pair nobody paints.** While
closing this, `link` on `surfaceContainerHighest` measured 4.23 and looked like
a second bug — but nothing puts a text button on that surface, so listing it
would have failed the gate over an imaginary screen. Check the widget, then
write the pair.

## 8. Widget design (home-screen / desktop — Epic 12)

_(Added 2026-07-17, feedback round 5. Full plan: [WIDGETS.md](WIDGETS.md);
decision [ADR-0010](adr/0010-home-screen-widgets-architecture.md).)_

Widgets render in **native views** (SwiftUI on Apple, RemoteViews on Android — the
research proposed Jetpack Glance; OPH-133 built RemoteViews), NOT Flutter — so they
can't consume `AwTokens`/`theme.dart` directly. They must still *read as AllisWell*.
Rules:

- **W1 — Token parity, not token reuse.** Mirror the DESIGN §3.1 palette as a
  small native constant table (light + dark), keyed by the same roles
  (`primary`, `onSurface`, `surface`, `error`, `success`, priority hues). One
  source of truth in spirit; when a token moves, the widget table moves in the
  same change.
- **W2 — Contrast floors still apply** (G2): text ≥ 4.5:1, icons/borders ≥ 3:1,
  in light AND dark. The OS switches the widget's appearance — provide both.
- **W3 — No fake glass.** A widget can't blur live content behind it. Use a
  **solid tinted card** that evokes the aurora (a subtle vertical wash), never a
  translucent panel. Respect the OS `containerBackground` on iOS 26 so the system
  themes it.
- **W4 — Circular checkbox, same as the app** (§4): completing animates the row
  away after ~1–2 s. Hit target ≥ 44 pt and **generous** — the stock Reminders
  widget's biggest complaint is accidental completion.
- **W5 — Project color = data (G6 exception).** The row's project dot/badge uses
  the user's color; compute readable ink over it with the SAME luminance rule as
  the "Project badge" (§4) so it stays ≥ 4.5:1.
  _(Amended 2026-11-29, OPH-497, owner:)_ the row has **no project dot and no priority
  dot** (they cost the title its width). The project color is the **completion circle's
  ring** (2 pt/dp stroke); done = the ring stays and the inside fills `success` green; no
  project color = the secondary-ink ring (green once done). A user color under **3:1**
  against the card (a ring is a boundary, W2) keeps its ring and gains a 1 pt neutral
  (secondary) inner ring: iOS decides per scheme against #FFFFFF / #1C1C1E; Android against
  **both** themes' backgrounds, because the launcher can switch themes without rebinding the
  list. The 28 pt frame and the 44 pt rule (W4) are unchanged.
- **W6 — Date header** (large/extraLarge): weekday **name** + big **day number**,
  tabular figures, mirroring the Apple-Calendar reference and DESIGN §3.3.
  _(Rev. 2026-07-28, feedback round 10 #4A/#4B — OPH-187:)_ the day number and the
  weekday/month stack are **optically centred on each other**, not baseline-aligned:
  aligning a 34 pt number's baseline to a 14 pt label's baseline leaves the month
  line hanging below and reads as a typo. **iOS and Android must draw this header
  identically** (W1's parity rule applied to layout, not just color) — the two
  platforms disagreed for a whole release because nobody compared them side by side.
  The header's right edge carries **today's open count** (see W9); at 0 the badge
  is hidden, because a badge reading "0" is noise, not information.
  _(Amended 2026-11-29, OPH-497, owner — supersedes the count above and §31 C1/C5:)_ the
  header is the **day number and the clock at one size** (40 pt/sp bold rounded, tabular)
  with the weekday (18 semibold) over the month (18, secondary) beside the number, the two
  lines together as tall as it. **No "+" and no open count** in the header; the rows take
  the room. When the width runs out the clock shrinks first (iOS `minimumScaleFactor(0.6)`,
  the date block at `layoutPriority(1)`; Android autosize 40→20 sp, the stack one line each,
  scaled then ellipsized) — the header never wraps or clips.
- **W9 — One number, and it is the honest one.** The count next to the date is
  "what is on me today" = **overdue + due today**, including snoozed and muted
  tasks (they are still open work). Dateless tasks are excluded — they belong to
  every day, so they would inflate every day. The number is computed in the Dart
  snapshot (pure + unit-tested), never in native code, and its label ships
  pre-localized in `strings` like every other widget word.
  _(Rev. 2026-11-12, ADR-0070:)_ Dart defines the rule; the server's widget snapshot is a
  second implementation locked to the same fixture; native code still carries no rule.
  _(Amended 2026-11-29, OPH-497:)_ the count left the header (W6); it still feeds the lock
  screen's circle. The calendar widget's marked days (W10) follow the same split: Dart's
  rule, the server's twin on the shared fixture, native code only looks a day up.
- **W7 — Density per size** (WIDGETS.md §5): 4×2 = header + 3–4 rows, no bucket
  labels; 4×4 = bucketed scroll ~8–10 rows + labels/counts; extraLarge/4×6 =
  richest, optional week strip. Truncate with an honest "+N more", never silently.
  _(Rev. 2026-09-23, OPH-339 — as built:)_ 4×2 draws **no** date header (the rows
  need the height) and keeps its bucket labels, with the "+" in a narrow trailing
  column; the week strip was not built. A user-chosen **compact** density (OPH-337)
  tightens gaps and type on every size and never the circle's hit target (W4).
  _(Amended 2026-11-29, OPH-497:)_ no "+" column on 4×2 either — the rows take the width;
  the widget draws its own tighter inset (`contentMarginsDisabled`, medium 12/10/8 pt).
- **W8 — Both themes + all sizes reviewed** before ship, on device (the native
  layer isn't covered by `flutter test`).
- **W10 — The calendar widget "Takvim"** _(added 2026-11-29, OPH-495/496, owner; mockup B2)._
  iPhone `systemMedium` only (iOS 17+; no Android this round). Header: the month name in
  the weekend red + the year, "Hafta N" (ISO week) right in secondary ink. Monday-first
  weekday row and a fixed 6-week grid; Saturday/Sunday in red (#D70015 light 5.38:1, #FF6961
  dark 6.03:1); other months' days at 40 % ink. Today: a filled `primary` disc with a bold
  number in **`onPrimary`** — the owner asked for white, but white on the dark primary
  #3E9BFF is 2.86:1 and fails I-11, so dark uses #04234E (5.41:1); light stays white. A day
  of this month with open work or an event: a `primary` disc at **12 % light / 18 % dark**
  (the mockup's 22 % put the weekend red at 4.25:1). The disc may be 2 pt taller than a row
  so two digits stay inside it on the smallest cards; the number is 0.6 × the disc, 10–12 pt.
  On a tinted/clear home screen (`.accented`) today is a ring around a primary number and the
  red joins the accent group. Tap → `alliswell://calendar` (Home's month grid on today's
  month). Data: `marks` in the snapshot (WIDGETS §3.1).

## 9. Localization & text (Epic 11)

_(Added 2026-07-17, feedback round 5 — [ADR-0009](adr/0009-localization-i18n-architecture.md).)_

- **L1 — No hardcoded user-facing strings.** Every label comes from the i18n
  facade (`lib/src/i18n/`); a CI grep guards against raw `Text('literal')`.
- **L2 — Layouts survive text expansion.** Turkish/German strings run longer than
  English — never assume a fixed width; prefer wrap or ellipsis + tooltip (already
  the §4 badge rule). Check the longest supported locale, not just `en`.
- **L3 — Tabular figures + locale-aware dates.** Numbers/dates format through the
  active locale (`intl`); day/month names come localized.
- **L4 — RTL is v1-out-of-scope but not precluded.** en + tr are LTR; don't bake
  in `EdgeInsets.only(left:)` where `.start`/`.end` (directional) is meant, so an
  RTL locale can drop in later without a layout rewrite.
- **L5 — Bottom-bar labels stay short (~≤10 chars, ideally one word).** The phone
  `NavigationBar` bolds the selected label (w700); a long label wraps to two lines
  and breaks the bar (feedback round 6: TR "Gelen Kutusu" wrapped when selected →
  renamed "Fikirler"). Every locale must pick tab labels that fit one line at
  `labelMedium` w700 on a five-tab 390 px bar.

## 10. Files & attachments (Epic 14)

_(Added 2026-07-18, feedback round 7 — [ATTACHMENTS.md](ATTACHMENTS.md),
[ADR-0011](adr/0011-attachments-r2-s3-storage.md).)_

- **F1 — One file row, three homes.** Task attachments, note attachments and the
  project Files tab all render the SAME row anatomy: leading 40 px square —
  image thumbnail (rounded `AwRadius.s`, `BoxFit.cover`) or a kind icon on a
  soft `surfaceContainerHighest` tile (video → `movie`, audio → `audiotrack`,
  archive → `folder_zip`, else `insert_drive_file`) — then filename (1 line,
  ellipsis), then a `size · date` subtitle in `onSurfaceVariant`. `Card` +
  `ListTile`, `awListPadding` lists, tap targets ≥ 44 px — the §4 card-row
  idiom, no new shapes.
- **F2 — Uploads are visible state, not chrome.** An uploading row shows a
  determinate `LinearProgressIndicator` under the subtitle + a cancel action.
  Failure flips the row to the inline-error treatment (`AwInlineError` colors)
  with a retry — never a silent disappearance (G-honesty).
- **F3 — Previews stay honest offline.** Metadata is local; bytes are not. An
  image that can't fetch renders a placeholder tile (kind icon + filename), not
  a broken-image glyph, not an endless shimmer. Shimmer only while a fetch is
  actually in flight.
- **F4 — Source badges on the Files tab.** Aggregated rows carry a small badge
  naming their origin (Project / task title / note title) with the same
  luminance-ink rule as the Project badge (§4) when tinted by project color.
- **F5 — Destructive = confirm.** Delete always confirms with the filename in
  the dialog (`AlertDialog`, error-colored action); rename uses the standard
  modal sheet with a prefilled `TextField`.
- **F6 — No raw storage talk in UI.** Users see filenames, sizes (`KB/MB`,
  locale-formatted) and dates — never storage keys, presigned URLs, bucket or
  MIME strings. Configuration problems speak product language ("File storage
  isn't set up on this server") with a docs pointer, in an `AwEmptyState`.

_(Rules F7…F9 added 2026-07-20, feedback round 8 — the global Files section,
[ADR-0014](adr/0014-folders-and-global-files.md).)_

- **F7 — One anatomy everywhere, including the global manager.** The Files
  section reuses F1 rows and F5 confirmations verbatim. Its two layers are
  visually distinct but structurally identical lists: **Klasörlerim** (user
  folders + workspace files) and **Kaynaklar** (attached files with F4 source
  badges + a "go to source" affordance). No second file-row design exists.
- **F8 — Folders are rows, location is a breadcrumb.** A folder row = leading
  `folder` icon on the same soft tile as F1 kind icons + name + "N öğe" count
  subtitle; tap descends, the current path renders as a breadcrumb line under
  the header (root = "Dosyalar"). Moving uses an explicit target-picker sheet
  (folder tree, current location disabled) — drag-to-move is desktop sugar for
  v2, never the only path (same fallback philosophy as K3).
- **F9 — Deleting a folder states its blast radius.** The confirm dialog names
  the folder AND counts what dies with it ("3 klasör, 12 dosya silinecek") —
  an F5 extension; empty folders still confirm but say "boş klasör". Cascades
  must never surprise (G-honesty).

## 12. Search (round 8 — OPH-167)

_(Added 2026-07-20; engine architecture in
[ADR-0013](adr/0013-local-first-search.md). Search is a per-screen capability
— BLUEPRINT §12.10 — not a separate destination; since OPH-374 one global
palette sits beside it, never instead of it — §40.)_

- **S1 — One search field pattern.** A body-level `TextField` under the app
  bar (the Notes screen shape): `search` prefix icon, clear (×) suffix when
  non-empty, `AwRadius.m` filled field, placed above the screen's filter chips
  and combining with them (AND). Never inside the glass app bar (G1 — glass is
  chrome, fields are content). One shared widget serves Home, Notes, Projects.
- **S2 — Folding is a product promise.** Case- and Turkish-diacritic-
  insensitive matching everywhere (`ı/i/İ/I`, `ü/u`, `ö/o`, `ş/s`, `ç/c`,
  `ğ/g`), via the single shared fold utility — a screen must never ship its own
  matcher. Multi-word queries AND their words, order-free.
- **S3 — Ranked tiers, honest match context.** Results order: title match >
  tag match > body/description match (stable within tiers by the screen's
  normal sort). When the hit is not in the title, the row's secondary line
  shows WHERE it hit: a body snippet with the matched word emphasized
  (`onSurface` w600 on the match, `onSurfaceVariant` around it) or the matched
  `#tag`. Rows themselves stay the screen's normal rows — search restyles
  nothing.
- **S4 — Loading only when it's real.** Results update as you type (debounce
  ~250 ms). A progress row appears only if the query takes ≥ 150 ms — no
  spinner flash on every keystroke. Zero hits = `AwEmptyState` ("'x' için
  sonuç yok") with a clear-search action; never a blank void.
- **S5 — Search never mutates state.** Entering/leaving search changes no
  filter, selection or view preference; clearing restores the exact prior
  list. External events surface as their normal read-only rows (§4) — search
  grants no new powers over them.

## 13. Tag input (round 8 — OPH-165)

_(Added 2026-07-20. The chip-input lives in the task create sheet and the task
detail Tags card — BLUEPRINT §12.4.)_

- **T1 — Type, commit, chip.** Tab / Enter / comma commits the typed text as a
  chip; the field clears and keeps focus (the quick-add serial-entry DNA).
  Chips render `#ad` with the tag's color as a leading dot (same dot idiom as
  project pickers — hex never shown), delete-× on each chip, ≥ 44 px targets.
- **T2 — Suggest first, create honestly.** While typing, existing tags match
  fold-insensitively (S2) in a suggestion row under the field; the exact-match
  suggestion is highlighted. If nothing matches, the first suggestion reads
  **"Oluştur: #ad"** — creation is explicit-but-frictionless (one tap / plain
  Enter), never a silent side effect the user can't see.
- **T3 — '#' is presentation.** Names are stored bare; a typed leading '#' is
  swallowed on commit. Tags keep their `colorRgb` (default neutral); recolor/
  rename/delete live in a "Etiketleri yönet" sheet (name field + the standard
  palette picker + delete with F5-style confirm naming affected task count).
- **T4 — Same component, both surfaces.** The create sheet and the detail card
  mount the identical widget — no divergent tag UIs. In lists, task rows show
  at most 2 tag chips + "+N" overflow (tooltip lists the rest); chips never
  wrap a list row taller than its card rhythm. _Amended (OPH-400, §46 R3): the
  first tag + "+N", on the row's one meta line._

## 14. Kanban board (round 8 — OPH-168)

_(Added 2026-07-20. Interaction model synthesized from Trello/Jira/GitHub
mobile patterns and NN/g drag-and-drop guidance — sources in the OPH-168 task
entry; product decisions in BLUEPRINT §12.11.)_

- **K1 — The board is a view, not a place.** Home's Liste | Pano segmented
  toggle sits at the top; the choice is device-local and persistent. Board
  columns = task statuses, rendered with the §4 card language (columns are
  `surfaceContainer` wells at `AwRadius.l`; cards are the task-row DNA:
  status icon, priority flag, project badge, due). _Since OPH-400 the card is
  the §46 row: glyphs only off the defaults, "Move" in its right slot._
- **K2 — Columns belong to the user.** "Görünümü düzenle" (app-bar action)
  opens a sheet with visibility toggles + drag-reorder of statuses; hidden
  columns stay reachable as move targets (K3). Default visible: open,
  in_progress, waiting, completed. Column headers pin name + count while the
  column scrolls. _OPH-394 (E-25): in an open column a series shows only its
  next occurrence, with "+N next" under the card; the count is the cards shown.
  Finished occurrences all stay._
- **K3 — Two coequal move paths, always.** (a) Drag: desktop/web full
  multi-column drag; phone long-press (~200 ms, haptic on lift) — feedback is
  the card scaled ~1.04 at ~85% opacity, origin dims to a placeholder; the
  WHOLE column body is the drop target (no precise slot demanded). (b) The
  sheet: tap card → detail, or long-press-release-in-place → context menu →
  "Durum değiştir" bottom sheet (all statuses, current checked, hidden ones
  included). The sheet path is the accessibility contract — every move must be
  completable with taps alone; drag is never the only way.
- **K4 — Phone = pager with a peek.** One column ≈ 90% viewport width so the
  neighbor peeks (~10%) as the "there's more" cue; a subtle "2/5" position
  label under the header, dots secondary. While dragging, hovering a screen
  edge (~48 dp zone, tinted `primary` at ~8%) for ~400 ms advances one column;
  vertical auto-scroll near column ends. Framework primitives only
  (`PageView` + `LongPressDraggable`/`DragTarget` + `EdgeDraggingAutoScroller`).
- **K5 — Drops are honest and reversible.** Drop = optimistic status change +
  snackbar with "Geri al"; a polite semantics announcement ("'X' → 'Yapılıyor'")
  fires for screen readers. If the drag can't complete (gesture eaten, sort
  active), the card snaps home visibly — never a silent no-op.
- **K6 — Empty columns stay alive.** An empty visible column renders a dashed
  `outlineVariant` placeholder well ("Buraya sürükleyin" while a drag is live,
  else a "+ Görev ekle" affordance that opens the create sheet with that
  status preset). Zero-height columns don't exist (drop targets must stay
  droppable).

## 11. Alarm surfaces (Epic 13 — OPH-143)

The urgent alarm has two in-app surfaces. Both obey rule G1 (glass is
chrome-only): the ring screen is a **solid** takeover, never live glass under
its text.

- **A1 — Ring screen = solid takeover, urgency-colored.** When an urgent alarm
  is due while the app is open, `AlarmRingScreen` fills the shell (above the
  onboarding tour). Background is `surface` with a faint `prioUrgent` wash
  (`Color.alphaBlend`, ~10% — never a saturated red field under text); the
  pulsing ring, the `label` and the primary button carry the urgency. Ink stays
  `onSurface`/`onSurfaceVariant` for ≥ 4.5:1. The primary "Onayla" uses the
  Material `error`/`onError` pair (contrast-guaranteed); snooze presets are
  `AwAlarmActionTile`s in one grid (A9), secondary actions are `TextButton`s. Radii/spacing
  from tokens; the pulse uses an `AnimationController` (repeat), so ring tests
  drive it with `pump()`, never `pumpAndSettle`.
- **A2 — It must be answered, not dismissed.** `PopScope(canPop:false)`: system
  back/ESC does nothing; only Onayla / snooze / complete / open clears it. This
  is the product's "insistent, must be acknowledged" rule (BLUEPRINT §8.2) made
  visual.
- **A3 — Insistence is a seam, and it MUST include sound (shipped round 9,
  OPH-180).** Physical alerting (`AlarmFeedback`) is injected: production plays
  a **looping audio bed + haptic pulse** (`AudioAlarmFeedback`), tests inject
  silence. Round 9's device report proved the haptic-only version wrong: while
  the app is open the ring screen was the loudest surface the user had, and it
  made no sound at all. The bed uses the user's chosen alarm sound (§18 N6) and
  the iOS `.playback` audio session so it is audible with the mute switch on
  **while the app is in the foreground** — never a background audio session
  (NOTIFICATIONS.md §2b rejects that trick). On web, autoplay may be blocked:
  degrade to visual + haptic and offer an explicit "start sound" button — never
  pretend it rang.
- **A4 — Degradation banner is honest, at the top of Home.** When the OS can't
  ring reliably, `AlarmDegradationBanner` says so (amber since OPH-393, below;
  radius `m`) with a fix —
  worst-problem-first, the same cascade as the Settings status row (OPH-139).
  Healthy delivery shows nothing: never nag a user whose alarms already work.
  **Round 19 (OPH-277)** widened it and moved the cascade onto the model
  (`AlarmSupport.worstProblem`): notifications off → provisional (quiet) grant →
  sound off → banners off → exact alarms denied → Time Sensitive off → AlarmKit
  declined. Both surfaces read one ordered list, because the banner and the
  Settings row each carried their own copy and five new conditions would have
  been five chances to disagree. The tap now opens a sheet that NAMES the switch
  and deep-links to it (`app-settings:`, native only) — it used to re-run the
  permission request, which iOS ignores once the prompt has been answered, so the
  "Fix" button could not fix anything. On the web the sheet never links anywhere
  (#19): it asks the browser, or names the address bar's site-info icon and
  offers "Check again", or — with no web push — shows no button at all.
  **OPH-393 (U-05, E-14) — a warning, not an alarm.** The strip is amber:
  `AwTokens.warning` at 10% over `surface`, the warning colour on the 20 pt icon
  only, `onSurface` words (§7). One calm sentence (persona Ek A, "sen", no
  "tap", no "nothing can reach you"), a verb button on the right ("Aç",
  "İzin ver", "Kurulumu tamamla", "Nasıl açılır?") and a 48 pt "×" that hides
  that problem for 7 days (device-local; a different problem still shows). At
  text scale > 1.3 the button drops below the sentence at full width. It is not
  shown while a permission prompt is open, and the probe runs again when the
  prompt closes. A server without VAPID keys (`/push/public-key` 404) is
  `webPushUnconfigured`: an admin-facing sentence, no button. Red stays for
  overdue and destructive actions; the Settings status row uses the warning
  icon too.
  **OPH-500 — "not asked yet" is not a problem.** Until the first alarm opens the
  permission prompt (NOTIFICATIONS §2g) there is no strip, and the Settings row is
  neutral: a plain alarm icon, no amber, one sentence, and a tap that asks now.
- **A5 — Silencing is a state, not a disappearance (round 9, OPH-178).** An
  alarm the user muted indefinitely ("Süresiz ertele") must keep saying so: the
  task row carries a `notifications_off` chip with a one-tap "Geri aç", the
  detail screen a switch, and the task stays **open** — muting is never
  completing. Same rule for a snoozed alarm: the row says "Ertelendi — 22:52"
  (OPH-177). An armed-looking task whose alarm is dead is the worst possible lie
  in this product.
- **A6 — The alarm log is a plain, honest list (round 9, OPH-176).** Settings →
  "Alarm günlüğü" renders the local ring buffer as read-only rows (instant,
  lane, slot, sound) plus one sentence of scope: iOS reports no "delivered"
  event for an untouched notification, so the log shows what was **scheduled**,
  what the user **interacted** with, and what rang **in-app** — it never claims
  delivery it cannot observe. Copy-to-clipboard, no charts: this surface exists
  to make the next device round evidence-based. **Round 19 (OPH-277)** added the
  two rows that make it answer the question it was built for: a request that
  leaves the OS queue after its instant is `delivered`, one that vanishes before
  it is `dropped`. Still never a claim about LOUDNESS — nothing on iOS can say
  that — but "scheduled → delivered, sound off" is now a complete sentence.
  **OPH-395 (E-29):** each row reads as words first — event, surface, "Urgent",
  "Rings at" in the local short format — and the raw line (ISO UTC, slot,
  level, ids) sits behind a per-row "Details" toggle (48 pt); "Copy" still
  copies the raw lines.
- **A7 — A rehearsal, on the real path (round 19, OPH-277).** Settings ▸
  Bildirimler arms a genuine urgent alarm 15 seconds out, through the same
  `schedule` call every other alarm uses. The row states the delay rather than
  implying immediacy, and a failure to arm is reported as a failure — saying
  "armed" for something the OS refused is the exact lie A6 exists against.
- **A8 — A missed alarm is history, not an emergency (round 19, OPH-278).** An
  urgent alarm whose moment passed longer ago than the re-alert chain lasts
  (`max(15 min, last slot + 5 min)`) must NOT take over the screen and must not
  make a sound: it appears as a card at the top of Home, under the degradation
  banner. The card carries the **urgency wash**, not `errorContainer` — A4 owns
  the error colour, and a missed alarm is not a broken app but a task still
  waiting. It names the newest one, counts the rest, and says how long ago.
  Tapping it opens A1's screen in a silent mode: no bed, no haptics, no pulse,
  `canPop: true`, and the time reads "09:00 · 8 h ago". The buttons are
  unchanged, because the alarm still has to be answered. The card looks back 24
  hours and then stops — beyond that the task is simply overdue, and the task
  list is where overdue lives (§22: the same fact in two places, one of which
  never clears, is a dead affordance).
- **A9 — Direction A: one grid, pinned to the thumb (#46, OPH-466/467).** Content on top
  (badge 96 with a pulse ring behind it, the "Acil hatırlatma" label, tabular time, word-safe title); actions
  pinned to the bottom only while the content fits above them — otherwise the whole screen scrolls as one
  page in that order, nothing clipped or overlapped (X-01) — top to bottom: the "Ertele" label, **one equal-width 2-column grid of
  `AwAlarmActionTile`** (56 pt, `surface` fill, 1 px `outline` edge; every preset and "Özel" in
  it, an odd last cell stays empty — never a wider tile), a **full-width "Onayla"** (56 pt,
  `error`/`onError`), then **"Tamamla" | "Aç"** as two 48 pt `link` text buttons. The column is
  screen − 2 × 24, **at most 440** (2 × 216 + 8); desktop and web centre content and actions
  together. **Under 700 pt** of height the badge drops to 64, the "Ertele" label goes and the
  title takes 2 lines, so every action stays on screen. **Above 1.3× text** the grid becomes
  one column and the screen scrolls. **Pressed:** `onSurface` 12% over the tile, scale 0.97, a
  selection haptic; after 300 ms the pressed tile shows a spinner and no button ever renders
  disabled. **Failed:** an `AwInlineError` and a 48 pt "Tekrar dene" tile above the actions,
  the sound stays off. Ink on the wash is `onSurface`/`onSurfaceVariant`; the label is
  `errorOnPage` (`prioUrgent` text measured 3.94 / 4.36 there — it stays the badge's 3:1 mark).
  A screen reader gets one node per piece in that order, each tile a button read as "5 dakika
  ertele, 09:05’te çalar"; "Ertele" is a heading, never the screen's name.
  Every pair is in `contrast.py` ("ring …", both themes). Several alarms at once: list mode,
  OPH-443.

## 15. Pull to refresh (round 9 — OPH-171)

_(Added 2026-07-27. Round 9 #1: "Home, Fikirler, Projeler, Notlar, Dosyalar —
hepsinde aşağı çekip yenileme istiyorum.")_

- **R1 — One indicator, one place: between the pinned filters and the list.**
  A single `AwRefresh` wrapper (`widgets/refreshable.dart`) wraps the screen's
  **scrollable**, never the whole body — so the spinner is born under whatever
  stays pinned (filter chips, segmented buttons) and above the first row, which
  is exactly where the user looks. Track color `colorScheme.primary` on
  `surfaceContainerHigh`, no shadow, no glass (G1: this is content chrome, and
  it sits over content).
- **R2 — Never blink.** The replica answers in milliseconds; a spinner that
  appears and vanishes reads as "nothing happened". The gesture holds the
  indicator for a **minimum ~450 ms**, then slides up. That is the whole
  animation contract: pull → spin in place → release → slide up.
- **R3 — Refresh means "sync now", per screen.** `syncNow()` plus the screen's
  own external truth (Home: calendar events + alarm permission probe; Dosyalar:
  storage status). It never re-mounts the list, never scrolls it, never clears a
  filter or a search query (the S5 rule for search applies here too).
- **R4 — Failure is a snackbar, not an empty screen.** A failed refresh leaves
  the visible data exactly as it was and says why (`localizedError`). Offline is
  not an error state in a local-first app.
- **R5 — Pointer-only platforms get a button.** The wheel does not overscroll,
  so on wide layouts (≥800 px) the section app bar carries a `refresh` action.
  Same capability everywhere, expressed in each platform's idiom — never a phone
  gesture the desktop user cannot perform.

## 16. Home's scroll layering (round 9 — OPH-172)

_(Added 2026-07-27. Round 9 #2 — the OPH-103 philosophy taken to its end:
"sabit kalıp yukarıda listeyi daraltmamalı".)_

- **H1 — On phones, exactly one thing is pinned: the app bar.** The section
  title and the settings button stay; **everything else scrolls** — the
  degradation banner, the Liste | Pano toggle, the quick-add field, the search
  field, the month calendar and the calendar toggle are all slivers of the one
  `home-scroll` view, in that order. Chrome does not get to eat a phone screen
  it is not currently earning. _Rev. 2026-07-29 (round 12 #5 — OPH-213): the
  view toggle and the calendar show/hide leave the scroll entirely — they become
  **app-bar icons** (the Notes pattern), placed left of settings, on phones and
  wide layouts alike. The sliver order becomes: banner, quick-add, search, month
  calendar. H1 gets stronger: the app bar earns its pin by carrying the view
  controls._
- **H2 — Wide layouts are unchanged.** ≥720 px keeps the calendar side panel and
  its own column; the complaint (and the fix) is about the phone.
- **H3 — A view switch that scrolls away must still be reachable (deliberate
  deviation).** In **Pano** the board is a horizontal pager filling the
  viewport, so the Liste | Pano row stays pinned there — scrolling it away
  would strand the user in the board with no way back. List mode scrolls it.
  _Rev. 2026-07-29 (OPH-213): dissolved — the switch now lives in the
  always-pinned app bar, so there is nothing left for this deviation to
  protect._
- **H4 — A scrolling text field keeps its text.** Quick-add's controller lives
  in the parent (a sliver scrolled past the cache extent is disposed), and
  focusing it scrolls it back into view (`Scrollable.ensureVisible`). Typed text
  surviving a scroll is a correctness requirement, not a nicety.
- **H5 — A phone's Home bar is three targets (OPH-398, [ADR-0062](adr/0062-phone-navigation-equal-slot-labelled-capsule.md) §6).**
  Below the rail (< 800 px): ⚡ (only while the Quick Access bubble is off), **"View ⌄"**
  (`HomeViewMenuButton`: the current view's glyph + ⌄, tooltip "View", ≥ 48 × 48) and Settings.
  The menu holds List/Board (checked), the calendar's show/hide and the §34 order with "Reverse";
  on the board, "Edit view" (columns) instead of calendar and order; on both, "Completed"
  (§20 C4, OPH-505). No magnifier in the bar: the
  orb beside the tab bar is the one search glyph (ADR-0055). Home's local filter (§12) is a body
  field, `filter_list` glyph and clear (×), the first sliver of `home-scroll`; the list rests one
  field-height down (a short list is padded so it still can), a pull reveals it, and the same pull
  carried past the top refreshes (`AwRefresh(triggerMode: anywhere)`); a live query keeps it in
  sight. The section title scales down to fit rather than "Ana S…" (AppBar already clamps it at
  1.34×). Wide layouts keep their bar. Measured: `home_app_bar_test` (360/375/393/430 × 1.0/1.3/2.0
  × TR/EN, list and board: ≤ 3 targets ≥ 48, no magnifier, title not cut).

## 17. Date & time display (round 9 — OPH-174)

_(Added 2026-07-27. Round 9 #5: "format 31.12.2026 23:59 olacak … hatta
ayarlardan kullanıcı seçebilecek".)_

- **D1 — One formatter, no exceptions.** Every user-visible instant goes through
  `core/date_format.dart`. `DateTime.toString()` in UI is a bug (round 9 found
  "2026-07-31 23:59:00" in two sheets); hand-rolled `padLeft` formats are a bug
  too — they cannot follow a preference or a locale.
- **D2 — The setting shows results, never patterns.** The picker lists the same
  sample instant rendered in each option (31.12.2026 23:59 · 31/12/2026 23:59 ·
  31 Aralık 2026 23:59 …). A user never sees `dd.MM.yyyy` — the round-1 rule
  (no technical concepts in end-user UI) applies to format strings exactly as it
  applies to hex codes.
- **D3 — "System" is the default and it is honest.** Factory setting follows the
  app language (tr → 31.12.2026 23:59, en → 12/31/2026 11:59 PM). An explicit
  pick overrides it everywhere — including the home-screen widget snapshot, or
  the widget and the app would disagree in front of the user.
- **D4 — Rows stay short.** List rows use the short form (no year inside the
  current year, time always 24h/12h per the chosen format); detail rows and
  pickers use the full form. Same source, two lengths.
- **D5 — One date *input* path, the way there is one date *formatter*** _(added
  2026-07-28, feedback round 10 #6 — OPH-191):_ any field that STORES a time must
  ASK for a time. Task date fields call the shared `awPickDateTime`
  (`core/date_input.dart`): date picker → time picker; an empty field opens on
  tomorrow (OPH-173); backing out of the DATE step changes nothing, while
  dismissing only the CLOCK is not a cancel — the day was chosen, so the time
  falls back to **the existing value first**, then the user's default task time
  (OPH-161). That fallback order is the fix itself: round 10 found the create
  sheet asking for date+time while the detail screen asked for a date and then
  stamped the default on it, **silently rewriting 14:30 to 23:59**. The same
  field, two behaviours, and the destructive one was invisible. **Editing a value
  must never change a part of it the user did not touch.** The rule is what is
  shared, not necessarily the function: the alarm ring screen's custom snooze
  keeps its own picker because its constraints differ (no past instants, "+30
  min" default) — it already asks for a time, which is what D5 requires.
  _Amended 2026-10-16 (OPH-372):_ "When" stores a DAY, not an instant, so it asks for a
  day only (`awPickDate`, same bounds and the same tomorrow opening). D5 is about fields
  that store a time.
- **D6 — Region, not language** _(OPH-408, ADR-0063 #6, U-09):_ the factory default's words
  follow the app language; the order of a date's parts, the 12/24-hour clock and the number
  separators follow the device **region** (`core/format_region.dart`). English UI on a German phone →
  `7 Nov 2026, 13:47`, `6,3 MB`. D3's "follows the app language" is replaced by this.
- **D7 — The default never writes a numeric date.** Rows: today `13:47`, `Yarın 11:00`, this year
  `7 Kas, 13:47`, another year `7 Kas 2025, 13:47`; a detail line says `Bugün 13:47`; a date alone
  carries the year only when it is not this year. A no-break space keeps a date with its time. The
  explicit numeric choices of D2 stay for whoever picks one.
- **D8 — One formatter for every figure** (`core/format.dart`): `awFormatNumber`, `awFormatPercent`
  (`%51,4` / `51.4%`; a ratio over 0 is `—`), `awFormatMoney` (`48.500 TL`, never the code `TRY`;
  `,00` dropped on whole amounts; a symbol several currencies share — `$`, `£`, `¥`, `kr` — is kept for
  the region's own currency and the others show their code, `CAD 100`), `awFormatFileSize` (`1 KB'den küçük`, then at most one decimal),
  `awFormatDuration` (`2 gün 12 saat` / `2 days 12 hours`; no `g`/`sa`; estimates and logged work
  keep counting hours). `test/core/format_single_source_test.dart` fails on a raw `NumberFormat`,
  `DateFormat`, `toStringAsFixed` or hand-built "MB" outside the formatter (names of months and
  weekdays are allow-listed).

## 18. Reminder system settings (round 9 — OPH-179 / OPH-181)

_(Added 2026-07-27. Round 9 #7: "kaç hatırlatıcı gelecek, sıklığı, zil sesi —
kurumsal, adım adım tasarlanabilir bir alan".)_

- **N1 — One destination: Settings → "Hatırlatıcı Sistemi Ayarları".** Chain,
  sounds, snooze presets and the alarm log live behind one row, not scattered
  across the settings list. Reachable from the alarm status row too (the user
  who just found a problem is already looking there).
- **N2 — Presets first, steps second.** Sakin (1 step) · Standart (5) · Israrcı
  (10) as segmented choices; the step editor is the escape hatch, pre-filled
  from the chosen preset. Most users must never touch a stepper.
- **N3 — The chain is a step list, and it says when each step rings.** Each row
  is "N. hatırlatma · +M dakika" with a minute stepper, delete, and "araya adım
  ekle". Above it, a live timeline in the user's own date format
  ("22:42 → 22:44 → 22:47 → 22:52") — the answer to "5 dk sonra ne olacak?" is
  visible before it is experienced.
- **N4 — No drag where drag is a lie (deliberate deviation).** The chain is
  sorted by definition, so dragging step 3 above step 1 would be undone
  instantly; the editor does not offer it (NN/g: never offer a gesture whose
  result the system immediately reverses). Drag-to-reorder IS offered where
  order is the user's to choose: the **snooze presets** shown on the alarm.
- **N5 — Limits are stated, never enforced silently.** Minimum 1 minute between
  steps (the user's own anti-collision rule) shown inline when violated; max 20
  steps; and the live OS-capacity line ("bu profille aynı anda ~N alarm tam
  kapsanır" — iOS keeps only the soonest 64 pending). A silently trimmed chain
  would look like the product losing alarms.
- **N6 — Sounds are chosen by hearing them.** Alarm sound and reminder sound are
  separate rows, each with a preview play button, bundled options first, then the
  workspace's uploaded ringtones. Upload says up front what a file can be used
  for (≤30 s + caf/wav/aiff for OS notifications; anything else can still serve
  the in-app bed) — an unusable file is refused with a reason at upload time,
  not by silence at alarm time.
  _(Rev. 2026-07-28, feedback round 10 #5 — OPH-190:)_ **hearing it means being
  able to stop it.** Three rules, each one a defect round 10 hit: a preview MUST
  be stoppable by the control that offers it — **a control always does what its
  icon says**, and an icon showing "stop" while `onPressed` is null is a lie;
  tapping another sound MUST switch immediately rather than queue behind the
  first (one preview may never disable the others); and leaving the screen MUST
  silence it — audio that outlives the surface that started it is the one outcome
  this section forbids. That last one has a mechanical consequence worth stating:
  the auto-stop is a **cancellable timer**, never an awaited delay, or it keeps
  running after the preview it belongs to is gone. **Every sound the user can
  choose is previewable, including their own uploads** — a library you can only
  audition half of is not a library.
- **N7 — The whole area obeys the alarm-honesty rules.** Every claim here is
  checked against what the OS actually allows (§11 A4/A6): a profile the device
  cannot deliver exactly, a sound iOS cannot resolve, or a mute switch that will
  silence the lane must be said in words, on this screen.

## 19. Destructive actions & swipe to delete (round 10 — OPH-184)

_(Added 2026-07-28. Round 10 #1: "Task silme? Yok. Sağa kaydırma, listeden ya da
detayın en altında — ikisinde de olmalı … ayrıca eklemesi düzenlemesi olan ama
silinmesi unutulmuş başka bişey var mı, iyice bakılması lazım".)_

The audit that produced this section found the delete **engine** complete —
optimistic local delete, outbox mutation, server subtree tombstone, attachment
cascade, reminder reconcile — and **no button anywhere on a task row**. That is
the failure mode this section exists to prevent: a capability nobody can reach is
not a shipped capability.

- **D1 — Every list row that can be created can be deleted, from the list.**
  Reaching a detail screen to delete is a fallback, not the path. Deletion is
  offered by a **swipe from the trailing edge that half-opens and waits** — the
  Apple idiom the user described: the swipe reveals a `Sil` button, and the
  button is what deletes. A single fling must not destroy anything.
- **D2 — Gestures are never the only way.** Every swipe action also exists as a
  visible control: the row's overflow menu, the detail screen's app-bar action,
  or a long-press equivalent. Mice do not swipe (the §15 R5 lesson) and neither
  do switch-control users. A destructive action reachable **only** by gesture is
  an accessibility defect, not a design choice.
- **D3 — Two grades of confirmation, chosen by consequence.** A leaf delete
  (task, note) uses **no dialog**: the row leaves and an **Undo** snackbar takes
  its place. A delete that **cascades or cannot be reasoned about from the row**
  (project, folder, tag) keeps its confirmation dialog, because the cascade
  question must never be skipped (the OPH-110 rule generalized).
- **D4 — Undo is real, not cosmetic.** "Undo" means the mutation has not
  happened yet: the row is hidden optimistically and the actual delete commits
  when the snackbar closes or the screen is left. If the app dies in between,
  **nothing was deleted** — the safe direction. An "Undo" that must re-create the
  record is not offered, because it cannot restore identity.
- **D5 — Destructive visuals are the error role, everywhere.** The revealed
  action pane uses `colorScheme.error` / `onError`, the confirm button is the
  error-colored `FilledButton` of §4, and both are contrast-checked in light and
  dark like any other surface.
- **D6 — Deliberate exception: horizontally paged surfaces.** Board cards live
  inside a horizontal `PageView` that owns the horizontal gesture; a swipe action
  there would either fight the pager or kill the way back to the List. The board
  offers delete in the card's status sheet instead — stated here so the gap is a
  decision, not an oversight.
- **D7 — A bar that offers an action still dismisses itself, and the window it
  shows is the window that exists.** _(Added 2026-08-15, round 18 — OPH-257.)_
  Every snackbar with an action passes `persist: false` through
  `widgets/snackbars.dart`; Flutter 3.44 defaults `persist` to `action != null`,
  which silently converts every undo bar into a permanent one — measured, and
  the reason the owner reported the same bar twice. Two consequences bind:
  **(a)** the bar going away *is* the commit (`commitNow`), so an undo the user
  can no longer see is an undo they no longer have — dismissing it, or starting
  another delete, accepts the pending one instead of leaving it hanging for a
  window nobody is being shown; **(b)** a control that has stopped working must
  not stay on screen, and if it is tapped in the frames it spends animating
  away, it says so (`common.undoTooLate`) rather than doing nothing. D4 stated
  this behaviour from round 10; until OPH-257 nothing implemented it — the
  early-commit path existed as an uncalled method.

## 20. Completed work: it stays, then it moves (round 10 — OPH-185 / OPH-186)

_(Added 2026-07-28. Round 10 #2 and #3: "tamamlandı olarak işaretlediğimde
kayboluyor — hayır, aynı gün içinde aynı gününde gözükmeli … tüm tamamlananları
bir yerden görmek gibi bişey olabilmeli".)_

- **C1 — Completing is feedback, not disappearance.** A task completed today
  stays in its own group for the rest of the local day, sorted to the **end** of
  that group. Vanishing at the instant of the tap makes the user doubt what they
  just did, removes the only natural undo (tap it again) and hides the day's
  progress. At the next local midnight it leaves the planning lists.
  _Rev. 2026-07-29 (round 12 #3 — OPH-211): the stay applies **only when the
  task's due date is today, or it has none**. An overdue task completed today
  leaves the planning lists immediately — "Geciken" holding a struck-through row
  says nothing ("the task was late, and now it is done" is the archive's
  sentence, not the planner's). Its address is §C4 from the moment of the tap._
  _Rev. 2026-11-07 (OPH-394, E-06): a group header's number counts what is still
  owed — a done row stays visible but is not counted. A deadline that passed
  earlier today files the row under Overdue, the moment the row turns red; a
  subtask is listed in its parent's detail, not as a Home row (unless its parent
  is not on the list)._
- **C2 — Done work is quiet, not dead.** _Scope, made explicit 2026-08-24
  (OPH-281): this section is about the TASK ROW. A checklist inside a note body
  is a §29 object and follows the reading view — green tick, text untouched. The
  PDF exporter cited C2 for a note's checklist and so printed something the
  screen it was exported from visibly disagreed with._ The whole row calms down
  together:
  `surfaceContainerLow` card, struck-through title in `onSurfaceVariant`, muted
  date/subtitle, and the alarm chips (urgent marker, snoozed, muted) **removed** —
  a finished task has no alarms, so showing them would be a false claim (§11 A5),
  not just noise. The check circle keeps its **full-strength** `success` fill:
  muting it toward the surface was measured and drops the check glyph to ~2.3:1,
  under the §5 floor. The calm comes from the row, not from weakening the one
  mark that says "done" — which is also how Apple Reminders reads.
- **C3 — Calm is built from tokens, never from `Opacity`.** An opacity wrapper
  makes contrast unmeasurable and silently voids the §5 floors (≥ 4.5:1 text,
  ≥ 3:1 icons). Every muted value is an explicit token pair that `contrast.py`
  checks — the completed row contributes eight of them (title/body ink and the
  success fill + its glyph, in both themes). The completed treatment must also
  stay visually distinct from the selected-day `dimmed` treatment — two
  different meanings may not share one look.

  **Amended round 22 (OPH-301), because the rule was written and broken anyway.**
  The selected-day recession was an `Opacity(0.45)` wrapper on task rows and
  event rows, and an inactive team member was an `Opacity(0.55)`. Measured:
  **2.13:1** and **2.63:1** for variant text, against a 4.5:1 floor — and none
  of it visible to `contrast.py`, which compares colour pairs and cannot see
  through a layer. `FAILURES: 0` had never once looked at them. The report came
  from a user: *"other days are deliberately translucent, which is hard to
  read."*

  Three things follow, and the second is the one worth remembering:

  1. **Recession is a container step, not an alpha.** A receded row takes
     `surfaceContainer` on light and `surfaceContainerLowest` on dark — darker
     than its surface in both, and a different step from the completed row's
     `surfaceContainerLow`, per the rule above. Four new pairs; worst is 6.83:1.
  2. **There is no alpha that both reads as dimmed and stays legible.** Holding
     4.5:1 for `onSurfaceVariant` on white needs **α ≥ 0.79**. So "fade it a
     bit" is not a design option for text — de-emphasis has to move onto the
     container, or onto saying the thing in words.
  3. **Say it once.** The group header's own 0.70 dim (3.63:1) is gone with
     nothing put in its place: the SELECTED day's header already takes the
     accent, so fading the other six encoded the same fact twice. The inactive
     team member lost its fade for the same reason — the subtitle already says
     "deactivated".

  A rule nobody can verify mechanically will be broken again, so C3 now has a
  gate: **`npm run check:opacity`** fails the build on an `Opacity` wrapper in
  `apps/app/lib`. A genuine exception is marked `// opacity-ok: <reason>` in the
  comment block above the line and must carry its own contrast argument — §22
  Q4b is the worked example, and the board's drag ghosts are the other two
  (the floating card measures 5.22:1 *with* the wrapper; the hole it leaves
  behind is a placeholder, not text anyone is asked to read).
- **C4 — Yesterday's work has an address.** Everything completed lives in
  **Settings → Tamamlananlar**: a reverse-chronological timeline, day-headed,
  paged as the user scrolls, sorted by **the task's own date when it has one and
  by its completion time when it does not**. It reads from the local replica —
  the data is already there, and an archive that needs the network is an archive
  you cannot trust. Its scope is stated above the data (v1: `completed` only),
  the way the alarm log states its own.
  _Rev. 2026-12-22 (OPH-505): Home's "View ⌄" opens it too (§16 H5), and so does C6.
  It starts with "This week N · last week M", counted by completion time over the whole
  replica, not over the loaded pages: local Monday-first weeks, as the calendar draws
  them; cancelled and reopened tasks are not in it. Two counts, never a percentage,
  arrow, chart or target._
- **C5 — The widget agrees with the app.** The same day-long persistence and the
  same muted row apply to the home-screen widget (§8 W6/W9). A task the app shows
  as done today and the widget shows as gone is the contradiction §17 D3 already
  rules out for dates.
- **C6 — Today says when its plan is done (OPH-504, Epic 39).** Once no open task
  is overdue or on today, and at least one was completed today, Today ends with one
  quiet line on the page: a check, "Today's plan is done · N tasks", both in
  `onSurfaceVariant`, and a "Completed" link to C4 (≥ 44 pt; it moves under the
  sentence when large text needs the width). N is what was completed on this local
  day, late tasks included although C1 already took their rows off the list; a
  cancelled or reopened task is not counted. The line folds with its section, sits in
  the selected day's group when that day is today, and Today's header is there to
  carry it even without a row. Never under a tag filter or in a search, and not on an
  empty Home, whose own state says "all caught up". A plain statement: no modal,
  sound, animation, streak, score or comparison.

## 21. Screen transitions (round 10 — OPH-194)

_(Added 2026-07-28. Round 10 #10: "sola doğru kayarak başka sayfaya geçerken
önceki sayfanın silueti kalıyor, 1 sn sonra siliniyor — donma takılma gibi
duruyor". It was not a performance problem; it was this design system's own
background rule.)_

- **T1 — A route is opaque to the route beneath it.** During a push or pop both
  routes are mounted; if the incoming screen's background is translucent, the
  outgoing screen shows through it and reads as lag. Screen backgrounds are
  therefore composited **per route** (§4 "Backgrounds"), not inherited from a
  single wash under the Navigator. This is testable and must be tested: pump a
  transition halfway and assert the outgoing screen's content is **not** on
  screen.
- **T2 — One transition family, all platforms.** `pageTransitionsTheme` is set
  explicitly, at `AwMotion.base` (220 ms). Leaving it unset means Android gets
  Zoom, iOS gets a Cupertino slide and desktop gets a third thing — three
  different products wearing one design system. Reduced-motion settings are
  respected.
- **T3 — Tabs are not a stack.** Switching sections in the shell
  (`StatefulShellRoute.indexedStack`) is instant and animation-free; sections are
  places, not pages you travel between (OPH-108). Only pushed routes — detail,
  settings, editor — animate.
- **T4 — Glass is measured during motion, not only at rest.** `BackdropFilter`
  samples whatever is painted behind it, so a transition is where blur costs the
  most and where it can sample the wrong thing. Any change to the glass chrome or
  the background composition is profiled mid-transition on a real device.

## 22. Reachability: the rule this round exists because of

_(Added 2026-07-28, feedback round 10 #9.)_

**A field in the schema, a method on the store or an endpoint on the server is
not a feature until a person can reach it.** Round 10 was mostly not about
missing code: task deletion, subtasks (`parent_task_id`, cascading server-side),
manual ordering (`sort_order`), task color (`color_rgb`) and widget
interactivity were all built, wired and tested at the layers below the UI — and
invisible above it.

Two consequences, binding on every future task:

- **R1 — Every task that adds a capability names its surface.** "Where does the
  user touch this, on phone and on desktop?" is part of Definition of Done, not
  a follow-up. If the answer is "nowhere yet", that is written down in the task
  and in the parking lot — never left implied.
- **R2 — CRUD is audited as a matrix, not per feature.** Entities × {create,
  read, update, **delete**, undo, empty state, error state, offline} is walked
  deliberately (OPH-195). Delete is the cell that goes missing, because it is the
  only one no happy-path demo ever exercises.

### 22a. A document owns its screen (round 18 — OPH-271)

_(Added 2026-08-15. The owner, mid-round: "not yazma ve düzenleme ekranında FAB
butonların tamamı görünmez olmalı … hızlı erişim butonu, ekleme butonu ve AI
sohbet butonu".)_

Reachability (§22) says a capability nobody can reach is not shipped. Its
corollary is this: a surface where the user is **producing** something must not
be covered by shortcuts to producing something else.

| # | Rule | Why |
| --- | --- | --- |
| U1 | **On a note — read or written — nothing floats.** The section FAB, the AI button and the quick-access bubble are all hidden while a document owns the screen. | Three separate controls sat over the text, two of them offering to start a *new* thing to someone already writing one. On a phone the bubble also lands where a thumb rests. |
| U2 | **The route decides, not the widget.** `awIsDocumentRoute` matches the shape (`/notes/<anything>`, `/edit-note/<id>`), and both layers ask it — the shell through `GoRouterState`, the bubble through the router delegate, because it sits above the Router. | The editor has four entry points and one (`/edit-note/:id`) is easy to forget; a list of literals would rot at the fifth. A provider raised by the screen was tried first and rejected: Riverpod forbids writing one from `initState`, and deferring to a post-frame callback flashes the buttons on the way in. |
| U3 | **The markdown import preview counts too.** | It is the same document one tap before it becomes a note, and it carries its own primary action. |
| U4 | **They come back when the document closes** — the controls belong to the lists, and the way back is the ordinary one. | Hiding must not become losing (§22 again). |

## 23. Quick Access: the sidebar section and the floating button (round 11 — Epic 18)

_(Added 2026-07-29, request round 11 #1: "Notion'daki sol menü gibi… mobilde iPhone'un
o beyaz noktası gibi sürüklenip bırakılan, tıklayınca aynı listeyi açan bir düğme."
Entity: BLUEPRINT §4.12; sync decision: ADR-0018. **Calibrated 2026-07-29 by OPH-196's
research pass** — the revised numbers and the three resolved conflicts are marked
"(OPH-196)" below; sources sit under OPH-196 in TASKS.md.)_

- **Q1 — One list, three surfaces.** The extended rail section (≥1160), the narrow
  rail's popover and the phone's floating-button panel render the **same store in
  the same order**. A shortcut added on the desktop appears in the phone bubble
  after sync, in the same position. The surfaces may differ in chrome, never in
  content or order.
- **Q2 — Quick Access is not the favorite star.** The warning-colored star
  (projects, notes) sorts a list in place; Quick Access composes a personal,
  cross-entity navigation list. Distinct affordance, distinct glyph: Quick Access
  uses `bolt` everywhere (menu items, rail header, app-bar fallback), never the
  star, never `AwTokens.warning` as its identity color.
- **Q3 — Rows read left to right: identity, name, hints.** Emoji if set, else the
  kind icon (project → the project's folder glyph tinted by project color, task →
  check circle, note → description, folder → folder, file → file, url → link);
  then the user's title; then, when applicable, a color dot and — for `url` rows —
  an external-link glyph. The glyph is mandatory for external links (G5: color
  alone never carries meaning; leaving the app is meaning).
- **Q4 — Bubble physics (phone).** The button drags freely under the finger and,
  on release, snaps to the nearest vertical edge with `AwMotion.base` and the
  standard emphasized curve. Diameter 56 px (≥44 px target, §5). Position persists
  device-locally as edge + height fraction, clamped inside safe areas and above
  the keyboard inset — and, on a phone, above the glass bar and the FAB lane
  (`kBubbleBottomReserve`, OPH-359). **Factory position: DOCKED (OPH-362)** — the bottom of
  that band is the dock: the button rests in the glass bar's own row, centred on it, on its
  edge (right by default), and **the layout keeps that lane free** rather than the button
  covering whatever is there. The shell's capsule ends a gap short of it (`AwBubbleDock.width`,
  72 px on a phone). A page OUTSIDE the
  shell — a root-navigator page route, go_router's or a pushed one — has no bar and so no dock:
  while one is on top a docked button steps aside (`AwModalRouteObserver.outsideShell`) and the
  page keeps the whole screen (OPH-391, E-09; until then it ended a lane above the bottom, a
  ~100 pt band of wash under task detail, settings and notes). A drag
  that lets go below the free band docks; anywhere above it is the person's choice, and then
  the page is not shortened: `awListPadding` / `awScrollEndPadding` / `awPagePadding` end every
  scrolling page above the button (`AwBubbleClearance`, OPH-361 — the FAB lane's rule applied to
  the bubble). A keyboard covers the bar's row, and a docked button goes with it. Its
  accessibility node is the 56 px button with one action, tap — the drag is not announced
  (OPH-363: the pan recognisers made it a screen-sized scroll region on the web). History: 35 %
  height until OPH-359 (on every row's ⋮, form switches and the count's own text); just above
  the FAB lane until OPH-362 — padding a list's END cannot uncover what a page draws at that
  height on first sight (a member's ⋮, the second approval's "Approve", the end of "Save";
  UI-AUDIT #57 retest). After 3 s idle it half-recedes into the edge and
  dims to **40 % opacity — the platform's own default, not a taste call (OPH-196:
  AssistiveTouch "fades to 40 % opacity a few seconds after you stop using it")**;
  any touch restores it fully. While a modal route (dialog, sheet) is open, and on
  auth/onboarding screens, the bubble is hidden entirely — a floating control over
  a modal is two competing surfaces. _(Amended by ADR-0062 §5, built by OPH-397: on phones the
  bubble is off by default, and its ways in are the ⚡, the palette's "Shortcuts" and a long press
  on Home (§44 F6). Turned on, there is no dock: it rests inside the safe area on the floating
  gutter, at the bottom of its band just above the "+" (`kBubbleFactoryPosition`), shows on the
  shell only (gone on every pushed page, which gives up nothing for it), and its idle state only
  fades — nothing slides past the screen's edge (U-03); the intro card opens above it, clear of
  the system bar (A-03).)_
- **Q4a — The recede is paint, never the hit box (OPH-196; the slide is gone since OPH-397 —
  only the 40 % fade remains, U-03).** Q4's two clauses
  fight: a 56 px control translated half off-screen leaves a 28 px target and
  breaks §5's 44 px floor. So the gesture/`Semantics` box stays fully on-screen at
  56×56 and never moves; only the painted circle inside it slides toward the edge
  and is clipped by it. This is what AssistiveTouch and Messenger's chat heads
  actually do ("partially moved outside of the screen", snap-with-bounce on
  release) and it keeps the target legal while the button still looks parked.
- **Q4b — The 40 % dim is a named exception to §20 C3 (OPH-196).** C3 bans
  `Opacity` for calm because dimmed text stops being measurable. The receded
  bubble carries no text anyone is asked to read and returns to full strength on
  first touch, so it is the one place an opacity animation is correct. Its own
  colour pair (glyph on container) is contrast-checked at **full** opacity in
  `scripts/design/contrast.py`; the exception is written in the code that
  implements it, never re-derived. **While the button carries a count (Q10) it
  neither recedes nor dims at rest** — a count is text somebody is asked to read,
  which is exactly what this exception excludes (EE-294). **While the content
  under it scrolls it fades whatever it carries** (OPH-359): the count is painted
  outside the fade, so it is never dimmed.
- **Q4c — The bubble is not a FAB (OPH-196).** Material's rule is one FAB per
  screen for the screen's single most important action; the quick-add FAB owns
  that slot and does not move. The bubble is a persistent *navigation* control,
  which is why it must live on the opposite side of the screen, must be
  switch-off-able (Q5), and must never render while a FAB-bearing modal is up.
- **Q5 — The bubble is optional and never the only way.** Settings owns a toggle
  (factory: off on phones since ADR-0062 §5; it was on). The bubble only appears when the list is non-empty. When the
  toggle is off — or on platforms without the bubble — the entry point is a `bolt`
  icon in the Home app bar. A gesture-only or overlay-only feature would repeat
  the mistake §19 D2 exists to prevent.
- **Q6 — Empty states are micro, not monumental.** The rail section shows a single
  hint line ("add from any ⚡ menu" in spirit), not an `AwEmptyState` card; the
  phone panel may use the standard empty state since it owns the whole sheet.
- **Q7 — Emoji is input, not a dependency.** The picker is: recents (device-local)
  + a curated ~48 grid + a free single-grapheme text field (the system keyboard's
  emoji page is the real picker; the field also serves desktop). No emoji-picker
  package — that dependency would need an ADR it cannot justify. "Remove" returns
  the row to its kind icon.
- **Q8 — Color is an accent, never a text color.** The user's color renders as a
  10 px dot (and the panel row's leading tint at most); titles and subtitles keep
  their normal `onSurface` roles so the ≥4.5:1 floor never depends on user input.
  The swatch set is the project palette, reused verbatim — no second palette is
  invented.
- **Q8a — The dot carries its contrast in a ring, not in its fill (OPH-196).**
  "≥3:1 against the surface" and "the project palette verbatim" cannot both hold
  for a bare fill: measured against the real surfaces, **5 of the 10 palette
  colours fail in light** (#F59E0B 2.15, #14B8A6 2.49, #10B981 2.54, #0EA5E9 2.77,
  #F97316 2.80 on `#FFFFFF`; worse on glass) — and project colour is not even
  bounded to the palette, since the full grid offers any `Colors.primaries` shade.
  So the dot is the user's colour filled, with a 1 px `outline`-token ring
  (`#63789E` light 4.46:1, `#7186B5` dark — both already guarded). WCAG 1.4.11
  measures the *boundary* of a non-text control, and the ring is that boundary;
  the fill stays honest to what the user picked. Quick Access therefore offers the
  10-swatch palette only — the unbounded grid stays in the parking lot, because
  no ring can rescue a fill nobody bounded.
- **Q9 — Dragging is never the only way to reorder (OPH-196).** Drag-and-drop is
  the one interaction a screen-reader user cannot aim: the accessibility
  literature's standing answer is a parallel path — per-row "Move up" / "Move
  down" actions plus a live-region announcement of the new position. Every Quick
  Access surface therefore carries both: the pointer/touch drag handle **and**
  `quick.moveUp` / `quick.moveDown` in the row's own menu. Same rule, same reason
  as §19 D2 and the K3 board lesson; the bubble's *position* needs no such twin,
  because position is a preference and the panel is the function.
  **Amended by OPH-405:** on a pointer layout the rail's handle is its own
  32×32 column after the ⋯ menu (also 32×32), 8 px apart, both columns aligned
  row to row; it shows while the row is hovered or holds keyboard focus and keeps
  its space otherwise. Flutter's default handle (painted over the trailing edge)
  is never used; touch platforms drag by long-pressing the row, with no handle.
  **Amended again (OPH-405, cila 4 T-05):** the held empty column cut every
  resting name short ("Design Sys…"). The handle now takes room only while it
  shows, 8 px *before* the ⋯ menu; the menu stays one aligned column at the
  row's trailing edge in every state, so the target a pointer aims at never
  moves and only the hovered row's name shortens.
- **Q10 — A pinned entry is the app's, not the person's (EE-294).** Some doors
  must exist for the person without them putting them there — today the
  Approvals entry, for anybody with approval authority, which on a phone has
  no room in the bottom bar. Such an entry is *pinned*: it is not a
  `quick_links` row, it does not sync, it counts against no cap, and it has no
  menu — it cannot be renamed, moved or removed (the named exception to Q9: it
  is not in the order). On the phone it is the first row of the panel, above a
  divider, with a count where a shortcut has its menu; it counts as "not empty"
  for Q5, so the button appears for somebody with no shortcuts of their own,
  and the button (or the ⚡ fallback) wears the count. On a wide layout the same
  door is NOT in the rail's Quick Access section: it sits in the rail directly
  under the section it belongs to (Approvals under Requests — the first thing
  in `NavigationRail.trailing`, never a destination, because destinations are
  the shell's positional branch identity). Q1's "same content" holds as "the
  same doors": the chrome decides where a pinned door sits, never whether it
  is there. A count is `AwCountBadge` everywhere — the `error`/`onError` pair,
  nothing at zero, "99+" beyond — and where it sits on another coloured shape
  it wears a surface-coloured ring (§7.1).

## 24. AI surfaces: the FAB, the bubble, the confirm card (round 11 — Epic 20)

_(Added 2026-07-29, request round 11 #2. Architecture: [AI.md](AI.md) + ADR-0019;
spec: BLUEPRINT §12.16. The owner's rule that shaped the gesture: "when the bubble
opens I can lift my finger and it stays open.")_

- **AI1 — Two FABs, two corners, forever.** The quick-create FAB stays bottom-right;
  the AI FAB lives bottom-left. Neither moves, neither replaces the other, and no
  screen shows a third floating action. On rail layouts the AI entry sits at the
  rail's bottom; desktop gets click-to-talk plus a keyboard shortcut. _(Amended by
  ADR-0062 §3: on phones the microphone joins "+" in one cluster on the right and the
  bottom-left corner stays empty; AI2 is unchanged. Built by OPH-397, §44; on rail layouts the
  same cluster stands at the window's end, never on the rail.)_
- **AI2 — The gesture machine is fixed:** press-and-hold (≥250 ms) opens the bubble
  and records with a live partial transcript; dragging left ≥80 px cancels (haptic);
  **releasing the finger locks recording and keeps the bubble open** — lift-to-lock,
  the owner's rule. Stop, or 2 s of silence (VAD), finalizes. A plain tap opens the
  bubble in text + mic-toggle mode — the hold gesture is never the only path (§19 D2,
  the K3 lesson).
- **AI3 — The bubble is an opaque content surface.** Streamed answers, transcripts
  and cards render on opaque panels; glass stays chrome-only (G1). All bubble text
  meets the §5 floors in both themes like any other surface.
- **AI4 — Every state has a face, and no state lies.** Listening (waveform),
  thinking (indicator), streaming (tokens + a live Stop), error (the
  `status_views.dart` idiom + retry), offline/unconfigured (honest copy + "save to
  Inbox" — voice capture works with zero AI; since OPH-402 the unconfigured face
  also has "Connect a provider", and with no provider the microphone dictates
  instead of opening the bubble, §48). Latency budgets: partials <300 ms
  cadence, finalize ≤500 ms, first token <2 s, full card <4 s; exceeding them shows
  progress, never a frozen surface.
- **AI5 — Proposals are cards, commits are human.** Extraction output renders as a
  confirm card reusing the create sheet's field rows (one date-input path — §17 D5),
  one row per proposed task, each independently toggleable, with the model's source
  phrase ("yarın 15:00") shown beside the resolved value. Nothing writes until the
  user accepts; accepted tasks go through the store's optimistic+outbox path and get
  the §19 undo idiom. **One deliberate exception since round 14 (owner decision,
  OPH-230): the quick-add ✨ rider auto-applies — see AI11.** Everywhere the AI
  proposes work that does not exist yet (bubble, voice, share), the card stays the
  law.
- **AI11 — The ✨ rider is optimistic, and failure means "plain quick add".**
  Tapping ✨ commits the typed text IMMEDIATELY as a normal quick-add task (round-14
  defaults included, §26) — the row itself is the feedback, marked with a small
  "AI is filling this in" progress badge (`ai-enriching-*`). Extraction runs in the
  background and lands as an UPDATE to that row (extra proposed tasks are created
  whole); the confirm card never appears on this path. Any failure — offline, slow
  provider, nothing extractable — simply clears the badge and leaves the plain task
  standing: the user never loses text, never waits, never reads an error for a task
  that already exists. Auto-applied proposals still report accept/reject to the
  `ai_action_log` (audit parity with the card). The card-first rule (AI5) is
  untouched wherever the AI would CREATE new work from nothing; here the human
  already committed the entry by typing it — the AI only decorates it.
- **AI6 — AI output is text, not surface.** Answers render as plain text / limited
  markdown — no HTML, no auto-opened links, no embedded webviews; `alliswell://`
  links route through the ADR-0016 resolver (navigation-only by construction).
- **AI7 — Provenance is visible.** Every AI message carries a context chip that
  expands to exactly what was packed and sent (T0/T1/T2 tiers, AI.md §7); shared-in
  text is visually framed as quoted external content. Trust is a UI feature. (Not built
  yet; what the user attached with "@" is shown — §41.)
- **AI8 — Consent is a screen, not a checkbox.** Per provider, before first use:
  what leaves the device, where the key lives, the provider's retention/training
  stance in one honest sentence — and an amber warning where the truth is
  uncomfortable (Gemini free tier trains on data). No AI surface is reachable
  pre-consent.
- **AI9 — Voice respects language.** STT locale follows the app language with a
  per-utterance override chip; the transcript is always editable before anything is
  sent; extraction is told the transcript language so titles stay in the user's
  words ("Ahmet projesine…" is never translated).
- **AI10 — Accessibility parity.** VoiceOver/TalkBack users get the tap path, typed
  input, labeled states and 44 px targets; press-and-hold, swipe-to-cancel and VAD
  are conveniences, never requirements; the bubble spring has a reduced-motion
  variant.

## 25. Recurrence: the switch, the dialog, the sentence (round 12 — Epic 19)

_(Added 2026-07-29, feedback round 12 #1: "çok detaylı configure edilebilir olmalı…
maksimum esneklik… belkemiği özelliklerimizden biri." Rule model and materialization:
[ADR-0020](adr/0020-recurring-tasks-and-materialization.md); product spec: BLUEPRINT
§12.17. The dialog the user pointed at is Google Calendar's custom-recurrence sheet.)_

- **R1 — The switch opens the dialog exactly once.** "Tekrarla" is a `SwitchListTile`
  in the detailed create sheet and in task detail, in the same Column as the other
  switches (urgent, mute alarms). Turning it **on for the first time opens the
  configuration dialog immediately** — a switch that can leave a half-configured rule
  behind is a lie about state (§11 A4). Cancelling the dialog turns the switch back
  off; there is no "on but unconfigured". Turning it off later is R7, not a silent
  reset.
- **R2 — A configured rule reads as a sentence, not as a form summary.** Under the
  switch sits one line — "Her ayın 22'sinden sonraki ilk Pazartesi · bitiş yok" — with
  **Değiştir** beside it. The sentence is **generated from the rule per language**, not
  assembled from translated fragments: Turkish and English build their own word order
  from the same object. i18n has no plural machinery (ADR-0009), so every count form is
  its own key (`repeat.everyNWeeks.one` / `.other`), never a runtime `+ 's'`.
- **R3 — Presets first, "Gelişmiş" second.** The dialog opens on five presets (her gün /
  her hafta / her ay / her yıl / hafta içi). Everything the three scenario classes need
  lives one disclosure deeper: **day of month** (with the clamp stated in plain words —
  "kısa aylarda ayın son gününe çekilir"), **Nth weekday** (1..5 + "son"), **"ayın
  X'inden sonraki ilk {gün}"** and **first/last {weekday}**, plus the end condition
  (asla / tarihe kadar / N kez). The advanced section is a disclosure, never a second
  screen — the user must see the preview change as they build the rule.
- **R4 — "Sonraki 5" is the proof, and it is never hidden.** The dialog shows the next
  five real dates, recomputed on every edit from the Dart engine port (ADR-0020 §6), and
  it shows **clamping and skipped months truthfully**: pick the 31st and February reads
  28/29. This preview is the only place a user can confirm the system did not quietly
  break their rule, so it stays visible above the fold — no scrolling to reach the
  answer, on the narrowest supported width.
- **R5 — The dialog owns its controllers.** Round 11 shipped this bug three times: a
  `TextEditingController` disposed the instant `showDialog` returned, while the route
  was still animating out, rebuilds the field and throws. Any dialog with a field owns
  its controllers for its whole lifetime.
- **R6 — The badge is quiet and everywhere the task is.** A recurring occurrence carries
  a small ↻ next to its metadata in list rows, task detail and the board card — same
  weight as the other row chips, never a colour of its own, with the rule sentence as
  its tooltip/semantics label. It disappears in the completed treatment along with the
  alarm chips (§20 C2): a finished occurrence does not repeat.
- **R7 — Stopping is honest about the past.** "Tekrarı durdur" removes the **future**
  occurrences and keeps every past and completed one, and says so in the confirm copy. The
  occurrence you stop from (the task the switch sits on, or today's/the first upcoming one)
  and every earlier open one stay as plain tasks, unlinked from the series; only open
  occurrences after it go (#32, OPH-417). "Delete this and future" removes the swiped
  occurrence too. The switch reads off wherever the series row is gone, and goes off the
  moment Stop is confirmed, offline too: the app applies the same cut to its own copy and
  sends it as the day after the kept occurrence, so both sides cut in the same place (OPH-418).
  A finished task is a historical fact (§20 C4); deleting history to tidy a rule would
  rewrite what the user actually did.
- **R8 — Scope is a question with a default, and the default follows the field.**
  Editing an occurrence asks "Yalnız bu / **Bu ve gelecektekiler** / Tümü" with the
  middle option preselected — the user's own rule ("birinden değiştirilince
  gelecektekilerin hepsi"). One exception, stated in the dialog: **moving a single
  date defaults to "Yalnız bu"**, because rescheduling one appointment is not
  rescheduling the series. Two things the answer means, decided in code
  (OPH-206) and visible to the user: **"Yalnız bu" keeps the row inside the
  series** — it stays a modified occurrence, badge and all, rather than
  becoming a loose task — and a date edit under the wider scopes moves **the
  time of day**, never the pattern ("bundan sonra 14:00'te"), because the days
  belong to the rule.
- **R9 — Accessibility parity.** The whole dialog is reachable by keyboard and screen
  reader: presets are radio semantics, the advanced builders are labelled fields (never
  bare dropdown glyphs), the preview is readable as text rather than as a chart, and
  every control clears the 44 px floor. Contrast is checked in both themes like any
  other surface — the dialog introduces no new colour.
- **R10 — After completion (OPH-375, ADR-0056).** A two-segment switch tops the
  dialog: **"Takvime göre / On a schedule"** (everything above, the default) and
  **"Tamamlanınca / After completion"**. The second mode has no pattern, so the presets
  and "Sonraki 5" give way to one interval field (labelled above, 1..366) with a
  full-width **gün / hafta / ay** unit switch under it — beside each other the units
  wrapped letter by letter at 390 px — and ONE date: **"Bugün tamamlarsan / If you
  complete it today"**, with the hint that the count runs from the completion, early or
  late, and the time of day stays. The end condition stays under Gelişmiş. The sentence
  reads "Tamamlanınca 90 gün sonra · bitiş yok" / "90 days after completion · no end".
  Such an occurrence asks **no scope question** — the next one is copied from it, so an
  edit carries forward — and deleting the open one stops the repeat in the same
  undoable commit (a finished one is deleted alone). Turning Repeat off keeps the open
  one as an ordinary task, and the stop dialog says so ("Bu görev kalır…"). EN "After completion" wraps to two
  centred lines in its segment at 390 px; TR fits on one. Tokens only, no new colour;
  checked in light and dark, EN and TR.

## 26. Creation defaults & the quick-add deadline ask (round 14 — Epic 21)

_(Added 2026-08-05, feedback round 14. The owner's stance: a task worth writing
down deserves a deadline, a reminder and an alarm by default — friction belongs
at capture time, not at 02:00 when nothing rang.)_

- **C1 — A new task is born medium + urgent-armed.** The create sheet opens with
  priority **medium** and the **urgent-alarm switch ON**; both are visible fields
  the user can flip before saving — defaults, never hidden behavior. Editing an
  existing task shows the task's own truth, untouched.
- **C2 — A deadline auto-arms its reminder, one hour before.** Picking a due date
  (create sheet, quick add, ✨ rider) sets the reminder to **due − 1 h**
  (`kAwAutoReminderGap`) — visibly. The derived value FOLLOWS the deadline while
  it stays derived; the moment the user hand-picks or clears the reminder it is
  theirs, and no due-date edit ever overwrites it again (§17 D5's "editing must
  not change what the user didn't touch", applied to derivation). Clearing the
  due date takes a still-derived reminder with it. _(Amended by OPH-501: in the
  create sheet a deadline an hour or less away derives no reminder; it would
  already have passed.)_
- **C3 — Home quick add asks for the deadline, once, skippably.** Submitting the
  Home quick-add bar opens the one shared date+time picker (§17 D5) prefilled
  with the selected calendar day. Backing out is the skip path: the task still
  lands instantly — on the selected day at the default task time when one is
  picked (the bar's own promise), dateless otherwise. Inbox capture stays a
  dateless capture box (§10) — the ask exists only where the user is planning,
  not where they are unloading. _(Amended by §39 Q4, OPH-373: when the typed
  text already gives a deadline, a When day or a repeat, the ask is skipped and
  the text wins.)_ _(Amended by OPH-401, polish 2 R-04: backing out is a skip,
  not a cancel, so the date step's button says so — "Tarihsiz ekle" with no day
  selected, "Seçili güne ekle" with one — never "İptal". Taking the task back is
  the "Geri al" of §47 Q6. On a phone the keyboard closes after the add, since
  the list moves to the new row; a wide window keeps the field focused for the
  next entry. A touch outside the bar closes the keyboard and keeps the text.)_
- **C4 — Defaults apply at every birth point identically.** Sheet, quick add and
  ✨ rider share `task_defaults.dart`; a surface that creates tasks and skips it
  is a bug (§22 reachability logic applied to behavior parity).

## 27. Exporting a note, and the app's own mark (round 16 — Epic 23)

### E1 — Export is a menu item, not a fifth icon bar button

The note editor's app bar is already at the phone's limit (§ OPH-201), so
"Export as PDF" lives in the overflow menu — alongside Quick Access, above it,
with a `picture_as_pdf_outlined` leading icon. The menu is NOT gated on the note
having been saved: the document being exported is the one in the editor.

### E2 — Producing a file is slow enough to need a face

Fonts have to be decoded and embedded media fetched, so the export shows a
BLOCKING, non-dismissible progress dialog ("Preparing the PDF…") and only then a
sheet. Silence while an app works is the failure mode this rule exists to
prevent — the same reason uploads got visible state (§10 F2).

### E3 — Name the way out after what actually happens

The result sheet offers what the platform really does, never a label for
something that does not happen:

| Platform | Actions |
| --- | --- |
| iOS / Android | **Share** (the OS sheet — which is also where "Save to Files" lives, so the subtitle says so) · **Save to Files** (system document picker) · **Print** |
| Web | **Download** · **Print** (the browser's print preview) |
| Desktop | **Save** · **Print** |

Backing out of the save dialog leaves the sheet open. Closing it silently would
read as success.

### E4 — The page is always light, and always legible

A PDF is print: it uses a fixed light palette derived from the tokens
(`#0F1B2E` ink, `#44536F` muted, `#0A5CFF` accent), never the dark theme. This
is the ONE place a raw colour is allowed outside `tokens.dart` (G6), because the
`pdf` package has no access to the Flutter theme — and the values are pinned in
`note_pdf.dart` next to the reason.

### E5 — Structure survives, and so does Turkish

The exporter renders the note's STRUCTURE (headings, lists, checklists, quotes,
code panels, figures, clickable links), not flattened text. Completed checklist
items keep their strikethrough on paper (§20), and media that could not be
fetched prints an honest placeholder (§10 F3).

The exporter EMBEDS its fonts, and this is a correctness requirement rather
than a style choice:

- **Roboto** for the text. The `pdf` package's built-in Helvetica is
  WinAnsi-encoded and has no `ı ğ ş İ`, so a Turkish note would export as
  mojibake.
- **DejaVu Sans** as a per-glyph fallback. Roboto's cmap is 896 code points and
  carries none of `→ ← ↔ ⇒ ✓ ✗ ★ ☆ ▪ ▫ ☐ ☑` — all things people type — so they
  drew as hollow boxes. PDF's base-14 Symbol and ZapfDingbats were tried first
  and measured to rescue none of them.

Both are PDF-only assets: the UI keeps system fonts (§3.3). Every `TextStyle`
the exporter builds must carry the fallback — `NotePdfFonts.fallback` exists so
that is one list, not seven copies.

Remaining limit, pinned by a test so nobody re-opens it as a bug: modern
pictographic emoji have no glyph in any monochrome face, and a PDF cannot embed
a colour emoji font.

### E6 — The app icon's layers are GENERATED, and verified

An Android adaptive icon's foreground layer must be TRANSPARENT with the mark
inside the safe zone — an opaque foreground covers the background layer and the
launcher draws a blank tile (round 16 #1, shipped for months). So the layers are
never hand-made: `scripts/design/branding_icons.py` derives all three
(foreground, background, monochrome) from the one master `icon.png` and asserts
the invariants — corners transparent, mark inside Google's 66 dp safe zone,
centred. Run it, then `dart run flutter_launcher_icons`; `--check` verifies the
committed layers without rewriting them.

Android's background layer is the brand GRADIENT, not a flat colour, so the icon
is the same artwork on both stores. Android 13+ themed icons get the monochrome
layer, or the launcher shrinks the whole icon into a grey circle.

**`flutter_launcher_icons` is configured `ios: false`, and REPLACED.** v0.14.4
rewrites every `ASSETCATALOG_COMPILER_*` build setting it finds to the icon name,
which corrupted the widget extension's accent and background colour names.
Reverting `project.pbxproj` after each run would be a landmine, so the same
script generates the iOS AppIcon set: from the same master, at the sizes the
catalog's own `Contents.json` declares, flattened to no alpha (App Store Connect
rejects a marketing icon that has one). It never rewrites that JSON — Xcode stays
the owner of which slots exist.

## 28. Markdown in, note out (round 16b — OPH-241)

AllisWell reads `.md` files: the OS can hand it one ("Open with"), or the user
picks one from the Notes tab.

| # | Rule | Why |
| --- | --- | --- |
| M1 | **The preview IS the import.** The viewer renders the exact delta a save would write, in a read-only editor — never a second markdown renderer. | A separate preview drifts from the importer and shows the user something they will not get. |
| M2 | **Nothing is dropped.** Markup the reader does not understand (tables, footnotes, HTML) survives as plain text. | A lossy import of somebody's own file is worse than an ugly one. |
| M3 | **Provenance is visible.** The source file name sits above the title. | This is an external document; the user decides to keep it, so they must see which one. |
| M4 | **The title comes from the document**, its leading `# H1` if it has one, otherwise the file name — and that heading is then removed from the body. | Apple-Notes rule (round 1): the title is the document's first block, not a repeated line. |
| M5 | **Filing is the create sheet's own control.** Choosing a project uses `ProjectPickerField`, not a new picker. | Importing must not invent a second way to do an existing thing. |
| M6 | **Reachable from inside the app**, not only when the OS starts it. | A feature only an OS handler can trigger is one most people never find (§22). |
| M7 | **Refuse honestly.** Over 2 MB is declined with the size in the message; a file the OS names but cannot deliver leaves the app where it was. | Silence and a spinner are the failure modes this rule exists to prevent. |

The converter (`markdown_delta.dart`) is the exact inverse of `deltaToMarkdown`,
which is what lets the tests assert a ROUND TRIP instead of hand-written
fixtures. It is not a CommonMark implementation and does not try to be — nested
lists are out because Quill's own model is flat.

> **Round 17 supersedes the scope of this section, not its rules.** §28's seven
> rules stay true for *importing*; §29 below covers reading, editing and owning
> a markdown document. The survey and the scope decision behind §29 live in
> [MARKDOWN.md](MARKDOWN.md).

## 29. The markdown workspace (round 17 — Epic 24, OPH-246…OPH-252)

A note is a document. Round 17 makes AllisWell good enough at documents that a
person stops leaving the app to read a `README.md`. The feature survey, the
take/later/reject inventory and the model decision are in
[MARKDOWN.md](MARKDOWN.md); this section is the binding UI contract.

### 29.1 The three modes

| # | Rule | Why |
| --- | --- | --- |
| D1 | **Exactly two modes: Source · Reading.** One control switches them; the control shows which one is active, never hides, and every note offers both. | One canonical form (ADR-0033) means one editor. A third mode would have to edit something a note is not. |

> **D1's amendment is RETIRED (OPH-274).** OPH-248 had to narrow D1 to "three
> modes exist in the app; a NOTE offers two", because ADR-0028 §1 made a note
> either Delta-canonical or markdown-canonical and only one editor could honour
> a given note's content. The third mode was reached through a named, warned,
> one-way conversion in the overflow menu.
>
> ADR-0033 left one canonical form, so there is no second editor to be
> unavailable, no conversion door, and no note that offers less than another.
> D1 now reads the way it was originally intended — and the reason the
> amendment had to exist is a useful record: **a design rule that needs an
> exception is usually pointing at a model problem, not a UI one.**
| D2 | **Reading is the default for a document that arrived from outside**; Source is the default for a note the user wrote here. Provenance is a fact the caller passes, never inferred from the content. | The first thing you do with someone else's file is read it; the first thing you do with yours is keep writing. Inferring it from the format is exactly the OPH-270 bug: "markdown" meant "foreign", so a note you converted yourself opened read-only forever. |
| D3 | **A mode switch preserves the caret, the scroll position and the undo history.** | A switch that loses your place is a switch nobody uses twice. |
| D4 | **Reading is never editable-looking.** No caret, no placeholder, no toolbar — but checkboxes in task lists ARE tappable, and ticking one writes to the document. | The one interaction people genuinely expect from a rendered task list. Everything else pretending to be editable is a lie. |
| D5 | **Split view (Source ⇄ Reading, scroll-synced both ways) appears only ≥ 900 px** and is a toggle inside Source mode, not a fourth mode. | Zettlr/VS Code behaviour. On a phone a split pane gives two useless columns. |

### 29.2 Rendering

| # | Rule | Why |
| --- | --- | --- |
| D6 | **GFM is the dialect.** If GitHub renders it, AllisWell renders it: tables, task lists, footnotes, strikethrough, autolinks, alerts (`> [!NOTE]`), fenced code, `$…$`/`$$…$$` math. | Every file our users already own is written for that renderer. Anything narrower is a broken viewer. |
| D7 | **Rendered markdown is themed from tokens, never from the package.** Headings use the type scale; code panels, tables and callouts use `AwTokens`; `contrast.py` passes in both themes. | Rule 11 has no carve-out for third-party widgets. |
| D8 | **Wide content scrolls inside its own box.** Tables and code blocks get horizontal scroll; the page never scrolls sideways. | The single most common markdown-on-mobile failure. |
| D9 | **Every code block carries its language label and a copy button.** | GitHub/VS Code baseline; the copy button is the reason people open a README on a phone. |
| D10 | **A document is untrusted input.** HTML blocks render as escaped source, never live. `javascript:`/`data:` URIs are inert text. Remote images follow the note-embed rules. Diagrams render from a parsed AST — no web view, no JS engine on the reading path. | §24 AI6 is not about AI; it is about untrusted documents, and a `.md` from a stranger's repo is exactly that. |
| D11 | **When a block cannot be drawn, show the source and say why** — never a blank, never a silent drop. | §10 F3. A missing diagram that leaves a gap is indistinguishable from a bug. |
| D12 | **Front matter is a properties header, not text.** A leading YAML block renders as a compact key/value strip that can be collapsed. | Every Jekyll/Hugo file starts with one; dumping it as body text makes the app look broken on the first screen. |

### 29.3 Navigating a long document

| # | Rule | Why |
| --- | --- | --- |
| D13 | **The outline is one tap away and follows you.** A heading tree, current section highlighted, scroll-synced. Sheet on phones, side panel ≥ 900 px. | Obsidian's auto-scroll-to-current-section; a 2 000-line README is unusable without it. |
| D14 | **Headings fold.** Collapse state is per-session, never persisted into the document. | VS Code. Folding must never mutate somebody's file. |
| D15 | **Find & replace exists and is reachable by keyboard.** | It shipped switched off in `QuillSimpleToolbarConfig` — a control that existed and did nothing (§22). The package is gone; the rule outlived it. |
| D16 | **In-document anchors work.** `[link](#heading)` scrolls to that heading. | Otherwise every table of contents in every imported file is dead. |

### 29.4 Writing comfort

| # | Rule | Why |
| --- | --- | --- |
| D17 | **Lists continue themselves**, renumber themselves, and nest with Tab / Shift-Tab. | The biggest single typing-comfort win, and it is the thing the flat Delta model blocked. |
| D18 | **One scrolling markdown toolbar, above the document, at every width** — with the media inserts pinned outside the scroll so they never slide out of reach. Shortcuts and the ⌘K palette are the second path, not the desktop's only one. | *Revised by OPH-274.* D18 originally put the bar above the KEYBOARD on a phone and gave a wide screen shortcuts alone, which was right while the rich editor's own toolbar owned the top of the screen. Removing that editor would have left a desktop window with no visible formatting controls at all — the rule was describing an arrangement, not a principle. |
| D19 | **Slash commands are the second path to every toolbar action**, never the only one. | §22 reachability: an invisible command surface is not a feature. |
| D20 | **Paste is smart and reversible.** HTML pastes as markdown; a URL over a selection makes a link; a clipboard image uploads as an attachment and lands as an embed. One undo restores the raw paste. | "Smart" paste without one-step undo is hostile. *Completed in OPH-274:* the HTML half had SHIPPED and never once run — `Clipboard.getData('text/html')` returns null on every platform, because Flutter's clipboard channel implements `text/plain` and nothing else. Both flavours now come through the host (`markdown_forge`'s clipboard seam → `alliswell_docref`, the plugin ADR-0030 already built). A failed image upload falls back to the clipboard's text rather than pasting nothing, and the whole result is ONE controller assignment, which is what keeps it one undo. |
| D21 | **Save state is visible.** Autosave keeps working; a small, non-blocking indicator says saved / saving / failed. | Silent autosave plus an eventual failure is how people lose work and trust. |
| D25 | **A document leaves room after its last line, in BOTH modes** (round 19c, OPH-282). Two numbers in one: the host's floating chrome (`MediaQuery.padding.bottom` — the shell's glass bar sits over the body, so without this the last paragraphs are not awkward but *unreachable*), plus a share of the viewport to scroll PAST the end. A share rather than a constant, so it means the same thing on a phone and a desktop and shrinks on its own when a keyboard takes half the screen. In the editor that space is a **tap target that puts the caret at the end** — blank space that places no caret is §22's dead affordance, and "tap below the text to keep writing" is the gesture every note app trains people to expect. | `editor.scrollBeyondLastLine` (VS Code, on by default); typewriter scrolling (iA Writer, Ulysses) is the same idea at its limit. The room must be scrollable CONTENT: a fixed inset on an `expands: true` field carves a permanent strip out of the visible area and still pins the last line to the bottom of a shorter box. |
| D22 | **Word and character count are always available, never in the way.** | Ulysses; a status affordance, not a panel. |
| D23 | **Focus mode dims, it does not hide.** Everything but the current paragraph fades; nothing is removed from the layout. | iA Writer. Hiding causes reflow; dimming does not. |
| D24 | **How much the source field paints is the reader's choice, and it defaults to LESS** (OPH-274, amended round 19 by OPH-280). Three levels: `plain` (no colour), **`markersOnly` — the default** (colour only: `#`, `**`, `>` and a link's target step back in `onSurfaceVariant`, a heading takes accent ink, and **nothing** changes weight, size, slant, background or decoration), and `live` (the original: headings sized, bold bold). The amendment is a report, not a preference change: bolding a selection in the WRITING surface also bolded it there, and the reader's objection — *"that is the editor, not the view; it should be bold in view mode"* — is right that rendering belongs to Reading mode. It composes with D23 rather than replacing it. The old switch for this existed and was wired to nothing, which is why it is a setting with a picker now, and why the picker renders the same sample line in each level with the REAL controller. Colours come from tokens; markers use `onSurfaceVariant`, a role that clears 4.5:1 in both themes. | Obsidian/Typora. This is what replaces the WYSIWYG feedback ADR-0033 removed. **Syntax is dimmed, never hidden — that is not a preference:** a `TextEditingController` must hand the field back exactly the characters of `text`, or every caret offset, selection, undo entry and IME composition after the first difference points at the wrong character. |

### 29.5 Somebody else's file (W-rules)

These govern writing back to a file the app did not create. This is the only
feature in the round that can destroy a user's data.

| # | Rule | Why |
| --- | --- | --- |
| W1 | **An external document is permanently marked as external** — a banner with the real file name, visible in every mode, for the whole session. | §28 M3 extended: the moment editing is possible, "which file am I changing" stops being a nicety. |
| W2 | **Writing back is explicit.** Autosave belongs to AllisWell's own notes; an external file changes only on a deliberate save. | Auto-writing somebody's repo file is indefensible. |
| W3 | **Editability is probed, not assumed.** If the OS gave us read-only access or an expired security scope, the banner says "read-only" and the save action is absent — not present and failing. | A dead button is worse than a missing one (§22). |
| W4 | **Byte-faithful or refuse.** If the note's canonical form is not markdown text, AllisWell offers "Save as a note", not "Save to file". | A WYSIWYG round-trip reflows a hand-formatted file; doing that silently to somebody's document is data loss with good intentions. |
| W5 | **Changed underneath = never silently overwritten.** If the file changed on disk since it was opened, the save is a choice: reload, overwrite, or save a copy. | The conflict-copy stance the sync layer already takes (AGENTS §6). |
| W6 | **Recently opened files are listed in the app.** | A file the OS handed us once is otherwise unreachable forever — §22 again. |

## 30. Attaching a photo, and looking at it (round 17 — OPH-244 / OPH-245)

Round 17 #2: on an iPhone, "Add file" opened the document browser, photos were
nowhere, and no permission was ever asked for.

| # | Rule | Why |
| --- | --- | --- |
| A1 | **Three named ways in, not one generic one: Photos · Camera · Files.** The attach control opens a small menu; each item says what it opens. | "Dosya seç" is a promise about the Files app. Someone looking for a photo has no reason to tap it, and if they do, their photos are not there. |
| A2 | **Photos means the system photo picker** (iOS `PHPickerViewController`, Android Photo Picker) — which needs **no permission at all** and shows no dialog. | Measured: `file_picker` 12 routes `FileType.image/video/media` to `PHPicker` and everything else to `UIDocumentPickerViewController`. The missing permission prompt was not a bug — the wrong picker was being opened. **Correction (OPH-244, measured):** `file_picker` cannot honour this on Android — its `FileUtils.kt` builds `ACTION_GET_CONTENT` for media too, never `PickVisualMedia`. The media sources therefore go through `image_picker` on mobile ([ADR-0027](adr/0027-attachment-capture-image-picker.md)), whose Android Photo Picker must be switched **on** explicitly. |
| A3 | **No broad media permission is ever requested.** If a path needs `READ_MEDIA_IMAGES` or full-library access, that path is wrong. | Play policy rejects apps that declare `READ_MEDIA_IMAGES` when the Photo Picker would do; a permission dialog is also a worse experience than no dialog. |
| A4 | **The description area carries the attach affordance too**, not just a section further down the screen. | Round 17: the owner looked for it in the description first. That is where people expect it, because that is where notes put it. |
| A5 | **Image attachments show as thumbnails**, other files as rows. | A grid of file names is not how anyone reviews photos. **Already true** (`FileLeadingThumb`) — the owner never saw it because they could not attach a photo in the first place. **Amended (OPH-245, owner decision):** the grid is **not** built; the 40 px leading thumbnail rows stay. A grid is a second row anatomy for the same data, and §10 F1 says the three homes render the SAME row — breaking F1 in one of them to solve a problem the viewer already solves is a bad trade. Reviewing photos happens *in the viewer*, by swiping. Only the tap wiring changed. |
| A6 | **Tapping an image opens a real viewer: pinch-zoom, double-tap zoom, pan, swipe between the images of that task, and the file name in the bar.** | The round's literal ask. **Amended (OPH-245, owner decision): no share and no save-to-gallery.** The viewer carries exactly the two actions the Files viewer already had — Open/Download and Delete. Two reasons: a gallery saver needs a new package and reopens the Android media-permission surface that [ADR-0027](adr/0027-attachment-capture-image-picker.md) closed **by measurement** (18 permissions in the release APK's binary manifest, none of them media or camera, enforced by `scripts/android/assert-permissions.sh`); and "Open / Download" already hands the bytes to the browser/OS, which is where saving belongs (ATTACHMENTS §2.2 — nothing is written to app storage in v1). **Delivered:** pinch (`maxScale: 6`), double-tap to 2.5× **about the tapped point** (`AwMotion.base`, `enter` in / `exit` out), pan, paging, filename + `n/m`, Escape and keyboard zoom/paging. The viewer renders in the dark theme whatever the app theme is, so its chrome stays contrast-safe on a black backdrop. |
| A7 | **One viewer, everywhere.** Task attachments, note embeds and the Files section all open the same component. | There were TWO — `showFileImageViewer` (files) and `_EmbedImageViewer`, private to `note_media.dart` and without even a loading or error builder — which is the §22 problem in its clearest form. **OPH-245 measured why they disagreed:** `FileRowTile` let a caller-supplied `onMore` swallow the tap for **every** kind, so an image opened the sheet in Dosyalar and the viewer in a project's Files tab. That was deliberate (OPH-170 had no other way to reach Move-to / Go-to-source), so the fix **added** an affordance rather than removing a branch: the tap now follows the file's kind, and the injected actions moved to the row's own ⋯ button — the one folder rows already use. |
| A11 | **The gallery is whatever the surface is showing, in the order it is showing it.** A task's attachments page in list order; the project Files tab pages in its **current sort**; a note pages in **document order**. | Swiping right has to land where the surface implied it would. A note's attachment list is `created_at DESC`, which has nothing to do with where the reader is looking — so the note gallery comes from the same `deltaToBlocks` walk the PDF exporter uses, and the two can never drift. Foreign `http(s)` embeds are not in the gallery, because they are not tappable in the body either. |
| A9 | **A camera capture is renamed** the way a gallery names one (`IMG_20260810_003215.jpg`). | `image_picker` hands back its own temp path (`image_picker_5B1F….jpg`); raw plumbing must not reach a file row (§10 F6). |
| A10 | **No camera in the note toolbar.** Those two buttons insert formats; they are not the attach control. | A1 is about the attach control. Widening a format button into a capture menu would blur what each button means. |
| A8 | **Failure is a stated reason, not a spinner.** Storage unconfigured, upload failed, file gone: each says which. | §10 F3, already the rule for attachments. **Measured (OPH-245): this was not deliverable.** `FileUrlCache.urlFor` caught `ApiException` and returned `null`, so "offline" and "the file is gone" arrived at the widget as the same nothing, and all of them rendered `file.couldNotOpen` ("Could not get a download link") — a sentence that is only true for one of them. The cache now keeps the code, and the viewer resolves six outcomes: offline · gone (404) · any other server code (through `localizedError`) · storage switched off · no link yet · the link worked but the bytes would not decode. `file.couldNotOpen` stays where it is still true — the two download paths, where you did ask for a link and there was none. |

## 31. The widget header: date, clock, count (round 17 — OPH-253)

Round 17 #4: the widget's header has the date on the left and today's open-task
count on the right; the owner wants the **system clock** above that count, bold
and readable.

| # | Rule | Why |
| --- | --- | --- |
| C1 | **The header's right column is two stacked lines: the clock on top (bold, prominent), the open count under it.** The left column (day number, weekday, month) is unchanged. _Superseded 2026-11-29 (OPH-497, owner): the clock alone, at the day number's size; no count (§8 W6)._ | The requested layout; the date block is already load-bearing and stays put. |
| C2 | **The clock respects the device's 12/24-hour setting and locale**, and is drawn with tabular figures so it does not jitter. | A clock that shows 24-hour time to someone who set 12-hour is not their clock. |
| C3 | **The clock is never a stale number pretending to be live.** On Android it ticks (`TextClock` is a `@RemoteView`, so it updates itself with no refresh budget). On iOS a widget cannot tick: `Text(date, style: .time)` renders the value from the timeline entry and holds it, and only `.timer`/`.relative`/`.offset` update live. iOS therefore gets minute-granular timeline entries — and if the system stops honouring them, the header must degrade to something that is *true* (the date block alone), never to a wrong time. | A wrong clock is worse than no clock, and this repo has already paid for "it looks right, so it is right" once (the white Android icon, round 16). |
| C4 | **The clock never costs a data refresh, and its reload cost is measured, not assumed.** No extra snapshot writes, ever. On Android it is free (`TextClock` ticks itself). On iOS it is not free and cannot be: see the measurement below. The rule is a budget — the clock may spend **at most a fifth** of the reload floor, and the horizon that buys is computed at runtime, not hardcoded. | WidgetKit budgets a widget to roughly 40–70 reloads a day; spending them on a clock would starve the task list. |
| C5 | **At zero open tasks the count still hides** (existing behaviour) and the clock moves to the vertical centre of the right column. _Moot since OPH-497: the header has no count._ | The count already hides at zero; a clock hanging off a missing second line looks broken. |

### What building it actually measured (2026-08-10)

Three things were checked before writing this section and three more were only
learned by putting the widget on a real Home Screen. Recording both, because the
difference between them is the point.

**Confirmed by research.** There is no self-updating wall clock on iOS, in any
version including 26. `Text(date, style: .time)` prints its timeline entry's
instant and freezes; only `.relative`, `.offset` and `.timer` update themselves,
and all three render *durations*. iOS 18's `TimeDataSource<Date>.currentDate`
auto-updates only with duration-shaped format styles. WWDC25's widget session
adds nothing here. C3's premise was right.

**Rejected, with reasons, so nobody re-proposes it.** A `Text(timerInterval:)`
counting up from midnight *is* a live 24-hour clock at literally zero reloads.
It is not usable: the seconds cannot be hidden, the twelve-o'clock hour renders
as `0:05` for anyone on a 12-hour clock, there is no AM/PM marker, and `.timer`
has a history of breaking outright (it did in iOS 16.0b7). C2 outranks the
saving.

**How every clock widget on the App Store actually does it** — and the number
that matters: *entries are free*. The 40–70/day budget is spent by **asking for
a new timeline**, not by rendering entries that already exist. So the cost of a
live clock is `1440 / horizon-in-minutes` reloads a day, and the engineering
question is how long a horizon you can afford to bake.

**The ceiling is the archive, not the budget — measured the hard way.** 241
minute entries of a `systemLarge` list archived to **16,665,560 bytes** and
chronod threw the whole timeline away (`failed with too large timeline archive`,
`CHSErrorDomain 1050`). The widget then sat on its placeholder — two grey bars,
no error anywhere a user could see it. ~69 KB per entry, scaling with the **rows
drawn**, so a fixed entry count fails precisely for the people with the most
tasks. The horizon is therefore derived from a byte budget at runtime: a
ten-row list settles at ~115 minutes (≈13 reloads/day), an empty one takes the
full 240 (6/day).

**And the header was being clipped off the top.** A full list is taller than a
`systemLarge` card, an oversized child centres itself, and the widget was losing
pixels at *both* ends — the day number came out sliced in half and the new clock
was cut off the card entirely. `.frame(maxHeight: .infinity, alignment: .top)`
does not fix this: a max frame only grows to the proposal, so when the child is
bigger the frame reports the child's size and the alignment has nothing to do.
Clamping to the geometry's exact height is what makes `.top` bite. **Rule: when
a widget has to lose something, it loses it at the bottom** — the list already
has a vocabulary for being cut short ("+N") and the header does not.

## 32. Settings, grouped (round 18 — OPH-260)

Round 18 #3: the Settings screen has become a 19-row flat list (measured:
`settings_screen.dart` — one giant card of 14 tiles, then four stray cards, one
`Divider` as the only visual structure). The owner wants it grouped by function
and split into sub-pages, "Entegrasyonlar" being the named example.

| # | Rule | Why |
| --- | --- | --- |
| S1 | **The root Settings screen is an index, not a form.** It shows the account header, then one row per group — icon + title + a subtitle naming what lives inside ("Google Takvim, Apple Takvim, Yapay zeka") — then the sign-out card and the About row. Nothing else stays on the root. | An index the eye can scan in one pass; the subtitle is the map, so nobody has to open a group to learn what it holds. |
| S2 | **Seven groups, fixed:** Hesap (account header target, server URL, account deletion) · Genel (language, date format, default task time, **editor formatting** — round 19 —, quick-access bubble, app tour; **a Widget card — density and "Private widget" — OPH-337, only on platforms that have widgets**, a card of Genel rather than an eighth group) · Bildirimler & Alarmlar (notification privacy, alarm permission status, **test alarm** — round 19 —, reminder system, alarm log) · Entegrasyonlar (Google Calendar, Apple Calendar, AI — whose screen keeps the MCP connector card) · **Geliştirici (API erişimi, API dokümantasyonu — round 20)** · Veri (**import from Todoist/TickTick — the first row, OPH-371, §37** —, **export everything — OPH-506, S8** —, completed tasks, share log) · Hakkında (version + licences, the existing About dialog; **its one switch, "Kullanım istatistikleri" — OPH-508, only in a build that has Analytics**). | Grouping is by what the user is trying to do, not by which subsystem implements it. Every existing row keeps its widget `Key` and i18n string — this is a re-homing, not a rewrite (§22: nothing becomes unreachable). **Amended by OPH-292 (was six groups, with API access inside Entegrasyonlar).** The original placement was right for what the API was in round 18 — one more thing the app could be wired to. It stopped being that when it grew a public reference, a Postman collection and a landing-page entry: an integration is something this app talks TO, and this is a surface other software is written AGAINST. The measured symptom was a report that the feature was missing in production when it had shipped two releases earlier — it was two levels down, behind a word ("Entegrasyonlar") that does not describe it. Putting webhooks or a second MCP surface behind the same door later is now additive rather than another re-home. |
| S3 | **Sub-pages are real routes** (`/settings/account`, `/settings/general`, `/settings/notifications`, `/settings/integrations`, `/settings/data`), pushed with `context.push` like the five settings routes that already exist; existing deep routes (`/settings/reminders`, `/settings/alarm-log`, `/settings/share-log`, `/settings/completed`, `/settings/ai`) stay valid and are linked from their new group pages. | Deep links, widget tests and muscle memory survive. A settings URL that worked yesterday works tomorrow. |
| S4 | **Sign out stays on the root**, error-coloured, below the groups. | The one action people arrive stressed for does not get buried a level down. |
| S5 | **No invented rows.** There is no theme switch today (`themeMode` is hardcoded to system — measured); regrouping must not smuggle new settings in. A group with one row is still a group. | This task's scope is architecture, not features; anything new gets its own task and its own row *inside* the structure. |
| S6 | Group rows and sub-pages use the same 720 px constrained card layout as today, chevroned rows, `AwSpace` paddings, both themes checked. | Rule 11. |
| S7 | **A team's rows are doors for the people who run it (EE-290).** Somebody on their own sees exactly S2's seven groups and nothing of a team's: a team-administration row (services, SLA, AI keys, identity, mail, webhooks, audit, public links) is drawn only for that team's owner or admin, on the team's own address; a member row only where the person's workspace has a team roster; the requests section only in a team's window. A group subtitle names only what its page holds. **Amended by EE-294:** Approvals was never administration — it is work somebody is asked to do, and the person asked is often not an admin (a requester's manager). It left Settings for the navigation (§23 Q10), drawn for whoever the server says has approval authority; `/settings/team/approvals` still lands on it (S3). | A door is drawn on a positive answer, never on a default. `canProvider`'s "nobody is asking, so yes" is right for a button inside a team screen and was wrong on the root: on a licensed server it gave a personal account nine rows onto screens that could only answer 404, and the Notifications subtitle promised everyone a team's notification centre. |
| S8 | **Export everything (OPH-506, ADR-0076)** is a page, not an action on the row: what the zip holds, below a divider what it does not (attached files and pictures), one filled button. While it works the button carries the spinner and "Verilerin toplanıyor…"; leaving the page drops the result. The finished file gets §27 E3's sheet, with a sentence above the actions when the server did not answer or a workspace has not reached the device. | A backup somebody trusts must say what is missing before they need it. Nothing blocks the app, unlike §27 E2: a large account takes longer than one note. |

## 33. Picking a color, remembering five (round 18 — OPH-259)

Round 18 #5: the color dialog in the markdown editor's Live mode is flutter_quill's
stock picker — it shows a **hex text field** (a standing violation of the round-1
"no technical concepts" rule) and looks nothing like the app. And no picker
anywhere remembers what you just used.

| # | Rule | Why |
| --- | --- | --- |
| R1 | **One picker component everywhere: `AwColorPicker`.** Project color, tag color, quick-link color and the editor's text/highlight colors all present the same anatomy: an optional "Son kullanılanlar" row, then the surface's own palette grid of `AwColorSwatchDot`s (44 px targets), then — only where the surface already offers it — the "more colors" grid. | Four hand-rolled pickers exist today (measured; the tag dialog doesn't even use the shared swatch widget). One component is the §22 rule applied to color. |
| R2 | **Recent colors: the last 5, globally.** One device-local MRU list (`localKv`, `alliswell_recent_colors`, hex-encoded) is appended by *every* picker on *every* pick; each picker **shows the intersection** of that list with its own palette, newest first, capped at five, and hides the row when the intersection is empty. | "Son kullanılanlar" is one memory, not one per screen — the color you chose for a project is the color you'll want in a note. Intersecting keeps every surface's own contrast guarantees intact (§23 Q8a's bounded quick-link palette stays bounded). |
| R3 | **Hex never appears.** No hex input, no hex label, nowhere. flutter_quill's `showColorButton`/`showBackgroundColorButton` are **off**, replaced by two buttons of our own that open `AwColorPicker`. | Round-1 rule; the stock dialog — a hex TEXT FIELD — is the measured violation this section existed to kill, and it is now unreachable. A test pins both flags, because the package defaults them ON. |
| R4 | **A note stores the NAME of a colour; each theme resolves it.** Eight text colours and six highlights, every one checked in both themes by `scripts/design/contrast.py` — text against the surface that theme paints, highlights against the body ink that will sit on them. | **The original rule (one fixed hex per colour) was measured to be impossible and is corrected here, not quietly dropped.** The surface under text and the ink over a highlight both move with the theme, so one value has to satisfy two backgrounds: of 18 candidate text hues **zero** cleared 4.5:1 against both `#FFFFFF` and `#151F3C`, and for highlights the two ratios multiply to at most 21, so both sides reach ~4.6 only at a single mid lightness — mid-grey `#808080` measured 4.37 / 3.46 and failed both. Names fix it, and flutter_quill already supports them: `stringToColor` consults `DefaultStyles.palette` before parsing anything, so the resolution is the package's own, not a fork of its renderer. This is also what the app's `==mark==` always did — tint a token, keep the body ink — so the two ways of marking text now agree. Measured after the change: all 14 pairs pass in both themes (text 6.0–9.8, highlights 7.6–15.3). |
| R5 | **Selection feedback is immediate**: the swatch ring marks the current value, tapping applies and closes; a "clear" affordance exists where clearing is meaningful (quick links today, editor color removal). | The old dialog's pick-then-confirm dance is why it felt clumsy. |
| R6 | **A note has a highlight and no text colour.** `==…==` is the mark, drawn from the named palette (R4) so each theme paints a value checked against the surface it lands on. Text colour is not built, because GFM has no syntax for it. | *Settled by OPH-274.* R6 used to be about making a CONVERSION honest — Delta→markdown carried the highlight across and dropped the colour, and the dialog said so first. ADR-0033 removed the conversion along with the second format, so the rule is no longer a promise about a lossy door: it is simply what a note can express. `kAwNoteTextColors` is gone with it. |

## 34. Sorting a list without spending a row (round 18 — OPH-258)

Round 18 #6: notes are listed by creation (measured: `orderBy id DESC` — a ULID
proxy for created-at), while the row itself already *shows* the edited date. The
owner wants edited-date ordering by default and a sort control that lives in the
app bar, not in a row of its own.

| # | Rule | Why |
| --- | --- | --- |
| L1 | **Notes default to edited-date, newest first** (`updatedAt DESC`, falling back to `createdAt`/id where null), in both the Notes tab and a project's notes list. | The note you touched last is the note you want first; every notes product ships this default. The column already exists and is bumped on every save (measured) — this is an `orderBy` change, not schema work. |
| L2 | **One shared control: `AwSortMenuButton`** — a `sort` icon opening a checkmarked menu of the surface's sort options plus a "Ters çevir" direction toggle. It mounts in the app bar (Notes: merged with the existing view toggle into one display menu, because that bar is measured to be at the phone's limit — the §22 escape is a menu, not a sixth icon). | The round's literal constraint: no new row. The project Files tab already proved the popup-menu sort pattern (OPH-170); this makes it a component instead of a one-off. |
| L3 | **Options are per-surface, persistence is per-surface.** Notes v1: Düzenlenme (default) · Oluşturma · Başlık (fold-aware A→Z, the ADR-0013 fold so İ/ı sort as Turkish expects). The choice persists per list (`PersistedChoice`, `alliswell_notes_sort`), survives restarts, and syncs nowhere (device preference, like view mode). | Sorting is a viewing preference, not data — the precedent is `alliswell_notes_view_mode`. |
| L4 | **The global Files section adopts the same control** with its existing option set (date · name · size), replacing nothing — it simply gains the selector it never had (measured: none), persisted as `alliswell_files_sort`. The project Files tab's inline enum migrates to the shared component. | One anatomy for "how is this list ordered" everywhere it exists. |
| L5 | **Deliberately not sorted:** Home's GROUPING (its day headings *are* its order — since OPH-305 the order *inside* each group is sortable, the headings are not), Projects (manual `sortOrder` is the product), board columns. **Starred notes ARE grouped above the list, always, before any sort applies** — corrected 2026-08-16 on the owner's call; this rule originally said the opposite. | Written non-goals keep the next round from reading absence as neglect. On the star, the original reasoning was wrong about what the gesture means: pinning is how someone says *keep this where I can see it*, so an order that can bury a starred note turns the star into a decoration. Inside each group the chosen order applies unchanged, so nothing else about §34 moves. |
| L6 | **Task lists share one order and one preference** (OPH-338): the project's Tasks tab offers `kTaskSortChoices` through the same `AwSortMenuButton`, orders with Home's own comparator (`homeItemOrder`, lifted out of `groupTasksForHome` unchanged — done work still sinks, C1), and reads and writes `alliswell_tasks_sort`. The control closes the tab's quick-add row (L2: no new row). | L4's pattern — the project Files tab and the Files section share one choice — applied to tasks. Two task lists ordered two ways, or two definitions of "by priority", would each be something to explain. Until OPH-338 the tab was in creation order, which no one chose. |

## 35. History you can stand on: versions & conflicts (round 18 — OPH-267…OPH-269)

Round 18 #7. Today a note edited on two devices ends in silent override — measured
to the exact line: the optimistic lock compares against the workspace pull cursor,
any pull disarms it, the editor never reloads pulled content, and no historical
body is stored anywhere, so the loss is unrecoverable. The design answer (research:
12+ products/systems, sources in TASKS Epic 25) is three layers: per-note base
revisions, server-side three-way merge, and version history as the safety net.

| # | Rule | Why |
| --- | --- | --- |
| V1 | **No edit is ever silently lost.** Every accepted body write leaves a version row; a losing concurrent edit becomes a version (`conflict`) even when the user never looks at it. | The one promise this feature exists for. Dropbox: "no one loses anything." |
| V2 | **Merge quietly when it's safe, ask when it isn't.** Disjoint edits (different regions) merge server-side (diff3, line-then-word refinement) with no ceremony beyond a passive "birleştirildi" note in history. Overlapping edits never guess: the incoming edit is kept as a conflict version and the note shows a banner. | Obsidian auto-merges markdown and users accept it; git never silently picks a side. Both are right — the split is *disjoint vs overlapping*. |
| V3 | **The conflict surface is a banner on the note, not a stray sibling note.** "Bu not başka bir cihazda da düzenlendi" + actions: Farkı gör · Benimkini kullan · Diğerini kullan · Kopya olarak ayır. The Dropbox-style copy (`Ad (çakışan kopya — cihaz, tarih)`) remains as the *chosen* outcome of the last action, never the automatic one. | Joplin's far-away Conflict folder is the documented anti-pattern for a single user on two devices; the banner keeps the decision where the user's attention already is. |
| V4 | **Version history is read in the editor's own clothes**: a day-grouped list (Bugün/Dün/date headers), each row time + origin chip (Bu cihaz · Diğer cihaz · Birleştirme · Çakışma · Geri yükleme · İçe aktarma), tap = read-only preview in the existing reading renderer, with a word-level diff toggle against the current body. | Google Docs/Notion group by day and label authors; for one human the author axis is *device*. Reusing the reading mode means zero new renderer surface. |
| V5 | **Restore never rewrites history.** "Geri yükle" writes the old body as a *new* head version (`restore`); "Kopya olarak geri yükle" births a new note. Both verified as the industry norm (Joplin, Notion, Standard Notes). | History that can be edited is not history. |
| V6 | **Version history is an online surface.** Offline it states plainly "Sürüm geçmişi çevrimiçi kullanılabilir" (status_views empty-state anatomy) — bodies live on the server and are never replicated to devices. | Replicating every historical body to every replica would tax exactly the sync path this epic is stabilising; Notion/Docs/Obsidian all fetch history remotely. Honest boundary, stated. |
| V7 | **An open editor follows the world when it safely can**: a pulled change lands in an open, *clean* editor in place (with base advanced); a *dirty* editor keeps the user's text and lets the push-time base check do its job. | The measured bug class: the editor held yesterday's text over today's replica. Clean = reload is free; dirty = reload would eat keystrokes. |
| V8 | **Every write channel versions the same way** — app sync, REST PATCH, API keys, MCP, import, restore: one capture point in the domain layer, origin-labelled. | A history with blind spots is worse than none; the label is what makes the history legible. |




## 36. Who is on this (round 19 — the assignee avatar)

A task can carry people, and a card has to say so at a glance without saying it
twice. The avatar row is the smallest surface in the product that renders a
value the **server** chose, so it is the one place where §23 Q8's rule ("colour
is an accent, never a text colour") has to be argued again from scratch rather
than inherited.

| # | Rule | Why |
|---|---|---|
| W1 | **Under the card, and nothing when empty.** The avatars sit in the row's subtitle — under the title, where the mandate puts them — and an unassigned task draws NO placeholder, no ghost circle, no "unassigned" label. | Most tasks in most workspaces have nobody on them. A placeholder per empty task is a per-row cost paid by every user to tell them nothing. The card that OFFERS the action (task detail) does state the empty case in words, because there the blank has a meaning to explain. |
| W2 | **The colour is a tint; a neutral ring carries the contrast.** The person's colour fills the circle at 20 % over the surface, a 1 px `outline`-token ring draws the boundary, and the initials are ordinary `onSurface` ink. | §23 Q8a's finding, met a second time and measured the same way: the roster palette's own comment claimed both themes were safe and they are not — **white initials fail 4.5:1 on 5 of the 10 fills** (worst `#CA8A04` at 2.94), best-ink-per-fill still leaves `#0284C7` at 4.22, and as a bare shape the fills miss 3:1 in both themes (2.94 / 2.58). Changing the palette would change people's colours for a rendering reason; the ring is the boundary WCAG 1.4.11 actually measures, so the ring is what carries it. Pinned pairs: worst ink 12.63 / 10.75, ring 4.46 / 4.47. |
| W3 | **A person who left still shows.** When the roster has no row for an assignee, the circle goes neutral (`surfaceContainerHighest` + `onSurfaceVariant` + an em dash) rather than disappearing. | The assignment is still true until the server releases it (EE-070). Dropping the avatar would show the task unowned on this device and owned on every other one — a replica that quietly disagrees is worse than one that shows an unfamiliar face. |
| W4 | **Four faces, then a count.** Beyond four the row ends in `+N` in caption ink. | A row is read at a glance (§17 D4's reasoning, applied to people): five small circles stop being individuals and become texture. |
| W5 | **Two named sizes, not literals** — 24 in a list row, 32 on the detail card and in the picker. | The same face at two scales is one decision; three call sites repeating `32` is three decisions waiting to drift. |

## 37. Moving in: the import wizard (OPH-371)

Settings › Veri › İçe aktar. One screen with four steps: choose the app (Todoist or TickTick),
choose its export (a Todoist backup ZIP or project CSVs, a TickTick backup CSV), look at what
will happen, import. The server parses (ADR-0052). Apple Reminders is not offered because it
has no export file, and the first step says so.

| # | Rule | Why |
| --- | --- | --- |
| I1 | **The preview IS the import.** Step 3 is the server's `dryRun` of the same request, and its counts (tasks, repeating tasks, sub-items as checklist items, notes, new and existing projects, tags, already imported) are the numbers the import works from. | §28 M1, met again: a client-side estimate would be a second parser that agrees with the first only by luck. |
| I2 | **Nothing is dropped silently.** Every loss or change (a repeat kept in the description, a date that could not be read, deeper sub-tasks flattened, an orphan sub-task, a reminder not converted) is a warning group with a count and up to five examples (file:row · title · value). | A person leaving another app checks the cases they care about. A warning they can expand is how they find theirs. |
| I3 | **Provenance.** The file step lists the chosen files with their sizes, the warnings name the file and row, and kept-in-note text says "Imported from Todoist/TickTick". | §28 M3: "where did this come from" has an answer in the task itself. |
| I4 | **Never ring.** Imported tasks are never urgent and need no acknowledgement. A reminder comes in only from a TickTick reminder in the future. The mapping card says so. | Moving 500 tasks in must not turn into 500 alarms. |
| I5 | **Refuse honestly.** Over 8 MB (the JSON escaping of a CSV must still fit the 10 MiB body), a ZIP without CSVs, the other app's file ("this looks like a TickTick backup"), a proxy 413 (with the `client_max_body_size` hint) and offline each have their own sentence in an `AwInlineError`. A file where everything is already imported says so and disables the button. If Google Calendar is connected, a notice says how many tasks will appear there and how many undated ones land on today. | §28 M7. A blank preview reads as "your file was empty". |
| I6 | **Glass only on the app bar; cards, tokens, both themes.** Count tiles and notes use `onSurfaceVariant`, warning icons use `AwTokens.warning` (never as text colour, LESSONS design-ui), priority flags use `taskPriorityColorOf`, buttons stay at ≥ 44 px. Every step is shot in light and dark (`test/features/import/import_wizard_screenshot_test.dart`). | Rule 11. |

## 38. When and duration (OPH-372)

A task has a deadline (Due), and now also a day you plan to do it (When) and how long it takes
(Duration). They are separate fields and never merged (ADR-0053).

| # | Rule | Why |
| --- | --- | --- |
| W1 | **When is a day, and it sits above Due**, in the create sheet (`task-sheet-when`) and on the detail screen (`when-row`): ☀ icon, a date with no time, ✕ to clear. | First the day you will do it, then the day it is due. A clock on a day field would be a value nobody reads (§17 D5 as amended). |
| W2 | **When never touches the reminder.** Setting or clearing it leaves Due, Remind and the round-14 auto-reminder alone. On a recurring task it asks no scope question, because it belongs to this occurrence. | Pulling a Friday deadline's "when" to Monday must not move the Friday alarm. |
| W3 | **Duration: presets plus a custom value.** The dialog offers 15/30/45 min, 1/1.5/2/3 h as `ChoiceChip`s and a minutes field (1–1440, an inline error outside that range). Rows read "1 h 30 min" / "1 sa 30 dk". A small ◔ chip on task rows shows it while the task is open. On a recurring task the scope question follows, as for a rename. | One tap for the common case, exact when needed. The calendar block is this long. |
| W4 | **Filing.** Overdue is decided by the deadline alone, first. Otherwise a task sits on its When day, rolled forward to Today once it arrives and never later than its deadline (`taskPlanDay`). Home, the month-grid dots, the widget buckets and count, the AI context and the MCP today view all use this. A task with When yesterday and Due Friday is on Today. Its widget row shows the due day ("Oct 20"), not a time. | One rule in one helper, so no two surfaces disagree. |
| W5 | **Both themes are shot:** `phone_sheet_dates_*`, `phone_task_detail_*` and `phone_duration_dialog_*` in `test/design_screenshots_test.dart` (use `shotLocale=tr` for the longer labels). Only existing tokens are used: onSurfaceVariant icons and solid dialog and card surfaces. | Rule 11. |


## 39. Quick add that reads (OPH-373)

The quick-add bars (Home, Inbox, a project's Tasks tab) understand Turkish and English offline,
without an AI key. The grammar is ADR-0054; `test/fixtures/quick_parse_cases.json` is its
contract.

| # | Rule | Why |
| --- | --- | --- |
| Q1 | **One grammar, both languages, every bar.** Relative days, weekdays (with Turkish suffixes), dates, times, `#tag`, `+Project` (existing projects only), `p1`..`p4` / `!acil`, and repeats ("her pazartesi", "every weekday"). A plain date is the deadline; `başla`/`start` makes it the When day; `son`/`due`/`…'e kadar` say deadline explicitly. The project tab does not read `+Project`. A repeat needs a real frequency phrase: "bu ayda bir" is a period, a bare "daily"/"mondays" repeats only in an English sentence, "pazarları" alone stays text ([ADR-0067](adr/0067-quick-add-recurrence-needs-a-real-frequency.md)); Home's confirmation names a started repeat. | A sentence means the same thing wherever it is typed; a series never starts from an ordinary word or silently (#32). |
| Q2 | **You see it before you save it.** Recognized words are painted in `tokens.link`, semibold (the measured "link on raised container" pair, ≥ 4.5 in both themes), and listed as `InputChip`s under the field — one per deadline (with its time), When, repeat, tag, project and priority, each with a kind icon (priority tinted by `taskPriorityColor`). ✕ ("Keep as text") gives the words back to the title. The chips row grows with `AnimatedSize` (`AwMotion.base`); chips keep the padded 48 px tap target. While the IME is composing, the field draws plain text. | No hidden magic: a misread "pazar" is visible and one tap undoes it. |
| Q3 | **A help sheet, one tap away.** `?` opens `QuickAddHelpSheet` (solid sheet surface, root navigator, above the glass bar): Dates, Times, Deadline or When, Repeat, Tags · project · priority, Undo — examples in the UI language, plus the line that both languages work. The `?` sits at the end of the chips row while typing; an empty bar reaches the sheet through "More" in its examples strip (§47 Q3, OPH-401). | Discoverable without stealing the text's width. |
| Q4 | **Home skips its deadline ask when the text says when** (amends §26 C3). A parsed deadline, When day or repeat is used as typed and the selected calendar day does not override it; otherwise the C3 picker opens exactly as before. Inbox and project captures with a parsed deadline get the C1/C2 defaults (C4). The ✨ rider still receives the raw text. | Asking for a date the user just typed is friction; relative words are relative to the real now. |
| Q5 | **Both themes are shot:** `phone_quick_add_tokens_*` and `phone_quick_add_help_*` in `test/design_screenshots_test.dart` (`shotLocale=tr` for Turkish). | Rule 11. |


## 40. Search everywhere (OPH-374)

One palette finds tasks, projects, notes, tags and file names from the replica, offline
([ADR-0055](adr/0055-global-search-palette.md)). Per-screen search (§12) stays beside it; on a
phone Home's moved from the bar to a pull-down field with a filter glyph (§16 H5, OPH-398).

| # | Rule | Why |
| --- | --- | --- |
| P1 | **Ways in.** ⌘K on Apple platforms (web on a Mac too), Ctrl+K elsewhere, bound at the app root so a focused field's own ⌘K (the note editor's palette) wins; a second press closes it. Wide: the rail's leading slot — a 44 px field-shaped button on `surfaceContainerHigh` with an `outlineVariant` hairline, `search.global.open` and the shortcut in `onSurfaceVariant` (extended), a search icon whose tooltip names the shortcut (collapsed). Phone: a 56 px round glass button (`GlassSurface(floating)`, solid-ink icon, no text on the glass) at the end of the bottom bar's row, on the capsule's centre line, 8 px from it (§44 F2; 64 px until OPH-397); no app-bar icon. Every tab is labelled, on ONE line (§43, ADR-0062 — until OPH-396 only the selected one was below 64 px per tab). | Reachable from every screen (§22) without taking Home's title room (OPH-359). |
| P2 | **Surface.** A SOLID dialog (`dialogTheme`, G1) on the root navigator: wide (≥ 600) top-aligned 72 px down, ≤ 640 wide and ≤ min(560, 70 %) tall, radius `xl`; phone full screen with a back button beside the field. The field is the theme's filled input (G3) with a search prefix and a clear suffix. | Glass under body text fails contrast; the root navigator keeps it above the glass bar. |
| P3 | **Groups and rows.** Fixed order Tasks · Projects · Notes · Tags · Files, ≤ 5 rows each; the header (`labelLarge`, `onSurfaceVariant`, `Semantics(header)`) adds "5 of 23" when there are more. Rows ≥ 48 px: kind icon (`onSurfaceVariant`; files by type), one-line title, a context line (`bodySmall`, `onSurfaceVariant`) saying WHERE it hit (S3: `#tag`, body snippet) or the project; a completed task shows a check icon and "Completed", an archived project "Archived"; a tag row says "Shows Home filtered by this tag". | One glance tells what and where; G5 — never colour alone. |
| P4 | **Keyboard and active row.** The field keeps focus: ↑/↓ move the active row (wrapping, scrolled into view), Enter opens it, Esc closes. The active row has a `surfaceContainerHighest` fill AND a ⏎ glyph, and reports `selected` to screen readers; hover moves it. A live region reads the result count. | Keyboard-only use, and a selection that is not colour-only (G5). |
| P5 | **Empty, no hits, create.** Empty field: "Recent" (≤ 8 things opened last, person-bound) or a one-line hint plus the shortcut tip. No hits: compact `AwEmptyState` naming the query. With text and `tasks.create`, the last row is "Create task “text”", which opens the normal create sheet prefilled — Enter takes it when nothing matched. Debounce 150 ms (faster than S4's ~250: the palette's lists are short), results stay while the next query loads, a 2 px progress line only after a further 150 ms. | No blank void, no spinner flash, no silent write. |
| P6 | **Opening.** The palette closes first, then: task → detail (pushed), project/note → its page, file → its actions sheet, tag → Home filtered by it (board switches to list). The kind → destination table is the one Quick Access uses. | One place decides where a thing opens. |
| P7 | **Both themes, both widths are shot:** `desktop_search_palette_*`, `desktop_search_recent_*`, `phone_search_palette_*`, `phone_search_orb_*` in `test/design_screenshots_test.dart`; only existing tokens (contrast pairs in `scripts/design/contrast.py`). | Rule 11. |

## 41. Attaching to the AI chat (OPH-377)

Notes, text files, tasks and projects reach the AI only when the user picks them with "@"
([ADR-0058](adr/0058-ai-chat-attachments-on-demand.md), AI.md §7). Nothing is attached
automatically.

| # | Rule | Why |
| --- | --- | --- |
| M1 | **Ways in.** Typing "@" at a word boundary (start, after a space or an opening bracket/quote — never inside an e-mail) opens the picker; the query may hold single spaces, ≤ 40 characters. A 44 px `@` icon button (`ai.attach.button` tooltip) beside the mic inserts the "@" and focuses the field. | Discoverable on touch, fast on a keyboard. |
| M2 | **Surface.** An inline panel between the conversation and the composer, NOT a modal — typing continues in the same field. Solid `surfaceContainerHigh`, radius `m`, `outlineVariant` hairline, height ≤ min(280, 40 % of the sheet); title "Attach to this message" (`labelLarge`, `onSurfaceVariant`). No glass (G1). | Text never sits on glass; the field keeps focus. |
| M3 | **Rows.** The §40 P3 anatomy over the same search: Notes · Files · Tasks · Projects (tags are not attachable), rows ≥ 48 px, group headers when a query is typed, recents (≤ 8) for a bare "@". A non-text file (PDF, image, Office, audio, video, archive) is drawn disabled — `onSurfaceVariant` title, context line "Only text files can be attached…" — and cannot be picked; an attached row shows a check; at 5 attachments the hint says so and rows are disabled. Keyboard as §40 P4: ↑/↓, Enter picks (also the mobile action key while the panel is open), Esc closes the panel and not the sheet; the same "@" stays closed until it is gone. Debounce 150 ms. | Same reading as the palette; a refusal is explained, not hidden. |
| M4 | **Chips.** A pick removes "@query" from the field and adds an `InputChip` above it: kind icon (files by type), title ≤ 220 px with ellipsis, a delete button ("Remove"). Loading: a 14 px progress avatar, and send is disabled until it settles. Refused: an `error`-coloured icon and one `bodySmall` `onSurfaceVariant` line "title: reason" under the chips. A shortened item reads "title · shortened". | The user sees exactly what will be sent before sending. |
| M5 | **The sent message.** Under the user bubble, compact non-interactive chips for what rode along; under them, when an item was cut, "Only the first 12,000 of N characters of “title” were sent.", and when the conversation cap left one out, "“title” was left out…" (`bodySmall`, `onSurfaceVariant`, end-aligned). | Truncation is visible to the user, not only to the model. |
| M6 | **Both themes, both widths are shot:** `phone_ai_attach_picker_*`, `phone_ai_attach_chips_*`, `desktop_ai_attach_picker_*`, `desktop_ai_attach_chips_*` in `test/design_screenshots_test.dart`; only existing tokens (pairs "ai attach …" in `scripts/design/contrast.py`). | Rule 11. |

## 42. The second-factor prompt (OPH-381)

Shown when sign-in (e-mail + password, Google or Apple) answers `AUTH_MFA_REQUIRED`
(`features/auth/ui/second_factor_prompt.dart`, ADR-0049 amendment).

| # | Rule | Why |
| --- | --- | --- |
| T1 | **A solid `AlertDialog`** (G1, radius from `dialogTheme`) on the root navigator, not dismissible by a tap beside it: shield icon in `primary`, title "Enter your verification code", one body line in `onSurfaceVariant`, one filled text field, Cancel (text) and Verify (filled) actions ≥ 44 px. | A half-typed code must not vanish with a stray tap; glass never sits under the field. |
| T2 | **One field for both kinds of code.** Text keyboard, capitals, no autocorrect, `oneTimeCode` autofill, 32 characters; the helper line says a recovery code works too. | The server tells them apart; asking which one it is would be a question the person cannot answer quickly. |
| T3 | **A wrong code keeps the dialog open** with an `AwInlineError` ("That code is not right…"); any other refusal (rate limit, policy) uses the shared error sentence in the same place. Cancel closes it and leaves the sign-in screen exactly as it was, with no error. The screen's own spinner stops when the dialog opens; the Verify button carries the progress. | One retype, not a new sign-in; backing out is not a failure. |
| T4 | **Both themes are shot:** `second-factor-prompt-*` and `second-factor-wrong-code-*` (`test/features/auth/second_factor_screenshot_test.dart`, `shotLocale=tr` for Turkish); only existing tokens. | Rule 11. |

## 43. The phone tab capsule (OPH-396)

The phone's bottom navigation is `AwTabCapsule` (`widgets/tab_capsule.dart`), not Material 3's
`NavigationBar` ([ADR-0062](adr/0062-phone-navigation-equal-slot-labelled-capsule.md)). Rails
(≥ 800 px) are unchanged.

| # | Rule | Why |
| --- | --- | --- |
| N1 | **A 64 px glass capsule, equal slots.** `GlassSurface(floating)`, radius `pill`, 12 px inner side padding (concentric with the 20 px selection), at most five slots of equal width, each ≥ 48 dp from 360 dp up with the search orb beside it — the factory layout, where the Quick Access bubble is off (§23 Q4/Q5). | G4 at every phone width; nothing touches the clipped curve (R-02). |
| N2 | **Every slot is labelled; selecting moves nothing.** Icon 22 over an 11/13 w600 label, letter spacing 0, one shared glyph centre line. The selection is a 40 px `primaryContainer` pill the width of its slot (`onPrimaryContainer` icon and label; others `onSurfaceVariant` on glass, the measured pairs); it fades in `AwMotion.fast`, instantly with reduced motion. Selected = filled glyph. | One baseline (R-01); unlabelled icons could not be told apart (U-01). |
| N3 | **A label never leaves its slot.** One line, no wrap; a label wider than its slot is scaled down to fit (TR "Ana Sayfa" at 360 dp), never ellipsized mid-word and never `overflow: visible`. Its box has the same height in every slot. | "Dosyala", "Taleple" (E-11). |
| N4 | **Label scaling stops at 1.3; above it the capsule is a labelled menu** (`awTabMenuMode`, [ADR-0066](adr/0066-phone-navigation-large-text-menu.md)): one button the capsule wide, the open section's glyph and whole name at the reader's size (shrunk only to fit the 64 px, never cut) and an unfold glyph on the `primaryContainer` pill; it opens a solid sheet with every section (no "More" step), full names at the reader's size that wrap, rows from 56 px growing with the text, the open one selected with a check. | Clamped names were unreadable at AX sizes and a long-press bubble was no way in (J-02). |
| N5 | **Past five sections the fifth slot is "More"** (`nav.more`), which opens a sheet with the remaining sections (icon, name, line; the open one marked) and is selected while one of them is open (`phoneTabLayout`: the first four keep their slots). | HIG/M3: 3–5 destinations; the grid never compresses. |
| N6 | **Distinct glyphs.** Inbox (TR "Fikirler") is a light bulb; Files a paperclip, not a second folder beside Projects (`sections_test`). | Two personas read the twin folders as one (U-46). |
| N7 | **Semantics.** One node per slot: button, selected state, label "Home\nTab 1 of 5" (`MaterialLocalizations.tabLabel`). | The same reading `NavigationBar` gave. |
| N8 | **Measured, not eyeballed:** `test/features/shell/tab_capsule_test.dart` runs 360/375/393/412/430 × 1.0/1.3 (slots) and 1.5/2.0/3.1 (menu) × TR/EN × light/dark × 5/6 sections and asserts slot width, equal widths, label containment in the capsule's curve, one glyph line and the 1.3 clamp; `phone_home_*` in `test/design_screenshots_test.dart` shoots it. | R-13: the shots never saw the bar's failures. |

## 44. What floats on a phone, and the grid it floats on (OPH-397)

[ADR-0062](adr/0062-phone-navigation-equal-slot-labelled-capsule.md) §3–§5. Rails keep their layout;
the action cluster is the same on both.

| # | Rule | Why |
| --- | --- | --- |
| F1 | **One gutter.** Capsule, search orb, action cluster and the Quick Access bubble keep `awFloatGutter`: 16, and 20 from 430 pt (`kAwFloatGutter*`). | Four insets (8/12/16, the dock) read as an accident (R-06). |
| F2 | **The bar's row:** capsule (64) + 8 + orb (56, `kAwSearchOrbSize`), one centre line; nothing else docks in it. | Two circles 8 pt apart (R-06); the dock cost the slots G4 (R-04). |
| F3 | **One action cluster on the right** (`AwFabLocation`): "+" 56 on the gutter, its bottom 16 above the capsule; the microphone 48 (`kAwMicFabSize`) 8 to its left, same centre — the quiet half: `secondaryContainer` fill, elevation 1 (the "+" 4), and a 1 px `outline` ring as its edge, because the fill alone is 1.27:1 on a white card; the ring clears 3:1 on the page and every surface, both themes (`contrast.py`, polish 3 J-07/HK-2). The "+" stands in the same place with AI on or off; the bottom-left corner is empty. While a list scrolls down, and while the on-screen keyboard is up, the cluster retracts — it steps down 16 and shrinks to nothing in `AwMotion.fast`, at once with reduced motion — and returns on the way up, after 600 ms still, or when the keyboard closes (`AwFabScrollScope`, `AwFabDrop`); a scale, never an `Opacity` layer, and a retracted cluster takes no touch and leaves the semantics tree _(polish 4 T-01: until then it only dropped 16 and stayed whole over the rows a reader scrolled past, the last visible title and, with the quick add focused, the calendar)_. A screen inside a section never floats its own create button: it lends it to the cluster (`AwSectionFab`), which stands it on the gutter in the "+"'s place — its label clamped at 1.3×, left of an open detail pane. In such a section the microphone floats only beside a lent button: a screen with none (a read-only board, a selection) floats nothing. | The left microphone sat on the headers and check circles (R-07, E-10); a screen's own extended button sat under the microphone ("New r…", polish 2 R-02); alone it covered a board's figures (polish 3 H-2). |
| F4 | **Bottom fade** (`shell-bottom-scrim`): from 24 above the capsule to the screen's edge, the page colour (veil over `auroraBottom`) 0 → 92 %; paint, not glass (G1), no motion, `IgnorePointer`. | Content ran under the bar at full contrast (R-03). |
| F5 | **Where a list ends:** bar + FAB lane (72) + 24 (`awListPadding`); a page without the bar ends at the safe area + 24. | E-09: the end of every list is reachable. |
| F6 | **Quick Access on a phone:** bubble off by default; ways in are the ⚡ in Home's app bar, "Shortcuts" (≤ 6) above "Recent" in the empty search palette, and a long press on the Home tab (hint `nav.homeLongPressHint`; slots only — above 1.3× text the capsule is the menu, §43 N4). | ADR-0062 §5. |
| F7 | **One breakpoint:** a page is two-column only beside the rail (`awWideContent`: content ≥ 720 AND window ≥ 800) — an iPad mini at 744 is the phone layout throughout. | Home went wide at 720 under the phone capsule (R-12). |
| F8 | **Measured:** `test/features/shell/floating_grid_test.dart` (360/393/430, AI on/off, bubble on/off: no floating object covers a check circle or a header, at rest and scrolled; retracted while scrolling down and with the keyboard up); `bubble_test` (inside the safe area at rest and idle, gone on pushed pages, intro above the system bar). | Kabul of OPH-397. |

## 45. Words: one address per surface, one glossary (OPH-407)

U-10 ([persona review](research/2026-11-design-ux/README.md) §3.3–§3.5, Ek A). The texts live in
`apps/app/assets/i18n/{tr,en}.json`; `check:i18n` and `test/i18n/copy_pass_test.dart` hold them.

| # | Rule | Why |
| --- | --- | --- |
| W1 | **Turkish address by surface.** The personal app says **sen**; the extension's screens (`ee.*`, plus the core-named keys in `scripts/i18n/surfaces.json`), the portal, the landing and the enterprise page say **siz**. No string mixes the two. A button stays a bare imperative ("Kaydet") in either. | The alarm strips and a few settings said "siz" inside a "sen" app; one extension form asked "Ne istiyorsun?" above "Seçin" (U-10). |
| W2 | **`check:i18n` reads the address** (`scripts/i18n/tone.mjs`): siz = the pronoun, the -(ı)nız family, plural imperatives; sen = the pronoun and second-person verb endings. Quotes, `{placeholders}` and code tokens are skipped. A listed key that no longer exists fails, so a rename cannot drift into "sen". | A rule without a gate rots (OPH-127's lesson). |
| W3 | **The licence is source-available.** "open source" / "açık kaynak" appears in neither catalogue (`check:i18n`), nor in the web shell (`source_available_test`). | ADR-0024; E-26. |
| W4 | **No device verb, no drama.** A text never says "tap/dokunun to …" — the button names its result ("Aç", "İzin ver", "Hesap değiştir"). A gesture hint ("basılı tut, yazmak için dokun") names a gesture and may stay. No "hiçbir şey size ulaşamaz"; a server gap is written to the admin ("Yöneticiysen …"). | U-05, §3.3. |
| W5 | **Glossary (§3.4).** Son tarih (not Bitiş) · Planlanan gün (not Ne zaman) · Proje özeti / Overview (not README) · Düzenle · Oku (not Kaynak · Okuma) · Görev ve not ekleri (not Kaynaklar) · due date (not deadline) · Kurumsal (not Enterprise in Turkish); the extension's words follow the same table. The copy test fails on a word that leaves. | One idea, one word, on every screen. |
| W6 | **A label is never cut inside a word.** Segment labels are `AwSegmentLabel` (one line, drawn smaller when it does not fit); a tab bar that may not fit scrolls (`isScrollable`, the project tabs); the bottom bar is §43. A short name is chosen where the long one cannot fit ("Özet", "Özel"). _Amended (OPH-400, polish R-09):_ wrapping text whose one word can outgrow its slot at AX3 (Settings rows, the create sheet's name) is `AwWordSafeText` — it wraps at spaces and draws the whole text smaller only when a word cannot fit; an address wraps right after the "@" and nowhere else, the domain one piece (`awBreakableAddress`; polish 4 T-06: "demo@alliswell / .space" read as a new word); a one-line heading that must stay whole (the calendar's month and year) scales down, never "…"; a scrolling form's top padding clears its floating label (`awFloatingLabelClearance`); a sheet's bar actions stop growing at 2× like a system bar. Measured: `test/widgets/word_safe_text_test.dart` (AX3/AX5, real glyphs). | "Standar / t", "Genel bak", "Dosyala" (E-11); "Entegrasyonla / r", "demo@alliswel / l.space", "Kasım 2…", "Yeni …" (polish R-09). |
| W7 | **Measured:** `apps/api/test/unit/i18n-tone.test.js` (the rules, and both catalogues pass), `test/i18n/copy_pass_test.dart` (Ek A word for word, the glossary, a segment at 2.0×), `projects_flow_test` (the project tabs whole at 360 pt, 2.0×). | Kabul of OPH-407. |

## 46. The task row (OPH-400)

R-09, T-02, U-06, U-12 ([research](research/2026-11-design-ux/ux-shell-mobile.md)). One widget,
`TaskTile`, on Home, the board, Completed, a project's Tasks tab and the subtask list.

| # | Rule | Why |
| --- | --- | --- |
| R1 | **The check circle sits on the title's first line.** Its 48 pt target is centred on that line; the title starts 12 pt down (lower only when a large line needs it). Indent: 4 + 48 + 4. | The circle sat in the middle of a five-line card (U-06). |
| R2 | **Title:** `rowTitle` 16/22 w400, at most **2 lines + "…"** (3 in the vertical row, R5); the detail screen shows all of it. A done row is struck through in `onSurfaceVariant`. | A short title broke into 3–5 lines beside the right column. |
| R3 | **One meta line** (`AwMetaLine`, `meta` 13/18 tabular, 8 apart, glyphs 14): date · repeat · alarm · status · priority · duration · first tag "+N" · the rest. Only what differs from a new task's defaults (§26 C1: open, medium, urgent-armed) gets a glyph: no hourglass on an open task, no flag on medium, no bell on an urgent alarm. The alarm item shows a snooze, a silenced alarm with its "turn back on" (§11 A5), or a plain bell for a reminder that is NOT urgent. "Overdue" is the red word (`metaStrong`, `error`), the date stays neutral. An item that does not fit whole is dropped from the end; only the date may shrink. Two items are never dropped or cut and open a line of their own instead (`AwMetaWrap`): the project name (R6) and the silenced alarm, so a muted row never reads as armed. Its way back is the short complete action ("Sesi aç" / "Unmute", never "Alarmı geri…"), a 48 pt target whose accessible name is the same visible words (WCAG 2.5.3; the full "Alarmı geri aç" is its tooltip, OPH-407); at AX3 the action may sit under its glyph (polish 3 J-04). | A flag, a bell and an hourglass on nearly every row said "default" (K6). |
| R4 | **A bare link is one line:** a title that is only a URL reads "host › path" after a link glyph (`awRowTitle`). A URL inside a title gets zero-width breaks after `/ ? & =`. No row breaks inside a word. | A pasted URL took five lines (U-12). |
| R5 | **Above 1.3× text the row goes vertical** (`kAwRowVerticalTextScale`): circle + title at full width, then the meta items (and the right item) wrapping under the title. _Polish 4 T-06:_ there the date wraps between its words, never "12:…". The same scale stacks the task detail's Durum and Öncelik at full width (a half-width field drew "Yüksek" smaller than "Açık"), lets a request's subject run to six lines in its list, and lets the unit's name under the phone's title take two lines in a bar that grows to hold them (`awSectionAppBarHeight`). | The title column was one word wide at large text. |
| R6 | **At most one item on the right**, centred on the first line: the screen's own action (Completed's "Reopen", the board's "Move"), else the assignee avatars, else the project badge — only when the whole name fits a ≤ 96 pt pill (`ProjectBadge.fits`). A project that loses the slot, or whose name is longer, shows in the meta line as an 8 pt dot and its **full** name (`AwMetaWrap`): never "…", never dropped; when it does not fit after the other items it takes a line of its own and wraps between words. Items stay 8 pt apart. Measured: `task_row_project_test.dart` (seeded names, 360/393 × 1.0/3.1×, real glyphs). | The right column took 25–35 % of the width; the six-letter badge ("Launch…", "Home r…") lost the project (polish 3 J-03). |
| R7 | **Measured:** `test/features/tasks/task_row_test.dart` — 360/375/393/430 × 1.0/1.3 × TR/EN × light/dark (≤ 2 title lines, circle on the first line, one meta line); 2.0× with the real Roboto/DejaVu (no mid-word break, ≤ 3 lines, the long row ≤ 240 pt). Goldens `phone_task_rows_*` with `--dart-define=screenshots=true`. | Kabul of OPH-400. |
| R8 | **The detail screen's switch rows share one icon column.** "Urgent alarm", "Silence this task's alarms" and "Repeat" each lead with a 24 pt glyph (urgent: `notification_important_outlined`, as in the new-task sheet), so every title starts on the same x. A subtitle says what the switch does and never restates its title ("Sen kapatana kadar çalmaya devam eder."). Measured: `urgent_row_alignment_test.dart` (1.0/2.0×). | The urgent row had no glyph, its title sat 38 pt left of the others and its subtitle repeated it (polish 3 H-5). |

## 47. Home's first screen: week strip, section headers, quick add (OPH-401)

U-04, U-13, C-06, R-11 ([research](research/2026-11-design-ux/mobbin-design.md) §3.2, §3.4, §3.5).

| # | Rule | Why |
| --- | --- | --- |
| W1 | **Under 600 pt the calendar opens as a week strip** (`awHomeCalendarMode`); the header's third button ("Show month" / "Show week", 48 pt) swaps strip and grid, and the choice is kept on the device (`homeCalendarModeProvider`). From 600 pt, and in the wide side panel, the grid stays. The arrows move a week in the strip, a month in the grid. | The month grid took ~40 % of a phone's first screen; Today was below the fold (U-04). |
| W2 | **The strip:** seven 64 pt cells, Monday first — weekday 11 pt w600 over the day (`dayNumber` 17/22 w600, tabular) in a 32 pt circle, the task dot under it. The circle is filled for the selected day, and for today while nothing is selected; text in the cell is clamped at 1.3×. A week across two months is named by its Thursday's month. | One row says the week and where "now" is. |
| S1 | **A section header is a name and a count:** `sectionLabel` 15/20 **w700**; the count is its own text 8 pt after (Mobbin's 6, on the 4-pt grid), w500 `onSurfaceVariant`, tabular. Overdue keeps `errorOnPage`, the selected day `link`, the rest `onSurface`. | The count read as part of the name (Mobbin §3.2). |
| S2 | **Every section folds:** the whole 48 pt header, as wide as the cards, is the one button; the chevron's 48 pt target ends on the cards' trailing edge (glyph 12 pt in, the row badges' axis), so every section shares one control axis (polish 3 J-05), and it turns 180°; rows close in `AwMotion.base` (at once with reduced motion). Folding is for this session only. Semantics: header + button + expanded, "Collapse Overdue (3)" / "Geciken bölümünü daralt, 3 görev". | A long Overdue or No-date pile no longer buries Today. |
| Q1 | **An empty bar has nothing on the right and no "+" in front.** | The "+" glyph was the FAB's sign on something that is not a button; "?" and ↑ did nothing while empty (C-06). |
| Q2 | **Text brings ✨ (with AI) and ↑**, scaled in over `AwMotion.fast`; ↑ is a 32 pt `primary` circle in a 48 pt target (`quick-add-submit`). | One filled control is the one primary action. |
| Q3 | **Focus on an empty bar shows one line of examples** ("yarın 9'da · #ev · +İş · p1", no `+Project` where it is not read) and "More", which opens the §39 sheet; typing replaces it with the recognized chips. | Syntax help where the typing happens, without a fourth icon. |
| Q6 | **Home says what quick add did:** a 5 s snackbar (`kQuickAddUndoWindow`; at least 5 s so Undo can be reached — polish 2 R-04) "Eklendi: {title} · {when}" (A-67; {when} is the short date, or "Tarihsiz") with "Geri al", which deletes the task (and stops a typed repeat's series). | The field emptied with no sign, and people typed it twice (U-13). |
| Q7 | **The new row is lit and brought into sight:** a `primary` 16 % wash fading over 1.2 s (held for 2 s with reduced motion); when the row is off screen — or in a folded section, which opens — the list moves to it (alignment 0.3). | The row could be under the calendar or at the end of a long list. |
| K1 | **Measured:** `test/features/home/home_first_screen_test.dart` (strip default/persisted/600 pt, headers, fold, snackbar + undo, reveal; first screen at 393×852 and 390×844 with the store set and the real Roboto), `month_calendar_test`, `quick_add_bar_test`. With the store set's dateless rows, No date sits between Overdue and Today (OPH-102), so the "Overdue + Today ≥ 3 rows" check runs on the set without them; with them, Overdue and two more rows are on the first screen. | Kabul of OPH-401. |

## 48. The microphone without an AI provider (OPH-402)

U-07, U-14; copy A-66, A-07. `ai/ui/dictation_sheet.dart`.

| # | Rule | Why |
| --- | --- | --- |
| V1 | **AI on, no provider → the microphone dictates** (`aiDictationMode`). Tap, hold and a screen reader's activation open the dictation sheet, not the bubble; the button reads "Sesle görev ekle". An unknown status (loading) keeps the bubble, which re-reads it. With a provider nothing changes. | The chat could not answer and led to a dead end (U-07). |
| V2 | **Three faces, none lies:** while the engine starts — on first use, behind the OS prompt — "Mikrofon izni bekleniyor"; listening: "Söylediğin görev olarak eklenecek" (`titleMedium`), the live words in `headlineSmall` w400, Cancel and a filled stop labelled "Bitir" under it; then the words in a quick-add field (§39/§47, hint "Fikirler'e kaydedilecek bir şey yaz…"). No mic or no permission → the field at once, with the denied line. The bubble's own listening face uses the same waiting line. | "Dinliyorum…" sat behind an unanswered permission prompt (U-14, A-66). |
| V3 | **Nothing is saved before ↑.** The field is the Inbox bar's: same parse, `createCapture` (ADR-0057 §3) — dateless → Inbox, dated → an open task — then the sheet closes with "Fikirler'e eklendi: …" / "Eklendi: … · {date}". Cancel or a swipe down discards. | The transcript is always editable (AI9); one capture rule. |
| V4 | **The bubble's unconfigured face has two buttons:** "Sağlayıcı bağla" (→ `/settings/ai`) and "Fikirler'e kaydet" (disabled until something is typed); Enter there saves to the Inbox, as the copy promises. | A-07: the face named a fix and offered no button. |
| V5 | **The bubble opened empty explains itself:** with no turn yet, "Sor ya da bir iş söyle" over one line of what it can do and three starter chips. A chip only fills the field; Send is still the user's. The sheet draws its own header: a handle that closes on a tap and a visible Close (×, the one "Kapat" a screen reader finds). Material's handle node said "Kapat" but a real touch on it did nothing. | iOS E-5: an empty full-height page over a lone field, and a close node that did not close. |
| K1 | `test/features/ai/dictation_test.dart` (10 widget tests), `ai_bubble_empty_close_test.dart` (V5). | Kabul of OPH-402. |

## 49. The new-task sheet: Cancel / Add (OPH-403)

U-11 (research `ux-core-screens.md` Q8); U-08's desktop dialog. `tasks/ui/task_create_sheet.dart`.

| # | Rule | Why |
| --- | --- | --- |
| N1 | **The header is the action row:** "Vazgeç" left (w400), the sheet's name centred (`titleMedium`, one line), "Ekle" right — "Kaydet" when triaging — in `barAction` 17/22 w600, `link` colour, 48 pt tall; dead while the title is blank. It sits above the scrolling form, so it is on the first screen with the keyboard up. No create button at the end of the form. | The only way to save was at the bottom of a long scroll, under the keyboard (U-11). |
| N2 | **The keyboard's Done creates** when the title has text (empty: it just closes the keyboard); **Ctrl/⌘+Enter creates from any field**, the multi-line description included. | One gesture from typing to done. |
| N3 | **Nothing typed is lost without a question:** once the title, description or picked files differ from what the sheet opened with, Cancel, the scrim, Back, Escape and a swipe down ask "Yazdıkların silinsin mi?" — "Yazmaya devam et" / "Sil". A swipe ends in `Navigator.pop`, past `PopScope`, so the sheet's own route refuses it in `didPop` and drives the sheet back up. An untouched sheet closes at once. | A swipe meant to peek threw a half-written task away. |
| N4 | **From `kAwWideBreakpoint` (800) the form is a centred 640 px dialog**, same header and rules (no sticky footer yet: U-08's shell round). | A phone sheet stretched across a desktop window. |
| N5 | **One input style (H-6):** title, description and tags are the same G3 field — a label (the hint shows once it floats), no leading icon, the theme's density — so their text starts on one x. The tag field takes `labelText` here; the detail's Tags card keeps its compact `#` field. | Three styles (floating label, placeholder, icon-led) started text at three x on one form. |
| N6 | **Every choice is a row of one pattern:** project, priority and files are `AwSheetTile` rows like the days below them — icon column, name, value (a project's dot, a priority's flag), chevron. A row opens `showAwChoiceSheet` (`widgets/choice_sheet.dart`): a SOLID root-navigator sheet (G1), the current choice checked and announced as selected, an optional action row ("+ Proje ekle"); backing out keeps the value. No Material dropdown, no bare "Dosya ekle" link. | A floating-label dropdown is a second input style; a text link is a third control kind. |
| N7 | Scope: the create sheet only. The task detail's Durum / Öncelik / Proje dropdowns are the next step, on the same choice sheet. | One surface per turn. |
| K1 | `test/features/tasks/create_sheet_header_test.dart` (7 widget tests); `create_sheet_input_style_test.dart` (N5–N6, phone and desktop at 1× and 2×, the choice sheet). | Kabul of OPH-403. |

## 50. First run: the four-step tour and the empty Home (OPH-404, OPH-501)

U-33, U-28; copy A-12. Research `ux-core-screens.md` §4.1. `onboarding/tour.dart`, `home/home_screen.dart`.

| # | Rule | Why |
| --- | --- | --- |
| F1 | **Four steps, each something to do:** Hızlı yaz (the syntax, with an example the offline parser reads — "yarın 15:00 diş hekimi #sağlık") · Sesle ekle · Acil alarm · Her yerde ara. Sesle ekle only where the microphone is drawn (`aiStatus.enabled`); a team's window puts Talepler in its place. No tab-by-tab steps, no welcome or farewell card. | Seven steps toured Notes and Files and never said how to add a task (U-33). |
| F2 | **Each step spotlights its own control** through a `TourAnchor` (quick-add field, microphone, search orb or rail entry). The alarm step points at the first open task on Home that will ring (urgent, alarm not silenced, due later — `tourAlarmTaskId`) when that row is wholly on screen, and otherwise at the quick-add field, where a time is typed; a target not on screen with no stand-in is a centred card. The search step's body names the search button on iOS and Android and teaches Ctrl+K / ⌘K only on a desktop (`tour.searchBodyTouch`). The card goes below an anchor in the top half, above one in the bottom half, right of a rail item; it is placed in the overlay's own box. "Atla" sits in the card left of "İleri", so "İleri" never moves; the last step has only "Bitti". | The spotlight used to point at unlabelled tab icons, and Skip sat on the settings gear; the alarm step was a card over the calendar and the search step told a phone about Ctrl+K (polish 4 T-03). |
| F3 | **Two empty Homes:** no task of any status in scope (`hasAnyTaskProvider`) → "Henüz görev yok" / "İlk ne ekleyelim? Birini seç ya da yukarıdaki kutuya yaz." + **three equal tonal tiles** (ADR-0074), each opening a real creation and saving nothing: **Görev** fills the quick-add field with "yarın 15:00 diş hekimi #sağlık" and focuses it (typed text stays), **Alarm** opens the new-task form with the urgent alarm on and the time two minutes ahead, **Not** opens an empty note. Side by side, icon over word, radius `m`; above 1.3× text full-width rows. Görev needs `tasks.create`, Alarm also `alarms.create_urgent`, Not `notes.create`; with none, "Yukarıdaki kutuya yazarak ilk görevini ekle." and no tile. No skip button, the choice is not stored. Then a text button "Todoist ya da TickTick'ten taşı" (→ `/settings/import`, §37). Otherwise "Bugünlük bu kadar" / "Açık görevin kalmadı." with a check circle. Unknown reads as done. Neither shows before the first pull of every workspace in scope has landed (`firstPullPendingProvider`): still placeholder rows announced "Görevlerin getiriliyor…" instead, at most `kFirstPullWait` (10 s), then the empty replica is trusted. | "Her şey tamam" and a beach umbrella were said to somebody who had never added a task (U-28); "Henüz görev yok" flashed for 2 s at a 41-task account on a cold sync (polish 2 R-06). One button into an empty field left the first task to be invented and never mentioned alarms or notes (OPH-501). |
| F4 | **The tour waits for what it points at and follows it** (R-01): auto-start waits (≤ 3 s) for Home's field to be laid out; the spotlight is re-measured after every frame, so a banner that arrives above the field moves the spotlight with it; an anchor leaves the registry when it is deactivated. Until the first "İleri" the script follows late answers (AI status, the service desk), so a cold start does not lose the voice or Talepler step. | First run: a red "inactive element" screen on 2/2 devices, step 1 framed the alarm banner, and the step count depended on which answer came first. |
| K1 | `test/features/onboarding/tour_test.dart`, `test/features/home/home_empty_test.dart`. | Kabul of OPH-404, OPH-501. |

## 51. The desktop: rail everywhere, the detail pane, keys (OPH-405)

U-08, U-36 (board); research `ux-core-screens.md` §3.3, §6. `widgets/list_detail.dart`, `screens/shell_rail.dart`, `home/home_board.dart`.

| # | Rule | Why |
| --- | --- | --- |
| D1 | **From `kAwPaneBreakpoint` (1200) the rail is on every signed-in page.** A page opened over the shell (Settings, a task by its address, a request, the knowledge base) draws the same rail (`AwRailFrame`, from `_contentPage`) with no destination selected; choosing one goes to that section. The page's own back/Home button stays. Below 1200 nothing changes. | Task detail and Settings dropped the navigation on a desktop (U-08). |
| D2 | **A list opens its item in a 480 px pane on the right** (`AwListDetailScope` holds what is open, `AwListDetailPane` lays it out, `AwListOrder` gives a list's order). The list keeps its place and the address; the open row gets a 2 px `primary` outline and `selected` semantics — the fill stays the selected day's. The pane is content: a solid `surface` with an `outlineVariant` hairline and the rail's radius, never glass (G1). The floating cluster stands left of it. A `kind` keeps scopes apart, so the extension's request lists reuse the same pieces (OPH-410). | A look at one task cost the whole list. |
| D3 | **Keys of the pane: Esc closes** — from a text field the first Esc only leaves the field; **↑/↓ open the previous/next item** of the list it was opened from (Home's visible groups, a folded group skipped; the board down each column, then on), scrolling its row into view, and stop at either end. A focused text field keeps its arrows. With the pane open Home keeps its wide list and gives the calendar panel's room to the pane; the board keeps its columns. Switching sections, or narrowing below 1200, closes it. | Linear/Things-style list work without a mouse trip. |
| D4 | **N opens the new-task form** (§49's dialog) anywhere in the shell, with `tasks.create`; **/ opens search everywhere** (§40, matched by the character, so Shift+7 on a Turkish keyboard works). Neither fires from a text field, during the tour or a ringing alarm. The "+" tooltip names N from 1200. | Two keys every desktop list app has (ux-core §6). |
| D5 | **The wide board: four columns share the width, none under 260** (`boardColumnWidth`); past four, or in a narrow window, it scrolls sideways under an always-visible scrollbar, and the right edge fades 24 px in the page colour while there is more (paint, not glass). | The fourth column was cut at 1440 with no sign there was more (U-36). |
| D6 | **A form or a settings page's content is at most `kAwFormMaxWidth` (720) wide** (`widgets/form_width.dart`, `AwFormWidth`): centred insets, so the child keeps its constraints and a phone is unchanged. **A screen shown in a pane leaves by the pane's close:** `AwListDetailPane` hands its detail an `AwPaneCloser`, and `awRouteLeading` then draws ✕ "Kapat (Esc)", never a back that would pop the list. The list stays the same element while the pane opens and closes (scroll and ↑/↓ order kept). (OPH-410) | A label and its field 1,350 px apart (U-08); opening a pane rebuilt the list. |
| K1 | `test/features/shell/desktop_pane_test.dart` (11 widget tests at 1440); `test/features/ee/ee_wide_layout_test.dart` (OPH-410). | Kabul of OPH-405, OPH-410. |

## 52. Forgot password (OPH-406)

C-13; research `ux-core-screens.md` §4.2; [ADR-0064](adr/0064-password-reset-links.md). `features/auth/ui/{login,forgot_password,reset_password}_screen.dart`.

| # | Rule | Why |
| --- | --- | --- |
| R1 | **"Parolamı unuttum" sits under the password field, end-aligned**, a text button on the auth card (opaque, G1); it carries the typed email to the form. Turkish says "parola", as every other auth label does. | The sign-in screen had no way back into an account (C-13). |
| R2 | **The answer never says whether an account exists.** Mail: "E-postanı kontrol et" with "{email} adresiyle bir hesap varsa…". No mail on the server: "Bu sunucu e-posta göndermiyor" and the operator's command, selectable and with a copy button (monospace, the same as API keys). Both outcomes are an icon (48), a `titleMedium` title and one `bodyMedium` paragraph. | Account enumeration is a security leak; an SMTP-less self-host still needs a way. |
| R3 | **"Bağlantım var" is always on the form**: the reset screen without a token in its address takes a pasted link or bare code (`awResetTokenFrom`). With the token in the address the field is not shown. | A link that arrives on the laptop must work in the phone app; the operator's command may print a code only. |
| R4 | **A dead link says so and offers the way out**: `AUTH_RESET_INVALID` → "Bu bağlantı artık çalışmıyor…" + "Yeni bağlantı iste". Success replaces the form with "Parolan değişti" and one "Giriş yap" button; it says every device was signed out. | A spent link is the common failure; the person must not guess what to do next. |
| K1 | `test/features/auth/password_reset_test.dart`, `test/router_redirect_test.dart`. | Kabul of OPH-406. |

