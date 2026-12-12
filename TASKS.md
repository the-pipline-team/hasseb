# Hasseb — Authoritative Task Register

This is the official implementation plan for the six-person, five-day Hasseb project. Detailed implementation belongs in this file; feature owners must not create duplicate task documents.

## 1. Project rules

- Exactly six developers: P1, P2, P3, P4, P5, P6.
- The MVP deadline is five days.
- MVP-first; defer stretch work until the core app is stable.
- Scope freeze after the end of Day 2.
- Core functionality is offline-first.
- One implementation owner owns each shared file or public API.
- No direct pushes to `main`; changes reach `main` only through reviewed pull requests.
- Mock UI data is temporary and must be removed before integration.
- No login, cloud sync, bank/SMS integration, receipt scanning, recurring expenses, or Firebase.
- No dependency or lockfile change without explicit team approval.

## 2. Team ownership

| Owner | Responsibility | Owned files |
|---|---|---|
| P1 — Core and Data | Models, enums, SharedPreferences, startup, expense/settings state | `lib/models/**`, `lib/enums/category.dart`, `lib/enums/wallet.dart`, `lib/core/constants/app_constants.dart`, `lib/core/errors/app_exception.dart`, `lib/services/storage_service.dart`, P1 providers |
| P2 — Logic and Networking | Pure finance logic, derived providers, parser, filters, pagination, currency API/cache | `lib/logic/**`, `lib/core/utils/date_cycle_utils.dart`, P2 providers, `lib/services/currency_service.dart` |
| P3 — Design and Navigation | Theme, reusable widgets, app root, router, ShellRoute | `lib/theme/**`, `lib/widgets/**`, `lib/app.dart`, `lib/main.dart`, `lib/router.dart` |
| P4 — Home and Onboarding | Onboarding, Home, daily card, countdown, Quick Add | `lib/pages/onboarding/onboarding_page.dart`, `lib/pages/home/home_page.dart`, `lib/widgets/daily_limit_card.dart`, `lib/widgets/allowance_countdown.dart`, `lib/widgets/quick_add_field.dart` |
| P5 — Expenses and History | Validation, Add/Edit, Expense Details, History, month selector, delete/Undo | `lib/core/validators/expense_validator.dart`, `lib/pages/expenses/add_edit_expense_page.dart`, `lib/pages/expenses/expense_details_page.dart`, `lib/pages/history/history_page.dart`, `lib/widgets/month_selector.dart` |
| P6 — Statistics, Settings and QA | Formatting, Statistics, Settings, currency display, tests and release QA | `lib/core/formatters/egp_formatter.dart`, `lib/pages/statistics/statistics_page.dart`, `lib/pages/settings/settings_page.dart`, tests and integration tests |

P3 owns shared `lib/widgets/expense_row.dart`; P5 defines callbacks and uses it. P1 owns `CurrencyRate`, Expense JSON contracts, and the complete shared `AppException` contract; P2 consumes those types and proposes changes only through P1.

### Day 1 provider contract lock

The following names are fixed for planning, but exact Riverpod 3 types and public return shapes remain team approvals on Day 1. A final decision must record the provider type, state/return shape, public methods, loading/error behavior, and dependencies.

