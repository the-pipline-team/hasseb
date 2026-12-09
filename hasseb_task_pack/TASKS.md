# Hasseb — Master Task Register

**Project:** Hasseb | حاسب  
**Team:** 6 people  
**Timebox:** 5 days  
**Product rule:** Offline-first for core functionality; the currency rate is optional network functionality.  
**Primary UX question:** “How much can I spend TODAY?”

## 1. Repository baseline and planning assumptions

The Copilot audit describes a scaffold rather than a functioning application: 56 empty Dart files, a generated counter app in `lib/main.dart`, a generated counter widget test, and empty test placeholders. It reports `flutter analyze` clean, but the full test suite cannot load until each empty test file contains real test declarations. The audit did not find a Git repository at the inspected path; verify the team's actual checkout before starting branches.

The following are requirements from the Hasseb specification:

- Expense fields: `id`, `title`, `amount`, `category`, `wallet`, `isNeed`, `date`, nullable `note`.
- `AppSettings`: `monthlyBudget`, `allowanceDay` (1–28), `themeMode`, `onboarded`.
- `CurrencyRate`: `base`, `target`, `rate`, `lastUpdated`.
- Monthly expense keys: `expenses_YYYY_MM`; settings key: `settings`.
- The allowance cycle drives Home's daily spending calculation. History and Statistics use calendar months.
- History loads 30 items per page.
- Core functionality must work offline. Only the USD→EGP rate uses Dio.
- Main routes: `/onboarding`, `/`, `/history`, `/stats`, `/settings`, `/expenses/add`, `/expenses/:id/edit`.

Where the audit identified ambiguity, the recommended starting decision is recorded in `TEAM_DECISIONS.md`. The team must confirm those decisions in the lock meeting before coding.

## 2. Team ownership matrix

| Person | Role | Primary ownership | Must not independently edit |
|---|---|---|---|
| P1 | Core & Data | models, enums, storage, expense/settings/startup providers | P2 derived providers; P3 app/router; pages |
| P2 | Logic, Networking & Pagination | pure logic, derived providers, filters, pagination, currency service/provider, statistics provider | models/storage; screens/shared widgets |
| P3 | Design System & Navigation | theme tokens, shared widgets, app root, router, shell/nav, generic states | business providers; feature pages |
| P4 | Home & Onboarding | onboarding page, Home page, Home-specific components | model/provider implementations; shared design-system components |
| P5 | Add/Edit & History | validator, expense form, History page, History UI wiring, delete/Undo flow | model/storage/provider implementation; shared ExpenseRow base API |
| P6 | Stats, Settings & QA | formatter, Statistics page, Settings page, QA/integration checks, demo | statistics provider implementation; settings provider implementation |

**Shared-file rule:** A file has one implementation owner. Other developers consume its public API. A change to another person's file goes through that owner or an explicitly approved PR; no simultaneous edits.

## 3. Task status legend

Use one of:

- `TODO` — not started.
- `IN_PROGRESS` — actively being implemented.
- `BLOCKED` — waiting on a named dependency or decision.
- `IN_REVIEW` — PR opened and awaiting review.
- `DONE` — acceptance criteria and Definition of Done satisfied in the integration branch.

The tasks below start as `TODO`. The audit found that most implementation files are empty; do not mark a task complete merely because its placeholder file exists.

## 4. Master task list

### Person 1 — Core and Data

| ID | Task | Main files | Depends on | Priority | Estimate | Status |
|---|---|---|---|---|---:|---|
| T1.1 | Lock data contracts; implement Category/Wallet enums | `lib/enums/category.dart`, `lib/enums/wallet.dart`; decision record | Day 1 lock | P0 | 2h | TODO |
| T1.2 | Implement Expense, AppSettings, CurrencyRate models and JSON | `lib/models/*.dart` | T1.1 | P0 | 3h | TODO |
| T1.3 | Implement SharedPreferences StorageService | `lib/services/storage_service.dart`, `lib/core/constants/app_constants.dart`, `lib/core/errors/app_exception.dart` (storage errors only) | T1.1–T1.2 | P0 | 5h | TODO |
| T1.4 | Storage provider and startup loading | `lib/providers/storage_provider.dart`, `lib/providers/initial_load_provider.dart` | T1.3 | P0 | 3h | TODO |
| T1.5 | Expenses notifier: add/update/delete/undo and month moves | `lib/providers/expenses_provider.dart` | T1.2–T1.4 | P0 | 5h | TODO |
| T1.6 | Settings state and persisted settings/theme values | `lib/providers/settings_provider.dart`, coordinate `theme_provider.dart` with P3 | T1.2–T1.4 | P0 | 4h | TODO |

**Person 1 total estimate: 22h.** Parallelize T1.1/T1.2 with P2 pure-logic scaffolding and P3 tokens after interfaces are agreed.

