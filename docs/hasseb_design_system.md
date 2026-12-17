---
name: "Hasseb Atmospheric Glass"
description: "Calm, minimal, offline-first frosted-glass design system on misty atmospheric gradients for the Hasseb (حاسب) mobile expense tracker."
---

## Overview

Hasseb (حاسب) is an offline-first personal expense tracker for Egyptian university students living on a monthly allowance. The interface answers one core question with zero noise: *"How much can I spend today?"*

The visual language pairs **Minimalism** with **Atmospheric Glassmorphism** in the style of a quiet, spacious AI-assistant app. Translucent frosted-glass cards float above a soft vertical sky gradient—the gradient is the only decoration, with no patterns, textures, or illustrations. Hierarchy relies strictly on typographic scale, weight, and layered translucency. All surfaces, rings, and blurs map directly to Flutter primitives (`BackdropFilter`, `LinearGradient`, `BoxDecoration`, and `CustomPaint`).

## Colors

Neutral near-black (`#111218`) anchors primary actions and text, while translucent frosted surfaces let the atmospheric sky breathe through. Semantic accents are used sparingly: soft mint (`#5FBF9F`) exclusively for on-track / under-budget states, and soft coral (`#F2766B`) exclusively for over-budget, validation errors, offline rate blockers, and destructive delete actions.

- **Atmospheric Sky (Light):** Vertical gradient from muted blue-grey (`#8FA9B8`) at the top to near-white (`#F2F3F6`) at the bottom.
- **Atmospheric Sky (Dark):** Vertical gradient from deep navy (`#0B1026`) through soft periwinkle (`#8E9BE0`) into pale grey-white (`#E9EAF0`).
- **Frosted Glass Cards:** Translucent white (`55–70%` opacity in light mode; `18–26%` white or `#161E3D/72` in dark mode) with `backdrop-blur`, `1px` semi-transparent white border, and a soft diffuse ambient shadow.

```yaml
colors:
  primary: "#111218"
  on-primary: "#FFFFFF"
  mint: "#5FBF9F"
  on-mint: "#0B1026"
  coral: "#F2766B"
  on-coral: "#111218"
  sky-top: "#8FA9B8"
  sky-bottom: "#F2F3F6"
  night-top: "#0B1026"
  night-mid: "#8E9BE0"
  night-bottom: "#E9EAF0"
  light:
    surface: "#F2F3F6"
    on-surface: "#111218"
    on-surface-muted: "#3E4552"
    glass: "#FFFFFF"
    on-glass: "#111218"
    glass-tint: "#EEF2F6"
    track: "#D6DCE4"
    coral-text: "#932820"
    mint-text: "#12543F"
  dark:
    surface: "#0B1026"
    on-surface: "#F4F5FA"
    on-surface-muted: "#E7EBF5"
    glass: "#161E3D"
    on-glass: "#F4F5FA"
    glass-tint: "#202A52"
    track: "#2F3A66"
    coral-text: "#FFD4D0"
    mint-text: "#B5F2DC"
```

## Typography

A single clean geometric sans-serif (**Inter**) unifies the entire experience, echoing SF-style clarity. Hierarchy is established purely through size, weight, and lowered-opacity muted labels—never decorative fonts or uppercase clutter. All currency figures, percentages, dates, and timestamps use `tabular-nums`.

```yaml
typography:
  display-lg:
    fontFamily: "Inter"
    fontSize: 44px
    fontWeight: 600
    lineHeight: 48px
    letterSpacing: -1.2px
  display-lg-mobile:
    fontFamily: "Inter"
    fontSize: 32px
    fontWeight: 600
    lineHeight: 36px
    letterSpacing: -0.8px
  headline-lg:
    fontFamily: "Inter"
    fontSize: 28px
    fontWeight: 600
    lineHeight: 34px
    letterSpacing: -0.6px
  headline-md:
    fontFamily: "Inter"
    fontSize: 22px
    fontWeight: 600
    lineHeight: 28px
    letterSpacing: -0.4px
  title-md:
    fontFamily: "Inter"
    fontSize: 16px
    fontWeight: 600
    lineHeight: 22px
    letterSpacing: -0.2px
  body-md:
    fontFamily: "Inter"
    fontSize: 15px
    fontWeight: 400
    lineHeight: 22px
    letterSpacing: 0px
  body-sm:
    fontFamily: "Inter"
    fontSize: 13px
    fontWeight: 400
    lineHeight: 18px
    letterSpacing: 0px
  label-lg:
    fontFamily: "Inter"
    fontSize: 14px
    fontWeight: 600
    lineHeight: 20px
    letterSpacing: 0px
  label-sm:
    fontFamily: "Inter"
    fontSize: 12px
    fontWeight: 500
    lineHeight: 16px
    letterSpacing: 0.1px
```