| Provider | Owner | Planned role | Planned state/result | Public API/status requiring approval |
|---|---|---|---|---|
| `storageProvider` | P1 | Exposes the initialized storage service | Service instance | Day 1: exact `Provider` or `FutureProvider` initialization shape |
| `initialLoadProvider` | P1 | Loads settings and persisted expense months | Loading/data/error startup result | Approve `FutureProvider<void>` versus async notifier and retry behavior |
| `expensesProvider` | P1 | Source list and expense mutations | Expense list plus mutation result/error | Approve Notifier/AsyncNotifier shape and `add`, `update`, `delete`, `undo`, `load` method signatures |
| `settingsProvider` | P1 | Monthly budget, allowance day and onboarding state | Typed `AppSettings` state | Approve Notifier/AsyncNotifier shape and persisted update methods |
| `themeProvider` | P1 | Exposes the persisted theme value | `ThemeMode` | Must derive from `AppSettings.themeMode`; no independent persisted theme setting |
| `cycleSpentProvider` | P2 | Sum of cycle expenses | `double` in EGP | Approve exact derived provider type; depends on `expensesProvider` and `settingsProvider` |
| `daysLeftProvider` | P2 | Days until next allowance | `int` | Approve boundary convention and dependencies |
| `dailyLimitProvider` | P2 | Daily target and available-now result | Typed daily-limit result | Approve result fields; depends on cycle, today, and settings providers |
| `todayExpensesProvider` | P2 | Today's expense list | `List<Expense>` | Approve derived provider type and ordering |
| `historyFilterProvider` | P2 | Month/search/category/page state | Typed filter state | Approve Notifier/AsyncNotifier shape and reset methods |
| `filteredExpensesProvider` | P2 | Search/filter/pagination result | Filtered page plus `hasMore` | Approve result shape and load-more method dependencies |
| `categoryTotalsProvider` | P2 | Calendar-month category totals | Totals, percentages and top category | Approve exact result shape and selected-month dependency |
| `currencyProvider` | P2 | Live/cached currency quote state | Loading/data/error with quote timestamp | Approve AsyncNotifier/FutureProvider shape, retry, cache fallback and P1 cache API |

The implementation may use Riverpod 3 types only after the table is approved. `themeProvider` is a view of `AppSettings.themeMode`; P1 owns both settings and theme exposure, while P3 owns only `ThemeData` assembly from theme tokens.

### Need/Want Day 1 decision

`isNeed` currently exists as a possible Expense field. It is not silently mandatory:

- **Option A:** Include `isNeed` and its form selector in MVP.
- **Option B:** Defer Need/Want and its UI to stretch scope.

The team must mark one option in the Day 1 meeting before P1 and P5 implement the contract. Until approved, no task may invent a separate `ExpenseType` enum or a second Need/Want concept.

## 3. Individual task breakdown

### P1 — Core and Data

| ID | Description | Exact files | Deliverable | Dependencies | Priority | Estimate | Status |
|---|---|---|---|---|---|---:|---|
| P1-T1 | Lock enum and model contracts | `lib/enums/category.dart`, `wallet.dart`, `models/*.dart` | Category/Wallet enums; Expense, AppSettings, CurrencyRate JSON contracts | Day 1 lock meeting | P0 | 5h | [ ] |
| P1-T2 | Implement SharedPreferences storage | `storage_service.dart`, `app_constants.dart`, `core/errors/app_exception.dart` | Settings and monthly expense persistence; P1-owned currency cache API and shared exception contract | P1-T1 | P0 | 5h | [ ] |
| P1-T3 | Implement startup and storage providers | `storage_provider.dart`, `initial_load_provider.dart` | Initialized service plus loading/error/data startup state | P1-T2 | P0 | 3h | [ ] |
| P1-T4 | Implement expense mutations | `expenses_provider.dart` | Add/update/delete/Undo, cross-month moves, affected-month writes | P1-T1–P1-T3 | P0 | 5h | [ ] |
| P1-T5 | Implement settings/theme state | `settings_provider.dart`, `theme_provider.dart` | Persisted budget, allowance day, onboarded and the single `AppSettings.themeMode` value | P1-T1–P1-T3 | P0 | 4h | [ ] |

`Expense` must contain `id`, `title`, `amount`, `currencyCode`, `exchangeRate`, `amountInEgp`, `exchangeRateTimestamp`, `category`, `wallet`, `date`, and nullable `note`. Include `isNeed` only if the team selects Option A above. `amountInEgp` is the only financial value used for calculations. EGP expenses use `exchangeRate = 1`.

Storage uses `settings` and `expenses_YYYY_MM`. Cross-month edits move the ID from the old month to the new month without duplicates. Normal mutations rewrite only affected month keys. Malformed data must be recoverable and must not silently erase unrelated valid months.

