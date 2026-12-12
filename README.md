# Hasseb (حاسب)

Hasseb is a Flutter project for Egyptian university students who budget around a monthly allowance. The planned app answers **“How much can I spend today?”** and keeps expense entry, history and budget calculations available offline.

## Current implementation and gaps

| Area | What is in the repository |
|---|---|
| App | The entry point displays “Hasseb - repository scaffold”. The other 50 Dart files under `lib/` contain only comments. Routing, expense storage and budget calculations still need implementation. |
| Tests | One widget test checks the scaffold text. The other six test files, including the integration test, assert `true`. Offline saving, restart and budget totals still need behavioral tests. |
| Day 1 decisions | P1 and P5 need a decision on the Need/Want field. P2 needs to verify the currency codes, rate direction and timestamp from a real API response before P5 offers foreign currencies. |
| Submission | The checkout has no registered project image, demo screenshots or release APK. P3 owns the in-app image and P6 coordinates screenshots and release verification. |

## Six-person team responsibilities

| Member | Responsibility | First handoff |
|---|---|---|
| P1 | Models, storage, startup and expense/settings providers | Give P3, P4 and P5 a common save/load API. Verify that a saved expense keeps its ID after restart. |
| P2 | Budget math, Quick Add parser, history filters, statistics and currency lookup | Give P4 and P6 a fixed-date calculation with expected totals, and P5 a verified timestamped quote. |
| P3 | Theme, shared widgets, routing and app entry | Connect onboarding, Home and expense entry. Give P5 the shared expense-row callback. |
| P4 | Onboarding, Home and Quick Add | Save a valid budget and show the updated available amount immediately after an expense is added. |
| P5 | Expense form, Details, History, edit/delete and Undo | Save an EGP expense offline and open it from History by ID. |
| P6 | Statistics, Settings, integration tests and release QA | Prepare the offline restart test, then check the integrated app on a device and record the results. |