### Person 2 — Logic, Networking and Pagination

| ID | Task | Main files | Depends on | Priority | Estimate | Status |
|---|---|---|---|---|---:|---|
| T2.1 | Date-cycle utilities and pure daily-limit calculations | `lib/core/utils/date_cycle_utils.dart`, `lib/logic/daily_limit.dart` | T1.1 contract lock | P0 | 5h | TODO |
| T2.2 | Daily-limit and today's-expenses derived providers | `lib/providers/daily_limit_providers.dart` | T1.5, T1.6, T2.1 | P0 | 3h | TODO |
| T2.3 | Pure Quick Add parser | `lib/logic/quick_add_parser.dart` | T1.1 | P1 | 3h | TODO |
| T2.4 | History filters and 30-item pagination | `lib/providers/history_filter_provider.dart`, `lib/providers/history_providers.dart` | T1.5 | P1 | 4h | TODO |
| T2.5 | CurrencyService with Dio, JSON mapping and custom errors | `lib/services/currency_service.dart`, `lib/core/errors/app_exception.dart`, `lib/models/currency_rate.dart` (coordinate model ownership with P1) | T1.2 | P1 | 4h | TODO |
| T2.6 | Currency provider and cache/fallback integration | `lib/providers/currency_provider.dart`, coordinate storage cache API with P1 | T1.3, T2.5 | P1 | 2h | TODO |
| T2.7 | Calendar-month statistics derived providers | `lib/providers/statistics_providers.dart` | T1.5 | P1 | 3h | TODO |
| T2.8 | Logic/provider tests | `test/logic/*`, relevant provider tests | T2.1–T2.7 | P0 | 4h | TODO |

**Person 2 total estimate: 28h.** The currency cache storage contract and error types must be agreed with P1 before T2.6.

### Person 3 — Design System and Navigation

| ID | Task | Main files | Depends on | Priority | Estimate | Status |
|---|---|---|---|---|---:|---|
| T3.1 | Semantic theme tokens and Light/Dark ThemeData | `lib/theme/app_colors.dart`, `app_radius.dart`, `app_spacing.dart`, `app_typography.dart`, `app_theme.dart` | Day 1 design lock | P0 | 4h | TODO |
| T3.2 | Shared glass card, pill button and category chip | `lib/widgets/glass_card.dart`, `pill_button.dart`, `category_chip.dart` | T3.1 | P0 | 4h | TODO |
| T3.3 | Floating bottom navigation | `lib/widgets/floating_nav_bar.dart` | T3.1 | P0 | 2h | TODO |
| T3.4 | Shared ExpenseRow UI contract and base widget | `lib/widgets/expense_row.dart` | T1.2, T3.1 | P1 | 3h | TODO |
| T3.5 | Loading, empty and error widgets | `lib/widgets/loading_skeleton.dart`, `empty_state.dart`, `error_state.dart` | T3.1 | P1 | 3h | TODO |
| T3.6 | Router, ShellRoute and route definitions | `lib/router.dart` | T3.3, route contract lock | P0 | 3h | TODO |
| T3.7 | Onboarding redirect guard and app root wiring | `lib/app.dart`, `lib/main.dart`, coordinate `initialLoadProvider` with P1 | T1.4, T1.6, T3.6 | P0 | 4h | TODO |
| T3.8 | Theme/nav/router widget tests and integration support | relevant `test/widgets/*`, `test/widget_test.dart` (coordinate P6) | T3.1–T3.7 | P1 | 2h | TODO |

**Person 3 total estimate: 25h.** P3 owns shared component APIs. P4–P6 build screens against those APIs or temporary local mock wrappers only until the APIs are published.

### Person 4 — Home and Onboarding

| ID | Task | Main files | Depends on | Priority | Estimate | Status |
|---|---|---|---|---|---:|---|
| T4.1 | Onboarding UI using mock settings | `lib/pages/onboarding/onboarding_page.dart` | Day 1 agreed form contract; T3.1 tokens may arrive progressively | P0 | 3h | TODO |
| T4.2 | Home daily-limit hero card | `lib/widgets/daily_limit_card.dart` | T3.1 component/token API; T2.2 for real wiring | P0 | 3h | TODO |
| T4.3 | Allowance countdown component | `lib/widgets/allowance_countdown.dart` | T2.2 for real wiring | P1 | 2h | TODO |
| T4.4 | Quick Add field UI and submission flow | `lib/widgets/quick_add_field.dart` | P2 parser API T2.3, P1 expense API T1.5 | P1 | 3h | TODO |
| T4.5 | Home dashboard composition and states | `lib/pages/home/home_page.dart` | T2.2, T3.2–T3.5, T4.2–T4.4 | P0 | 5h | TODO |
| T4.6 | Onboarding/Home real-provider integration and tests | same owned pages/components; tests owned by P4 | T1.4–T1.6, T2.2–T2.3, T3.6–T3.7 | P0 | 3h | TODO |