**P1 tests:** model JSON round-trip, nullable note, malformed/unknown enum handling, missing/corrupt storage, monthly key writes, cross-month moves, provider add/update/delete/Undo and startup retry.

**P1 acceptance:** public contracts are published before UI integration; P1 is the only implementation owner of `app_exception.dart`; old expenses never recalculate; pages never write SharedPreferences directly.

### P2 — Logic and Networking

| ID | Description | Exact files | Deliverable | Dependencies | Priority | Estimate | Status |
|---|---|---|---|---|---|---:|---|
| P2-T1 | Implement allowance-cycle math | `core/utils/date_cycle_utils.dart`, `logic/daily_limit.dart` | Pure, injectable-date cycle calculations | P1-T1 | P0 | 5h | [ ] |
| P2-T2 | Implement Quick Add parser | `logic/quick_add_parser.dart` | Arabic/Persian digit normalization, amount/title/category result | P1-T1 | P1 | 3h | [ ] |
| P2-T3 | Implement derived daily/history/statistics providers | P2 providers under `lib/providers/` | Daily limit, 30-item pagination, calendar-month totals | P1-T3/T4, P2-T1 | P0 | 7h | [ ] |
| P2-T4 | Implement currency retrieval and cache | `services/currency_service.dart`, `providers/currency_provider.dart` | Verified Dio API mapping, typed errors, timestamped cache | P1-T1/T2, P2-T3 | P1 | 6h | [ ] |
| P2-T5 | Test all logic/providers | `test/logic/*`, relevant provider tests | Edge and provider regression coverage | P2-T1–P2-T4 | P0 | 4h | [ ] |

P1 owns the currency-cache persistence API. P2 calls that API through P1's agreed methods and never edits storage implementation or invents a cache entry. Currency output is `{ rate, timestamp }`; timestamps come from the real API/cache, never from a generated estimate. P2 must verify the selected real API supports every currency P5 offers. Offline conversion may use only a valid cached rate and must display its timestamp.

Daily formula: cycle spent, spent today, remaining at dawn, days left, daily limit, and available now. History and Statistics use calendar months; Home uses the allowance cycle. Statistics and budget calculations use `amountInEgp`.

**P2 tests:** allowance reset/rollover/days 1–28/leap year/over-budget; parser cases; filter reset/pagination/deduplication; Dio success/error/malformed/timeout/offline; statistics zero totals.

**P2 acceptance:** pure logic has no Flutter/Riverpod imports; no page repeats finance logic; P2 never edits P1's shared exception or storage implementation; currency failure never blocks startup or core features.

### P3 — Design System and Navigation

| ID | Description | Exact files | Deliverable | Dependencies | Priority | Estimate | Status |
|---|---|---|---|---|---|---:|---|
| P3-T1 | Create semantic theme and ThemeData | `lib/theme/**` | Light/dark semantic tokens and no hardcoded page colors | lock meeting | P0 | 4h | [ ] |
| P3-T2 | Create shared components | `lib/widgets/*.dart` | Card, button, chip, nav, row, loading/empty/error APIs | P3-T1 | P0 | 9h | [ ] |
| P3-T3 | Create routes and ShellRoute | `lib/router.dart`, `lib/widgets/floating_nav_bar.dart` | Main tabs, Add/Edit, Details, onboarding routes | P3-T1/T2 | P0 | 3h | [ ] |
| P3-T4 | Wire app root and onboarding guard | `lib/app.dart`, `lib/main.dart` | ProviderScope, theme, startup loading and redirect guard | P1-T3/T5, P3-T3 | P0 | 4h | [ ] |
| P3-T5 | Test shared UI/navigation | `test/widgets/*`, `test/widget_test.dart` | Theme/nav/router widget coverage | P3-T1–P3-T4 | P1 | 2h | [ ] |

Routes: `/onboarding`, `/`, `/history`, `/stats`, `/settings`, `/expenses/add`, `/expenses/:id/edit`, `/expenses/:id`. The Details route passes the expense ID and displays immutable conversion data. Onboarding and Add/Edit/Details are outside the main shell.

