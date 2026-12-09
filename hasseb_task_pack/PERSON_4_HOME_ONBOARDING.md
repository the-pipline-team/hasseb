# Person 4 — Home and Onboarding

**Mission:** Deliver the first-run setup and the most important screen: an immediate answer to “How much can I spend TODAY?”

**Owned files:** `lib/pages/onboarding/onboarding_page.dart`, `lib/pages/home/home_page.dart`, `lib/widgets/daily_limit_card.dart`, `lib/widgets/allowance_countdown.dart`, `lib/widgets/quick_add_field.dart`, and tests for these features.

**Do not edit:** P1 model/providers, P2 daily math/parser, P3 shared theme/widgets/router. Consume their interfaces.

## Day 1 rule — mock first

Build the layout with isolated sample data while P1/P2/P3 implement foundations. Keep mock data in a clearly named local fixture/helper, not inside a provider or permanent production default. Remove all mocks when connecting real providers.

## Task T4.1 — Onboarding UI

- **Priority/estimate:** P0 · 3h · Day 1.
- **File:** modify `lib/pages/onboarding/onboarding_page.dart`.
- **Implement:** app mark/name, short welcome, monthly budget input, allowance-day selector limited to 1–28, validation helper text, Get Started button. No login/registration.
- **Dependencies:** mock UI can start Day 1; final save depends on P1 settings provider and P3 router/guard.
- **Acceptance:** budget must be > 0; day in 1–28; success calls settings notifier to persist values and mark onboarded; navigates to Home.

## Task T4.2 — Daily limit hero card

- **Priority/estimate:** P0 · 3h · Day 1–2.
- **File:** modify `lib/widgets/daily_limit_card.dart`.
- **Implement:** large `availableNow`; separately label daily target and spent today; thin progress indicator; coral warning when available is zero or cycle is over budget; EGP formatter consumed from P6 when available.
- **Sample data during Day 1:** monthly budget EGP 6,000; daily target 200; spent today 65; available 135.
- **Dependencies:** T3.1/T3.2 for tokens/components; T2.2 for real provider wiring.
- **Acceptance:** adding an expense refreshes the amount; never confuse daily target with remaining amount; theme states work.

## Task T4.3 — Allowance countdown

- **Priority/estimate:** P1 · 2h · Day 1–2.
- **File:** modify `lib/widgets/allowance_countdown.dart`.
- **Implement:** “N days to next allowance” card using days-left result. Do not recalculate date logic in the widget.
- **Dependencies:** mock data initially; T2.2 for real provider.
- **Acceptance:** countdown is consistent with daily-limit cycle and reacts to allowance-day changes.

## Task T4.4 — Quick Add UI

- **Priority/estimate:** P1 · 3h · Day 2.
- **File:** modify `lib/widgets/quick_add_field.dart`.
- **Implement:** pill input with example `Koshary 45`, submit action, loading/disabled state while saving, clear on success. Call P2's pure parser; create an Expense with defaults through P1's expenses notifier. If parser returns unknown-category/needs-review, route to Add/Edit with prefilled title/amount where the agreed route supports it.
- **Dependencies:** T1.5, T2.3, T3.2 and route/API agreement with P3/P5.
- **Tests:** valid input creates expense; Arabic digits parse; invalid/no-amount gives useful feedback; fallback opens edit flow; failed save preserves user input.

## Task T4.5 — Home dashboard composition

- **Priority/estimate:** P0 · 5h · Day 2–3.
- **File:** modify `lib/pages/home/home_page.dart`.
- **Implement:** greeting/date; DailyLimitCard; allowance countdown; Quick Add; today's expense list; View All → History; currency card only as secondary content if supplied by P6. Use provider states and shared UI components.
- **Dependencies:** T2.2, T3.2–T3.5, T4.2–T4.4.
- **Acceptance:** Home contains no finance calculations; `ref.watch` drives displayed state; displays only today's expenses; empty state offers Add first expense; tap row can open edit if agreed.

## Task T4.6 — Real integration and feature tests

- **Priority/estimate:** P0 · 3h · Day 3–4.
- **Files:** owned Home/Onboarding files and related tests.
- **Implement:** remove sample fixtures; connect real state; check onboarding route guard; verify live updates after add/delete/budget change.
- **Acceptance:** first launch → onboarding → Home works; available-today calculation changes after expense; no mock records leak into release; loading/error/empty states are correct.

## Handoffs

- Day 1 end: share screenshot/layout and list of required provider/widget APIs.
- Day 2: connect to the published P1/P2 interfaces.
- Day 3: complete main expense flow integration with P5; coordinate any row interactions with P3.

## Definition of Done

Home clearly prioritizes `availableNow`; daily target and spent today are separately labeled; no calculation logic in UI; no hardcoded colors; real data replaces mocks; tests and analyzer pass.
