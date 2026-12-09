# Person 2 — Logic, Networking and Pagination

**Mission:** Implement pure finance calculations, derived Riverpod providers, Quick Add parsing, local History filtering/pagination, the optional currency network feature, and category statistics calculations.

**Owned files:** `lib/logic/**`, `lib/core/utils/date_cycle_utils.dart`, `lib/providers/daily_limit_providers.dart`, `lib/providers/history_filter_provider.dart`, `lib/providers/history_providers.dart`, `lib/providers/statistics_providers.dart`, `lib/services/currency_service.dart`, `lib/providers/currency_provider.dart`, relevant tests.

**Do not independently edit:** model files, StorageService, feature pages, shared UI widgets. Coordinate currency cache API and exception shape with P1.

## Task T2.1 — Pure allowance-cycle calculation

- **Priority/estimate:** P0 · 5h · Day 1–2.
- **Files:** modify `lib/core/utils/date_cycle_utils.dart`, `lib/logic/daily_limit.dart`.
- **Inputs:** agreed `Expense` fields, `AppSettings.monthlyBudget`, `allowanceDay`, and an injectable `today` parameter for deterministic tests.
- **Required outputs/formulas:**
  - `cycleSpent`: expenses from current allowance-cycle start through today.
  - `spentToday`: sum of today's expenses.
  - `daysLeft`: days from today until next allowance day, minimum 1, today included according to the chosen boundary convention.
  - `remainingAtDawn = budget - (cycleSpent - spentToday)`.
  - `dailyLimit = remainingAtDawn / daysLeft` with negative remaining handled as 0 for display/available calculation.
  - `availableNow = max(0, dailyLimit - spentToday)`.
- **Dependencies:** model fields and allowance-day rules locked in T1.1/T1.2.
- **Tests:** normal day, allowance day, day before reset, month rollover, days 1 and 28, leap year, no expenses, over-budget, today's expenses excluded from prior-cycle spend, deterministic date injection.
- **Acceptance:** pure Dart; no Flutter/Riverpod imports; matches the specification's daily-limit formula and documented boundary policy.

## Task T2.2 — Derived daily providers

- **Priority/estimate:** P0 · 3h · Day 2.
- **Files:** modify `lib/providers/daily_limit_providers.dart`.
- **Implement:** `todayExpensesProvider`, `spentTodayProvider`, `cycleSpentProvider`, `daysLeftProvider`, `dailyLimitProvider` (or exact agreed names), using P1 expense/settings providers and T2.1 functions.
- **Dependencies:** T1.5, T1.6, T2.1.
- **Tests:** provider recomputes after expense add/delete and budget/allowance-day change; no stale derived state.
- **Acceptance:** pages only watch derived results; no finance calculations duplicated inside widgets.

## Task T2.3 — Quick Add parser

- **Priority/estimate:** P1 · 3h · Day 1–2.
- **Files:** modify `lib/logic/quick_add_parser.dart`.
- **Implement:** normalize Arabic-Indic and Persian digits to ASCII; find first valid amount using an explicit numeric rule; remove that number from input to form title; map keywords to categories (`koshary`, `lunch`, `sandwich` → Food; `metro`, `microbus` → Transport; `recharge`, `internet` → Credit & Internet); fallback to Other and return an explicit needs-review flag. Defaults: Cash, today, Need if the parse result is converted into an Expense by the caller.
- **Dependencies:** T1.1 enum/model contract.
- **Tests:** `Koshary 45`, Arabic `٤٥ كشرى`, number first, multiple numbers, decimal amount, no number, zero/negative rejection, unknown keyword, mixed digits.
- **Acceptance:** pure Dart function; no state mutation or UI/router dependency; predictable typed result.

## Task T2.4 — History filters and pagination logic

- **Priority/estimate:** P1 · 4h · Day 2.
- **Files:** modify `lib/providers/history_filter_provider.dart`, `lib/providers/history_providers.dart`.
- **Implement:** selected calendar month, optional category, search text, page index; derive filtered expenses and visible first 30/page; expose `hasMore` and a load-more action. Reset page to 1 when search/category/month changes. Search title and note. Sort newest first before grouping.
- **Dependencies:** T1.5 and filter contract lock.
- **Tests:** search case handling, note search, month/category intersection, page boundary, duplicate prevention, filter change resets page, no-results behavior.
- **Acceptance:** 30 rows initially; next page appends without duplicates; pagination works with active search and category filters.

## Task T2.5 — CurrencyService

- **Priority/estimate:** P1 · 4h · Day 2–3.
- **Files:** modify `lib/services/currency_service.dart`; coordinate `lib/core/errors/app_exception.dart` with P1; consume P1's `CurrencyRate` model (do not edit it without approval).
- **Implement:** Dio request to the specification's `open.er-api.com` endpoint; explicit JSON field mapping to USD→EGP; sensible connection/receive timeout; map non-200, timeout, malformed JSON, and transport failures to typed `AppException`.
- **Dependencies:** T1.2 and endpoint-response contract verification.
- **Tests:** valid response, missing rate, malformed JSON, HTTP error, timeout, offline/Dio exception.
- **Acceptance:** a network failure is a typed error, not an unhandled crash; core app features do not depend on this service.

## Task T2.6 — Currency provider and cache fallback

- **Priority/estimate:** P1 · 2h · Day 3.
- **Files:** modify `lib/providers/currency_provider.dart`; coordinate cache read/write methods with P1 StorageService.
- **Implement:** wrap CurrencyService with Riverpod async state; expose loading/data/error and retry; display cached last valid rate when offline according to the agreed cache policy.
- **Dependencies:** T1.3 cache interface, T2.5.
- **Tests:** first fetch, refresh, offline with cache, offline without cache, retry.
- **Acceptance:** UI can show live/cached/unavailable distinctly; currency failure never blocks app startup.

## Task T2.7 — Statistics derived providers

- **Priority/estimate:** P1 · 3h · Day 2–3.
- **Files:** modify `lib/providers/statistics_providers.dart`.
- **Implement:** selected calendar-month total, totals by category, percentages, top category and one short insight value. History/Statistics use calendar months; allowance cycle is not reused here.
- **Dependencies:** T1.5 and selected-month contract from P5/P6.
- **Tests:** empty month, one category, multiple categories, percentages sum to 100 where total > 0, deterministic dominant-category insight.
- **Acceptance:** no calculations embedded in Statistics page; empty total returns safe empty values rather than divide-by-zero.

## Task T2.8 — Logic and provider test coverage

- **Priority/estimate:** P0 · 4h · Day 3–4.
- **Files:** `test/logic/daily_limit_test.dart`, `test/logic/quick_add_parser_test.dart`, plus relevant provider test files (coordinate file ownership with P1/P6).
- **Acceptance:** test files contain valid `main()` and actual tests; all required edge cases pass; `flutter test` no longer fails merely because empty test files cannot load.

## Handoffs

Publish function signatures and provider return shapes as soon as T2.1/T2.2/T2.3/T2.4 are stable. P4 needs daily provider and parser contracts; P5 needs filter/pagination contracts; P6 needs statistics and currency contracts.

## Definition of Done

Pure logic tests pass; all providers rebuild from source state; no widget duplicates calculation logic; currency is optional/offline-tolerant; `flutter analyze` is clean.