**Person 4 total estimate: 19h.** Day 1 UI work must use isolated sample data; remove mock data during T4.6.

### Person 5 — Add/Edit and History

| ID | Task | Main files | Depends on | Priority | Estimate | Status |
|---|---|---|---|---|---:|---|
| T5.1 | Expense validation rules | `lib/core/validators/expense_validator.dart` | T1.1 contract lock | P0 | 2h | TODO |
| T5.2 | Add/Edit Expense form with mock data | `lib/pages/expenses/add_edit_expense_page.dart` | T1.1/T3.1 form contract; route API later | P0 | 4h | TODO |
| T5.3 | History search/filter/month controls | `lib/pages/history/history_page.dart`, `lib/widgets/month_selector.dart`; category chip owned by P3 | T2.4 contracts, T3.1/T3.2 | P1 | 3h | TODO |
| T5.4 | Grouped History list and pagination UI | `lib/pages/history/history_page.dart` | T2.4, T3.4/T3.5 | P1 | 4h | TODO |
| T5.5 | Swipe delete and 3-second Undo integration | History page + agreed `ExpenseRow` callback API; provider owned by P1 | T1.5, T3.4, T5.4 | P1 | 3h | TODO |
| T5.6 | Connect Add/Edit/History to real providers and tests | owned pages/validator and their tests | T1.5, T2.4, T3.6, T5.1–T5.5 | P0 | 4h | TODO |

**Person 5 total estimate: 20h.** P3 owns `expense_row.dart`; P5 defines required delete/Undo callback behavior and requests changes through P3 or an agreed PR.

### Person 6 — Statistics, Settings, Formatting and QA

| ID | Task | Main files | Depends on | Priority | Estimate | Status |
|---|---|---|---|---|---:|---|
| T6.1 | EGP formatter | `lib/core/formatters/egp_formatter.dart` | Day 1 amount-format decision | P1 | 2h | TODO |
| T6.2 | Statistics page with mock data | `lib/pages/statistics/statistics_page.dart` | T3.1/T3.2; T2.7 later | P1 | 3h | TODO |
| T6.3 | Settings page with mock settings | `lib/pages/settings/settings_page.dart` | T3.1/T3.2; T1.6 later | P1 | 3h | TODO |
| T6.4 | Currency card UI and async states | Settings page or agreed shared currency widget; service/provider owned by P2 | T2.5/T2.6, T3.5 | P1 | 2h | TODO |
| T6.5 | Replace generated counter test and complete QA tests | `test/widget_test.dart`, empty `test/**`, `integration_test/app_flow_test.dart` | implementation contracts; coordinate owners | P0 | 5h | TODO |
| T6.6 | Cross-screen QA, analyzer, build and demo | docs/QA checklist; avoid editing feature owners' source without PR | all integration PRs | P0 | 4h | TODO |

**Person 6 total estimate: 19h.** P6 owns QA coordination, not the implementation of P1/P2/P3 business providers or shared widgets.

## 5. Critical dependency rules

1. Day 1 lock meeting precedes all public contracts.
2. Enums and model field contracts precede serialization, storage, and provider implementations.
3. Storage and core providers precede real-data UI wiring.
4. Pure daily-limit and parser logic can be implemented in parallel after the model/category contract is locked.
5. Theme tokens precede final shared widgets and final screen styling.
6. Floating navigation and route names precede final ShellRoute integration.
7. P4/P5/P6 build screen layouts with sample data on Day 1; they must not wait for all providers.
8. Real-data integration occurs on Day 2 onward, once provider/widget/route signatures are published.
9. `ExpenseRow` has one owner (P3); P5 consumes its stable API for History delete/Undo.
10. Currency is a non-blocking enhancement for core offline flows; an unavailable rate must never prevent Home/expenses/history from opening.

See `PROJECT_PIPELINE.md` for the full Mermaid graph and daily timeline.

## 6. Global Definition of Done

Every task must satisfy `DEFINITION_OF_DONE.md`. At minimum:

- Compiles in the shared integration branch.
- No analyzer errors.
- `ref.watch` for displayed state; `ref.read` inside callbacks/actions.
- No hardcoded UI colors; semantic theme tokens only.
- Relevant loading/empty/error states.
- Business logic tests pass.
- PR reviewed by at least one other developer.
- No unapproved dependency/lockfile changes.

## 7. Required lock-meeting decisions

Resolve all items in `TEAM_DECISIONS.md` during Day 1, Hour 1. Do not silently choose different APIs mid-implementation.
