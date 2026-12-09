# Person 6 — Statistics, Settings, Formatting and QA

**Mission:** Build Statistics and Settings UI, centralize EGP formatting, integrate currency display, and own project-wide verification and demo readiness.

**Owned files:** `lib/core/formatters/egp_formatter.dart`, `lib/pages/statistics/statistics_page.dart`, `lib/pages/settings/settings_page.dart`, QA/test files assigned below, and test/release documentation.

**Must consume:** P1 settings provider; P2 statistics/currency providers; P3 theme/shared widgets. Do not implement or edit those owners' provider/widget internals.

## Day 1 rule — mock first

Build Statistics and Settings page layout with sample values. Keep fixture data isolated and replace it during integration.

## Task T6.1 — EGP formatter

- **Priority/estimate:** P1 · 2h · Day 1–2.
- **File:** modify `lib/core/formatters/egp_formatter.dart`.
- **Implement:** consistent `intl` formatting for the selected spec style (`EGP 1,250` pending lock decision); define decimals and negative-value policy once. Expose a small pure formatting API for all screens.
- **Dependencies:** Day 1 currency formatting decision.
- **Tests:** zero, integer, thousands separator, decimal policy, negative policy.
- **Acceptance:** pages do not format money independently or use ad hoc `toStringAsFixed`.

## Task T6.2 — Statistics UI

- **Priority/estimate:** P1 · 3h mock + integration.
- **File:** modify `lib/pages/statistics/statistics_page.dart`.
- **Implement:** calendar month selector; monthly total; category share visualization; readable amounts/percentages; one insight based on top category; empty/loading/error states. Keep the screen uncluttered.
- **Dependencies:** T3.1/T3.2/T3.5; P2 T2.7 for live values.
- **Acceptance:** percentage labels derive from provider; zero-total month has no divide-by-zero; insight matches leading category; no calculation logic in page.

## Task T6.3 — Settings UI

- **Priority/estimate:** P1 · 3h mock + integration.
- **File:** modify `lib/pages/settings/settings_page.dart`.
- **Implement:** monthly budget; allowance day 1–28; light/dark/system theme selector; currency rate area or separate component according to lock decision. Save through P1 settings provider and P3 theme API.
- **Dependencies:** T3.1/T3.2; P1 T1.6; P3 app theme wiring.
- **Acceptance:** budget/day changes immediately update Home derived values; theme change affects whole app; validation matches onboarding.

## Task T6.4 — Currency display UI

- **Priority/estimate:** P1 · 2h · Day 3.
- **File:** Settings page or an explicitly assigned reusable currency widget. Do not create a second currency service/provider.
- **Implement:** USD→EGP rate, last updated, loading state, error + retry, cached value, calm unavailable-offline state.
- **Dependencies:** P2 T2.5/T2.6 and P3 error-state widget.
- **Acceptance:** network failure never crashes or blocks core screens; retry is actionable; timestamp is explicit.

## Task T6.5 — Test suite and QA coverage

- **Priority/estimate:** P0 · 5h · Day 3–5.
- **Files:** replace `test/widget_test.dart`; coordinate ownership of `test/logic/daily_limit_test.dart`, `test/logic/quick_add_parser_test.dart`, `test/providers/expenses_provider_test.dart`, `test/services/storage_service_test.dart`, `test/widgets/expense_row_test.dart`; implement `integration_test/app_flow_test.dart`.
- **Important baseline:** the audit found empty test files that caused the full `flutter test` suite to fail loading. Every test file must contain a proper test `main()` and real tests before the suite can pass.
- **Implement:** replace counter smoke test with Hasseb app startup/onboarding test; add test coverage for provider/storage/widget/feature flows; coordinate test files with the person who owns the underlying implementation so test assumptions match APIs.
- **Dependencies:** feature code and agreed interfaces. Start writing test skeletons early; finish end-to-end after integration.
- **Acceptance:** full unit/widget suite passes; integration flow covers onboarding → add expense → daily amount updates → delete/Undo → History/Stats → theme. Report any device/tooling blockers precisely.

## Task T6.6 — Final quality, release and demo

- **Priority/estimate:** P0 · 4h · Day 5.
- **Files:** QA checklist and demo notes; source fixes belong to their owner via PR.
- **Run:** `flutter analyze`, `flutter test`, platform integration test on available device, and release build for the target platform. Validate cold start and offline flow.
- **Demo script (3 minutes):** fresh onboarding → Quick Add expense → available-today amount decreases → open History → swipe delete + Undo → Statistics → switch theme → show currency success/offline fallback if network is available.
- **Acceptance:** no unresolved P0 defect; no crash on cold start; core offline flow works; build succeeds; demo rehearsed twice; known limitations documented.

## Handoffs

- Day 1: publish formatting and visual content needs; build mocks.
- Day 2: connect Settings to P1 state and Statistics to P2 derived values.
- Day 3: begin currency UI and full-suite test repair.
- Day 4: report blockers, regression failures, and missing states to file owners.
- Day 5: coordinate final release gate; do not silently fix another person's source files.

## Definition of Done

Money formatting is consistent; Statistics uses calendar months; Settings updates real state; currency gracefully degrades offline; tests are executable; QA report includes exact commands/results; release build succeeds or blocker is documented.