**P3 acceptance:** shared widgets use semantic tokens and stable callbacks; active navigation follows the route; fresh startup waits for initial load and redirects only when appropriate; no provider implementation inside shared widgets.

### P4 — Home and Onboarding

| ID | Description | Exact files | Deliverable | Dependencies | Priority | Estimate | Status |
|---|---|---|---|---|---|---:|---|
| P4-T1 | Build onboarding | `lib/pages/onboarding/onboarding_page.dart` | Budget/allowance form with validation and save | P1-T5, P3-T1/T3 | P0 | 3h | [ ] |
| P4-T2 | Build Home components | `daily_limit_card.dart`, `allowance_countdown.dart`, `quick_add_field.dart` | Available-now card, countdown, Quick Add | P2-T1/T2/T3, P3-T1/T2 | P0 | 8h | [ ] |
| P4-T3 | Compose Home | `lib/pages/home/home_page.dart` | Today's expenses, Quick Add, navigation and states | P4-T1/T2 | P0 | 5h | [ ] |
| P4-T4 | Integrate and test | owned P4 files/tests | Real provider state; remove mocks | P1-T4/T5, P2-T1–T3 | P0 | 3h | [ ] |

Home separates available now, daily target, and today's spent. Quick Add calls P2's parser and P1's expense provider; unknown-category results open prefilled Add/Edit. All UI state is driven by `ref.watch`; actions use `ref.read`.

**P4 tests:** budget/day validation, add from Quick Add, live Home updates, empty/loading/error states.

### P5 — Expenses and History

| ID | Description | Exact files | Deliverable | Dependencies | Priority | Estimate | Status |
|---|---|---|---|---|---|---:|---|
| P5-T1 | Implement validation | `lib/core/validators/expense_validator.dart` | Structured title, amount, date, category and wallet errors | P1-T1 | P0 | 2h | [ ] |
| P5-T2 | Implement Add/Edit | `lib/pages/expenses/add_edit_expense_page.dart` | Currency choice, conversion preview, save snapshot, edit behavior | P1-T1/T4, P2-T4, P3-T3 | P0 | 6h | [ ] |
| P5-T3 | Implement Expense Details | `lib/pages/expenses/expense_details_page.dart` | Display original amount, code, EGP amount, applied rate, timestamp | P1-T1, P3-T1/T3 | P0 | 3h | [ ] |
| P5-T4 | Implement History controls/list | `history_page.dart`, `month_selector.dart` | Search, month/category filters, grouped 30-item pages | P2-T3, P3-T2/T3 | P1 | 7h | [ ] |
| P5-T5 | Implement delete/Undo | owned History and P3 ExpenseRow callback contract | 3-second Undo and stable ID row keys | P1-T4, P3-T2, P5-T4 | P1 | 3h | [ ] |
| P5-T6 | Integrate and test | owned P5 files/tests | Real add/edit/details/history flows | P1-T4, P2-T3/T4, P3-T3 | P0 | 4h | [ ] |

Add/Edit obtains a rate only when saving; EGP uses exchange rate `1`. Editing title or note preserves the existing conversion snapshot. Changing original currency or amount requires P5 to request an explicit new conversion snapshot. Offline conversion uses only a timestamped cached rate. P5 sends the complete immutable snapshot through P1's expense provider. Purchase date and `exchangeRateTimestamp` are separate concepts.

A foreign-currency expense cannot be finalized while a valid conversion rate is unavailable. Ordinary EGP entry remains available offline and never calls the currency service.

History passes the selected expense ID to `/expenses/:id` through go_router. Tapping a row opens Details. The details screen never recalculates historical EGP values.

**P5 tests:** validation, currency snapshot save/edit, missing ID, cross-month move, search/filter/pagination, delete/Undo, details route.

### P6 — Statistics, Settings and QA