## Layout & Spacing

Mobile-first `390×844` frame on a strict `8px` spacing scale (`4px` micro-step only where needed). Screen horizontal margins are `24px`, stacked cards are separated by `16px`, and internal card padding is `20px` to `24px`. Generous empty space around the hero card keeps the screen calm and scannable.

```yaml
spacing:
  gutter-xs: 4px
  gutter-sm: 8px
  gutter-md: 16px
  gutter-lg: 20px
  gutter-xl: 24px
  section: 32px
  page-margin: 24px
```

## Elevation & Depth

Hierarchy is built through **layered frosted-glass depth** rather than heavy drop shadows:

- **Main Hero Card:** Highest translucency (`bg-light-glass/70` in light, `bg-dark-glass/75` in dark), `backdrop-blur-xl`, `1px` semi-transparent white border, and a very soft diffuse shadow (`0 16px 40px -12px rgba(17, 18, 24, 0.10)`).
- **Nested / Tucked Layers:** A slightly wider progress strip and secondary info strip tuck cleanly beneath the hero card with stepped-down opacity (`bg-light-glass/55`, `bg-dark-glass/55`) so layers feel physically stacked on the gradient sky.
- **Floating Pill Navigation & Quick-Add:** Elevated frosted pills pinned near the bottom safe area with explicit `z-index` and matching bottom content padding.

## Shapes

Generous, pillowy radii soften every container. Cards use `28px–32px` corners, nested strips step down cleanly to `20px–24px`, and all buttons, chips, segmented controls, and navigation bars are fully rounded pills (`9999px`).

```yaml
rounded:
  sm: 8px
  DEFAULT: 16px
  md: 20px
  lg: 28px
  xl: 32px
  full: 9999px
```

## Motion & Micro-interaction

Motion is calm, linear-decelerated, and never bouncy. Cards fade in and rise `12px` over `250ms ease-out`. Progress rings animate from `0` and hero amounts count up smoothly. Pressed controls scale down slightly (`scale-98`) with a subtle translucent overlay; focus states show a `2px` outline in the text color; disabled states drop to `40%` opacity.

```yaml
motion:
  state-change:
    duration: 120ms
    delay: 0ms
    timingFunction: ease-out
  surface-enter:
    duration: 250ms
    delay: 0ms
    timingFunction: ease-out
  ring-draw:
    duration: 500ms
    delay: 0ms
    timingFunction: ease-out
```

## Voice & Content Strategy

- **Tone:** Calm, direct, and reassuring—like a thoughtful financial companion for an Egyptian university student. Never preachy, never cluttered with financial jargon.
- **Capitalisation:** Sentence case across all headings, labels, pills, and buttons (e.g., *"Available to spend now"*, *"Save & start tracking"*).
- **Currency & Numbers:** EGP by default (`EGP 85.00`, `EGP 1,550`). Foreign-currency items always display their locked rate snapshot (`1 USD = EGP 50.00`) and timestamp (`Dec 10, 14:32`). Never invent or hide a rate.
- **States:** Every list provides a calm empty state (*"Nothing spent yet"*), a shimmering frosted loading state, and a clear error state with a *Retry* pill.

## Components

Component implementations live as individual HTML sticker sheet files in
`components/`. Each file contains the canonical, styled HTML components with
`<!-- COMPONENT: name -->` comment markers. Read each file before use.

- **Button** → `@components/button.html` — `button-primary`, `button-icon`, `button-with-icon`
- **Card** → `@components/card.html` — `card-elevated`, `card-action`, `card-interactive`, `card-interactive-2`
- **Chip** → `@components/chip.html` — `chip-action`, `chip-input`, `chip-with-icon`
- **Input Field** → `@components/input-field.html` — `input-field-text`, `input-field-icon`
- **List** → `@components/list.html` — `list-single`, `list-two-line`, `list-leading-icon`, `list-trailing-action`, `list-interactive`, `list-interactive-2`
