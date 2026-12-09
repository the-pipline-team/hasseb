# Person 3 — Design System and Navigation

**Mission:** Create the shared visual language and stable app shell/navigation APIs used by every screen.

**Owned files:** `lib/theme/**`, `lib/widgets/**` shared components, `lib/app.dart`, `lib/router.dart`, and `lib/main.dart`.

**Do not independently edit:** model/provider implementation or feature page implementation. Publish constructors and theme token names early so P4–P6 can build against them.

## Task T3.1 — Theme tokens and ThemeData

- **Priority/estimate:** P0 · 4h · Day 1.
- **Files:** modify `lib/theme/app_colors.dart`, `app_radius.dart`, `app_spacing.dart`, `app_typography.dart`, `app_theme.dart`.
- **Implement:** semantic color roles (surface, background, text, border, success/mint, warning/coral), light and dark palettes; 8px spacing scale; card radius 28px and pill radius 999px; Inter text styles; light/dark ThemeData. Keep the supplied palette direction: soft blue-grey, coral `#F2766B`, mint `#5FBF9F`.
- **Dependencies:** Day 1 design lock.
- **Acceptance:** one semantic token set consumed by components; switching ThemeMode changes all semantic values; no page-level hardcoded colors.

## Task T3.2 — Shared card/button/chip components

- **Priority/estimate:** P0 · 4h · Day 1–2.
- **Files:** modify `lib/widgets/glass_card.dart`, `lib/widgets/pill_button.dart`, `lib/widgets/category_chip.dart`.
- **Implement:** reusable card, primary/secondary pill action, selected/unselected chip. Avoid excessive blur; readable contrast in both themes. Constructor parameters must be locked and documented.
- **Dependencies:** T3.1.
- **Acceptance:** P4–P6 can use these without re-implementing styling; widgets accept content/callbacks and do not read feature providers.

## Task T3.3 — Floating navigation

- **Priority/estimate:** P0 · 2h · Day 1–2.
- **Files:** modify `lib/widgets/floating_nav_bar.dart`.
- **Implement:** four destinations Home, History, Stats, Settings; selected state; destination taps call router navigation through a clearly defined callback or current route API. Use icons and theme tokens.
- **Dependencies:** T3.1 and route names lock.
- **Acceptance:** active tab correctly reflects current location; taps navigate to the expected route; nav remains visually stable across shell pages.

## Task T3.4 — Shared ExpenseRow API

- **Priority/estimate:** P1 · 3h · Day 2.
- **Files:** modify `lib/widgets/expense_row.dart` (note the repository audit surfaced the filename as `expense_row.dart`; do not create a second file with an escaped or alternate name).
- **Implement:** category icon/label, title, wallet, amount, date/time display. Define stable callback contract for tap/edit and optional dismiss/delete behavior. P5 supplies the expected Undo/delete interaction; P3 owns the widget implementation.
- **Dependencies:** T1.2 and T3.1.
- **Acceptance:** usable on Home and History; stable keys use expense ID at call site; callback ownership clear; works in light/dark.

## Task T3.5 — Generic loading/empty/error components

- **Priority/estimate:** P1 · 3h · Day 2.
- **Files:** modify `lib/widgets/loading_skeleton.dart`, `empty_state.dart`, `error_state.dart`.
- **Implement:** provider-agnostic visual components; `ErrorState` has retry callback; EmptyState supports title/message/action; Skeleton supports list/card variants.
- **Dependencies:** T3.1/T3.2.
- **Acceptance:** no Riverpod dependency inside generic widgets; P4–P6 can pass display data/actions.

## Task T3.6 — Router and ShellRoute

- **Priority/estimate:** P0 · 3h · Day 2.
- **Files:** modify `lib/router.dart`.
- **Implement routes:** `/onboarding`, `/`, `/history`, `/stats`, `/settings`, `/expenses/add`, `/expenses/:id/edit`. Four main screens inside ShellRoute; onboarding and Add/Edit outside the shell. Agree route IDs/parameters and missing-expense behavior with P5.
- **Dependencies:** T3.3 and Day 1 route lock.
- **Acceptance:** all destinations render; deep link `/stats` shows shell and Statistics; Add/Edit does not show bottom navigation; unknown/missing expense ID has safe fallback.

## Task T3.7 — Onboarding guard and app root

- **Priority/estimate:** P0 · 4h · Day 2.
- **Files:** modify `lib/app.dart`, `lib/main.dart`; coordinate with P1 startup provider.
- **Implement:** replace generated counter app with `ProviderScope` and Hasseb root; inject router; apply light/dark theme; wait for initial load before deciding redirect; redirect to `/onboarding` when `onboarded == false`; return to `/` after onboarding.
- **Dependencies:** T1.4/T1.6, T3.1/T3.6.
- **Acceptance:** fresh install cannot enter Home before onboarding; completed onboarding does not get trapped in redirect loop; no nested/duplicate ProviderScope.

## Task T3.8 — Shared widget/router tests

- **Priority/estimate:** P1 · 2h · Day 3–4.
- **Files:** relevant tests under `test/widgets/`; coordinate `test/widget_test.dart` with P6.
- **Acceptance:** theme/nav/router shared components pump in tests; basic navigation and first-launch redirect are covered.

## Handoffs

- Day 1: publish token names, spacing/radius API, common component constructors and route paths.
- Day 2: publish shell/router and guard interfaces.
- Day 3: complete shared widget API so P4/P5/P6 only integrate, not fork shared components.

## Definition of Done

Every shared component uses semantic theme tokens; no hardcoded colors; light/dark legible; navigation routes correctly; app root replaces counter demo; widget tests and analyzer pass.