| ID | Description | Exact files | Deliverable | Dependencies | Priority | Estimate | Status |
|---|---|---|---|---|---|---:|---|
| P6-T1 | Implement EGP formatter | `lib/core/formatters/egp_formatter.dart` | Standardized positive/negative/decimal formatting | lock meeting | P1 | 2h | [ ] |
| P6-T2 | Build Statistics | `lib/pages/statistics/statistics_page.dart` | Calendar month totals, category shares, top-category insight | P2-T3, P3-T1/T2 | P1 | 3h | [ ] |
| P6-T3 | Build Settings | `lib/pages/settings/settings_page.dart` | Budget, allowance, theme and currency status UI | P1-T5, P2-T4, P3-T1/T2 | P1 | 5h | [ ] |
| P6-T4 | Repair test suite and integration | `test/**`, `integration_test/app_flow_test.dart` | Executable unit/widget/integration tests | all implementation tasks | P0 | 5h | [ ] |
| P6-T5 | Release QA and demo | QA/release notes | Analyzer, tests, integration, APK/build and 3-minute demo | P6-T4 | P0 | 4h | [ ] |

Statistics displays amounts derived from `amountInEgp`; if applicable, the UI also shows original currency values from the transaction. Settings currency UI distinctly shows live, cached, unavailable and error states, always with a timestamp for cached/live values.

**P6 acceptance:** all test files contain tests; no test placeholder stays empty; cold start, onboarding, offline core flow and APK/build or exact blocker are recorded.

## 4. Critical dependencies

| Dependency | Required by |
|---|---|
| P1-T1 model/enums | P1-T2–T5, P2-T1–T4, P5-T1–T3, P6 formatting |
| P1-T2 storage | P1-T3/T4, P2-T4 cache |
| P1-T3/T4 providers | P2-T3, P4-T4, P5-T6 |
| P1-T5 settings | P3-T4, P4-T1, P6-T3 |
| P2-T1 daily math | P2-T3, P4-T2/T3 |
| P2-T3 derived providers | P4-T3, P5-T4, P6-T2 |
| P2-T4 currency | P5-T2/T6, P6-T3 |
| P3-T1/T2 theme/widgets | P3-T3, P4, P5, P6 |
| P3-T3 router | P3-T4, P4-T1, P5-T2/T3/T4 |

```mermaid
flowchart TD
  LOCK[Day 1 lock meeting] --> MODELS[P1-T1 enums/models]
  MODELS --> STORAGE[P1-T2 storage]
  STORAGE --> START[P1-T3 startup]
  START --> EXP[P1-T4 expense provider]
  START --> SETTINGS[P1-T5 settings]
  MODELS --> MATH[P2-T1 daily math]
  MATH --> DAILY[P2-T3 daily providers]
  EXP --> DAILY
  SETTINGS --> DAILY
  EXP --> HISTORY[P2-T3 history providers]
  EXP --> STATS[P2-T3 statistics providers]
  MODELS --> CURRENCY[P2-T4 Dio provider/cache]
  STORAGE --> CURRENCY
  LOCK --> THEME[P3-T1 theme]
  THEME --> WIDGETS[P3-T2 shared widgets]
  WIDGETS --> ROUTER[P3-T3 router]
  START --> GUARD[P3-T4 app/guard]
  ROUTER --> GUARD
  DAILY --> HOME[P4 Home]
  EXP --> FORM[P5 add/edit/details]
  CURRENCY --> FORM
  HISTORY --> HLIST[P5 History]
  STATS --> STAT[P6 Statistics]
  SETTINGS --> SET[P6 Settings]
  CURRENCY --> SET
  HOME --> QA[P6 QA/release]
  FORM --> QA
  HLIST --> QA
  STAT --> QA
  SET --> QA
```

## 5. Five-day execution pipeline

### Day 1 — Lock and scaffold
- Hold the lock meeting; confirm all model fields, routes, exact provider contracts, theme APIs, file owners, supported currencies, and whether `isNeed` is MVP or stretch.
- P1: enums/models and storage start.
- P2: allowance math and parser plus test skeletons.
- P3: theme tokens, shared widgets and route skeleton.
- P4: onboarding/Home mock UI.
- P5: validation, Add/Edit/Details/History mock UI.
- P6: formatter and Statistics/Settings mock UI.
- Exit gate: no developer implements against unapproved contracts.

