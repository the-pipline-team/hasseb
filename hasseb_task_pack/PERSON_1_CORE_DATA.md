# Person 1 — Core and Data

**Mission:** Deliver reliable model contracts, local persistence, and the core providers consumed by all other developers.

**Owned files:** `lib/models/**`, `lib/enums/category.dart`, `lib/enums/wallet.dart`, `lib/services/storage_service.dart`, `lib/providers/storage_provider.dart`, `lib/providers/expenses_provider.dart`, `lib/providers/settings_provider.dart`, `lib/providers/initial_load_provider.dart`, and related model/storage/provider tests.

**Do not independently edit:** P2 derived providers, P3 app/router/theme/shared widgets, or feature pages.

## Task T1.1 — Lock data contracts and implement enums

- **Priority/estimate:** P0 · 2h · Day 1.
- **Files:** modify `lib/enums/category.dart`, `lib/enums/wallet.dart`; review but do not independently redesign the agreed model schemas.
- **Implement:** `Category { food, transport, internet, study, outings, bills, health, other }`; `Wallet { cash, instapay, vodafoneCash, visa }`. Provide stable serialization/display labels if the team contract requires them.
- **Dependencies:** Day 1 lock meeting.
- **Publish:** exact enum values, labels, JSON mapping, and agreed model constructor signatures to the team before parallel work.
- **Acceptance:** enum round-trip tests pass; no extra category/wallet values; names match the specification.

## Task T1.2 — Implement models and JSON

- **Priority/estimate:** P0 · 3h · Day 1.
- **Files:** modify `lib/models/expense.dart`, `lib/models/app_settings.dart`, `lib/models/currency_rate.dart`.
- **Implement:**
  - `Expense`: `String id`, `String title`, `double amount`, `Category category`, `Wallet wallet`, `bool isNeed`, `DateTime date`, `String? note`; `toJson`, `fromJson`, and `copyWith` if agreed.
  - `AppSettings`: `double monthlyBudget`, `int allowanceDay`, `ThemeMode themeMode`, `bool onboarded`; JSON or agreed storage mapping.
  - `CurrencyRate`: `String base`, `String target`, `double rate`, `DateTime lastUpdated`; JSON mapping.
- **Dependencies:** T1.1.
- **Tests:** round-trip for each model, nullable note, invalid/unknown enum value, missing/malformed fields, date parsing.
- **Acceptance:** typed models; safe and documented malformed-data behavior; no provider/UI dependencies inside models.
- **Publish:** constructors, field names, JSON schema, date policy, ID policy.

## Task T1.3 — Implement StorageService

- **Priority/estimate:** P0 · 5h · Day 1–2.
- **Files:** modify `lib/services/storage_service.dart`, `lib/core/constants/app_constants.dart`; coordinate `lib/core/errors/app_exception.dart` with P2.
- **Implement:** SharedPreferences wrapper; settings key `settings`; monthly keys `expenses_YYYY_MM`; load settings; load all month keys; save a single month; persist changed settings; currency-cache methods only after cache contract is agreed.
- **Important edge case:** if an expense date changes from one calendar month to another, remove it from the old month's list and write it into the new month's list. Do not duplicate it.
- **Dependencies:** T1.1–T1.2 and lock decisions on key discovery/index strategy and error policy.
- **Tests:** missing keys, valid settings, corrupt settings, corrupt month JSON, save affected month only, load all months, move expense between months, partial-write/error behavior.
- **Acceptance:** normal mutation rewrites only affected month key; cross-month edit updates old and new keys consistently; malformed storage does not crash without explanation.

## Task T1.4 — Storage provider and startup loading

- **Priority/estimate:** P0 · 3h · Day 2.
- **Files:** modify `lib/providers/storage_provider.dart`, `lib/providers/initial_load_provider.dart`.
- **Implement:** expose initialized SharedPreferences/StorageService through Riverpod; gate app startup on loading settings and expenses; expose a clear loading/error/data state. Lock whether this is `FutureProvider<void>`, an async notifier, or another Riverpod 3 pattern.
- **Dependencies:** T1.3 and the Riverpod 3 provider contract.
- **Tests:** provider container startup, missing preferences/default settings, corrupt-data behavior, retry/reload if supported.
- **Acceptance:** router does not evaluate `onboarded` against uninitialized defaults; loading and error states are exposed consistently.

## Task T1.5 — Expenses notifier

- **Priority/estimate:** P0 · 5h · Day 2.
- **Files:** modify `lib/providers/expenses_provider.dart`.
- **Implement:** state as a typed expense list; methods `add`, `update`, `delete`, `undo`, `loadFromStorage` or exact agreed names. Persist only changed month keys. For cross-month edits, remove old-month record and add new-month record.
- **Dependencies:** T1.2–T1.4.
- **Tests:** add, update same month, update across month, delete, undo restores same record and order, persistence failure policy, duplicate ID protection.
- **Acceptance:** provider's public method signatures are stable; state and persisted data remain consistent; no page writes to storage directly.
- **Publish:** signatures and whether mutations are sync/async; P4/P5 need these before Day 2 wiring.

## Task T1.6 — Settings provider

- **Priority/estimate:** P0 · 4h · Day 2.
- **Files:** modify `lib/providers/settings_provider.dart`; coordinate `lib/providers/theme_provider.dart` with P3 (P3 owns the theme provider file unless team assigns it differently).
- **Implement:** budget, allowance day 1–28, `onboarded`, theme persistence according to lock decision. Changing budget/day must rebuild derived providers immediately.
- **Dependencies:** T1.2–T1.4; lock decision on whether theme lives in AppSettings or separate persisted provider.
- **Tests:** defaults, invalid allowance day, budget update, onboarding completion, persisted/reloaded values, theme selection if included.
- **Acceptance:** onboarding/settings call public notifier methods; settings changes trigger fresh derived values without manual refresh.

## Handoffs

- **After T1.1–T1.2:** publish model/enums contract to all developers.
- **After T1.3:** publish storage API and key rules to P2.
- **After T1.4–T1.6:** publish provider interfaces to P2/P3/P4/P5/P6.
- **Day 2 end:** open one PR for core/data integration, request review from P2 or P3.

## Definition of Done

See `DEFINITION_OF_DONE.md`. Additionally: JSON round trips, malformed-data tests, monthly storage tests, cross-month edit tests, provider mutations, and startup loading tests pass. `flutter analyze` is clean.