P1 owns the shared exception contract. P4 owns the Home-specific widgets and P5 owns the month selector. P3 owns the remaining shared widgets. Use the existing task IDs when opening issues. [Detailed assignments and acceptance criteria](TASKS.md#six-member-handoff) · [Task issue form](.github/ISSUE_TEMPLATE/task.yml) · [Pull request template](.github/PULL_REQUEST_TEMPLATE.md)

## First offline demo · Day 2 target

1. Start offline with empty storage and the test date set to **1 March 2028**. Complete onboarding with a monthly budget of **EGP 3,100** and allowance day **1**.
2. Open Home. The 31-day cycle gives a daily target of **EGP 100**.
3. Save **Lunch** for **EGP 35**. Home should show **EGP 65** available, and History should contain one Lunch entry.
4. Close and reopen the app while offline. It should open directly to Home with the same budget, available amount and single expense.

The full walkthrough also covers a cross-month edit, Undo and cached exchange rates. [Shared offline acceptance scenario](TASKS.md#shared-offline-acceptance-scenario)

## Problem statement

Students commonly receive a monthly allowance but need a clear, practical answer for the current day. Hasseb converts a monthly budget into an allowance cycle, shows spending remaining today, and keeps core tracking usable without internet access.

## Product goals

- Make today's safe spending amount immediately understandable.
- Track expenses accurately across days and allowance cycles.
- Keep historical expense values stable when exchange rates change.
- Work offline for expense entry, history, budgets, statistics, and settings.
- Provide a polished, maintainable MVP within five development days.

## Target audience

Egyptian university students aged approximately 18–23 who live on a monthly allowance or regular small income and spend on food, transport, phone/internet, study materials, outings, bills, and health.

## Planned user lifecycle

1. First launch shows onboarding.
2. The user enters a monthly budget and allowance day (1–28).
3. Home calculates the allowance cycle and shows available spending for today.
4. The user adds an expense manually or through Quick Add.
5. The expense is saved locally and appears immediately in Home and History.
6. The user searches, filters, edits, deletes, or restores an expense.
7. Statistics summarize the selected calendar month by category.
8. Settings updates the budget, allowance day, theme, and optional currency display.
9. Data remains available offline.
10. For a foreign-currency expense, the app takes a rate snapshot at save time.

## Daily and monthly budget management

- Daily spending control and monthly budget management are equally important MVP goals.
- Home answers today's safe spending question; Settings and budget cycles control the larger monthly allowance.
- Monthly budget and allowance day define the budget cycle.
- The allowance cycle runs from one allowance day to the next.
- History and Statistics use calendar months.
- Home calculates today's spent amount, remaining cycle budget, days left, and available spending now.
- All spending calculations use stored EGP amounts.

## MVP scope decision: Need/Want

The proposed Expense model lists `isNeed`, but the team has not approved whether Need/Want belongs in the five-day MVP. It remains pending: either retain the field and form selector or defer both to stretch scope. No separate expense type or duplicate Need/Want model may be added before the Day 1 decision.

## Planned application features

- Onboarding and route guard
- Home daily-limit card and allowance countdown
- Quick Add
- Expense add/edit/delete, Expense Details, and 3-second Undo
- History search, category/month filters, grouping, and pagination
- Statistics by category
- Monthly budget and allowance settings
- Light, dark, and system themes
- Offline-first local persistence
- Optional live currency-rate lookup with timestamped cache fallback

## Planned screens and routes

| Screen | Route | Purpose |
|---|---|---|
| Onboarding | `/onboarding` | Set budget and allowance day |
| Home | `/` | Daily limit, countdown, Quick Add, today's expenses |
| History | `/history` | Search, filter, edit, delete, and Undo |
| Statistics | `/stats` | Calendar-month category totals and insight |
| Settings | `/settings` | Budget, allowance day, theme, currency status |
| Add/Edit expense | `/expenses/add`, `/expenses/:id/edit` | Create or update an expense |
| Expense details | `/expenses/:id` | Show original currency, EGP conversion, applied rate and timestamp |

## Multi-currency expense management

The approved MVP includes EGP. The exact additional currencies and the real API response support must be locked on Day 1; README and tasks will not promise currencies until P2 verifies the API. Foreign-currency expenses use the exchange rate available when the user records/saves the expense.

Every saved expense permanently stores:

- ID and title
- Original amount and currency code
- Applied EGP-per-unit exchange rate
- Stored converted EGP amount
- Exchange-rate timestamp
- Category and wallet
- Date and optional note
- Need/Want value only if the Day 1 MVP decision includes `isNeed`

EGP expenses use `exchangeRate = 1`. Historical expenses never recalculate when rates change. Offline conversion uses only an actual cached rate together with its timestamp. The app never invents or estimates a rate.

All financial totals, budgets, filters, and statistics use `amountInEgp`.

## Offline-first functionality

Settings and expenses are stored on the device. The app starts and supports core workflows without network access. Currency lookup is optional and must never block app startup or unrelated core features. Ordinary EGP expenses remain available offline. A foreign-currency expense cannot be finalized without a valid live or timestamped cached rate. Cached rates are real snapshots, never invented values.

## Exchange-rate snapshot rule

At save time, the app selects the current available rate and snapshots it into the expense. Editing a title or note preserves the conversion snapshot. Changing currency or original amount requires an explicit new conversion. Historical EGP amounts never recalculate when the exchange rate later changes. Purchase date and exchange-rate timestamp are separate values.

## Technology stack

The versions below come from `pubspec.yaml`:

- Flutter SDK and Dart `^3.14.2`
- `flutter_riverpod ^3.5.0`
- `go_router ^18.2.0`
- `dio ^5.11.1`
- `shared_preferences ^2.5.6`
- `intl ^0.20.3`
- `flutter_slidable ^5.2.0`
- `material_ui ^1.1.0`
- `cupertino_icons ^1.0.8`
- `flutter_lints ^6.0.0`

## Project architecture

```text
lib/
  app.dart                 # application root
  main.dart                # Flutter entry point
  router.dart              # routes and navigation
  core/                    # constants, errors, formatters, utilities, validators
  enums/                   # category, wallet, expense type
  models/                  # data contracts and JSON mapping
  logic/                   # pure calculation and parser logic
  providers/               # Riverpod state and derived state
  services/                # local storage and network services
  pages/                   # onboarding and application screens
  theme/                   # semantic design tokens and ThemeData
  widgets/                 # reusable UI components
test/                      # unit, provider, service, and widget tests
integration_test/          # end-to-end smoke coverage
```

Pure calculations and parsers must remain independent of Flutter. Widgets read state with `ref.watch`; callbacks and actions use `ref.read` or the approved Riverpod 3 equivalent.

## Prerequisites

- Flutter 3.50.2 or a compatible stable SDK
- Dart 3.14.2 or a compatible SDK allowed by `pubspec.yaml`
- Android/iOS/desktop tooling for the target device

## Installation

```bash
git clone https://github.com/the-pipline-team/hasseb.git
cd hasseb
flutter pub get
```

## Run

```bash
flutter run
```

## Five-day development roadmap

| Day | Outcome |
|---|---|
| 1 | Lock contracts, implement foundations, themes, models/storage scaffolds, and sample screens |
| 2 | Complete core providers and connect the main real-data flows |
| 3 | Complete Home, Quick Add, History, Statistics, currency, and primary user journeys |
| 4 | Themes, states, validation, edge cases, offline behavior, and regression tests |
| 5 | Device QA, bug fixes, analyzer/tests/build verification, and demo rehearsal |

## Submission requirements

- Main stays protected and receives changes through reviewed pull requests.
- Core MVP is complete and works offline.
- Foreign-currency expenses preserve original and converted values permanently.
- Every task has an owner, acceptance criteria, and passing applicable tests.
- `flutter analyze` is clean or blockers are documented.
- `flutter test` passes or failures are documented exactly.
- An Android or agreed target build runs successfully or the exact blocker is documented.
- A working 3-minute demo covers onboarding, add expense, Home, History, Statistics, settings, and offline behavior.

## Professor submission checklist

- Build at least 3–4 screens with a responsive layout.
- Use `go_router`, route parameters/data passing, and a redirect route guard.
- Use `Row`, `Column`, `Stack`, `ListView.builder`, and `GridView` where appropriate.
- Use `Form`, `TextFormField`, `GlobalKey<FormState>`, and visible validation.
- Use Dio to call a real API and map JSON into a typed model.
- Keep API services separate from UI and provide loading/error/empty/retry states.
- Persist local data with SharedPreferences and verify it survives restart.
- Implement `ThemeData` and an accessible light/dark theme.
- Register and display at least one project image with `Image.asset`.
- Follow reusable-code, naming, `const`, `super.key`, and controller-disposal conventions.
- Publish the source publicly and include README documentation, screenshots, and a release APK.
- Riverpod is strongly recommended, but it is not an official mandatory course technology.

The authoritative implementation plan is [TASKS.md](TASKS.md). README and TASKS are the only official project documentation entry points.