### Day 2 — Providers and integration
- P1 completes storage, startup, expense and settings providers.
- P2 completes derived providers, filter/pagination and currency.
- P3 completes ShellRoute, shared states and onboarding guard.
- P4/P5/P6 replace mocks and connect real state.
- Scope freezes at end of Day 2.

### Day 3 — Complete flows
- Complete Home, Quick Add, Add/Edit, Details, History, delete/Undo and Statistics.
- Verify add → Home update → History/Details → Statistics.
- Complete cached/live currency states without blocking core work.

### Day 4 — Edge cases and integration
- Test allowance boundaries, corrupt storage, cross-month edits, validation, pagination, currency errors and offline mode.
- Add responsive layouts and loading/empty/error states.
- Run integration tests and correct P0/P1 defects.

### Day 5 — Release and presentation
- Run `flutter analyze`, `flutter test`, integration tests and a release build.
- Verify cold start and offline expense flow.
- Rehearse the 3-minute demo twice.
- Record every blocker with exact command/result.

## 6. Beginner GitHub issue guide

- **Issue:** a trackable task or bug in GitHub.
- **Branch:** an isolated workspace for feature code.
- **Pull Request:** a reviewable proposal to merge a branch into `main`.
- **TODO:** a reminder inside an implementation file, not a task tracker.

Create one issue for a task, select the P1–P6 owner label, assign a priority/type label, and paste acceptance criteria and exact files. Use `Closes #123` in a PR description only when the PR fully resolves that issue.

Example:

```text
Title: P5-T2 Add/Edit currency snapshot
Labels: person:P5-expenses-history, type:feature, priority:high
Acceptance: currency selection, snapshot fields, validation, P1 provider save
```

Link an issue to work by naming the task/issue in the PR. Link a branch by opening a PR from that branch.

## 7. Git workflow

Use these branches:

- `feature/p1-core-data`
- `feature/p2-logic-networking`
- `feature/p3-design-navigation`
- `feature/p4-home-onboarding`
- `feature/p5-expenses-history`
- `feature/p6-statistics-settings-qa`

For a new developer:

```bash
git switch main
git pull --ff-only
git switch -c feature/p5-expenses-history
# Edit only P5-owned files
dart format <owned-files>
flutter analyze
flutter test
git add <owned-files>
git commit -m "feat: implement P5 expense snapshot"
git push -u origin feature/p5-expenses-history
```

Open a PR to `main`. Request at least one other teammate. A consuming developer is preferred for public API changes. Resolve comments, rerun checks, then merge only after approval. Never force-push shared work or directly push `main`.

## 8. Global Definition of Done

- [ ] Compiles on `main`.
- [ ] `flutter analyze` has no errors.
- [ ] Controllers are disposed; `const` and `super.key` are used where appropriate.
- [ ] `ref.watch` is used in build/display code; `ref.read` is used for actions.
- [ ] No hardcoded interface colors.
- [ ] Loading, empty, error and retry behavior is present where needed.
- [ ] Images/assets are registered where used.
- [ ] Business logic is separated from widgets and unit tested.
- [ ] One owner implements each shared file/provider/widget.
- [ ] All expenses keep original amount/code/rate/EGP/timestamp snapshot fields.
- [ ] Calculations use `amountInEgp`; EGP uses rate `1`.
- [ ] Relevant tests pass.
- [ ] At least one teammate reviewed and approved the PR.
- [ ] Task status and PR are recorded.
- [ ] No unexpected package or lockfile changes.

Task-specific P0/P1 blockers must be reported clearly. P0 blocks release.

## 9. Professor mandatory requirements

- At least 3–4 application screens.
- `go_router` navigation.
- Redirect route guard.
- Data passing between screens.
- Responsive layouts.
- `Row`, `Column`, `Stack`, `ListView.builder`, and `GridView` where appropriate.
- `Form`, `TextFormField`, and `GlobalKey<FormState>`.
- Validation with visible, useful errors.
- Dio and a real API.
- API JSON mapped into a model using `fromJson`.
- API service separated from UI.
- Loading, error, empty and retry states.
- SharedPreferences persistence that survives app restart.
- Light/dark `ThemeData`.
- `Image.asset` with asset registration in `pubspec.yaml`.
- Organized reusable code and consistent naming.
- `const`, `super.key`, controller `dispose`, and formatting conventions.
- Public GitHub repository.
- README, screenshots and release APK.
- Riverpod is strongly recommended but not mandatory for course credit.

## Six-member handoff

Use these first milestones with the existing task IDs. Aim to demonstrate one offline EGP expense surviving restart by the end of Day 2. Keep the live API and cached-rate checks on the five-day submission plan.

| Member | First deliverable | Handoff or acceptance check |
|---|---|---|
| P1 · Core data (P1-T1–T5) | Publish the Expense and AppSettings contracts, then persist onboarding and a single EGP expense. | P3 can distinguish loading, first launch and returning user. P4 and P5 can save through the same provider. Reloading returns the original expense ID once. |
| P2 · Calculations and currency (P2-T1–T5) | Publish a fixed-date budget example for P4 and month totals for P6. Verify the real API response and rate direction for P5 on Day 1. | Tests cover the allowance boundary and the example below. Give P5 the supported codes and an example timestamped quote. |
| P3 · Navigation and shared UI (P3-T1–T5) | Connect startup, onboarding, Home and Add/Edit routes. Supply the expense-row callback to P5 and register the required project image. | First launch opens onboarding, returning users reach Home and selecting a row opens Details for its ID. Show the asset on a screen. |
| P4 · Onboarding and Home (P4-T1–T4) | Validate and save a budget and allowance day. Show the daily target, spending today and available amount from P2. | Onboarding rejects day 29. Saving an expense updates Home immediately. Quick Add with an unknown category opens the prefilled form. |
| P5 · Expenses and History (P5-T1–T6) | Deliver manual EGP entry and History first. Then add edit, Details, Undo and the verified conversion flow. | An offline expense is visible in History. Moving it to another month leaves one copy. A title-only edit preserves the rate and timestamp. |
| P6 · Statistics, Settings and QA (P6-T1–T5) | Prepare the offline walkthrough while providers are being built. Connect monthly totals and persisted settings, then run the walkthrough against the integrated app. | Record observed totals, restart behavior and release-device results. Each feature owner supplies their own regression tests for P6 to run with the suite. |

### Shared offline acceptance scenario

Use a fixed local date of 1 March 2028 in tests, a monthly budget of EGP 3,100 and allowance day 1. Start with empty storage and keep the device offline.

| Action | Expected result | Members |
|---|---|---|
| Complete onboarding and open Home. | Daily target and available amount both show EGP 100 across the 31-day cycle. | P1, P2, P3, P4 |
| Add “Lunch” for EGP 35 under Food on 1 March. | Home shows EGP 35 spent and EGP 65 available. March History has one row and March Statistics shows Food at EGP 35. | P2, P4, P5, P6 |
| Close and reopen the app from its launcher. | Home opens directly. The saved budget and the single Lunch expense survive restart. | P1, P3, P6 |
| Edit Lunch's purchase date to 29 February 2028. | March History is empty, March spending is zero, and February contains the same ID once. Home returns to EGP 100 available. | P1, P2, P4, P5, P6 |
| Delete Lunch from February and tap Undo within three seconds. | February Food returns to EGP 35 and the restored row opens the same Details record. | P1, P3, P5, P6 |

For the separate currency check, P2 supplies a recorded response from the chosen API. P5 saves an expense with that quote, edits its title after the quote changes, and checks that the stored EGP amount, rate and timestamp all match the original. P6 repeats foreign entry offline with an empty cache and verifies that the form explains the missing rate and still permits a separate EGP entry.

Use the [task issue form](.github/ISSUE_TEMPLATE/task.yml) with the existing task ID. Copy the relevant scenario row into its acceptance criteria. Record the device, app revision, expected result and observed result in the [pull request template](.github/PULL_REQUEST_TEMPLATE.md).
